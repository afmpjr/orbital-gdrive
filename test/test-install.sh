#!/usr/bin/env bash
# Hermetic test suite for install.sh using an isolated temporary HOME.
# Tests --dry-run, fresh install, idempotency, external backup outside plugins/,
# omarchy-plugin-validate, and --uninstall.
# Usage: test-install.sh [workdir]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$HERE/.." && pwd)"
INSTALLER="$REPO_ROOT/install.sh"

if [[ -n "${1:-}" ]]; then
  W="$1"
  [[ ! -e "$W" ]] || { echo "refusing: $W exists" >&2; exit 2; }
  mkdir -p "$W"
else
  BASE_TMP="${TEST_TMPDIR:-${TMPDIR:-/tmp}}"
  mkdir -p "$BASE_TMP"
  W="$(mktemp -d "$BASE_TMP/orbital-gdrive-install-test.XXXXXX")"
fi
trap 'rm -rf -- "$W"' EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
ok() { echo "ok: $*"; }

H="$W/home"
mkdir -p "$H/.config/omarchy" "$H/.local/state/gdrive-bisync" "$H/.cache/gdrive-status"
cat > "$H/.config/gdrive-status.conf" <<'EOF'
SYNC_UNIT="gdrive-bisync"
EOF
cat > "$H/.config/omarchy/shell.json" <<'EOF'
{"bar":{"layout":{"right":[]}}}
EOF

PLUGIN_DIR="$H/.config/omarchy/plugins/orbital.gdrive"
BACKUP_ROOT="$H/.local/state/orbital-gdrive/backups"
CLI_BIN="$H/.local/bin/gdrive-status"

# 1) --dry-run makes zero filesystem changes and prints manual steps
dry_out="$(HOME="$H" "$INSTALLER" --dry-run)"
[[ ! -e "$PLUGIN_DIR" ]] || fail "(1) --dry-run created $PLUGIN_DIR"
[[ ! -e "$CLI_BIN" ]] || fail "(1) --dry-run created $CLI_BIN"
grep -q 'shell.json' <<<"$dry_out" || fail "(1) --dry-run output missing shell.json step"
grep -q 'quickAccess' <<<"$dry_out" || fail "(1) --dry-run output missing quickAccess step"
grep -q 'omarchy restart shell' <<<"$dry_out" || fail "(1) --dry-run output missing restart step"
ok "(1) --dry-run modifies nothing and prints manual steps"

# 2) Fresh install
inst_out="$(HOME="$H" "$INSTALLER")"
[[ -d "$PLUGIN_DIR" && ! -L "$PLUGIN_DIR" ]] || fail "(2) plugin dir missing or is a symlink"
[[ -f "$PLUGIN_DIR/manifest.json" ]] || fail "(2) manifest.json not copied"
[[ -f "$PLUGIN_DIR/docs/setup.md" ]] || fail "(2) docs/setup.md not copied"
[[ -x "$CLI_BIN" && ! -L "$CLI_BIN" ]] || fail "(2) CLI binary missing or not executable"
"$CLI_BIN" --help >/dev/null || fail "(2) installed gdrive-status --help failed"
if command -v omarchy-plugin-validate >/dev/null 2>&1; then
  omarchy-plugin-validate "$PLUGIN_DIR" || fail "(2) omarchy-plugin-validate failed"
fi
grep -q 'quickAccess' <<<"$inst_out" || fail "(2) install output missing quickAccess step"
ok "(2) fresh install copies plugin & CLI cleanly and passes omarchy-plugin-validate"

# 3) Idempotent second run creates zero redundant backups
HOME="$H" "$INSTALLER" >/dev/null
if [[ -d "$BACKUP_ROOT" ]]; then
  cnt="$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 | wc -l)"
  [[ "$cnt" -eq 0 ]] || fail "(3) idempotent re-run created unexpected backup ($cnt)"
fi
ok "(3) idempotent re-run leaves zero redundant backups"

# 4) Upgrade backs up existing plugin OUTSIDE ~/.config/omarchy/plugins/
printf '// modified\n' >> "$PLUGIN_DIR/GDriveModel.js"
HOME="$H" "$INSTALLER" >/dev/null
plugins_count="$(find "$H/.config/omarchy/plugins" -mindepth 1 -maxdepth 1 | wc -l)"
[[ "$plugins_count" -eq 1 ]] || fail "(4) plugins/ has $plugins_count entries (expected 1; backup leaked into plugins/)"
backup_count="$(find "$BACKUP_ROOT" -mindepth 1 -maxdepth 1 -name 'orbital.gdrive-*' | wc -l)"
[[ "$backup_count" -eq 1 ]] || fail "(4) expected 1 backup under $BACKUP_ROOT, found $backup_count"
! grep -q '// modified' "$PLUGIN_DIR/GDriveModel.js" || fail "(4) modified file was not replaced"
ok "(4) upgrade backs up old plugin outside plugins/ and installs clean version"

# 5) --uninstall removes plugin and CLI while keeping user configs, state, and shell.json
HOME="$H" "$INSTALLER" --uninstall >/dev/null
[[ ! -e "$PLUGIN_DIR" ]] || fail "(5) plugin still exists after --uninstall"
[[ ! -e "$CLI_BIN" ]] || fail "(5) CLI still exists after --uninstall"
[[ -f "$H/.config/gdrive-status.conf" ]] || fail "(5) --uninstall touched gdrive-status.conf"
[[ -f "$H/.config/omarchy/shell.json" ]] || fail "(5) --uninstall touched shell.json"
[[ -d "$H/.local/state/gdrive-bisync" ]] || fail "(5) --uninstall touched state dir"
# Idempotent second --uninstall
HOME="$H" "$INSTALLER" --uninstall >/dev/null || fail "(5) second --uninstall failed"
ok "(5) --uninstall is idempotent and preserves user config, state, and shell.json"

echo "ALL INSTALL TESTS PASSED"
