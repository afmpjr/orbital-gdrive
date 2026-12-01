import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "GDriveModel.js" as Model
import "I18n.js" as I18n

// BarWidget.qml — Compact bar indicator and background status controller for
// orbital.gdrive. Stays hidden while healthy ("ok" or "never") and before the
// initial read completes; surfaces to the bar on syncing, warning, error, paused,
// or unavailable states.
BarWidget {
  id: root
  moduleName: "orbital.gdrive"

  Component.onCompleted: {
    Model.setI18n(I18n)
    if (!pausedPolling) refresh()
  }

  // ---- Reactive backend state ----
  property var gdriveStatus: ({})
  property bool statusValid: false
  property bool hasInitialRead: false
  property bool futureSchema: false
  property var schemaVersion: null
  property string statusError: ""
  property double lastReadMs: 0
  property double nowTick: Date.now()

  // ---- Polling & command hooks ----
  property bool pausedPolling: false
  property var resolveCommand: null

  // ---- Action state (owned here so actions survive panel close) ----
  property string actionRunningName: ""
  readonly property bool isActing: actionRunningName !== ""
  property string actionMessage: ""
  property bool actionOk: false

  readonly property string locale: I18n.detectLocale()
  readonly property string overall: Model.resolveOverallStatus(gdriveStatus, statusValid)
  readonly property bool showOnlyOnAnomaly: !(settings && settings.showOnlyOnAnomaly === false)
  readonly property bool barVisible: Model.shouldShowBarWidget(overall, showOnlyOnAnomaly, hasInitialRead)
  readonly property int pollIntervalMs: Model.refreshIntervalMs(root.opened, root.overall)
  readonly property bool refreshing: statusProc.running

  // ---- Panel integration contract (Bar.findPanelWidget) ----
  readonly property bool opened: panelLoader.item ? panelLoader.item.opened === true : false
  readonly property bool popoutSwitchClosing: panelLoader.item ? panelLoader.item.popoutSwitchClosing === true : false

  function open() {
    if (panelLoader.item) panelLoader.item.open()
  }

  function close() {
    if (panelLoader.item) panelLoader.item.close()
  }

  function togglePanel() {
    if (panelLoader.item) panelLoader.item.toggle()
  }

  function closeForPopoutSwitch() {
    if (panelLoader.item && typeof panelLoader.item.closeForPopoutSwitch === "function") {
      panelLoader.item.closeForPopoutSwitch()
    } else {
      root.close()
    }
  }

  function injectPanel() {
    var target = panelLoader.item
    if (!target) return
    if ("bar" in target) target.bar = root.bar
    if ("settings" in target) target.settings = root.settings
    if ("anchorItem" in target) target.anchorItem = button
    if ("hostWidget" in target) target.hostWidget = root
  }

  onBarChanged: injectPanel()
  onSettingsChanged: injectPanel()
  onOpenedChanged: {
    if (opened && !pausedPolling) refresh()
  }

  // ---- Command builder (PATH first, then ~/.local/bin/gdrive-status) ----
  function buildCommand(args) {
    if (typeof resolveCommand === "function") {
      return resolveCommand(args)
    }
    var quoted = args.map(function(a) {
      return "'" + String(a).replace(/'/g, "'\"'\"'") + "'"
    }).join(" ")
    var script = 'bin=$(command -v gdrive-status || true); '
      + 'if [ -z "$bin" ] && [ -x "$HOME/.local/bin/gdrive-status" ]; then bin="$HOME/.local/bin/gdrive-status"; fi; '
      + 'if [ -z "$bin" ]; then exit 127; fi; '
      + 'exec "$bin" ' + quoted
    return ["sh", "-c", script]
  }

  // ---- Status polling ----
  property int _statusExitCode: -1
  property bool _statusExitSeen: false
  property bool _statusStdoutDone: false
  property bool _statusStderrDone: false
  property bool _statusTimedOut: false
  property bool _statusHandled: true

  function ingestStatus(rawText) {
    var parsed = Model.parseStatus(rawText)
    if (parsed.valid && parsed.status) {
      root.gdriveStatus = parsed.status
      root.statusValid = true
      root.futureSchema = parsed.futureSchema === true
      root.schemaVersion = parsed.schemaVersion
      root.statusError = ""
      root.lastReadMs = Date.now()
      root.nowTick = root.lastReadMs
      root.hasInitialRead = true
      return true
    }
    root.gdriveStatus = ({})
    root.statusValid = false
    root.futureSchema = false
    root.schemaVersion = null
    root.statusError = Model.statusErrorText("invalid", 0, "", root.locale)
    root.nowTick = Date.now()
    root.hasInitialRead = true
    return false
  }

  function refresh() {
    if (statusProc.running) return
    _statusExitCode = -1
    _statusExitSeen = false
    _statusStdoutDone = false
    _statusStderrDone = false
    _statusTimedOut = false
    _statusHandled = false
    statusProc.command = buildCommand(["--json"])
    statusTimeoutTimer.restart()
    statusProc.running = true
  }

  function _maybeFinishStatus() {
    if (_statusHandled || !_statusExitSeen || !_statusStdoutDone || !_statusStderrDone) return
    _statusHandled = true
    statusTimeoutTimer.stop()
    statusGraceTimer.stop()
    if (_statusTimedOut) return
    if (_statusExitCode !== 0) {
      root.gdriveStatus = ({})
      root.statusValid = false
      root.futureSchema = false
      root.schemaVersion = null
      root.statusError = Model.statusErrorText("exit", _statusExitCode, statusStderr.text, root.locale)
      root.nowTick = Date.now()
      root.hasInitialRead = true
      return
    }
    ingestStatus(statusStdout.text)
  }

  Timer {
    id: statusGraceTimer
    interval: 250
    repeat: false
    onTriggered: {
      if (root._statusHandled) return
      root._statusStdoutDone = true
      root._statusStderrDone = true
      root._maybeFinishStatus()
    }
  }

  Timer {
    id: statusTimeoutTimer
    interval: Model.STATUS_TIMEOUT_MS
    repeat: false
    onTriggered: {
      if (root._statusHandled) return
      root._statusTimedOut = true
      root._statusHandled = true
      statusGraceTimer.stop()
      if (statusProc.running) statusProc.running = false
      root.gdriveStatus = ({})
      root.statusValid = false
      root.futureSchema = false
      root.schemaVersion = null
      root.statusError = Model.statusErrorText("timeout", 1, "", root.locale)
      root.nowTick = Date.now()
      root.hasInitialRead = true
    }
  }

  Process {
    id: statusProc
    command: []
    stdout: StdioCollector {
      id: statusStdout
      onStreamFinished: {
        root._statusStdoutDone = true
        root._maybeFinishStatus()
      }
    }
    stderr: StdioCollector {
      id: statusStderr
      onStreamFinished: {
        root._statusStderrDone = true
        root._maybeFinishStatus()
      }
    }
    onExited: function(exitCode, exitStatus) {
      root._statusExitCode = exitCode
      root._statusExitSeen = true
      statusGraceTimer.restart()
      root._maybeFinishStatus()
    }
  }

  Timer {
    id: pollTimer
    interval: root.pollIntervalMs
    running: !root.pausedPolling
    repeat: true
    onTriggered: root.refresh()
  }

  Timer {
    id: clockTick
    interval: 5000
    running: root.barVisible || root.opened
    repeat: true
    onTriggered: root.nowTick = Date.now()
  }

  // ---- Actions (--sync-now, --pause --for <dur>, --resume) ----
  property string _actionPauseDuration: Model.DEFAULT_PAUSE_DURATION
  property int _actionExitCode: -1
  property bool _actionExitSeen: false
  property bool _actionStdoutDone: false
  property bool _actionStderrDone: false
  property bool _actionTimedOut: false
  property bool _actionHandled: true

  function runAction(actionName, pauseDuration) {
    if (root.isActing || actionProc.running) return
    var dur = Model.normalizePauseDuration(pauseDuration)
    var args = Model.buildActionArgs(actionName, dur)
    if (args.length === 0) return

    actionResultClearTimer.stop()
    root.actionMessage = ""
    root.actionOk = false
    root._actionPauseDuration = dur
    root._actionExitCode = -1
    root._actionExitSeen = false
    root._actionStdoutDone = false
    root._actionStderrDone = false
    root._actionTimedOut = false
    root._actionHandled = false
    root.actionRunningName = actionName

    actionProc.command = buildCommand(args)
    actionTimeoutTimer.restart()
    actionProc.running = true
  }

  function openFolder(dirPath) {
    var path = String(dirPath || "").trim()
    if (!path) {
      root.actionOk = false
      root.actionMessage = I18n.t("Could not open folder.", null, root.locale)
      actionResultClearTimer.restart()
      return false
    }
    Quickshell.execDetached(["xdg-open", path])
    return true
  }

  function openDoc(docPath) {
    var path = String(docPath || "").trim()
    if (!path) {
      root.actionOk = false
      root.actionMessage = I18n.t("Could not open setup guide.", null, root.locale)
      actionResultClearTimer.restart()
      return false
    }
    Quickshell.execDetached(["xdg-open", path])
    return true
  }

  function _finishAction(ok, message) {
    actionTimeoutTimer.stop()
    actionGraceTimer.stop()
    var completedAction = root.actionRunningName
    root.actionRunningName = ""
    root.actionOk = ok
    root.actionMessage = message
    actionResultClearTimer.restart()
    if (completedAction !== "" && !root.pausedPolling) {
      Qt.callLater(root.refresh)
    }
  }

  function _maybeFinishAction() {
    if (_actionHandled || !_actionExitSeen || !_actionStdoutDone || !_actionStderrDone) return
    _actionHandled = true
    if (_actionTimedOut) return
    var res = Model.parseActionOutput(
      root.actionRunningName,
      _actionExitCode,
      actionStdout.text,
      actionStderr.text,
      _actionPauseDuration,
      root.locale
    )
    _finishAction(res.ok, res.message)
  }

  Timer {
    id: actionGraceTimer
    interval: 250
    repeat: false
    onTriggered: {
      if (root._actionHandled) return
      root._actionStdoutDone = true
      root._actionStderrDone = true
      root._maybeFinishAction()
    }
  }

  Timer {
    id: actionTimeoutTimer
    interval: Model.ACTION_TIMEOUT_MS
    repeat: false
    onTriggered: {
      if (root._actionHandled) return
      root._actionTimedOut = true
      root._actionHandled = true
      actionGraceTimer.stop()
      if (actionProc.running) actionProc.running = false
      _finishAction(false, I18n.t("Action timed out.", null, root.locale))
    }
  }

  Timer {
    id: actionResultClearTimer
    interval: 8000
    repeat: false
    onTriggered: root.actionMessage = ""
  }

  Process {
    id: actionProc
    command: []
    stdout: StdioCollector {
      id: actionStdout
      onStreamFinished: {
        root._actionStdoutDone = true
        root._maybeFinishAction()
      }
    }
    stderr: StdioCollector {
      id: actionStderr
      onStreamFinished: {
        root._actionStderrDone = true
        root._maybeFinishAction()
      }
    }
    onExited: function(exitCode, exitStatus) {
      root._actionExitCode = exitCode
      root._actionExitSeen = true
      actionGraceTimer.restart()
      root._maybeFinishAction()
    }
  }

  // ---- Bar visibility & sizing ----
  visible: root.barVisible
  implicitWidth: root.barVisible ? button.implicitWidth : 0
  implicitHeight: root.barVisible ? button.implicitHeight : 0

  // ---- IPC control verbs ----
  IpcHandler {
    target: "orbital.gdrive"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.togglePanel() }
    function refresh(): void { root.broadcast("refresh") }
  }

  PopupTokens {
    id: tokens
    fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    labelVisible: false
    hasVisualContent: true
    fixedWidth: Style.bar.iconSlot
    horizontalMargin: 7
    tooltipText: Model.tooltipFor(root.gdriveStatus, root.overall, root.locale, root.nowTick)
    onPressed: function(mouse) { root.togglePanel() }

    SvgIcon {
      id: barIcon
      anchors.centerIn: parent
      size: Style.space(18)
      name: Model.iconForStatus(root.overall)
      tint: root.bar ? root.bar.barForeground : tokens.text
      opacity: root.overall === "paused" || root.overall === "unavailable" ? 0.65 : 1.0
    }

    Rectangle {
      id: statusDot
      visible: root.overall !== "ok" && root.overall !== "never" && root.overall !== "not_configured"
      width: Style.space(8)
      height: Style.space(8)
      radius: width / 2
      color: Model.statusColor(root.overall, tokens, false)
      anchors.top: parent.top
      anchors.topMargin: Math.max(0, Math.round((parent.height - barIcon.size) / 2 - 2))
      anchors.right: parent.right
      anchors.rightMargin: Math.max(0, Math.round((parent.width - barIcon.size) / 2 - 2))

      SequentialAnimation on opacity {
        running: root.overall === "error" || root.overall === "syncing"
        loops: Animation.Infinite
        NumberAnimation { to: 0.35; duration: 750; easing.type: Easing.InOutQuad }
        NumberAnimation { to: 1.0; duration: 750; easing.type: Easing.InOutQuad }
      }
    }
  }

  Loader {
    id: panelLoader
    active: true
    source: Qt.resolvedUrl("Panel.qml")
    visible: false
    onLoaded: {
      root.injectPanel()
      Qt.callLater(root.injectPanel)
    }
  }
}
