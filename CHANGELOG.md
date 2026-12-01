# Changelog

## 0.2.2 - 2026-12-01

### Changed
- Aligned `cli/gdrive-status` cache TTL (`CACHE_TTL_SECONDS`) from `6h` to `36h` (`129600s`), matching `STALE_HOURS_DEFAULT` to support once-daily post-backup cache refreshes without premature expiry.
- Updated `gdrive-status --refresh-cache` to acquire the shared `flock` non-blocking (exiting `0` with `{"refreshed": false, "exit_code": 75}` when busy) and run a single `rclone size --json --tpslimit <N> --tpslimit-burst <M>` call (defaulting to `2` / `1`, configurable via environment, `~/.config/gdrive-status.conf`, or `backup-offsite.conf` with positive-number validation).

### Added
- Documented best-effort post-backup cache scheduling via `ExecStopPost=-%h/.local/bin/gdrive-status --refresh-cache` in [docs/gdrive-status.md](docs/gdrive-status.md) and added a portable [examples/backup-offsite.service](examples/backup-offsite.service) example unit.
- Added hermetic CLI test coverage in `test/test-gdrive-status.sh` for 12h cache validity, >36h cache expiry, `--refresh-cache` lock/rate-limit handling, and zero-`rclone` `--json` guarantees.

## 0.2.1 - 2026-12-01

### Fixed
- Prevented label truncation in Drive Sync and Offsite Backup metric blocks (`StatGrid` 2x2 layout powered by `GDriveModel.syncMetricBlocks` and `GDriveModel.backupMetricBlocks`) as well as action buttons (`ActionButton` `implicitWidth` and proportional `RowLayout` footer sizing, plus concise `Starting sync...` translation in `I18n.js`) across both `en` and `pt` locales at 460 px and minimum 380 px panel widths.
- Capped flyout height via `GDriveModel.maxPanelHeight` (~70% of usable screen height, leaving clear margin above/below the bar on 768 px screens) while keeping the header and action footer fixed.
- Styled an always-visible vertical `ScrollBar` when the body overflows, reserved scrollbar gutter width so content never overlaps, and added keyboard (`Up`/`Down`/`PageUp`/`PageDown`/`Home`/`End`) plus focus-into-view scrolling alongside mouse wheel support.

## 0.2.0 - 2026-12-01

### Added
- Standalone public package layout bundling the portable `cli/gdrive-status` CLI, `install.sh`, `examples/`, and `docs/` (`setup.md`, `gdrive-status.md`).
- Full CLI configurability via `~/.config/gdrive-status.conf` and environment variables (`SYNC_UNIT`, `EXPORT_UNIT`, `BACKUP_UNIT`, `LOCAL_DIR`, `EXPORT_DIR`, `DISK_MOUNT`, log directories/prefixes, lock/cache paths), with neutral defaults and automatic filesystem detection from `LOCAL_DIR`.
- Optional per-section support (`state: "not_configured"`): sections whose systemd units do not exist are ignored by `overall` and hidden in `PanelContent.qml`; when no sections are configured, the panel renders a clear empty-state card with a setup guide link.
- English (`en`) default terminal output in `gdrive-status` (switching to `pt-BR` when `ORBITAL_LANG` / `GDRIVE_STATUS_LANG` / `LANG` starts with `pt`).
- Hermetic CLI test suite (`test/test-gdrive-status.sh`) and installer test suite (`test/test-install.sh`).

### Changed
- Updated `GDriveModel.js`, `I18n.js`, `BarWidget.qml`, `Panel.qml`, and `PanelContent.qml` to handle `not_configured` states cleanly and keep `barVisible` hidden when `not_configured` under `showOnlyOnAnomaly`.

## 0.1.0 - 2026-12-01

### Added
- Initial release of `orbital.gdrive` (`bar-widget` v0.1.0).
- `BarWidget.qml`: `gdrive-status --json` polling (`60s` idle, `10s` while open or `syncing`), startup-flash-free `shouldShowBarWidget` visibility (`ok`/`never` hidden; `syncing`/`warning`/`error`/`paused`/`unavailable` shown), distinct vector cloud state SVGs, and `orbital.gdrive` IPC handler (`open`, `close`, `toggle`, `refresh`).
- `Panel.qml`: Orbital flyout with Drive Sync, Docs Export, Encrypted Offsite Backup, Space & Folders (with `xdg-open`), Recent Log (hard-capped at 30 redacted lines), and Sync now / Pause (`1h`/`24h`/`7d`) / Resume controls.
- `GDriveModel.js` & `I18n.js`: Pure testable model, UTC-to-local date/time formatting, defensive schema v1/future parsing, action result/error mapping, WCAG AA dark/light palette derivation, and `en` / `pt` localisation (`ORBITAL_LANG`).
- Automated Node unit tests, QML offscreen smoke suite, and QtTest pointer interaction suite using `PATH` stubs.
