# Changelog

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
