# Changelog

## 0.1.0 - 2026-12-01

### Added
- Initial release of `orbital.gdrive` (`bar-widget` v0.1.0).
- `BarWidget.qml`: `gdrive-status --json` polling (`60s` idle, `10s` while open or `syncing`), startup-flash-free `shouldShowBarWidget` visibility (`ok`/`never` hidden; `syncing`/`warning`/`error`/`paused`/`unavailable` shown), distinct vector cloud state SVGs, and `orbital.gdrive` IPC handler (`open`, `close`, `toggle`, `refresh`).
- `Panel.qml`: Orbital flyout with Drive Sync, Docs Export, Encrypted Offsite Backup, Space & Folders (with `xdg-open`), Recent Log (hard-capped at 30 redacted lines), and Sync now / Pause (`1h`/`24h`/`7d`) / Resume controls.
- `GDriveModel.js` & `I18n.js`: Pure testable model, UTC-to-local date/time formatting, defensive schema v1/future parsing, action result/error mapping, WCAG AA dark/light palette derivation, and `en` / `pt` localisation (`ORBITAL_LANG`).
- Automated Node unit tests, QML offscreen smoke suite, and QtTest pointer interaction suite using `PATH` stubs.
