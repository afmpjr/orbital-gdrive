#!/usr/bin/env bash
# Hermetic test suite for cli/gdrive-status using stubs for systemctl, systemd-run, rclone, and df.
# No network, no real systemd mutations, no real rclone/Drive calls.
# Usage: test-gdrive-status.sh [workdir]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$HERE/.." && pwd)"
S="$REPO_ROOT/cli/gdrive-status"

if [[ -n "${1:-}" ]]; then
  W="$1"
  [[ ! -e "$W" ]] || { echo "refusing: $W exists" >&2; exit 2; }
  mkdir -p "$W"
else
  BASE_TMP="${TEST_TMPDIR:-${TMPDIR:-/tmp}}"
  mkdir -p "$BASE_TMP"
  W="$(mktemp -d "$BASE_TMP/gdrive-status-test.XXXXXX")"
fi
trap 'rm -rf -- "$W"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }

mkdir -p "$W/bin" "$W/basebin" "$W/home/.config" "$W/home/.local/state/gdrive-bisync" \
  "$W/home/.local/state/backup-offsite" "$W/home/.cache/gdrive-status" \
  "$W/local/sub" "$W/export/docs" "$W/runtime"

for t in bash env flock nice ionice date mkdir rm cat grep sed awk dirname basename tee find sort head tail stat readlink printf python3 sleep touch git; do
  src="$(command -v "$t" 2>/dev/null || true)"
  [[ -n "$src" ]] && ln -sf "$src" "$W/basebin/$t"
done

# Stub: df (supports -PB1 and -Pk, logs queried path, returns $STUB_DF_MOUNT)
cat > "$W/bin/df" <<'EOF'
#!/usr/bin/env bash
if [[ -n "${STUB_DF_LOG:-}" ]]; then
  echo "df $*" >> "$STUB_DF_LOG"
fi
mount_pt="${STUB_DF_MOUNT:-/mnt/storage}"
if [[ "${1:-}" == "-PB1" ]]; then
  echo "Filesystem         1-blocks         Used    Available Capacity Mounted on"
  echo "/dev/sdb3      100000000000  25000000000  75000000000      25% $mount_pt"
else
  echo "Filesystem     1024-blocks      Used Available Capacity Mounted on"
  echo "/dev/sdb3         97656250  24414062  73242188      25% $mount_pt"
fi
EOF
chmod +x "$W/bin/df"

# Stub: rclone (must NEVER be called during --json)
cat > "$W/bin/rclone" <<'EOF'
#!/usr/bin/env bash
echo "rclone $*" >> "${STUB_RCLONE_LOG:?}"
if [[ "${STUB_RCLONE_FORBID:-0}" == "1" ]]; then
  echo "ERROR: rclone must not be invoked!" >&2
  exit 99
fi
if [[ "${1:-}" == "size" ]]; then
  echo '{"count": 42, "bytes": 987654321}'
  exit 0
fi
exit 0
EOF
chmod +x "$W/bin/rclone"

# Stub: systemctl (reads JSON scenario from $STUB_UNITS_JSON and logs mutating calls)
cat > "$W/bin/systemctl" <<'EOF'
#!/usr/bin/env python3
import json, os, sys

args = sys.argv[1:]
if args and args[0] == "--user":
    args = args[1:]

log_path = os.environ["STUB_SC_LOG"]
state_path = os.environ["STUB_UNITS_JSON"]

with open(state_path, "r", encoding="utf-8") as fh:
    units = json.load(fh)

if not args:
    sys.exit(2)

cmd = args[0]
if cmd == "show":
    req_units = []
    req_props = []
    i = 1
    while i < len(args):
        if args[i] == "-p" and i + 1 < len(args):
            req_props.append(args[i + 1])
            i += 2
        elif args[i].startswith("--property="):
            req_props.extend(args[i].split("=", 1)[1].split(","))
            i += 1
        else:
            req_units.append(args[i])
            i += 1
    blocks = []
    for u in req_units:
        props = units.get(u, {"Id": u, "LoadState": "not-found", "ActiveState": "inactive"})
        lines = []
        for p in req_props:
            lines.append(f"{p}={props.get(p, '')}")
        blocks.append("\n".join(lines))
    sys.stdout.write("\n\n".join(blocks) + "\n")
    sys.exit(0)

with open(log_path, "a", encoding="utf-8") as logf:
    logf.write("systemctl " + " ".join(args) + "\n")

if cmd == "start":
    targets = [a for a in args[1:] if not a.startswith("-")]
    if os.environ.get("STUB_START_RC75") == "1" and any(t.endswith(".service") for t in targets):
        sys.exit(75)
    for t in targets:
        if t in units and t.endswith(".timer"):
            units[t]["ActiveState"] = "active"
            units[t]["SubState"] = "waiting"
    with open(state_path, "w", encoding="utf-8") as fh:
        json.dump(units, fh)
    sys.exit(0)

if cmd == "stop":
    targets = [a for a in args[1:] if not a.startswith("-")]
    for t in targets:
        if t in units and t.endswith(".timer"):
            units[t]["ActiveState"] = "inactive"
            units[t]["SubState"] = "dead"
    with open(state_path, "w", encoding="utf-8") as fh:
        json.dump(units, fh)
    sys.exit(0)

if cmd == "reset-failed":
    sys.exit(0)

if cmd == "is-active":
    sys.exit(1)

sys.exit(0)
EOF
chmod +x "$W/bin/systemctl"

# Stub: systemd-run
cat > "$W/bin/systemd-run" <<'EOF'
#!/usr/bin/env python3
import os, sys
with open(os.environ["STUB_SR_LOG"], "a", encoding="utf-8") as fh:
    fh.write("systemd-run " + " ".join(sys.argv[1:]) + "\n")
sys.exit(0)
EOF
chmod +x "$W/bin/systemd-run"

export PATH="$W/bin:$W/basebin"
export HOME="$W/home"
export XDG_RUNTIME_DIR="$W/runtime"
export LOCK_FILE="$W/runtime/gdrive-status.lock"
export LOCAL_DIR="$W/local"
export EXPORT_DIR="$W/export"
export GDRIVE_LOG_DIR="$W/home/.local/state/gdrive-bisync"
export BACKUP_LOG_DIR="$W/home/.local/state/backup-offsite"
export GDRIVE_PAUSE_FILE="$GDRIVE_LOG_DIR/paused.json"
export GDRIVE_STATUS_CACHE_DIR="$W/home/.cache/gdrive-status"
export GDRIVE_STATUS_DISK_MOUNT="/mnt/storage"
export GDRIVE_STATUS_NOW="2026-12-01T10:00:00Z"
export STUB_DF_MOUNT="/mnt/storage"
export STUB_DF_LOG="$W/df.log"
export STUB_UNITS_JSON="$W/units.json"
export STUB_SC_LOG="$W/sc.log"
export STUB_SR_LOG="$W/sr.log"
export STUB_RCLONE_LOG="$W/rclone.log"
export STUB_RCLONE_FORBID=1
unset GDRIVE_STATUS_LANG ORBITAL_LANG || true
export LANG="en_US.UTF-8"

cat > "$W/home/.config/gdrive-bisync.conf" <<EOF
GDRIVE_BISYNC_REMOTE="gdrive:"
LOCAL_DIR="$W/local"
EXPORT_DIR="$W/export"
EOF
cat > "$W/home/.config/backup-offsite.conf" <<EOF
BACKUP_OFFSITE_REMOTE="gdrive-crypt:"
EOF

printf 'hello' > "$W/local/a.txt"
printf '1234567890' > "$W/local/sub/b.bin"
printf 'docdata' > "$W/export/docs/note.docx"

write_units() {
  python3 - "$STUB_UNITS_JSON" "$@" <<'PY'
import json, sys
out = sys.argv[1]
mode = sys.argv[2]
base = {
  "gdrive-bisync.service": {
    "Id": "gdrive-bisync.service", "LoadState": "loaded", "ActiveState": "inactive",
    "Result": "success", "ExecMainStatus": "0",
    "ExecMainStartTimestamp": "Tue 2026-12-01 04:30:00 UTC",
    "ExecMainExitTimestamp": "Tue 2026-12-01 04:31:15 UTC",
  },
  "gdrive-bisync.timer": {
    "Id": "gdrive-bisync.timer", "LoadState": "loaded", "ActiveState": "active",
    "NextElapseUSecRealtime": "Wed 2026-12-02 04:30:00 UTC",
  },
  "gdrive-export.service": {
    "Id": "gdrive-export.service", "LoadState": "loaded", "ActiveState": "inactive",
    "Result": "success", "ExecMainStatus": "0",
    "ExecMainStartTimestamp": "Tue 2026-12-01 05:00:00 UTC",
    "ExecMainExitTimestamp": "Tue 2026-12-01 05:00:45 UTC",
  },
  "gdrive-export.timer": {
    "Id": "gdrive-export.timer", "LoadState": "loaded", "ActiveState": "active",
    "NextElapseUSecRealtime": "Wed 2026-12-02 05:00:00 UTC",
  },
  "backup-offsite.service": {
    "Id": "backup-offsite.service", "LoadState": "loaded", "ActiveState": "inactive",
    "Result": "success", "ExecMainStatus": "0",
    "ExecMainStartTimestamp": "Tue 2026-12-01 03:00:00 UTC",
    "ExecMainExitTimestamp": "Tue 2026-12-01 03:03:20 UTC",
  },
  "backup-offsite.timer": {
    "Id": "backup-offsite.timer", "LoadState": "loaded", "ActiveState": "active",
    "NextElapseUSecRealtime": "Wed 2026-12-02 03:00:00 UTC",
  },
}
if mode == "never":
    for s in ("gdrive-bisync.service", "gdrive-export.service", "backup-offsite.service"):
        base[s]["ExecMainStartTimestamp"] = ""
        base[s]["ExecMainExitTimestamp"] = ""
elif mode == "error":
    base["gdrive-bisync.service"]["Result"] = "exit-code"
    base["gdrive-bisync.service"]["ExecMainStatus"] = "1"
elif mode == "exit75":
    base["gdrive-bisync.service"]["Result"] = "success"
    base["gdrive-bisync.service"]["ExecMainStatus"] = "75"
elif mode == "syncing":
    base["gdrive-bisync.service"]["ActiveState"] = "active"
    base["gdrive-bisync.service"]["ExecMainExitTimestamp"] = ""
elif mode == "stale":
    base["backup-offsite.service"]["ExecMainStartTimestamp"] = "Sun 2026-11-29 03:00:00 UTC"
    base["backup-offsite.service"]["ExecMainExitTimestamp"] = "Sun 2026-11-29 03:02:00 UTC"
elif mode == "sync_only":
    base = {
      "gdrive-bisync.service": base["gdrive-bisync.service"],
      "gdrive-bisync.timer": base["gdrive-bisync.timer"],
    }
elif mode == "none":
    base = {}
elif mode == "custom":
    base = {
      "my-sync.service": dict(base["gdrive-bisync.service"], Id="my-sync.service"),
      "my-sync.timer": dict(base["gdrive-bisync.timer"], Id="my-sync.timer"),
      "my-backup.service": dict(base["backup-offsite.service"], Id="my-backup.service"),
      "my-backup.timer": dict(base["backup-offsite.timer"], Id="my-backup.timer"),
    }

with open(out, "w", encoding="utf-8") as fh:
    json.dump(base, fh)
PY
}

# 1) Never state (no logs, no systemd timestamps)
: > "$STUB_RCLONE_LOG"
write_units never
out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["schema_version"] == 1
assert d["overall"] == "warning"
for k in ("sync", "export", "backup"):
    assert d[k]["state"] == "never", (k, d[k])
    assert d[k]["last_run"] is None
assert d["sync"]["local_files"] == 2
assert d["sync"]["local_size_bytes"] == 15
assert d["export"]["exported_files"] == 1
assert d["export"]["export_size_bytes"] == 7
assert d["disk"] == {"mount": "/mnt/storage", "total_bytes": 100000000000, "free_bytes": 75000000000, "used_percent": 25.0}
assert d["backup"]["remote_size_bytes"] is None
assert d["paused"] == {"is_paused": False, "since": None, "resume_at": None}
PY
[[ ! -s "$STUB_RCLONE_LOG" ]] || fail "(1) --json called rclone!"
ok "(1) never state, schema_version=1, local/export/disk metrics, and --json never calls rclone"

# 2) OK state + log parsing + secret redaction + cache TTL 36h
cat > "$GDRIVE_LOG_DIR/gdrive-bisync-2026-12-01.log" <<'EOF'
2026-12-01 04:30:00 start mode=run
2026-12-01 04:30:01 local free space: 372047 MiB at /mnt/storage/user/google-drive (min 10240 MiB)
2026-12-01 04:30:02 check-access sentinels verified on both sides (RCLONE_TEST)
2026/12/01 04:30:10 NOTICE: SECRET_FOLDER_ALPHA/secret_tax_return_2026.pdf: Duplicate object found in source - ignoring
2026/12/01 04:30:15 INFO  : TOP_SECRET_DOSSIER/confidential-budget.xlsx: Copied (new)
2026/12/01 04:31:15 INFO  : Bisync successful
2026/12/01 04:31:15 INFO  :
Transferred:   	   10.000 KiB / 10.000 KiB, 100%, 0 B/s, ETA -
Checks:              100 / 100, 100%, Listed 200
Transferred:            3 / 3, 100%
Elapsed time:        1m15s

2026-12-01 04:31:15 finished OK (mode=run)
EOF

cat > "$GDRIVE_LOG_DIR/gdrive-export-2026-12-01.log" <<'EOF'
2026-12-01 05:00:00 start mode=run
2026-12-01 05:00:10 native Google documents listed for export: 12
2026-12-01 05:00:45 finished OK (mode=run, listed=12)
EOF

cat > "$BACKUP_LOG_DIR/backup-offsite-2026-12-01.log" <<'EOF'
2026-12-01 03:00:00 start mode=run
2026-12-01 03:00:05 planned upload: 350 MiB (limit 2048 MiB)
2026-12-01 03:00:40 shared_postgres: 3 dump(s) processed, 3 sent, 0 failed, 1 pruned
2026-12-01 03:02:10 ai-memory: 1 archive created (123456 bytes), 1 sent, 0 failed, 0 pruned (keep=7)
2026-12-01 03:03:20 env files: 19 listed, 19 sent, 0 missing, 0 failed (paths and contents are never logged)
2026-12-01 03:03:20 finished OK (mode=run)
EOF

cat > "$GDRIVE_STATUS_CACHE_DIR/remote_size.json" <<'EOF'
{"checked_at": "2026-12-01T09:00:00Z", "size_bytes": 555666777}
EOF

write_units ok
out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
raw = sys.argv[1]
d = json.loads(raw)
assert d["overall"] == "ok", d
assert d["sync"]["state"] == "ok"
assert d["export"]["state"] == "ok"
assert d["backup"]["state"] == "ok"
assert d["sync"]["last_counts"] == {"transferred": 3, "deleted": 0, "conflicts": 0, "errors": 0}
assert d["backup"]["last_log_summary"] == {
    "postgres_dumps": 3,
    "ai_memory_archives": 1,
    "env_sent": 19,
    "env_failed": 0,
    "failed_stages": [],
}
assert d["backup"]["remote_size_bytes"] == 555666777
for secret in ("SECRET_FOLDER_ALPHA", "secret_tax_return_2026", "TOP_SECRET_DOSSIER", "confidential-budget"):
    assert secret not in raw, f"leaked {secret}"
assert len(d["log"]) <= 30
PY
[[ ! -s "$STUB_RCLONE_LOG" ]] || fail "(2) --json called rclone!"
ok "(2) ok state, counts/summary parsed, NOTICE duplicate ignored, fresh cache read without rclone"

# 2b) 12h-old cache is still valid under 36h TTL (supports 1x/day post-backup refresh)
cat > "$GDRIVE_STATUS_CACHE_DIR/remote_size.json" <<'EOF'
{"checked_at": "2026-11-30T22:00:00Z", "size_bytes": 555666777}
EOF
out="$(STUB_RCLONE_FORBID=1 "$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["backup"]["remote_size_bytes"] == 555666777, d
PY
[[ ! -s "$STUB_RCLONE_LOG" ]] || fail "(2b) --json called rclone!"
ok "(2b) 12h-old cache remains valid under 36h TTL without calling rclone"

# 3) Expired cache (>36h -> null) + privacy redaction on ERROR/WARN lines
cat > "$GDRIVE_STATUS_CACHE_DIR/remote_size.json" <<'EOF'
{"checked_at": "2026-11-29T21:00:00Z", "size_bytes": 555666777}
EOF

cat > "$GDRIVE_LOG_DIR/gdrive-bisync-2026-12-01.log" <<'EOF'
2026-12-01 04:30:00 start mode=run
2026/12/01 04:30:10 ERROR : UltraSecretDir/my_private_passport.pdf: Failed to copy: googleapi: Error 403: https://oauth2.googleapis.com/token?access_token=DUMMY_SAMPLE_TOKEN cannotDownloadAbusiveFile
2026/12/01 04:30:11 WARNING: Personal_Taxes_2026/payroll.xlsx: Conflict detected, renaming to Personal_Taxes_2026/payroll.conflict1.xlsx
2026-12-01 04:31:00 ERROR: bisync failed (mode=run, rc=1; see /opt/sampleuser/.local/state/gdrive-bisync/gdrive-bisync-2026-12-01.log)
EOF
cat > "$BACKUP_LOG_DIR/backup-offsite-2026-12-01.log" <<'EOF'
2026-12-01 03:00:00 start mode=run
2026-12-01 03:01:00 WARN: /srv/secret-saas/.env.production failed once, retrying
2026-12-01 03:02:00 shared_postgres: 3 dump(s) processed, 3 sent, 0 failed, 0 pruned
2026-12-01 03:02:30 ai-memory: 1 archive created (1000 bytes), 1 sent, 0 failed, 0 pruned (keep=7)
2026-12-01 03:03:00 env files: 10 listed, 9 sent, 1 missing, 0 failed (paths and contents are never logged)
2026-12-01 03:03:00 finished OK (mode=run)
EOF

write_units error
rc=0
out="$("$S" --json)" || rc=$?
[[ $rc -eq 0 ]] || fail "(3) --json exited non-zero ($rc) when sync had error"
python3 - "$out" <<'PY'
import json, sys
raw = sys.argv[1]
d = json.loads(raw)
assert d["overall"] == "error", d
assert d["sync"]["state"] == "error"
assert d["backup"]["state"] == "warning"
assert d["backup"]["remote_size_bytes"] is None
assert len(d["log"]) <= 30
joined = "\n".join(x["message"] for x in d["log"])
for secret in (
    "UltraSecretDir",
    "my_private_passport",
    "DUMMY_SAMPLE_TOKEN",
    "oauth2.googleapis.com",
    "Personal_Taxes_2026",
    "payroll",
    "secret-saas",
    ".env.production",
    "/opt/sampleuser/.local/state",
):
    assert secret not in joined, f"SECRET LEAKED in log: {secret} -> {joined}"
assert "<file>" in joined and "<path>" in joined and "<url>" in joined
PY
ok "(3) error state exits 0, expired cache returns null, all secret paths/.env/tokens redacted"

# 4) Exit 75 is NOT error; stale >36h is warning; conflicts -> warning; syncing -> syncing
cat > "$GDRIVE_LOG_DIR/gdrive-bisync-2026-12-01.log" <<'EOF'
2026-12-01 04:30:00 start mode=run
2026/12/01 04:30:10 NOTICE: SecretDoc/notes.txt: Renaming Path1 to SecretDoc/notes.conflict1.txt
2026-12-01 04:31:00 finished OK (mode=run)
EOF
cat > "$BACKUP_LOG_DIR/backup-offsite-2026-12-01.log" <<'EOF'
2026-11-29 03:00:00 start mode=run
2026-11-29 03:02:00 finished OK (mode=run)
EOF

write_units exit75
out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["sync"]["state"] == "warning"
assert d["sync"]["last_counts"]["conflicts"] == 1
assert d["sync"]["last_run"]["exit_code"] == 75
assert d["sync"]["last_run"]["result"] == "success"
assert d["overall"] == "warning"
PY

cat > "$GDRIVE_LOG_DIR/gdrive-bisync-2026-12-01.log" <<'EOF'
2026-12-01 04:30:00 start mode=run
2026-12-01 04:31:00 finished OK (mode=run)
EOF
write_units stale
out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["sync"]["state"] == "ok"
assert d["backup"]["state"] == "warning"
assert d["overall"] == "warning"
PY

write_units syncing
out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["sync"]["state"] == "syncing"
assert d["overall"] == "syncing"
PY
ok "(4) exit 75 not treated as error; conflicts & >36h stale trigger warning; active service triggers syncing"

# 5) Pause (default 24h, reject >7d, stops only bisync/export timers, schedules systemd-run) & Resume
write_units ok
: > "$STUB_SC_LOG"
: > "$STUB_SR_LOG"
rc=0; "$S" --pause --for 8d >/dev/null 2>&1 || rc=$?
[[ $rc -eq 2 ]] || fail "(5) expected exit 2 for --for 8d, got $rc"

rc=0; "$S" --pause --for 0s >/dev/null 2>&1 || rc=$?
[[ $rc -eq 2 ]] || fail "(5) expected exit 2 for --for 0s, got $rc"

p_out="$("$S" --pause)"
python3 - "$p_out" "$GDRIVE_PAUSE_FILE" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["paused"] is True
assert res["duration_seconds"] == 86400
with open(sys.argv[2], "r", encoding="utf-8") as fh:
    pf = json.load(fh)
assert pf["since"] == "2026-12-01T10:00:00Z"
assert pf["resume_at"] == "2026-12-02T10:00:00Z"
PY
grep -q '^systemctl stop gdrive-bisync.timer gdrive-export.timer$' "$STUB_SC_LOG" || fail "(5) timers not stopped"
! grep -q 'backup-offsite' "$STUB_SC_LOG" || fail "(5) backup-offsite timer must NEVER be touched by --pause!"
grep -q -- '--on-active=86400s --unit=gdrive-status-auto-resume' "$STUB_SR_LOG" || fail "(5) transient timer not scheduled"
grep -q -- '--resume' "$STUB_SR_LOG" || fail "(5) transient timer missing --resume"

out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["paused"] == {"is_paused": True, "since": "2026-12-01T10:00:00Z", "resume_at": "2026-12-02T10:00:00Z"}
assert d["sync"]["state"] == "paused"
assert d["export"]["state"] == "paused"
assert d["backup"]["state"] == "ok"
assert d["overall"] == "paused"
PY

"$S" --pause --for 7d >/dev/null

: > "$STUB_SC_LOG"
: > "$STUB_SR_LOG"
sn_out="$("$S" --sync-now --with-export)"
python3 - "$sn_out" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["started"] is True
assert res["paused"] is True
assert res["units"] == ["gdrive-bisync.service", "gdrive-export.service"]
PY
grep -q '^systemctl start --no-block gdrive-bisync.service$' "$STUB_SC_LOG" || fail "(5) --sync-now did not start gdrive-bisync.service"
grep -q -- '--unit=gdrive-status-export-followup' "$STUB_SR_LOG" || fail "(5) --with-export did not queue followup export"

: > "$STUB_SC_LOG"
r_out="$("$S" --resume)"
python3 - "$r_out" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["resumed"] is True
assert res["was_paused"] is True
PY
[[ ! -e "$GDRIVE_PAUSE_FILE" ]] || fail "(5) paused.json not removed by --resume"
grep -q '^systemctl start gdrive-bisync.timer gdrive-export.timer$' "$STUB_SC_LOG" || fail "(5) timers not started on resume"
grep -q '^systemctl stop gdrive-status-auto-resume.timer$' "$STUB_SC_LOG" || fail "(5) transient timer not cancelled on resume"
"$S" --resume >/dev/null || fail "(5) second --resume not idempotent"
ok "(5) pause/resume idempotent, max 7d enforced, backup-offsite untouched, sync-now allowed while paused"

# 6) --sync-now respects shared lock (exit 75 handled)
: > "$STUB_SC_LOG"
sn_locked=$(
  exec 8>"$LOCK_FILE"
  flock -n 8
  "$S" --sync-now
)
python3 - "$sn_locked" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["started"] is False
assert res["exit_code"] == 75
PY
! grep -q '^systemctl start ' "$STUB_SC_LOG" || fail "(6) --sync-now started unit despite held lock"

sn_rc75=$(STUB_START_RC75=1 "$S" --sync-now)
python3 - "$sn_rc75" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["started"] is False
assert res["exit_code"] == 75
PY
ok "(6) --sync-now respects shared lock and handles exit 75 cleanly"

# 7) Max 30 log entries + human output in en (default) and pt-BR (ORBITAL_LANG=pt_BR)
python3 - "$GDRIVE_LOG_DIR/gdrive-bisync-2026-12-01.log" <<'PY'
import sys
with open(sys.argv[1], "w", encoding="utf-8") as fh:
    fh.write("2026-12-01 04:00:00 start mode=run\n")
    for i in range(45):
        fh.write(f"2026-12-01 04:01:{i:02d} WARN: SecretDir{i}/file_{i}.txt warning number {i}\n")
    fh.write("2026-12-01 04:02:00 finished OK (mode=run)\n")
PY
out="$("$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert len(d["log"]) == 30, len(d["log"])
assert all("SecretDir" not in item["message"] for item in d["log"])
PY
human_en="$("$S")"
grep -q 'overall status:' <<<"$human_en" || fail "(7) human en summary missing expected header"
human_pt="$(ORBITAL_LANG=pt_BR "$S")"
grep -q 'estado geral:' <<<"$human_pt" || fail "(7) human pt-BR summary missing expected header"
ok "(7) log capped at 30 entries and human en/pt-BR summaries work"

# 7b) --refresh-cache respects shared flock, passes/validates --tpslimit, and populates cache for --json without rclone
: > "$STUB_RCLONE_LOG"
rm -f "$GDRIVE_STATUS_CACHE_DIR/remote_size.json"
ref_locked=$(
  exec 8>"$LOCK_FILE"
  flock -n 8
  STUB_RCLONE_FORBID=0 "$S" --refresh-cache
)
python3 - "$ref_locked" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["refreshed"] is False and res["exit_code"] == 75, res
PY
[[ ! -s "$STUB_RCLONE_LOG" ]] || fail "(7b) --refresh-cache invoked rclone while shared lock was held"

: > "$STUB_RCLONE_LOG"
ref_ok=$(STUB_RCLONE_FORBID=0 "$S" --refresh-cache)
python3 - "$ref_ok" <<'PY'
import json, sys
res = json.loads(sys.argv[1])
assert res["refreshed"] is True, res
assert res["remote_size_bytes"] == 987654321, res
PY
grep -q '^rclone size --json --tpslimit 2 --tpslimit-burst 1 gdrive-crypt:$' "$STUB_RCLONE_LOG" || fail "(7b) missing default --tpslimit in rclone size call: $(cat "$STUB_RCLONE_LOG")"

: > "$STUB_RCLONE_LOG"
TPSLIMIT="0" TPSLIMIT_BURST="invalid" STUB_RCLONE_FORBID=0 "$S" --refresh-cache >/dev/null
grep -q '^rclone size --json --tpslimit 2 --tpslimit-burst 1 gdrive-crypt:$' "$STUB_RCLONE_LOG" || fail "(7b) invalid TPSLIMIT did not fall back to defaults: $(cat "$STUB_RCLONE_LOG")"

: > "$STUB_RCLONE_LOG"
TPSLIMIT="4" TPSLIMIT_BURST="2" STUB_RCLONE_FORBID=0 "$S" --refresh-cache >/dev/null
grep -q '^rclone size --json --tpslimit 4 --tpslimit-burst 2 gdrive-crypt:$' "$STUB_RCLONE_LOG" || fail "(7b) custom TPSLIMIT/TPSLIMIT_BURST not honoured: $(cat "$STUB_RCLONE_LOG")"

: > "$STUB_RCLONE_LOG"
out="$(STUB_RCLONE_FORBID=1 "$S" --json)"
python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["backup"]["remote_size_bytes"] == 987654321, d
PY
[[ ! -s "$STUB_RCLONE_LOG" ]] || fail "(7b) --json invoked rclone after --refresh-cache!"
ok "(7b) --refresh-cache respects shared flock & --tpslimit; --json reads refreshed cache without rclone"

# 8) Portability: gdrive-status.conf, auto-detected disk mount from LOCAL_DIR, partial & all not_configured
(
  unset LOCAL_DIR EXPORT_DIR GDRIVE_LOG_DIR BACKUP_LOG_DIR GDRIVE_PAUSE_FILE GDRIVE_STATUS_DISK_MOUNT || true
  mkdir -p "$W/custom/drive" "$W/custom/logs"
  printf 'custom-file' > "$W/custom/drive/readme.txt"
  cat > "$W/custom/logs/my-sync.log" <<'EOF'
2026/12/01 04:31:15 INFO  : Bisync successful
2026/12/01 04:31:15 INFO  :
Transferred:   	   0 B / 0 B, -, 0 B/s, ETA -
Checks:              10 / 10, 100%, Listed 10
Elapsed time:        5s
EOF
  cat > "$W/home/.config/gdrive-status.conf" <<EOF
SYNC_UNIT="my-sync"
EXPORT_UNIT=""
BACKUP_UNIT="my-backup"
LOCAL_DIR="$W/custom/drive"
GDRIVE_LOG_DIR="$W/custom/logs"
SYNC_LOG_PREFIX="my-sync"
TPSLIMIT="3"
TPSLIMIT_BURST="2"
EOF
  write_units custom
  : > "$STUB_DF_LOG"
  : > "$STUB_RCLONE_LOG"
  export STUB_DF_MOUNT="$W/custom"
  out="$("$S" --json)"
  python3 - "$out" "$W/custom/drive" "$W/custom" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["overall"] == "ok", d
assert d["sync"]["state"] == "ok", d["sync"]
assert d["sync"]["local_dir"] == sys.argv[2]
assert d["sync"]["local_files"] == 1
assert d["export"]["state"] == "not_configured", d["export"]
assert d["export"]["export_dir"] is None
assert d["backup"]["state"] == "ok", d["backup"]
assert d["disk"]["mount"] == sys.argv[3], d["disk"]
PY
  grep -q -- "$W/custom/drive" "$STUB_DF_LOG" || fail "(8) df was not queried on LOCAL_DIR when DISK_MOUNT unset"
  STUB_RCLONE_FORBID=0 "$S" --refresh-cache >/dev/null
  grep -q '^rclone size --json --tpslimit 3 --tpslimit-burst 2 gdrive-crypt:$' "$STUB_RCLONE_LOG" || fail "(8) gdrive-status.conf TPSLIMIT/TPSLIMIT_BURST not applied"

  # Pause with only my-sync configured must only stop my-sync.timer
  : > "$STUB_SC_LOG"
  "$S" --pause --for 1h >/dev/null
  grep -q '^systemctl stop my-sync.timer$' "$STUB_SC_LOG" || fail "(8) custom pause did not stop only my-sync.timer"
  "$S" --resume >/dev/null

  # Sync-only (export and backup missing from systemd)
  rm -f "$W/home/.config/gdrive-status.conf"
  cat > "$W/home/.local/state/gdrive-bisync/gdrive-bisync-2026-12-01.log" <<'EOF'
2026-12-01 04:30:00 start mode=run
2026-12-01 04:31:15 finished OK (mode=run)
EOF
  write_units sync_only
  out="$("$S" --json)"
  python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["overall"] == "ok", d
assert d["sync"]["state"] == "ok"
assert d["export"]["state"] == "not_configured"
assert d["backup"]["state"] == "not_configured"
PY

  # None configured -> overall=not_configured, human hint, action errors cleanly
  write_units none
  out="$("$S" --json)"
  python3 - "$out" <<'PY'
import json, sys
d = json.loads(sys.argv[1])
assert d["overall"] == "not_configured", d
for k in ("sync", "export", "backup"):
    assert d[k]["state"] == "not_configured", (k, d[k])
PY
  human_nc="$("$S")"
  grep -q 'NOT_CONFIGURED' <<<"$human_nc" || fail "(8) missing NOT_CONFIGURED header"
  grep -q 'gdrive-status.conf' <<<"$human_nc" || fail "(8) missing config hint"
  rc=0; "$S" --sync-now >/dev/null 2>&1 || rc=$?
  [[ $rc -eq 1 ]] || fail "(8) expected rc=1 for --sync-now when not configured, got $rc"
)
ok "(8) portability: gdrive-status.conf, auto disk mount, partial/empty not_configured sections"

# 8b) Example backup unit schedules best-effort --refresh-cache cleanly without personal paths
EXAMPLE_BACKUP_SVC="$REPO_ROOT/examples/backup-offsite.service"
grep -qE '^ExecStopPost=-%h/\.local/bin/gdrive-status --refresh-cache$' "$EXAMPLE_BACKUP_SVC" || fail "(8b) examples/backup-offsite.service missing best-effort ExecStopPost=- refresh"
grep -qE '^TimeoutStopSec=[0-9]+s?$' "$EXAMPLE_BACKUP_SVC" || fail "(8b) examples/backup-offsite.service missing TimeoutStopSec"
grep -qE '^SuccessExitStatus=75$' "$EXAMPLE_BACKUP_SVC" || fail "(8b) examples/backup-offsite.service missing SuccessExitStatus=75"
ok "(8b) examples/backup-offsite.service declares best-effort ExecStopPost=- refresh, TimeoutStopSec, and SuccessExitStatus=75"

# 9) Git index mode 100755 and disk +x check
if git -C "$REPO_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  for p in cli/gdrive-status install.sh scripts/test-all.sh scripts/smoke-qml.sh scripts/test-pointer-qml.sh test/test-gdrive-status.sh test/test-install.sh; do
    [[ -x "$REPO_ROOT/$p" ]] || fail "(9) $p is not executable on disk"
    mode="$(git -C "$REPO_ROOT" ls-files -s -- "$p" | awk '{print $1}')"
    if [[ -n "$mode" && "$mode" != "100755" ]]; then
      fail "(9) $p git index mode is '$mode' (expected 100755)"
    fi
  done
  ok "(9) executable permissions verified on disk and git index"
fi

echo "ALL CLI TESTS PASSED"
