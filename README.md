# Orbital Google Drive (`orbital.gdrive`)

Google Drive bisync, Google Docs export, and encrypted offsite backup monitor for the Orbital theme in Omarchy (`omarchy-shell` / Quickshell).

- **Kind:** `bar-widget`
- **Version:** `0.1.0`
- **Entry point:** `BarWidget.qml` + `Panel.qml`
- **Backend CLI:** `gdrive-status` (`--json`, `--sync-now`, `--pause --for 1h|24h|7d`, `--resume`)
- **Language:** English (`en`) by default; Brazilian Portuguese (`pt`) when `ORBITAL_LANG=pt*` (`LANG`/`LC_*` are ignored).

## Behaviour

- **Tray-first, anomaly-on-bar:** Hidden from the top/bottom bar while `overall` is `ok` or `never` (and before the initial `gdrive-status --json` read completes so startup never flickers). Automatically surfaces on the bar with distinct cloud SVG icons and status indicators when `overall` is `syncing`, `warning`, `error`, `paused`, or `unavailable`.
- **Quick access:** Designed to live in `orbital.tray`'s **Quick access** drawer alongside `orbital.doctor` so users can inspect status or trigger sync/pause/resume at any time without cluttering the bar.
- **Polling cadence:** Refreshes every `60s` while idle, speeding up to `10s` while the panel is open or `overall == "syncing"`.
- **Self-contained tokens & dark/light adaptation:** Uses `PopupTokens.qml` and `GDriveModel.derivePalette()` (WCAG 2.x AA contrast derivation) plus `MultiEffect`-tinted vector SVGs in `icons/`, with zero dependency on `orbital.ui` or `shell.shellConfig`.

## Panel Sections & Actions

1. **Drive Sync (`sync`):** Last/next run in local timezone, exit result, and counts (`Transferred`, `Deleted`, `Conflicts`, `Errors`).
2. **Docs Export (`export`):** Last/next run in local timezone, exported file count, and export directory size.
3. **Offsite Backup (`backup`):** Last/next run, Postgres dumps, `ai-memory` archives, `.env` sent/failed counts, failed stages, and cached remote size (`N/D` / expired when >6h).
4. **Space & Folders (`disk`):** Local Drive directory and exported Docs directory with **Open folder** buttons (`xdg-open`), plus disk free/used progress bar for `disk.mount`.
5. **Recent Log (`log`):** Up to 30 already-redacted recent log entries with empty-state handling.
6. **Actions:** **Sync now** (`--sync-now`), **Pause** (`--pause --for 1h|24h|7d`, default `24h`), and **Resume** (`--resume`), with busy/disabled states and clear error reporting (including shared lock busy exit `75` and unavailable CLI states).

## IPC

```bash
omarchy-shell orbital.gdrive open
omarchy-shell orbital.gdrive close
omarchy-shell orbital.gdrive toggle
omarchy-shell orbital.gdrive refresh
```

## Installation

1. Copy the plugin folder (excluding `.git`) to `~/.config/omarchy/plugins/orbital.gdrive/`.
2. Validate the manifest:
   ```bash
   omarchy plugin validate ~/.config/omarchy/plugins/orbital.gdrive
   ```
3. Add `"orbital.gdrive"` to `bar.layout.right` (or run `omarchy plugin enable orbital.gdrive --section right`) in `~/.config/omarchy/shell.json`, and optionally add its entry to `orbital.tray`'s `quickAccess` list.

## Testing

```bash
./scripts/test-all.sh
```

- `node --test test/`: unit tests for `GDriveModel.js`, `I18n.js`, `manifest.json`, SVG assets, defensive JSON parsing, timezone formatting, and 30-line log cap.
- `scripts/smoke-qml.sh`: `omarchy plugin validate` + offscreen Quickshell compilation & bar visibility verification across all states.
- `scripts/test-pointer-qml.sh`: offscreen `QtTest` pointer interaction suite exercising real button clicks against stubbed `gdrive-status` and `xdg-open` binaries in `PATH`.

## Licence

MIT (see `LICENSE`).
