#!/usr/bin/env bash
# Offscreen QtTest pointer & keyboard regression test for orbital.gdrive
# PanelContent + BarWidget. Stubs `gdrive-status` and `xdg-open` in PATH.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SHELL_SRC="${OMARCHY_SHELL_DIR:-/usr/share/omarchy/shell}"
BASE_TMP="${TEST_TMPDIR:-${TMPDIR:-/tmp}}"
mkdir -p "$BASE_TMP"
WORK="$(mktemp -d "$BASE_TMP/gdrive-pointer-test.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

for d in Commons Ui services; do
  ln -s "$SHELL_SRC/$d" "$WORK/$d"
done

mkdir -p "$WORK/orbital.gdrive" "$WORK/bin" "$WORK/xdg-runtime"
chmod 700 "$WORK/xdg-runtime"
for item in "$ROOT_DIR"/*; do
  ln -s "$item" "$WORK/orbital.gdrive/$(basename "$item")"
done

CALL_LOG="$WORK/calls.log"
STATE_FILE="$WORK/stub-mode.txt"
echo "ok" > "$STATE_FILE"

cat >"$WORK/bin/gdrive-status" <<EOF
#!/usr/bin/env bash
set -euo pipefail
echo "gdrive-status \$*" >> "$CALL_LOG"
mode="\$(cat "$STATE_FILE")"

if [[ "\${1:-}" == "--json" ]]; then
  if [[ "\$mode" == "fail" ]]; then
    echo "stub status failure" >&2
    exit 1
  fi
  python3 - "\$mode" <<'PY'
import json, sys
mode = sys.argv[1]
logs = [{"ts": "2026-12-01T08:00:00Z", "level": "INFO", "message": f"redacted line {i}"} for i in range(1, 46)]
if mode == "emptylog":
    logs = []
    mode = "ok"
overall_val = "ok" if mode == "partial" else mode
payload = {
    "schema_version": 1,
    "generated_at": "2026-12-01T10:00:00Z",
    "overall": overall_val,
    "sync": {
        "state": "not_configured" if mode == "not_configured" else ("ok" if mode == "partial" else (mode if mode != "paused" else "paused")),
        "last_run": None if mode == "not_configured" else {"started_at": "2026-12-01T04:30:00Z", "finished_at": "2026-12-01T04:31:15Z", "duration_s": 75, "result": "success", "exit_code": 0},
        "next_run": None if mode == "not_configured" else "2026-12-02T04:30:00Z",
        "timer_active": mode not in ("paused", "not_configured"),
        "local_dir": None if mode == "not_configured" else "/tmp/stub-drive-dir",
        "local_size_bytes": None if mode == "not_configured" else 5591836897,
        "local_files": None if mode == "not_configured" else 2014,
        "last_counts": {"transferred": 1, "deleted": 0, "conflicts": 0, "errors": 0},
    },
    "export": {
        "state": "not_configured" if mode in ("partial", "not_configured") else "ok",
        "last_run": None if mode in ("partial", "not_configured") else {"started_at": "2026-12-01T05:00:00Z", "finished_at": "2026-12-01T05:00:22Z", "duration_s": 22, "result": "success", "exit_code": 0},
        "next_run": None if mode in ("partial", "not_configured") else "2026-12-02T05:00:00Z",
        "timer_active": mode not in ("paused", "partial", "not_configured"),
        "export_dir": None if mode in ("partial", "not_configured") else "/tmp/stub-export-dir",
        "exported_files": None if mode in ("partial", "not_configured") else 718,
        "export_size_bytes": None if mode in ("partial", "not_configured") else 141076635,
    },
    "backup": {
        "state": "not_configured" if mode in ("partial", "not_configured") else "ok",
        "last_run": None if mode in ("partial", "not_configured") else {"started_at": "2026-12-01T03:00:00Z", "finished_at": "2026-12-01T03:02:10Z", "duration_s": 130, "result": "success", "exit_code": 0},
        "next_run": None if mode in ("partial", "not_configured") else "2026-12-02T03:00:00Z",
        "timer_active": mode not in ("partial", "not_configured"),
        "last_log_summary": {"postgres_dumps": 3, "ai_memory_archives": 1, "env_sent": 25, "env_failed": 0, "failed_stages": []},
        "remote_size_bytes": None,
    },
    "disk": {"mount": "/tmp", "total_bytes": 678081269760, "free_bytes": 389947879424, "used_percent": 42.4},
    "paused": {"is_paused": mode == "paused", "since": "2026-12-01T09:00:00Z" if mode == "paused" else None, "resume_at": "2026-12-02T09:00:00Z" if mode == "paused" else None},
    "log": [] if mode == "not_configured" else logs,
}
print(json.dumps(payload))
PY
  exit 0
fi

if [[ "\${1:-}" == "--sync-now" ]]; then
  if [[ "\$mode" == "busy" ]]; then
    echo '{"started": false, "reason": "shared lock is held (exit 75)", "exit_code": 75}'
    exit 0
  fi
  echo '{"started": true, "units": ["gdrive-bisync.service"], "paused": false, "reason": "triggered sync"}'
  exit 0
fi

if [[ "\${1:-}" == "--pause" ]]; then
  echo "paused" > "$STATE_FILE"
  echo '{"paused": true, "since": "2026-12-01T10:00:00Z", "resume_at": "2026-12-01T11:00:00Z", "duration_seconds": 3600}'
  exit 0
fi

if [[ "\${1:-}" == "--resume" ]]; then
  echo "ok" > "$STATE_FILE"
  echo '{"resumed": true, "was_paused": true}'
  exit 0
fi

exit 2
EOF
chmod +x "$WORK/bin/gdrive-status"

cat >"$WORK/bin/xdg-open" <<EOF
#!/usr/bin/env bash
echo "xdg-open \$*" >> "$CALL_LOG"
exit 0
EOF
chmod +x "$WORK/bin/xdg-open"

cat >"$WORK/bin/set-stub-mode" <<EOF
#!/usr/bin/env bash
echo "\$1" > "$STATE_FILE"
exit 0
EOF
chmod +x "$WORK/bin/set-stub-mode"

cat >"$WORK/shell.qml" <<'EOF'
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.Commons
import "orbital.gdrive" as GDrive
import "orbital.gdrive/GDriveModel.js" as Model

ShellRoot {
  id: root
  property int failCount: 0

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
    function moduleWidgets(name) { return [bw] }
  }

  GDrive.PopupTokens { id: tk }

  GDrive.BarWidget {
    id: bw
    bar: fakeBar
    pausedPolling: true
  }

  Window {
    id: win
    width: 460
    height: 860
    visible: true

    GDrive.PanelContent {
      id: content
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

      onRefreshRequested: bw.refresh()
      onActionRequested: function(name, dur) { bw.runAction(name, dur) }
      onOpenFolderRequested: function(dirPath) { bw.openFolder(dirPath) }
      onOpenDocRequested: function(docPath) { bw.openDoc(docPath) }
    }

    TestCase {
      id: tc
      name: "GDrivePointerTest"
      when: false

      function check(cond, msg) {
        if (!cond) {
          root.failCount += 1
          console.error("FAIL: " + msg)
        }
      }

      function findByObjectName(item, name) {
        if (!item) return null
        if (item.objectName === name) return item
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) {
          var found = findByObjectName(kids[i], name)
          if (found) return found
        }
        return null
      }

      function setStubMode(m) {
        modeSetter.command = ["set-stub-mode", m]
        modeSetter.running = true
        for (var i = 0; i < 20; i++) {
          wait(20)
          if (!modeSetter.running) break
        }
      }

      function collectTruncatedTexts(item, out) {
        if (!item || item.visible === false) return
        if (item.hasOwnProperty("truncated") && item.hasOwnProperty("elide")) {
          if (item.elide !== Text.ElideMiddle && item.truncated === true) {
            out.push(item.text + " (w=" + Math.round(item.width) + ", iw=" + Math.round(item.implicitWidth) + ")")
          }
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; i++) {
          collectTruncatedTexts(kids[i], out)
        }
      }

      function checkNoTruncatedLabels(testWidth, testLocale, testFont) {
        win.width = testWidth
        content.locale = testLocale
        tk.fontFamily = testFont || "sans"
        wait(40)
        var truncated = []
        collectTruncatedTexts(content, truncated)
        check(truncated.length === 0, "no truncated labels at width=" + testWidth + " locale=" + testLocale + " font=" + tk.fontFamily + " (found: " + truncated.join("; ") + ")")
      }

      function runAll() {
        // 1. Initial read with 45 log lines -> capped at 30 in model and Repeater
        bw.refresh()
        for (var w = 0; w < 40; w++) {
          wait(40)
          if (bw.hasInitialRead && !bw.refreshing) break
        }
        wait(40)
        check(bw.hasInitialRead === true, "initial read completed")
        check(bw.overall === "ok", "initial overall is ok")
        check(bw.barVisible === false, "bar icon hidden on ok")

        var logRep = findByObjectName(content, "logRepeater")
        check(!!logRep, "logRepeater exists")
        check(logRep.count === 30, "logRepeater capped at 30 lines (got " + (logRep ? logRep.count : -1) + ")")

        // 1b. Layout & truncation checks at 460px and minimum 380px in en and pt
        var cap768 = typeof Model.maxPanelHeight === "function" ? Model.maxPanelHeight(768, 28, 16) : 0
        check(cap768 > 0 && cap768 <= Math.round((768 - 28 - 32) * 0.72), "768px screen maxPanelHeight capped at ~70% usable (got " + cap768 + ")")
        check(cap768 > 0 && cap768 + 28 + 16 * 2 <= 768, "panel clears bar and screen bounds at 768px")

        win.height = cap768 > 0 ? cap768 : 496
        wait(40)

        checkNoTruncatedLabels(460, "en", "sans")
        checkNoTruncatedLabels(460, "pt", "sans")
        checkNoTruncatedLabels(380, "en", "sans")
        checkNoTruncatedLabels(380, "pt", "sans")
        checkNoTruncatedLabels(460, "en", "monospace")
        checkNoTruncatedLabels(460, "pt", "monospace")
        checkNoTruncatedLabels(380, "en", "monospace")
        checkNoTruncatedLabels(380, "pt", "monospace")
        tk.fontFamily = "sans"

        // 1c. Scrollable body with visible scrollbar, fixed header/footer, wheel & keyboard scroll
        win.width = 460
        content.locale = "en"
        wait(40)
        var flick = findByObjectName(content, "sectionsFlick")
        var sbar = findByObjectName(content, "bodyScrollBar")
        var hdr = findByObjectName(content, "headerColumn")
        var ftr = findByObjectName(content, "footerColumn")
        check(!!flick && !!sbar && !!hdr && !!ftr, "scroll layout elements exist")
        if (flick && sbar && hdr && ftr) {
          var hdrY0 = hdr.y
          var ftrY0 = ftr.y
          var cols = findByObjectName(content, "sectionsColumn")
          check(flick.contentHeight > flick.height, "body overflows and requires scrolling at 768px cap")
          check(sbar.visible === true && sbar.opacity > 0.5, "bodyScrollBar is clearly visible when body overflows")
          check(!!cols && cols.width + sbar.width <= flick.width, "bodyScrollBar does not overlap section content")
          check(flick.y >= hdr.y + hdr.height, "body starts below fixed header")
          check(flick.y + flick.height <= ftr.y, "body ends above fixed footer")

          // Mouse wheel scroll
          var yBeforeWheel = flick.contentY
          mouseWheel(flick, flick.width / 2, flick.height / 2, 0, -240)
          wait(60)
          check(flick.contentY > yBeforeWheel, "mouse wheel scrolls body downward (before=" + yBeforeWheel + " after=" + flick.contentY + ")")
          check(hdr.y === hdrY0 && ftr.y === ftrY0, "header and footer stay fixed during wheel scroll")

          // Keyboard scroll (PageDown, End, Home, Down, Up)
          content.forceActiveFocus()
          wait(20)
          var yBeforeKey = flick.contentY
          keyClick(Qt.Key_PageDown)
          wait(40)
          check(flick.contentY > yBeforeKey, "PageDown scrolls body downward")
          keyClick(Qt.Key_End)
          wait(40)
          check(flick.contentY >= flick.contentHeight - flick.height - 2, "End scrolls to bottom of body")
          keyClick(Qt.Key_Home)
          wait(40)
          check(flick.contentY === 0, "Home returns to top of body")
          keyClick(Qt.Key_Down)
          wait(40)
          check(flick.contentY > 0, "Down arrow scrolls body downward")
          keyClick(Qt.Key_Up)
          wait(40)
          check(flick.contentY === 0, "Up arrow scrolls body back up")
          check(hdr.y === hdrY0 && ftr.y === ftrY0, "header and footer stay fixed during keyboard scroll")
        }

        // Restore full height for remaining pointer click tests
        win.height = 860
        wait(40)

        // 2. Verify button states in ok mode (default 24h selected, Pause enabled, Resume disabled, Sync now enabled)
        var dur1h = findByObjectName(content, "pauseDur_1h")
        var dur24h = findByObjectName(content, "pauseDur_24h")
        var syncBtn = findByObjectName(content, "syncNowButton")
        var pauseBtn = findByObjectName(content, "pauseButton")
        var resumeBtn = findByObjectName(content, "resumeButton")
        var openLocalBtn = findByObjectName(content, "openLocalFolderButton")
        var openExportBtn = findByObjectName(content, "openExportFolderButton")
        var refreshBtn = findByObjectName(content, "refreshButton")

        check(!!dur1h && !!dur24h && !!syncBtn && !!pauseBtn && !!resumeBtn && !!openLocalBtn && !!openExportBtn && !!refreshBtn, "all panel buttons exist")
        check(dur24h.selected === true, "24h is default pause duration")
        check(syncBtn.disabled === false, "Sync now enabled in ok mode")
        check(pauseBtn.disabled === false, "Pause enabled in ok mode")
        check(resumeBtn.disabled === true, "Resume disabled when not paused")

        // 3. Click 1h then click Pause -> runs gdrive-status --pause --for 1h
        mouseClick(dur1h, dur1h.width / 2, dur1h.height / 2)
        wait(30)
        check(content.selectedPauseDuration === "1h", "clicking 1h selects 1h")
        mouseClick(pauseBtn, pauseBtn.width / 2, pauseBtn.height / 2)
        for (var w2 = 0; w2 < 40; w2++) {
          wait(40)
          if (!bw.isActing) break
        }
        check(bw.actionOk === true, "pause action succeeded: " + bw.actionMessage)

        // Refresh into paused state -> bar becomes visible, Pause disabled, Resume enabled
        bw.refresh()
        for (var w3 = 0; w3 < 40; w3++) {
          wait(40)
          if (!bw.refreshing && bw.overall === "paused") break
        }
        check(bw.overall === "paused", "stub transitioned to paused")
        check(bw.barVisible === true, "bar icon appears when paused")
        check(pauseBtn.disabled === true, "Pause disabled when already paused")
        check(resumeBtn.disabled === false, "Resume enabled when paused")

        // 4. Click Resume -> runs gdrive-status --resume
        mouseClick(resumeBtn, resumeBtn.width / 2, resumeBtn.height / 2)
        for (var w4 = 0; w4 < 40; w4++) {
          wait(40)
          if (!bw.isActing) break
        }
        check(bw.actionOk === true, "resume action succeeded: " + bw.actionMessage)

        bw.refresh()
        for (var w5 = 0; w5 < 40; w5++) {
          wait(40)
          if (!bw.refreshing && bw.overall === "ok") break
        }
        check(bw.overall === "ok", "returned to ok after resume")

        // 5. Click Sync now -> runs gdrive-status --sync-now
        mouseClick(syncBtn, syncBtn.width / 2, syncBtn.height / 2)
        for (var w6 = 0; w6 < 40; w6++) {
          wait(40)
          if (!bw.isActing) break
        }
        check(bw.actionOk === true, "sync-now action succeeded: " + bw.actionMessage)

        // 6. Lock busy (exit_code 75) produces clear non-ok error banner
        setStubMode("busy")
        mouseClick(syncBtn, syncBtn.width / 2, syncBtn.height / 2)
        for (var w7 = 0; w7 < 40; w7++) {
          wait(40)
          if (!bw.isActing) break
        }
        check(bw.actionOk === false && bw.actionMessage.indexOf("lock") !== -1, "busy lock reported clearly: " + bw.actionMessage)

        // 7. Scroll to & click Open folder buttons -> invokes xdg-open with local_dir & export_dir
        content.ensureItemVisible(openLocalBtn)
        wait(30)
        mouseClick(openLocalBtn, openLocalBtn.width / 2, openLocalBtn.height / 2)
        wait(40)
        content.ensureItemVisible(openExportBtn)
        wait(30)
        mouseClick(openExportBtn, openExportBtn.width / 2, openExportBtn.height / 2)
        wait(60)

        // 8. Empty log state renders emptyLogBox cleanly
        setStubMode("emptylog")
        mouseClick(refreshBtn, refreshBtn.width / 2, refreshBtn.height / 2)
        for (var w8 = 0; w8 < 40; w8++) {
          wait(40)
          if (!bw.refreshing && logRep.count === 0) break
        }
        var emptyBox = findByObjectName(content, "emptyLogBox")
        check(logRep.count === 0 && !!emptyBox && emptyBox.visible === true, "empty log state visible when log is empty")

        // 9. Syncing state disables Sync now button
        setStubMode("syncing")
        bw.refresh()
        for (var w9 = 0; w9 < 40; w9++) {
          wait(40)
          if (!bw.refreshing && bw.overall === "syncing") break
        }
        check(syncBtn.disabled === true, "Sync now disabled while already syncing")
        check(bw.barVisible === true, "bar icon visible while syncing")
        checkNoTruncatedLabels(380, "pt", "monospace")
        win.width = 460
        content.locale = "en"
        tk.fontFamily = "sans"
        wait(20)

        // 10. Partial configuration hides not_configured sections cleanly
        setStubMode("partial")
        bw.refresh()
        for (var w9b = 0; w9b < 40; w9b++) {
          wait(40)
          if (!bw.refreshing && bw.overall === "ok" && !content.exportConfigured) break
        }
        var syncSec = findByObjectName(content, "syncSection")
        var exportSec = findByObjectName(content, "exportSection")
        var backupSec = findByObjectName(content, "backupSection")
        var exportCard = findByObjectName(content, "exportDirCard")
        var notConfBox = findByObjectName(content, "notConfiguredBox")
        var footerCol = findByObjectName(content, "footerColumn")
        check(!!syncSec && syncSec.visible === true, "syncSection visible in partial mode")
        check(!!exportSec && exportSec.visible === false, "exportSection hidden when not_configured")
        check(!!backupSec && backupSec.visible === false, "backupSection hidden when not_configured")
        check(!!exportCard && exportCard.visible === false, "exportDirCard hidden when export is not_configured")
        check(!!notConfBox && notConfBox.visible === false, "notConfiguredBox hidden when sync is configured")
        check(!!footerCol && footerCol.visible === true, "footerColumn visible when sync is configured")

        // 11. All sections not_configured -> empty state card + setup guide button
        setStubMode("not_configured")
        bw.refresh()
        for (var w9c = 0; w9c < 40; w9c++) {
          wait(40)
          if (!bw.refreshing && bw.overall === "not_configured") break
        }
        check(bw.barVisible === false, "bar icon hidden when not_configured")
        check(!!notConfBox && notConfBox.visible === true, "notConfiguredBox visible when nothing configured")
        check(syncSec.visible === false && exportSec.visible === false && backupSec.visible === false, "all sections hidden when not_configured")
        check(footerCol.visible === false, "footer hidden when nothing configured")
        var openGuideBtn = findByObjectName(content, "openSetupGuideButton")
        check(!!openGuideBtn && openGuideBtn.visible === true, "openSetupGuideButton visible")
        checkNoTruncatedLabels(380, "pt", "monospace")
        win.width = 460
        content.locale = "en"
        tk.fontFamily = "sans"
        wait(20)
        mouseClick(openGuideBtn, openGuideBtn.width / 2, openGuideBtn.height / 2)
        wait(60)

        // 12. Command failure -> unavailable state without crashing
        setStubMode("fail")
        bw.refresh()
        for (var w10 = 0; w10 < 40; w10++) {
          wait(40)
          if (!bw.refreshing && bw.overall === "unavailable") break
        }
        var unavailBox = findByObjectName(content, "unavailableBox")
        check(bw.overall === "unavailable" && bw.statusValid === false && !!unavailBox && unavailBox.visible === true,
          "command failure sets unavailable cleanly")

        console.log("GDRIVE_POINTER_TEST_DONE failures=" + root.failCount)
        Qt.quit()
      }
    }
  }

  Process {
    id: modeSetter
    command: []
  }

  Timer {
    interval: 150
    running: true
    onTriggered: tc.runAll()
  }
}
EOF

LOG="$WORK/pointer.log"
PATH="$WORK/bin:$PATH" XDG_RUNTIME_DIR="$WORK/xdg-runtime" QT_QPA_PLATFORM=offscreen QT_QPA_PLATFORMTHEME="" \
  timeout 25 quickshell -n -p "$WORK" >"$LOG" 2>&1 || true

if ! grep -q "GDRIVE_POINTER_TEST_DONE failures=0" "$LOG"; then
  cat "$LOG" >&2
  exit 1
fi

grep -q "^gdrive-status --pause --for 1h$" "$CALL_LOG" || { echo "FAIL: missing --pause --for 1h call" >&2; cat "$CALL_LOG" >&2; exit 1; }
grep -q "^gdrive-status --resume$" "$CALL_LOG" || { echo "FAIL: missing --resume call" >&2; cat "$CALL_LOG" >&2; exit 1; }
grep -q "^gdrive-status --sync-now$" "$CALL_LOG" || { echo "FAIL: missing --sync-now call" >&2; cat "$CALL_LOG" >&2; exit 1; }
grep -q "^xdg-open /tmp/stub-drive-dir$" "$CALL_LOG" || { echo "FAIL: missing xdg-open local_dir call" >&2; cat "$CALL_LOG" >&2; exit 1; }
grep -q "^xdg-open /tmp/stub-export-dir$" "$CALL_LOG" || { echo "FAIL: missing xdg-open export_dir call" >&2; cat "$CALL_LOG" >&2; exit 1; }
grep -q "^xdg-open .*docs/setup\.md$" "$CALL_LOG" || { echo "FAIL: missing xdg-open docs/setup.md call" >&2; cat "$CALL_LOG" >&2; exit 1; }

echo "gdrive-pointer-qml-test: ok"
