# Orbital Google Drive (`orbital-gdrive`)

Standalone Omarchy plugin (`orbital.gdrive`) and deterministic status/control CLI (`gdrive-status`) for monitoring Google Drive `rclone bisync`, native Google Docs exports, and optional off-site backup `systemd --user` units.

- **Plugin ID:** `orbital.gdrive` (`bar-widget`, v0.1.0)
- **CLI Binary:** `cli/gdrive-status` (installed to `~/.local/bin/gdrive-status`)
- **Language:** English (`en`) by default; Brazilian Portuguese (`pt`) when `ORBITAL_LANG=pt*` (`LANG`/`LC_*` ignored by the QML widget)
- **Documentation:** [Setup Guide](docs/setup.md) · [CLI & JSON Contract](docs/gdrive-status.md)

## Features

- **Portable & modular:** Every section (`sync`, `export`, `backup`) is optional. Unconfigured systemd units return `state: "not_configured"` and are automatically hidden in the panel; `overall` ignores unconfigured sections. If nothing is configured yet, the panel displays a clear setup prompt with a link to `docs/setup.md`.
- **Tray-first, anomaly-on-bar:** Hidden from the bar while `overall` is `ok`, `never`, or `not_configured` (and before initial read so startup never flickers). Automatically surfaces on the bar with distinct cloud vector SVG icons when `overall` is `syncing`, `warning`, `error`, `paused`, or `unavailable`.
- **Quick access:** Designed to live in `orbital.tray`'s **Quick access** drawer alongside `orbital.doctor` so users can inspect status or trigger sync/pause/resume at any time.
- **Polling cadence:** Refreshes every `60s` while idle, speeding up to `10s` while the panel is open or `overall == "syncing"`.
- **Zero-network `--json`:** `gdrive-status --json` reads systemd user properties, local directory stats, disk usage, and redacted local logs without ever invoking `rclone` or calling the Google Drive API.
- **Self-contained Orbital theme:** Uses `PopupTokens.qml` and `GDriveModel.derivePalette()` (WCAG 2.x AA contrast derivation) plus `MultiEffect`-tinted vector SVGs in `icons/`, with zero dependency on `orbital.ui` or `shell.shellConfig`.

## Repository Layout

```text
orbital-gdrive/
├── manifest.json            # Omarchy bar-widget manifest v1
├── BarWidget.qml            # Bar indicator, polling & action controller, IPC handler
├── Panel.qml                # KeyboardPanel flyout wrapper
├── PanelContent.qml         # Collapsible sections, space/folders, redacted log, controls
├── PopupTokens.qml          # Self-contained Orbital design tokens
├── SvgIcon.qml              # Vector SVG renderer
├── GDriveModel.js           # Pure testable data model & WCAG palette math
├── I18n.js                  # en (default) / pt localisation
├── icons/                   # Symbolic vector SVGs
├── cli/
│   └── gdrive-status        # Portable Python 3 status & control CLI
├── examples/                # Generic gdrive-status.conf & systemd user units/timers
├── docs/
│   ├── setup.md             # End-to-end setup guide
│   └── gdrive-status.md     # CLI options, configuration, and JSON contract
├── test/                    # Node, CLI, and installer test suites
├── scripts/                 # QML smoke, QtTest pointer, and full test runner
├── install.sh               # Idempotent installer with --dry-run and --uninstall
├── LICENSE                  # MIT Licence
├── README.md
└── CHANGELOG.md
```

## Quick Start

```bash
./install.sh --dry-run   # preview what will be installed
./install.sh             # installs ~/.config/omarchy/plugins/orbital.gdrive & ~/.local/bin/gdrive-status
```

Then follow the printed manual steps (or [docs/setup.md](docs/setup.md)) to:
1. Enable `"orbital.gdrive"` in `~/.config/omarchy/shell.json` (`bar.layout.right` and optionally `orbital.tray.quickAccess`).
2. Copy `examples/gdrive-status.conf.example` to `~/.config/gdrive-status.conf` and adjust unit names / folders (or install the example systemd units from `examples/`).
3. Run `omarchy restart shell`.

## Configuration

`gdrive-status` reads `~/.config/gdrive-status.conf` (or `$GDRIVE_STATUS_CONF`), falling back to `~/.config/gdrive-bisync.conf` and `~/.config/backup-offsite.conf` if present. Environment variables override config files.

Key settings include `SYNC_UNIT`, `EXPORT_UNIT`, `BACKUP_UNIT`, `LOCAL_DIR`, `EXPORT_DIR`, `DISK_MOUNT` (auto-detected from `LOCAL_DIR` when unset), `GDRIVE_LOG_DIR`, `BACKUP_LOG_DIR`, `LOCK_FILE`, and `STALE_HOURS`. See [docs/gdrive-status.md](docs/gdrive-status.md) for the complete table.

## IPC

```bash
omarchy-shell orbital.gdrive open
omarchy-shell orbital.gdrive close
omarchy-shell orbital.gdrive toggle
omarchy-shell orbital.gdrive refresh
```

## Testing

```bash
./scripts/test-all.sh
```

- `node --test test/`: unit tests for `GDriveModel.js`, `I18n.js`, `manifest.json`, SVG assets, defensive JSON parsing, optional `not_configured` sections, timezone formatting, and 30-line log cap.
- `test/test-gdrive-status.sh`: hermetic CLI suite using stubbed `systemctl`, `systemd-run`, `rclone`, and `df` (covers portability, `gdrive-status.conf`, auto-detected disk mount, `not_configured` sections, privacy redaction, lock exit `75`, and pause/resume).
- `test/test-install.sh`: hermetic `install.sh` suite using an isolated temporary `HOME` (`--dry-run`, idempotency, external backup outside `plugins/`, `omarchy-plugin-validate`, `--uninstall`).
- `scripts/smoke-qml.sh`: `omarchy plugin validate` + offscreen Quickshell compilation & bar visibility verification across all states.
- `scripts/test-pointer-qml.sh`: offscreen `QtTest` pointer interaction suite exercising real clicks across full, partial (`not_configured`), empty, and failure payloads.

## Licence

MIT (see [LICENSE](LICENSE)).
