# Setup Guide (`orbital-gdrive`)

`orbital-gdrive` combines the `orbital.gdrive` Omarchy bar widget and the `gdrive-status` CLI. Each monitored pipeline (**Drive Sync**, **Docs Export**, **Offsite Backup**) is **optional** — you can configure one, two, or all three, or point `gdrive-status` at existing `systemd --user` units.

## 1. Prerequisites

- `omarchy-shell` / Quickshell (for the desktop widget)
- `python3` (standard library only; no third-party Python packages required)
- `systemd --user`
- `rclone` (required only if you are setting up Google Drive bisync/export)

## 2. Install Plugin and CLI

From the repository root:

```bash
./install.sh --dry-run   # preview changes
./install.sh             # installs plugin + ~/.local/bin/gdrive-status
```

Ensure `~/.local/bin` is in your `PATH`.

## 3. Option A — Set Up `rclone bisync` with Example Units

1. **Create an `rclone` Google Drive remote** (named `gdrive:` in the examples):

   ```bash
   rclone config
   ```

2. **Create local directories and sentinel file** (never use `/tmp` for bisync):

   ```bash
   mkdir -p ~/GoogleDrive ~/GoogleDrive-Export ~/.cache/rclone/bisync ~/.local/state/gdrive-bisync
   touch ~/GoogleDrive/RCLONE_TEST
   rclone copyto ~/GoogleDrive/RCLONE_TEST gdrive:RCLONE_TEST
   ```

3. **Run the initial bisync baseline once** (dry-run first, then real `--resync`):

   ```bash
   rclone bisync gdrive: ~/GoogleDrive \
     --workdir ~/.cache/rclone/bisync \
     --check-access --check-filename RCLONE_TEST \
     --drive-skip-gdocs --drive-skip-shortcuts --drive-skip-dangling-shortcuts \
     --conflict-resolve newer --conflict-loser num \
     --dry-run

   rclone bisync gdrive: ~/GoogleDrive \
     --workdir ~/.cache/rclone/bisync \
     --check-access --check-filename RCLONE_TEST \
     --drive-skip-gdocs --drive-skip-shortcuts --drive-skip-dangling-shortcuts \
     --conflict-resolve newer --conflict-loser num \
     --resync
   ```

4. **Install the example systemd user units**:

   ```bash
   mkdir -p ~/.config/systemd/user
   cp examples/rclone-bisync.service ~/.config/systemd/user/gdrive-bisync.service
   cp examples/rclone-bisync.timer   ~/.config/systemd/user/gdrive-bisync.timer
   # Optional: daily export of Google Docs/Sheets/Slides to .docx/.xlsx/.pptx
   cp examples/rclone-export.service ~/.config/systemd/user/gdrive-export.service
   cp examples/rclone-export.timer   ~/.config/systemd/user/gdrive-export.timer

   systemctl --user daemon-reload
   systemctl --user enable --now gdrive-bisync.timer
   systemctl --user enable --now gdrive-export.timer   # if installed
   ```

5. **Create `~/.config/gdrive-status.conf`**:

   ```bash
   cp examples/gdrive-status.conf.example ~/.config/gdrive-status.conf
   chmod 600 ~/.config/gdrive-status.conf
   ```

   Edit `LOCAL_DIR`, `EXPORT_DIR`, `DISK_MOUNT` (leave empty to auto-detect the filesystem of `LOCAL_DIR`), and unit names as needed.

## 4. Option B — Point to Existing `systemd --user` Units

If you already run your own `rclone` or cloud-sync systemd user units (even with different names or only one unit), set them in `~/.config/gdrive-status.conf`:

```ini
SYNC_UNIT="my-drive-sync"
EXPORT_UNIT=""
BACKUP_UNIT=""
LOCAL_DIR="$HOME/Sync/Drive"
GDRIVE_LOG_DIR="$HOME/.local/state/my-drive-sync"
SYNC_LOG_PREFIX="my-drive-sync"
```

Any section whose unit does not exist (or is set to `""`) automatically gets `"state": "not_configured"` and is hidden in the `orbital.gdrive` panel.

## 5. Enable in Omarchy (`~/.config/omarchy/shell.json`)

1. Add the widget to `bar.layout.right`:

   ```json
   { "id": "orbital.gdrive" }
   ```

   Or run:

   ```bash
   omarchy-shell shell rescanPlugins
   omarchy plugin enable orbital.gdrive --section right
   ```

2. *(Recommended)* Add the **Quick Access** entry inside `orbital.tray` in `~/.config/omarchy/shell.json` so you can open the panel even when the bar icon is hidden (`ok` / `never` / `not_configured`):

   ```json
   {
     "id": "orbital.gdrive",
     "label": "Google Drive",
     "glyph": "\uf0c2",
     "ipcTarget": "orbital.gdrive",
     "ipcMethod": "open",
     "hostInTray": false,
     "showWhen": "always"
   }
   ```

3. Restart the Omarchy shell:

   ```bash
   omarchy restart shell
   ```

## 6. Verify

```bash
gdrive-status --json
omarchy-shell orbital.gdrive open
```

See [gdrive-status.md](gdrive-status.md) for the full CLI reference and JSON contract.
