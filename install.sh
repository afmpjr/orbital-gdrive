#!/usr/bin/env bash
# Install or uninstall the orbital.gdrive Omarchy plugin and gdrive-status CLI.
#
# Usage:
#   ./install.sh              Install/update plugin and CLI (backs up existing plugin outside plugins/)
#   ./install.sh --dry-run    Print planned actions without modifying any files
#   ./install.sh --uninstall  Remove installed plugin and CLI (keeps configs, logs, and Drive data)
#   ./install.sh --help       Show this help message
#
# Environment overrides (useful for packaging or hermetic tests):
#   OMARCHY_PLUGIN_DIR        Target plugin dir (default: ~/.config/omarchy/plugins/orbital.gdrive)
#   ORBITAL_GDRIVE_BACKUP_DIR Backup dir outside plugins/ (default: ~/.local/state/orbital-gdrive/backups)
#   BIN_DIR                   Target CLI bin dir (default: ~/.local/bin)
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_DIR="${OMARCHY_PLUGIN_DIR:-$HOME/.config/omarchy/plugins/orbital.gdrive}"
STATE_DIR="${ORBITAL_GDRIVE_STATE_DIR:-$HOME/.local/state/orbital-gdrive}"
BACKUP_ROOT="${ORBITAL_GDRIVE_BACKUP_DIR:-$STATE_DIR/backups}"
BIN_DIR="${BIN_DIR:-$HOME/.local/bin}"

MODE="install"
for arg in "$@"; do
  case "$arg" in
    --dry-run) MODE="dry-run" ;;
    --uninstall) MODE="uninstall" ;;
    -h|--help)
      sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "usage: $(basename "$0") [--dry-run|--uninstall|--help]" >&2
      exit 2
      ;;
  esac
done

run() {
  if [[ "$MODE" == "dry-run" ]]; then
    echo "[dry-run] $*"
  else
    "$@"
  fi
}

PLUGIN_ITEMS=(
  "manifest.json"
  "BarWidget.qml"
  "Panel.qml"
  "PanelContent.qml"
  "PopupTokens.qml"
  "SvgIcon.qml"
  "GDriveModel.js"
  "I18n.js"
  "LICENSE"
  "README.md"
  "CHANGELOG.md"
  "icons"
  "docs"
)

print_manual_steps() {
  cat <<'EOF'

Manual next steps:
  1. Add "orbital.gdrive" to bar.layout.right in ~/.config/omarchy/shell.json
     (or run: omarchy-shell shell rescanPlugins && omarchy plugin enable orbital.gdrive --section right):
       { "id": "orbital.gdrive" }

  2. Optional — add quick-access entry inside orbital.tray.quickAccess in ~/.config/omarchy/shell.json:
       {
         "id": "orbital.gdrive",
         "label": "Google Drive",
         "glyph": "\uf0c2",
         "ipcTarget": "orbital.gdrive",
         "ipcMethod": "open",
         "hostInTray": false,
         "showWhen": "always"
       }

  3. Configure ~/.config/gdrive-status.conf (see examples/gdrive-status.conf.example and docs/setup.md).
     If you do not have systemd user units yet, copy and enable the units from examples/.

  4. Restart Omarchy shell to load the plugin:
       omarchy restart shell
EOF
}

if [[ "$MODE" == "uninstall" ]]; then
  if [[ -e "$PLUGIN_DIR" || -L "$PLUGIN_DIR" ]]; then
    rm -rf -- "$PLUGIN_DIR"
    echo "Removed plugin: $PLUGIN_DIR"
  else
    echo "Plugin not present: $PLUGIN_DIR"
  fi
  if [[ -e "$BIN_DIR/gdrive-status" || -L "$BIN_DIR/gdrive-status" ]]; then
    rm -f -- "$BIN_DIR/gdrive-status"
    echo "Removed CLI: $BIN_DIR/gdrive-status"
  else
    echo "CLI not present: $BIN_DIR/gdrive-status"
  fi
  cat <<'EOF'

Uninstalled orbital.gdrive (configs, logs, cache, and Drive data were untouched).
Remember to remove "orbital.gdrive" entries from ~/.config/omarchy/shell.json and run:
  omarchy restart shell
EOF
  exit 0
fi

[[ -f "$ROOT_DIR/manifest.json" ]] || { echo "error: missing manifest.json in $ROOT_DIR" >&2; exit 1; }
[[ -f "$ROOT_DIR/cli/gdrive-status" ]] || { echo "error: missing cli/gdrive-status in $ROOT_DIR" >&2; exit 1; }

if [[ "$MODE" == "dry-run" ]]; then
  echo "[dry-run] mkdir -p $(dirname "$PLUGIN_DIR") $BIN_DIR"
  if [[ -e "$PLUGIN_DIR" || -L "$PLUGIN_DIR" ]]; then
    echo "[dry-run] check differences and back up existing $PLUGIN_DIR into $BACKUP_ROOT (outside plugins/) if changed"
  fi
  echo "[dry-run] copy plugin files (${PLUGIN_ITEMS[*]}) to $PLUGIN_DIR"
  echo "[dry-run] install -m 0755 $ROOT_DIR/cli/gdrive-status $BIN_DIR/gdrive-status"
  if command -v omarchy-plugin-validate >/dev/null 2>&1; then
    echo "[dry-run] omarchy-plugin-validate $PLUGIN_DIR"
  fi
  print_manual_steps
  exit 0
fi

STAGE_PARENT="$STATE_DIR"
mkdir -p "$STAGE_PARENT" "$(dirname "$PLUGIN_DIR")" "$BIN_DIR"
STAGE_DIR="$(mktemp -d "$STAGE_PARENT/.stage.XXXXXX")"
trap 'rm -rf -- "$STAGE_DIR"' EXIT

for item in "${PLUGIN_ITEMS[@]}"; do
  src="$ROOT_DIR/$item"
  if [[ ! -e "$src" ]]; then
    echo "error: expected plugin asset missing: $src" >&2
    exit 1
  fi
  cp -RL "$src" "$STAGE_DIR/$item"
done

plugin_changed=1
if [[ -d "$PLUGIN_DIR" && ! -L "$PLUGIN_DIR" ]]; then
  if diff -rq "$STAGE_DIR" "$PLUGIN_DIR" >/dev/null 2>&1; then
    plugin_changed=0
  fi
fi

if [[ "$plugin_changed" -eq 0 ]]; then
  echo "Plugin already up to date: $PLUGIN_DIR"
else
  if [[ -e "$PLUGIN_DIR" || -L "$PLUGIN_DIR" ]]; then
    mkdir -p "$BACKUP_ROOT"
    ts="$(date +%Y%m%d-%H%M%S)"
    backup_dest="$BACKUP_ROOT/orbital.gdrive-$ts"
    n=1
    while [[ -e "$backup_dest" ]]; do
      backup_dest="$BACKUP_ROOT/orbital.gdrive-$ts-$n"
      n=$((n + 1))
    done
    mv -- "$PLUGIN_DIR" "$backup_dest"
    echo "Backed up previous plugin to: $backup_dest"
  fi
  mv -- "$STAGE_DIR" "$PLUGIN_DIR"
  chmod 0755 "$PLUGIN_DIR"
  echo "Installed plugin: $PLUGIN_DIR"
fi

if [[ ! -L "$BIN_DIR/gdrive-status" && -f "$BIN_DIR/gdrive-status" ]] && cmp -s "$ROOT_DIR/cli/gdrive-status" "$BIN_DIR/gdrive-status"; then
  chmod 0755 "$BIN_DIR/gdrive-status"
  echo "CLI already up to date: $BIN_DIR/gdrive-status"
else
  rm -f -- "$BIN_DIR/gdrive-status"
  install -m 0755 "$ROOT_DIR/cli/gdrive-status" "$BIN_DIR/gdrive-status"
  echo "Installed CLI: $BIN_DIR/gdrive-status"
fi

if command -v omarchy-plugin-validate >/dev/null 2>&1; then
  omarchy-plugin-validate "$PLUGIN_DIR"
  echo "Validated plugin manifest: ok"
fi

print_manual_steps
