# Google Drive Status & Control CLI (`gdrive-status`)

Deterministic read/control CLI for Google Drive `rclone bisync`, native Google Docs export, and optional off-site backup systemd user units. Designed both for terminal diagnostics and as the JSON backend for the `orbital.gdrive` Omarchy plugin.

## Configuration (`~/.config/gdrive-status.conf`)

All unit names, paths, log directories, and mount points are configurable via `~/.config/gdrive-status.conf` (or `$GDRIVE_STATUS_CONF`) and environment variables. Environment variables always take precedence over config files, and `~/.config/gdrive-status.conf` takes precedence over auxiliary `~/.config/gdrive-bisync.conf` / `~/.config/backup-offsite.conf` files if present.

See [examples/gdrive-status.conf.example](../examples/gdrive-status.conf.example) for a full template.

| Variable | Conf key | Default | Purpose |
| :--- | :--- | :--- | :--- |
| `GDRIVE_STATUS_CONF` | — | `~/.config/gdrive-status.conf` | Primary config file |
| `GDRIVE_STATUS_SYNC_UNIT` | `SYNC_UNIT` | `gdrive-bisync` | Sync unit base name (empty disables) |
| `GDRIVE_STATUS_EXPORT_UNIT` | `EXPORT_UNIT` | `gdrive-export` | Export unit base name (empty disables) |
| `GDRIVE_STATUS_BACKUP_UNIT` | `BACKUP_UNIT` | `backup-offsite` | Backup unit base name (empty disables) |
| `LOCAL_DIR` | `LOCAL_DIR` | `~/GoogleDrive` | Local Drive bisync directory |
| `EXPORT_DIR` | `EXPORT_DIR` | `~/GoogleDrive-Export` | Local exported Docs directory |
| `GDRIVE_STATUS_DISK_MOUNT` | `DISK_MOUNT` | Auto (filesystem of `LOCAL_DIR`) | Mount point or path passed to `df` |
| `GDRIVE_LOG_DIR` | `GDRIVE_LOG_DIR` | `~/.local/state/<SYNC_UNIT>` | Directory with `<prefix>-*.log` or `<prefix>.log` |
| `GDRIVE_STATUS_EXPORT_LOG_DIR` | `EXPORT_LOG_DIR` | Same as `GDRIVE_LOG_DIR` | Optional separate export log directory |
| `BACKUP_LOG_DIR` | `BACKUP_LOG_DIR` | `~/.local/state/<BACKUP_UNIT>` | Optional backup log directory |
| `GDRIVE_STATUS_SYNC_LOG_PREFIX` | `SYNC_LOG_PREFIX` | `<SYNC_UNIT>` | Log file prefix for sync |
| `GDRIVE_STATUS_EXPORT_LOG_PREFIX` | `EXPORT_LOG_PREFIX` | `<EXPORT_UNIT>` | Log file prefix for export |
| `GDRIVE_STATUS_BACKUP_LOG_PREFIX` | `BACKUP_LOG_PREFIX` | `<BACKUP_UNIT>` | Log file prefix for backup |
| `LOCK_FILE` | `LOCK_FILE` | `${XDG_RUNTIME_DIR:-/tmp}/gdrive-status.lock` | Shared `flock` preventing concurrent runs |
| `GDRIVE_PAUSE_FILE` | `PAUSE_FILE` | `<GDRIVE_LOG_DIR>/paused.json` | Pause metadata file |
| `GDRIVE_STATUS_CACHE_DIR` | `CACHE_DIR` | `~/.cache/gdrive-status` | Directory for `remote_size.json` cache |
| `GDRIVE_STATUS_STALE_HOURS` | `STALE_HOURS` | `36` | Age threshold before `ok` becomes `warning` |
| `BACKUP_OFFSITE_REMOTE` | `BACKUP_OFFSITE_REMOTE` | `""` | Remote queried only by `--refresh-cache` |
| `GDRIVE_STATUS_TPSLIMIT` / `TPSLIMIT` | `TPSLIMIT` | `2` | `--tpslimit` passed to `rclone size` during `--refresh-cache` |
| `GDRIVE_STATUS_TPSLIMIT_BURST` / `TPSLIMIT_BURST` | `TPSLIMIT_BURST` | `1` | `--tpslimit-burst` passed to `rclone size` during `--refresh-cache` |
| `ORBITAL_LANG` / `GDRIVE_STATUS_LANG` | — | `en` | Set to `pt` / `pt_BR` for Portuguese output |

## Optional Sections (`not_configured`)

Each section (`sync`, `export`, `backup`) is **optional**:

- If both `<unit>.service` and `<unit>.timer` report `LoadState=not-found` in `systemctl --user` (or the unit name is set to `""`), the section returns `"state": "not_configured"`.
- `overall` ignores `not_configured` sections.
- If **all three** sections are `not_configured`, `overall` is `"not_configured"`.

## Usage

```bash
gdrive-status                         # Human-readable summary (en by default; pt with ORBITAL_LANG=pt)
gdrive-status --json                  # Stable schema_version=1 JSON (read-only, no network calls)
gdrive-status --sync-now              # Trigger configured sync service (--no-block)
gdrive-status --sync-now --with-export
                                      # Trigger sync service, then export service
gdrive-status --pause                 # Pause sync/export timers for 24h (default)
gdrive-status --pause --for 7d        # Pause for up to 7d (max allowed; never infinite)
gdrive-status --resume                # Start sync/export timers, clear pause file, cancel transient timer
gdrive-status --refresh-cache         # Explicitly populate ~/.cache/gdrive-status/remote_size.json
```

### Exit codes

- `0`: Success. `gdrive-status --json` **always** exits `0` even when units report `error`, `warning`, or `not_configured`. `--sync-now` and `--refresh-cache` also exit `0` with `"exit_code": 75` when the shared lock is busy.
- `1`: Failure of `gdrive-status` itself (e.g. `systemctl --user` or `df` failure, or an action on an unconfigured unit).
- `2`: Invalid CLI flags or invalid `--for` duration (`<= 0` or `> 7d`).

## JSON Contract (`--json`, `schema_version: 1`)

```json
{
  "schema_version": 1,
  "generated_at": "2026-12-01T10:00:00Z",
  "overall": "ok|syncing|warning|error|paused|not_configured",
  "sync": {
    "state": "ok|syncing|warning|error|paused|never|not_configured",
    "last_run": {
      "started_at": "2026-12-01T04:30:00Z",
      "finished_at": "2026-12-01T04:31:15Z",
      "duration_s": 75,
      "result": "success|failed",
      "exit_code": 0
    },
    "next_run": "2026-12-02T04:30:00Z",
    "timer_active": true,
    "local_dir": "/data/GoogleDrive",
    "local_size_bytes": 5591836897,
    "local_files": 2014,
    "last_counts": {
      "transferred": 1,
      "deleted": 0,
      "conflicts": 0,
      "errors": 0
    }
  },
  "export": {
    "state": "ok|syncing|warning|error|paused|never|not_configured",
    "last_run": { "...": "..." },
    "next_run": "2026-12-02T05:00:00Z",
    "timer_active": true,
    "export_dir": "/data/GoogleDrive-Export",
    "exported_files": 718,
    "export_size_bytes": 141076635
  },
  "backup": {
    "state": "not_configured",
    "last_run": null,
    "next_run": null,
    "timer_active": false,
    "last_log_summary": {
      "postgres_dumps": null,
      "ai_memory_archives": null,
      "env_sent": null,
      "env_failed": null,
      "failed_stages": []
    },
    "remote_size_bytes": null
  },
  "disk": {
    "mount": "/home",
    "total_bytes": 678081269760,
    "free_bytes": 389947879424,
    "used_percent": 42.4
  },
  "paused": {
    "is_paused": false,
    "since": null,
    "resume_at": null
  },
  "log": [
    {
      "ts": "2026-12-01T08:45:33Z",
      "level": "INFO",
      "message": "[sync] finished OK (mode=resync)"
    }
  ]
}
```

## State Rules

Per-unit state (`sync.state`, `export.state`, `backup.state`) is evaluated in strict order:

1. `not_configured` if neither `<unit>.service` nor `<unit>.timer` exists (`LoadState=not-found`), or the unit name is empty.
2. `syncing` if the `.service` unit `ActiveState` is `active`, `activating`, or `reloading`.
3. `paused` (only for `sync` and `export`) if `paused.json` is valid and unexpired **and** all configured sync/export timers are stopped.
4. `never` if neither systemd nor the logs record a completed real run.
5. `error` if the last run failed (`result != "success"` and `exit_code` is neither `0` nor `75`). Exit `75` (shared flock held) is not treated as an error.
6. `warning` if the timer is inactive (while unpaused), the last run logged `WARN`/`WARNING` or conflicts, or the last successful run is older than `STALE_HOURS` (default `36h`). (Rclone `NOTICE: ... Duplicate object found` lines are informational and do not trigger `warning`.)
7. `ok` otherwise.

`overall` reflects the worst state across configured sections (`error > warning > syncing > paused > ok`; `never` maps to `warning`). If no sections are configured, `overall` is `not_configured`.

## Privacy & No-Network Guarantee

- `gdrive-status --json` is strictly read-only and **never** invokes `rclone` or calls the Google Drive API.
- `backup.remote_size_bytes` reads `~/.cache/gdrive-status/remote_size.json` passively and returns `null` when missing or older than 36 hours (`129600s`, matching the `36h` stale threshold).
- To keep the cache fresh without hitting the Drive API from status polls, schedule `gdrive-status --refresh-cache` once daily after your backup completes via `ExecStopPost=-%h/.local/bin/gdrive-status --refresh-cache` (`TimeoutStopSec=75s`, see [examples/backup-offsite.service](../examples/backup-offsite.service)), or run `gdrive-status --refresh-cache` manually. `--refresh-cache` acquires the shared `flock` non-blocking (exiting `0` with `{"refreshed": false, "exit_code": 75}` if busy) and executes a single `rclone size --json --tpslimit 2 --tpslimit-burst 1` call without listing filenames.
- `log[]` contains at most 30 recent `WARN`/`ERROR` and milestone lines. Personal Drive file names, Drive folder paths, filesystem paths, `.env*` filenames, URLs, and OAuth/secret values are redacted to `<file>`, `<path>`, `<url>`, or `<redacted>` before emission.

## Pause, Resume, and Manual Sync Semantics

- **Never touches `BACKUP_UNIT` timer**: `--pause` and `--resume` only stop/start the configured sync and export `.timer` units.
- **Bounded duration**: defaults to `24h` and rejects durations `<= 0` or `> 7d`. Auto-resume is scheduled via `systemd-run --user --collect --on-active=<N>s --unit=gdrive-status-auto-resume`.
- **Units stay enabled across reboots**: `--pause` intentionally uses `systemctl --user stop` rather than `disable`. Keeping the units enabled ensures a crash or reboot never leaves cloud sync silently disabled forever.
- **Manual `--sync-now` while paused**: allowed intentionally so you can trigger an immediate one-off sync without cancelling a scheduled timer pause. The shared `flock` still prevents concurrent collisions (`exit 75`).
