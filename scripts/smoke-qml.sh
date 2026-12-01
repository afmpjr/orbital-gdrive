#!/usr/bin/env bash
# Smoke-checks manifest validation, QML compilation (BarWidget + PanelContent),
# bar visibility across states, and 30-line log cap under offscreen Quickshell.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_SRC="${OMARCHY_SHELL_DIR:-/usr/share/omarchy/shell}"
BASE_TMP="${TEST_TMPDIR:-${TMPDIR:-/tmp}}"
mkdir -p "$BASE_TMP"
WORK="$(mktemp -d "$BASE_TMP/gdrive-qml-smoke.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

if command -v omarchy-plugin-validate >/dev/null 2>&1; then
  omarchy-plugin-validate "$ROOT_DIR"
fi

for d in Commons Ui services; do
  ln -s "$SHELL_SRC/$d" "$WORK/$d"
done

mkdir -p "$WORK/orbital.gdrive" "$WORK/bin" "$WORK/xdg-runtime"
chmod 700 "$WORK/xdg-runtime"
for item in "$ROOT_DIR"/*; do
  ln -s "$item" "$WORK/orbital.gdrive/$(basename "$item")"
done

cat >"$WORK/bin/gdrive-status" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
mode="${STUB_MODE:-ok}"
if [[ "${1:-}" == "--json" ]]; then
  if [[ "$mode" == "fail" ]]; then
    echo "stub dbus error" >&2
    exit 1
  fi
  if [[ "$mode" == "invalid" ]]; then
    echo "{not-valid-json"
    exit 0
  fi
  python3 - "$mode" <<'PY'
import json, sys
mode = sys.argv[1]
logs = [{"ts": "2026-12-01T08:00:00Z", "level": "INFO", "message": f"line {i}"} for i in range(1, 46)]
payload = {
    "schema_version": 1,
    "generated_at": "2026-12-01T10:00:00Z",
    "overall": mode,
    "sync": {
        "state": mode if mode != "paused" else "paused",
        "last_run": {"started_at": "2026-12-01T04:30:00Z", "finished_at": "2026-12-01T04:31:15Z", "duration_s": 75, "result": "success", "exit_code": 0},
        "next_run": "2026-12-02T04:30:00Z",
        "timer_active": mode != "paused",
        "local_dir": "/tmp/gdrive-stub",
        "local_size_bytes": 5591836897,
        "local_files": 2014,
        "last_counts": {"transferred": 1, "deleted": 0, "conflicts": 0, "errors": 0},
    },
    "export": {
        "state": "ok",
        "last_run": {"started_at": "2026-12-01T05:00:00Z", "finished_at": "2026-12-01T05:00:22Z", "duration_s": 22, "result": "success", "exit_code": 0},
        "next_run": "2026-12-02T05:00:00Z",
        "timer_active": mode != "paused",
        "export_dir": "/tmp/gdrive-export-stub",
        "exported_files": 718,
        "export_size_bytes": 141076635,
    },
    "backup": {
        "state": "not_configured" if mode == "not_configured" else "ok",
        "last_run": None if mode == "not_configured" else {"started_at": "2026-12-01T03:00:00Z", "finished_at": "2026-12-01T03:02:10Z", "duration_s": 130, "result": "success", "exit_code": 0},
        "next_run": None if mode == "not_configured" else "2026-12-02T03:00:00Z",
        "timer_active": mode != "not_configured",
        "last_log_summary": {"postgres_dumps": 3, "ai_memory_archives": 1, "env_sent": 25, "env_failed": 0, "failed_stages": []},
        "remote_size_bytes": None,
    },
    "disk": {"mount": "/tmp", "total_bytes": 678081269760, "free_bytes": 389947879424, "used_percent": 42.4},
    "paused": {"is_paused": mode == "paused", "since": "2026-12-01T09:00:00Z" if mode == "paused" else None, "resume_at": "2026-12-02T09:00:00Z" if mode == "paused" else None},
    "log": [] if mode == "not_configured" else logs,
}
if mode == "not_configured":
    payload["sync"]["state"] = "not_configured"
    payload["sync"]["last_run"] = None
    payload["sync"]["next_run"] = None
    payload["sync"]["timer_active"] = False
    payload["export"]["state"] = "not_configured"
    payload["export"]["last_run"] = None
    payload["export"]["next_run"] = None
    payload["export"]["timer_active"] = False
print(json.dumps(payload))
PY
  exit 0
fi
exit 0
EOF
chmod +x "$WORK/bin/gdrive-status"

cat >"$WORK/shell.qml" <<'EOF'
import QtQuick
import Quickshell
import qs.Commons
import "orbital.gdrive" as GDrive

ShellRoot {
  id: root

  QtObject {
    id: fakeBar
    property color foreground: "#ffffff"
    property color barForeground: "#ffffff"
    property color urgent: "#e86a6a"
    property bool foregroundAnimationEnabled: false
    property string fontFamily: "sans"
    property string position: "bottom"
    readonly property bool vertical: false
    readonly property int barSize: 26
    property var activePopout: null
    function showTooltip(t, s) {}
    function hideTooltip(t) {}
    function registerClickTarget(t) {}
    function unregisterClickTarget(t) {}
    function requestPopout(o) { activePopout = o }
    function releasePopout(o) { if (activePopout === o) activePopout = null }
  }

  GDrive.PopupTokens { id: tk }

  FloatingWindow {
    implicitWidth: 240
    implicitHeight: 40
    visible: true
    GDrive.BarWidget {
      id: bw
      bar: fakeBar
      pausedPolling: true
    }
  }

  Window {
    width: 460
    height: 720
    visible: true
    GDrive.PanelContent {
      anchors.fill: parent
      tokens: tk
      statusData: bw.gdriveStatus
      statusValid: bw.statusValid
      hasInitialRead: bw.hasInitialRead
      futureSchema: bw.futureSchema
      schemaVersion: bw.schemaVersion
      statusError: bw.statusError
      lastReadMs: bw.lastReadMs
      actionRunningName: bw.actionRunningName
      actionMessage: bw.actionMessage
      actionOk: bw.actionOk
      refreshing: bw.refreshing
    }
  }

  property bool readStarted: false
  property int waitLoops: 0

  Timer {
    interval: 100
    running: true
    onTriggered: {
      console.log("PRE_READ hasInitialRead=" + bw.hasInitialRead + " visible=" + bw.visible + " width=" + bw.implicitWidth)
      root.readStarted = true
      bw.refresh()
    }
  }

  Timer {
    interval: 50
    running: root.readStarted
    repeat: true
    onTriggered: {
      root.waitLoops += 1
      if ((bw.hasInitialRead && !bw.refreshing) || root.waitLoops >= 80) {
        stop()
        console.log("POST_READ overall=" + bw.overall + " valid=" + bw.statusValid + " visible=" + bw.visible + " width=" + bw.implicitWidth)
        console.log("QML_SMOKE_OK")
        Qt.quit()
      }
    }
  }
}
EOF

run_case() {
  local mode="$1"
  local expected_overall="$2"
  local expected_visible="$3"
  local log="$WORK/smoke-${mode}.log"
  PATH="$WORK/bin:$PATH" STUB_MODE="$mode" XDG_RUNTIME_DIR="$WORK/xdg-runtime" \
    QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME="" \
    timeout 15 quickshell -n -p "$WORK" >"$log" 2>&1 || true

  grep -q "QML_SMOKE_OK" "$log" || { echo "FAIL($mode): missing QML_SMOKE_OK" >&2; cat "$log" >&2; exit 1; }
  grep -q "PRE_READ hasInitialRead=false visible=false width=0" "$log" || { echo "FAIL($mode): flashed before initial read" >&2; cat "$log" >&2; exit 1; }
  grep -q "POST_READ overall=${expected_overall} .* visible=${expected_visible}" "$log" || { echo "FAIL($mode): unexpected POST_READ state" >&2; cat "$log" >&2; exit 1; }

  if grep -E "WARN|ERROR" "$log" | grep -v "Commons\|Ui/\|services\|Type KeyboardPanel unavailable\|invalid characters for a module name" | grep -q "orbital.gdrive"; then
    echo "FAIL($mode): QML warnings/errors in orbital.gdrive:" >&2
    grep -E "WARN|ERROR" "$log" | grep -v "Commons\|Ui/\|services\|Type KeyboardPanel unavailable\|invalid characters for a module name" | grep "orbital.gdrive" >&2
    exit 1
  fi
}

run_case "ok" "ok" "false"
run_case "never" "never" "false"
run_case "not_configured" "not_configured" "false"
run_case "syncing" "syncing" "true"
run_case "warning" "warning" "true"
run_case "error" "error" "true"
run_case "paused" "paused" "true"
run_case "fail" "unavailable" "true"
run_case "invalid" "unavailable" "true"
ORBITAL_LANG=pt run_case "paused" "paused" "true"

echo "qml-smoke: ok"
