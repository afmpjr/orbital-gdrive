import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
import "GDriveModel.js" as Model
import "I18n.js" as I18n

// PanelContent.qml — Pure QtQuick flyout content for orbital.gdrive.
// Kept separate from KeyboardPanel so it can be mounted in both the Wayland
// overlay (Panel.qml) and offscreen QtQuick/QtTest harnesses.
Item {
  id: root

  required property var tokens
  property var statusData: ({})
  property bool statusValid: false
  property bool hasInitialRead: false
  property bool futureSchema: false
  property var schemaVersion: null
  property string statusError: ""
  property double lastReadMs: 0
  property string actionRunningName: ""
  property string actionMessage: ""
  property bool actionOk: false
  property bool refreshing: false
  property double panelNow: Date.now()
  property string locale: I18n.detectLocale()

  signal refreshRequested()
  signal actionRequested(string actionName, string pauseDuration)
  signal openFolderRequested(string dirPath)
  signal openDocRequested(string docPath)
  signal closeRequested()

  readonly property bool isActing: actionRunningName !== ""
  readonly property string overall: Model.resolveOverallStatus(statusData, statusValid)
  readonly property var syncInfo: (statusValid && statusData && statusData.sync) ? statusData.sync : ({})
  readonly property var exportInfo: (statusValid && statusData && statusData.export) ? statusData.export : ({})
  readonly property var backupInfo: (statusValid && statusData && statusData.backup) ? statusData.backup : ({})
  readonly property var diskInfo: (statusValid && statusData && statusData.disk) ? statusData.disk : ({})
  readonly property var pausedInfo: (statusValid && statusData && statusData.paused) ? statusData.paused : ({})
  readonly property bool syncConfigured: root.statusValid && Model.isSectionConfigured(root.syncInfo)
  readonly property bool exportConfigured: root.statusValid && Model.isSectionConfigured(root.exportInfo)
  readonly property bool backupConfigured: root.statusValid && Model.isSectionConfigured(root.backupInfo)
  readonly property bool anyConfigured: syncConfigured || exportConfigured || backupConfigured
  readonly property string setupDocPath: Qt.resolvedUrl("docs/setup.md").toString().replace(/^file:\/\//, "")
  readonly property var cappedLogEntries: Model.normalizeLog(
    (statusValid && statusData && Array.isArray(statusData.log)) ? statusData.log : [],
    Model.MAX_LOG_LINES
  )

  readonly property bool isSyncing: overall === "syncing" || String(syncInfo.state || "") === "syncing"
  readonly property bool isPaused: pausedInfo.is_paused === true || overall === "paused"

  property string selectedPauseDuration: Model.DEFAULT_PAUSE_DURATION
  property bool syncExpanded: true
  property bool exportExpanded: true
  property bool backupExpanded: true
  property bool spaceExpanded: true
  property bool logExpanded: true

  readonly property real naturalHeight: headerColumn.implicitHeight
    + sectionsColumn.implicitHeight
    + (footerColumn.visible ? footerColumn.implicitHeight + tokens.sp2 : 0)
    + tokens.sp2
    + tokens.padding * 2

  focus: true

  Component.onCompleted: Model.setI18n(I18n)

  function clampContentY(targetY) {
    var maxY = Math.max(0, sectionsFlick.contentHeight - sectionsFlick.height)
    return Math.max(0, Math.min(maxY, targetY))
  }

  function scrollBodyBy(deltaY) {
    if (sectionsFlick.contentHeight <= sectionsFlick.height + 1) return false
    sectionsFlick.contentY = clampContentY(sectionsFlick.contentY + deltaY)
    return true
  }

  function ensureItemVisible(item) {
    if (!item || sectionsFlick.contentHeight <= sectionsFlick.height + 1) return
    var mapped = item.mapToItem(sectionsColumn, 0, 0)
    var top = mapped.y
    var bottom = top + item.height
    var pad = root.tokens.sp1
    if (top < sectionsFlick.contentY + pad) {
      sectionsFlick.contentY = clampContentY(top - pad)
    } else if (bottom > sectionsFlick.contentY + sectionsFlick.height - pad) {
      sectionsFlick.contentY = clampContentY(bottom - sectionsFlick.height + pad)
    }
  }

  Keys.onPressed: function(event) {
    if (event.key === Qt.Key_Escape) {
      root.closeRequested()
      event.accepted = true
      return
    }
    var lineStep = Style.space(48)
    var pageStep = Math.max(lineStep, Math.round(sectionsFlick.height * 0.85))
    if (event.key === Qt.Key_Down) {
      if (root.scrollBodyBy(lineStep)) event.accepted = true
    } else if (event.key === Qt.Key_Up) {
      if (root.scrollBodyBy(-lineStep)) event.accepted = true
    } else if (event.key === Qt.Key_PageDown) {
      if (root.scrollBodyBy(pageStep)) event.accepted = true
    } else if (event.key === Qt.Key_PageUp) {
      if (root.scrollBodyBy(-pageStep)) event.accepted = true
    } else if (event.key === Qt.Key_Home) {
      if (sectionsFlick.contentHeight > sectionsFlick.height + 1) {
        sectionsFlick.contentY = 0
        event.accepted = true
      }
    } else if (event.key === Qt.Key_End) {
      if (sectionsFlick.contentHeight > sectionsFlick.height + 1) {
        sectionsFlick.contentY = clampContentY(sectionsFlick.contentHeight)
        event.accepted = true
      }
    }
  }

  function formatRunLine(lastRun) {
    if (!lastRun) return ""
    var ts = lastRun.finished_at || lastRun.started_at
    if (!ts) return ""
    var dtStr = Model.formatLocalDateTime(ts, root.panelNow, root.locale)
    var rel = Model.relativeTime(ts, root.panelNow, root.locale)
    var dur = lastRun.duration_s !== null && lastRun.duration_s !== undefined
      ? " · " + Model.formatDurationSeconds(lastRun.duration_s, root.locale)
      : ""
    return dtStr + " (" + rel + dur + ")"
  }

  function formatResultLine(lastRun) {
    if (!lastRun) return I18n.t("N/D", null, root.locale)
    if (lastRun.result === "success") return I18n.t("Success", null, root.locale)
    if (lastRun.result === "failed") {
      var code = lastRun.exit_code !== null && lastRun.exit_code !== undefined ? lastRun.exit_code : 1
      return I18n.t("Failed (exit %d)", [code], root.locale)
    }
    return I18n.t("Running", null, root.locale)
  }

  function formatNextRunLine(part, pausedState) {
    if (pausedState) return I18n.t("Paused", null, root.locale)
    if (!part || !part.timer_active) return I18n.t("Timer inactive", null, root.locale)
    if (!part.next_run) return I18n.t("N/D", null, root.locale)
    var dtStr = Model.formatLocalDateTime(part.next_run, root.panelNow, root.locale)
    var rel = Model.relativeTime(part.next_run, root.panelNow, root.locale)
    return dtStr + " (" + rel + ")"
  }

  // ---- Reusable UI components ----

  component Divider: Rectangle {
    height: 1
    color: root.tokens.divider
  }

  component StateChip: Rectangle {
    id: chip
    property string state: "ok"
    readonly property color chipColor: Model.statusColor(state, root.tokens, true)
    readonly property color borderTint: Model.statusColor(state, root.tokens, false)
    implicitWidth: chipLabel.implicitWidth + root.tokens.sp2 * 2
    implicitHeight: Math.max(Style.space(20), chipLabel.implicitHeight + root.tokens.sp1)
    width: implicitWidth
    height: implicitHeight
    radius: height / 2
    color: root.tokens.alpha(borderTint, 0.14)
    border.color: root.tokens.alpha(borderTint, 0.45)
    border.width: 1

    Text {
      id: chipLabel
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: Model.unitStateLabel(chip.state, root.locale)
      color: chip.chipColor
      font.family: root.tokens.fontFamily
      font.pixelSize: root.tokens.fontLabel
      font.bold: true
    }
  }

  component KeyValueRow: Item {
    id: kv
    property string label: ""
    property string value: ""
    property color valueColor: root.tokens.text
    property bool mono: false
    property bool boldValue: false
    width: parent ? parent.width : 0
    height: Math.max(kvLabel.implicitHeight, kvValue.implicitHeight)

    Text {
      id: kvLabel
      anchors.left: parent.left
      anchors.top: parent.top
      textFormat: Text.PlainText
      text: kv.label
      color: root.tokens.textSecondary
      font.family: root.tokens.fontFamily
      font.pixelSize: root.tokens.fontBody
      width: Math.min(implicitWidth, Math.round(parent.width * 0.45))
      wrapMode: Text.WordWrap
    }

    Text {
      id: kvValue
      anchors.right: parent.right
      anchors.top: parent.top
      width: Math.max(0, parent.width - kvLabel.width - root.tokens.sp2)
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: kv.value
      color: kv.valueColor
      font.family: kv.mono ? "JetBrainsMono Nerd Font, monospace" : root.tokens.fontFamily
      font.pixelSize: root.tokens.fontBody
      font.bold: kv.boldValue
      wrapMode: Text.Wrap
    }
  }

  component StatPill: Rectangle {
    id: stat
    property string label: ""
    property string value: ""
    property bool alert: false
    property bool warn: false
    readonly property color toneColor: alert ? root.tokens.urgentText : (warn ? root.tokens.warningText : root.tokens.text)
    readonly property color borderTint: alert ? root.tokens.urgent : (warn ? root.tokens.warning : root.tokens.outline)
    height: statCol.implicitHeight + root.tokens.sp1 * 2
    radius: root.tokens.rowRadius
    color: alert ? root.tokens.urgentTint : root.tokens.raised
    border.color: (alert || warn) ? root.tokens.alpha(borderTint, 0.55) : root.tokens.outline
    border.width: 1

    Column {
      id: statCol
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.margins: root.tokens.sp1
      spacing: 2

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: stat.label
        color: root.tokens.textSecondary
        font.family: root.tokens.fontFamily
        font.pixelSize: root.tokens.fontLabel
        elide: Text.ElideRight
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: stat.value
        color: stat.toneColor
        font.family: "JetBrainsMono Nerd Font, monospace"
        font.pixelSize: root.tokens.fontBody
        font.bold: true
      }
    }
  }

  component StatGrid: Grid {
    id: sg
    property var items: []
    columns: 2
    columnSpacing: root.tokens.sp1
    rowSpacing: root.tokens.sp1
    readonly property real cellW: (width - columnSpacing * (columns - 1)) / columns

    Repeater {
      model: sg.items

      delegate: StatPill {
        required property var modelData
        width: sg.cellW
        label: modelData.label
        value: modelData.value
        warn: modelData.warn === true
        alert: modelData.alert === true
      }
    }
  }

  component ActionButton: Rectangle {
    id: ab
    property string label: ""
    property string iconName: ""
    property bool primary: false
    property bool disabled: false
    property bool busy: false
    property bool compact: false
    property bool selected: false
    signal activated()

    readonly property bool interactiveEnabled: !disabled && !busy
    readonly property int iconAllowance: iconName !== "" ? (compact ? 12 + root.tokens.sp1 : 14 + root.tokens.sp1) : 0
    readonly property int horizontalPad: root.tokens.sp2 * 2
    readonly property color fillBase: primary
      ? root.tokens.alpha(root.tokens.accent, abMouse.containsMouse && interactiveEnabled ? 0.28 : 0.18)
      : (selected
        ? root.tokens.alpha(root.tokens.accent, 0.16)
        : (abMouse.containsMouse && interactiveEnabled ? root.tokens.hover : root.tokens.raised))
    readonly property color borderBase: (primary || selected)
      ? root.tokens.alpha(root.tokens.accent, interactiveEnabled || selected ? 0.65 : 0.28)
      : root.tokens.outline

    implicitWidth: abText.implicitWidth + iconAllowance + horizontalPad
    height: compact ? root.tokens.miniHeight : root.tokens.buttonHeight
    radius: root.tokens.controlRadius
    color: abMouse.pressed && interactiveEnabled ? root.tokens.pressed : fillBase
    border.color: borderBase
    border.width: 1
    opacity: interactiveEnabled ? 1.0 : 0.45
    activeFocusOnTab: interactiveEnabled

    Accessible.role: Accessible.Button
    Accessible.name: ab.label
    Accessible.onPressAction: if (ab.interactiveEnabled) ab.activated()

    Keys.onReturnPressed: if (ab.interactiveEnabled) ab.activated()
    Keys.onEnterPressed: if (ab.interactiveEnabled) ab.activated()
    Keys.onSpacePressed: if (ab.interactiveEnabled) ab.activated()

    Rectangle {
      visible: ab.activeFocus
      anchors.fill: parent
      anchors.margins: -3
      radius: ab.radius + 2
      color: "transparent"
      border.color: root.tokens.accent
      border.width: root.tokens.ringWidth
    }

    MouseArea {
      id: abMouse
      anchors.fill: parent
      enabled: ab.interactiveEnabled
      hoverEnabled: true
      cursorShape: ab.busy ? Qt.WaitCursor : (ab.interactiveEnabled ? Qt.PointingHandCursor : Qt.ArrowCursor)
      onClicked: if (ab.interactiveEnabled) ab.activated()
    }

    Row {
      id: abRow
      anchors.centerIn: parent
      spacing: root.tokens.sp1
      width: Math.min(abText.implicitWidth + ab.iconAllowance, Math.max(0, parent.width - ab.horizontalPad))

      SvgIcon {
        visible: ab.iconName !== ""
        size: ab.compact ? 12 : 14
        name: ab.busy ? "refresh-symbolic" : ab.iconName
        tint: (ab.primary || ab.selected) ? root.tokens.accentText : root.tokens.text
        anchors.verticalCenter: parent.verticalCenter

        RotationAnimation on rotation {
          running: ab.busy
          loops: Animation.Infinite
          from: 0
          to: 360
          duration: 900
        }
      }

      Text {
        id: abText
        textFormat: Text.PlainText
        text: ab.label
        color: (ab.primary || ab.selected) ? root.tokens.accentText : root.tokens.text
        font.family: root.tokens.fontFamily
        font.pixelSize: ab.compact ? root.tokens.fontLabel : root.tokens.fontBody
        font.bold: true
        elide: Text.ElideRight
        width: Math.min(implicitWidth, Math.max(0, ab.width - ab.horizontalPad - ab.iconAllowance))
        anchors.verticalCenter: parent.verticalCenter
      }
    }
  }

  component SectionBox: Column {
    id: sec
    property string title: ""
    property string iconName: ""
    property string state: "ok"
    property string rightLabel: ""
    property bool showStateChip: true
    property bool expanded: true
    signal toggled()
    default property alias body: bodyColumn.data
    spacing: 0

    Rectangle {
      id: secHeader
      width: sec.width
      height: Style.space(30)
      radius: root.tokens.rowRadius
      color: secMouse.containsMouse ? root.tokens.hover : "transparent"
      border.color: secHeader.activeFocus ? root.tokens.accent : "transparent"
      border.width: secHeader.activeFocus ? root.tokens.ringWidth : 0
      activeFocusOnTab: true
      onActiveFocusChanged: if (activeFocus) root.ensureItemVisible(secHeader)

      Keys.onReturnPressed: sec.toggled()
      Keys.onEnterPressed: sec.toggled()
      Keys.onSpacePressed: sec.toggled()

      MouseArea {
        id: secMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: sec.toggled()
      }

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.tokens.sp1
        anchors.rightMargin: root.tokens.sp1
        spacing: root.tokens.sp2

        SvgIcon {
          size: 12
          name: "chevron-right-symbolic"
          tint: root.tokens.textSecondary
          rotation: sec.expanded ? 90 : 0
          Behavior on rotation { NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic } }
        }

        SvgIcon {
          visible: sec.iconName !== ""
          size: 14
          name: sec.iconName
          tint: sec.showStateChip ? Model.statusColor(sec.state, root.tokens, false) : root.tokens.textSecondary
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: sec.title
          color: root.tokens.textSecondary
          font.family: root.tokens.fontFamily
          font.pixelSize: root.tokens.fontLabel
          font.bold: true
          font.letterSpacing: root.tokens.labelLetterSpacing
          elide: Text.ElideRight
        }

        Text {
          visible: sec.rightLabel !== ""
          textFormat: Text.PlainText
          text: sec.rightLabel
          color: root.tokens.textSecondary
          font.family: root.tokens.fontFamily
          font.pixelSize: root.tokens.fontLabel
        }

        StateChip {
          visible: sec.showStateChip
          state: sec.state
        }
      }
    }

    Item {
      id: bodyHolder
      width: sec.width
      clip: true
      height: sec.expanded ? bodyColumn.implicitHeight + root.tokens.sp2 : 0
      opacity: sec.expanded ? 1 : 0
      visible: height > 0

      Column {
        id: bodyColumn
        x: root.tokens.sp1
        y: root.tokens.sp1
        width: sec.width - root.tokens.sp1 * 2
        spacing: root.tokens.sp2
      }
    }
  }

  // 1px inner top highlight matching Orbital cards
  Rectangle {
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    height: 1
    color: root.tokens.highlight
  }

  Item {
    anchors.fill: parent
    anchors.margins: root.tokens.padding

    // ---- Fixed Header ----
    Column {
      id: headerColumn
      objectName: "headerColumn"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: root.tokens.sp2

      RowLayout {
        width: parent.width
        height: Style.space(34)
        spacing: root.tokens.sp2

        SvgIcon {
          size: 22
          name: Model.iconForStatus(root.overall)
          tint: root.overall === "ok" ? root.tokens.accent : Model.statusColor(root.overall, root.tokens, false)
        }

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: I18n.t("GOOGLE DRIVE", null, root.locale)
          color: root.tokens.text
          font.family: root.tokens.fontFamily
          font.pixelSize: root.tokens.fontTitle
          font.bold: true
          elide: Text.ElideRight
        }

        // Status Pill
        Rectangle {
          readonly property color pillTone: Model.statusColor(root.overall, root.tokens, false)
          readonly property color pillTextTone: Model.statusColor(root.overall, root.tokens, true)
          height: root.tokens.pillHeight
          width: pillRow.implicitWidth + root.tokens.sp3
          radius: height / 2
          color: root.tokens.alpha(pillTone, 0.16)
          border.color: root.tokens.alpha(pillTone, 0.48)
          border.width: 1

          Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: root.tokens.sp1

            SvgIcon {
              size: 13
              name: Model.iconForStatus(root.overall)
              tint: parent.parent.pillTextTone
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              textFormat: Text.PlainText
              text: Model.badgeTextForStatus(root.overall, root.locale)
              color: parent.parent.pillTextTone
              font.family: root.tokens.fontFamily
              font.pixelSize: root.tokens.fontLabel
              font.bold: true
              font.letterSpacing: root.tokens.labelLetterSpacing
              anchors.verticalCenter: parent.verticalCenter
            }
          }
        }

        ActionButton {
          id: refreshBtn
          objectName: "refreshButton"
          compact: true
          width: root.tokens.miniHeight
          height: root.tokens.miniHeight
          iconName: "refresh-symbolic"
          label: ""
          busy: root.refreshing
          Accessible.name: I18n.t("Refresh status", null, root.locale)
          onActivated: root.refreshRequested()
        }
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        font.family: root.tokens.fontFamily
        font.pixelSize: root.tokens.fontBody
        color: root.overall === "unavailable" ? root.tokens.urgentText : (root.isPaused ? root.tokens.warningText : root.tokens.textSecondary)
        text: {
          if (!root.hasInitialRead && !root.statusValid) {
            return I18n.t("Waiting for initial status...", null, root.locale)
          }
          if (!root.statusValid) {
            var errTxt = root.statusError || I18n.t("Unavailable", null, root.locale)
            return I18n.t("Could not read status from gdrive-status (%s).", [errTxt], root.locale)
          }
          if (root.isPaused && root.pausedInfo.resume_at) {
            var resumeStr = Model.formatLocalDateTime(root.pausedInfo.resume_at, root.panelNow, root.locale)
            var rem = Model.remainingSeconds(root.pausedInfo.resume_at, root.panelNow)
            if (rem !== null) {
              return I18n.t("Paused until %s (%s left)", [resumeStr, Model.formatDurationSeconds(rem, root.locale)], root.locale)
            }
            return I18n.t("Paused until %s", [resumeStr], root.locale)
          }
          if (!root.anyConfigured) {
            return I18n.t("No systemd units configured", null, root.locale)
          }
          var genTs = root.statusData.generated_at || root.lastReadMs
          var rel = Model.relativeTime(genTs, root.panelNow, root.locale)
          var anyTimerActive = (root.syncConfigured && root.syncInfo.timer_active)
            || (root.exportConfigured && root.exportInfo.timer_active)
            || (root.backupConfigured && root.backupInfo.timer_active)
          var timerTxt = anyTimerActive
            ? I18n.t("Timer active", null, root.locale)
            : I18n.t("Timer inactive", null, root.locale)
          return I18n.t("Updated %s · %s", [rel, timerTxt], root.locale)
        }
      }

      Rectangle {
        visible: root.statusValid && root.futureSchema
        width: parent.width
        height: futureSchemaText.implicitHeight + root.tokens.sp2
        radius: root.tokens.rowRadius
        color: root.tokens.alpha(root.tokens.warning, 0.12)
        border.color: root.tokens.alpha(root.tokens.warning, 0.45)
        border.width: 1

        Text {
          id: futureSchemaText
          anchors.centerIn: parent
          width: parent.width - root.tokens.sp2 * 2
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: root.tokens.warningText
          font.family: root.tokens.fontFamily
          font.pixelSize: root.tokens.fontLabel
          text: I18n.t("Future schema version (v%d); some fields may not be displayed.", [Number(root.schemaVersion) || 2], root.locale)
        }
      }

      Rectangle {
        id: actionBanner
        objectName: "actionBanner"
        visible: root.actionMessage !== ""
        width: parent.width
        height: actionBannerText.implicitHeight + root.tokens.sp2
        radius: root.tokens.rowRadius
        color: root.actionOk ? root.tokens.alpha(root.tokens.success, 0.14) : root.tokens.urgentTint
        border.color: root.actionOk ? root.tokens.alpha(root.tokens.success, 0.45) : root.tokens.alpha(root.tokens.urgent, 0.55)
        border.width: 1

        Text {
          id: actionBannerText
          anchors.centerIn: parent
          width: parent.width - root.tokens.sp2 * 2
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          color: root.actionOk ? root.tokens.successText : root.tokens.urgentText
          font.family: root.tokens.fontFamily
          font.pixelSize: root.tokens.fontBody
          font.bold: true
          text: root.actionMessage
        }
      }

      Divider { width: parent.width }
    }

    // ---- Scrollable Body ----
    Flickable {
      id: sectionsFlick
      objectName: "sectionsFlick"
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: headerColumn.bottom
      anchors.topMargin: root.tokens.sp2
      anchors.bottom: footerColumn.visible ? footerColumn.top : parent.bottom
      anchors.bottomMargin: footerColumn.visible ? root.tokens.sp2 : 0
      clip: true
      contentWidth: width
      contentHeight: sectionsColumn.implicitHeight
      boundsBehavior: Flickable.StopAtBounds
      flickableDirection: Flickable.VerticalFlick
      readonly property bool scrollable: contentHeight > height + 1

      ScrollBar.vertical: ScrollBar {
        id: bodyScrollBar
        objectName: "bodyScrollBar"
        width: Style.space(8)
        policy: sectionsFlick.scrollable ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
        visible: sectionsFlick.scrollable
        opacity: 1.0
        hoverEnabled: true

        contentItem: Rectangle {
          implicitWidth: Style.space(6)
          radius: width / 2
          color: bodyScrollBar.pressed
            ? root.tokens.accent
            : (bodyScrollBar.hovered ? root.tokens.text : root.tokens.alpha(root.tokens.textSecondary, 0.72))
        }

        background: Rectangle {
          implicitWidth: Style.space(8)
          radius: width / 2
          color: root.tokens.alpha(root.tokens.text, 0.08)
        }
      }

      Column {
        id: sectionsColumn
        objectName: "sectionsColumn"
        width: sectionsFlick.width - (bodyScrollBar.visible ? bodyScrollBar.width + root.tokens.sp1 : 0)
        spacing: root.tokens.sp2

        // Unavailable empty-state card
        Rectangle {
          objectName: "unavailableBox"
          visible: !root.statusValid
          width: parent.width
          height: unavailCol.implicitHeight + root.tokens.sp3 * 2
          radius: root.tokens.rowRadius
          color: root.tokens.urgentTint
          border.color: root.tokens.alpha(root.tokens.urgent, 0.45)
          border.width: 1

          Column {
            id: unavailCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: root.tokens.sp3
            spacing: root.tokens.sp1

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: I18n.t("Status command unavailable", null, root.locale)
              color: root.tokens.urgentText
              font.family: root.tokens.fontFamily
              font.pixelSize: root.tokens.fontName
              font.bold: true
              wrapMode: Text.WordWrap
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: root.statusError || I18n.t("Invalid response from gdrive-status.", null, root.locale)
              color: root.tokens.textSecondary
              font.family: root.tokens.fontFamily
              font.pixelSize: root.tokens.fontBody
              wrapMode: Text.WordWrap
            }
          }
        }

        // Not-configured empty-state card
        Rectangle {
          id: notConfiguredBox
          objectName: "notConfiguredBox"
          visible: root.statusValid && !root.anyConfigured
          width: parent.width
          height: notConfCol.implicitHeight + root.tokens.sp3 * 2
          radius: root.tokens.rowRadius
          color: root.tokens.raised
          border.color: root.tokens.outline
          border.width: 1

          Column {
            id: notConfCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: root.tokens.sp3
            spacing: root.tokens.sp2

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: I18n.t("Nothing configured yet", null, root.locale)
              color: root.tokens.text
              font.family: root.tokens.fontFamily
              font.pixelSize: root.tokens.fontName
              font.bold: true
              wrapMode: Text.WordWrap
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: I18n.t("No sync, export, or backup systemd user units were found. Configure ~/.config/gdrive-status.conf or follow the setup guide to get started.", null, root.locale)
              color: root.tokens.textSecondary
              font.family: root.tokens.fontFamily
              font.pixelSize: root.tokens.fontBody
              wrapMode: Text.WordWrap
            }

            Text {
              width: parent.width
              textFormat: Text.PlainText
              text: "~/.config/gdrive-status.conf · docs/setup.md"
              color: root.tokens.textSecondary
              font.family: "JetBrainsMono Nerd Font, monospace"
              font.pixelSize: root.tokens.fontLabel
              elide: Text.ElideMiddle
            }

            ActionButton {
              id: openSetupGuideBtn
              objectName: "openSetupGuideButton"
              width: Math.min(parent.width, Math.max(Style.space(180), implicitWidth + root.tokens.sp3))
              primary: true
              iconName: "document-export-symbolic"
              label: I18n.t("Open setup guide", null, root.locale)
              onActivated: root.openDocRequested(root.setupDocPath)
            }
          }
        }

        // ---------------------------------------------------------
        // 1. Drive Sync (bisync)
        // ---------------------------------------------------------
        SectionBox {
          id: syncSection
          objectName: "syncSection"
          visible: root.syncConfigured
          width: parent.width
          title: I18n.t("DRIVE SYNC", null, root.locale)
          iconName: Model.iconForStatus(root.syncInfo.state || "never")
          state: String(root.syncInfo.state || "never")
          expanded: root.syncExpanded
          onToggled: root.syncExpanded = !root.syncExpanded

          KeyValueRow {
            label: I18n.t("Last run", null, root.locale)
            value: root.syncInfo.last_run
              ? root.formatRunLine(root.syncInfo.last_run)
              : I18n.t("No sync run recorded", null, root.locale)
          }

          KeyValueRow {
            visible: !!root.syncInfo.last_run
            label: I18n.t("Result", null, root.locale)
            value: root.formatResultLine(root.syncInfo.last_run)
            valueColor: root.syncInfo.last_run && root.syncInfo.last_run.result === "failed"
              ? root.tokens.urgentText
              : (root.syncInfo.last_run && root.syncInfo.last_run.result === "success" ? root.tokens.successText : root.tokens.text)
            boldValue: true
          }

          KeyValueRow {
            label: I18n.t("Next run", null, root.locale)
            value: root.formatNextRunLine(root.syncInfo, root.isPaused)
            valueColor: root.isPaused ? root.tokens.warningText : root.tokens.text
          }

          StatGrid {
            width: parent.width
            items: Model.syncMetricBlocks(root.syncInfo.last_counts, root.locale)
          }
        }

        Divider { visible: root.syncConfigured && (root.exportConfigured || root.backupConfigured || root.anyConfigured); width: parent.width }

        // ---------------------------------------------------------
        // 2. Docs Export
        // ---------------------------------------------------------
        SectionBox {
          id: exportSection
          objectName: "exportSection"
          visible: root.exportConfigured
          width: parent.width
          title: I18n.t("DOCS EXPORT", null, root.locale)
          iconName: "document-export-symbolic"
          state: String(root.exportInfo.state || "never")
          rightLabel: root.exportInfo.exported_files !== null && root.exportInfo.exported_files !== undefined
            ? I18n.tn(root.exportInfo.exported_files, "%d file", "%d files", [root.exportInfo.exported_files], root.locale)
            : ""
          expanded: root.exportExpanded
          onToggled: root.exportExpanded = !root.exportExpanded

          KeyValueRow {
            label: I18n.t("Last run", null, root.locale)
            value: root.exportInfo.last_run
              ? root.formatRunLine(root.exportInfo.last_run)
              : I18n.t("No export run recorded", null, root.locale)
          }

          KeyValueRow {
            visible: !!root.exportInfo.last_run
            label: I18n.t("Result", null, root.locale)
            value: root.formatResultLine(root.exportInfo.last_run)
            valueColor: root.exportInfo.last_run && root.exportInfo.last_run.result === "failed"
              ? root.tokens.urgentText
              : (root.exportInfo.last_run && root.exportInfo.last_run.result === "success" ? root.tokens.successText : root.tokens.text)
            boldValue: true
          }

          KeyValueRow {
            label: I18n.t("Next run", null, root.locale)
            value: root.formatNextRunLine(root.exportInfo, root.isPaused)
            valueColor: root.isPaused ? root.tokens.warningText : root.tokens.text
          }

          KeyValueRow {
            label: I18n.t("Exported files", null, root.locale)
            mono: true
            value: {
              var cnt = root.exportInfo.exported_files !== null && root.exportInfo.exported_files !== undefined
                ? I18n.tn(root.exportInfo.exported_files, "%d file", "%d files", [root.exportInfo.exported_files], root.locale)
                : I18n.t("N/D", null, root.locale)
              var sz = Model.formatBytes(root.exportInfo.export_size_bytes, root.locale)
              return cnt + " · " + sz
            }
          }
        }

        Divider { visible: root.exportConfigured; width: parent.width }

        // ---------------------------------------------------------
        // 3. Encrypted Offsite Backup
        // ---------------------------------------------------------
        SectionBox {
          id: backupSection
          objectName: "backupSection"
          visible: root.backupConfigured
          width: parent.width
          title: I18n.t("OFFSITE BACKUP", null, root.locale)
          iconName: "backup-shield-symbolic"
          state: String(root.backupInfo.state || "never")
          expanded: root.backupExpanded
          onToggled: root.backupExpanded = !root.backupExpanded

          KeyValueRow {
            label: I18n.t("Last run", null, root.locale)
            value: root.backupInfo.last_run
              ? root.formatRunLine(root.backupInfo.last_run)
              : I18n.t("No backup run recorded", null, root.locale)
          }

          KeyValueRow {
            visible: !!root.backupInfo.last_run
            label: I18n.t("Result", null, root.locale)
            value: root.formatResultLine(root.backupInfo.last_run)
            valueColor: root.backupInfo.last_run && root.backupInfo.last_run.result === "failed"
              ? root.tokens.urgentText
              : (root.backupInfo.last_run && root.backupInfo.last_run.result === "success" ? root.tokens.successText : root.tokens.text)
            boldValue: true
          }

          KeyValueRow {
            label: I18n.t("Next run", null, root.locale)
            value: root.formatNextRunLine(root.backupInfo, false)
          }

          StatGrid {
            width: parent.width
            items: Model.backupMetricBlocks(root.backupInfo.last_log_summary, root.locale)
          }

          KeyValueRow {
            readonly property var stages: (root.backupInfo.last_log_summary && Array.isArray(root.backupInfo.last_log_summary.failed_stages))
              ? root.backupInfo.last_log_summary.failed_stages : []
            label: I18n.t("Failed stages", null, root.locale)
            value: stages.length > 0 ? stages.join(", ") : I18n.t("None", null, root.locale)
            valueColor: stages.length > 0 ? root.tokens.urgentText : root.tokens.textSecondary
            boldValue: stages.length > 0
          }

          KeyValueRow {
            label: I18n.t("Remote size", null, root.locale)
            mono: true
            value: root.backupInfo.remote_size_bytes !== null && root.backupInfo.remote_size_bytes !== undefined
              ? Model.formatBytes(root.backupInfo.remote_size_bytes, root.locale)
              : I18n.t("Cache expired / unavailable", null, root.locale)
            valueColor: root.backupInfo.remote_size_bytes !== null && root.backupInfo.remote_size_bytes !== undefined
              ? root.tokens.text : root.tokens.textSecondary
          }
        }

        Divider { visible: root.backupConfigured; width: parent.width }

        // ---------------------------------------------------------
        // 4. Space & Folders
        // ---------------------------------------------------------
        SectionBox {
          id: spaceSection
          objectName: "spaceSection"
          visible: root.anyConfigured && (root.syncConfigured || root.exportConfigured || !!root.diskInfo.mount)
          width: parent.width
          title: I18n.t("SPACE & FOLDERS", null, root.locale)
          iconName: "drive-harddisk-symbolic"
          showStateChip: false
          rightLabel: root.diskInfo.used_percent !== null && root.diskInfo.used_percent !== undefined
            ? Model.formatPercent(root.diskInfo.used_percent, root.locale)
            : ""
          expanded: root.spaceExpanded
          onToggled: root.spaceExpanded = !root.spaceExpanded

          Rectangle {
            objectName: "localDirCard"
            visible: root.syncConfigured
            width: parent.width
            height: localDirRow.implicitHeight + root.tokens.sp2 * 2
            radius: root.tokens.rowRadius
            color: root.tokens.raised
            border.color: root.tokens.outline
            border.width: 1

            RowLayout {
              id: localDirRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: root.tokens.sp2
              spacing: root.tokens.sp2

              Column {
                Layout.fillWidth: true
                spacing: 2

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: I18n.t("Local Drive folder", null, root.locale)
                  color: root.tokens.text
                  font.family: root.tokens.fontFamily
                  font.pixelSize: root.tokens.fontBody
                  font.bold: true
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.syncInfo.local_dir || I18n.t("N/D", null, root.locale)
                  color: root.tokens.textSecondary
                  font.family: "JetBrainsMono Nerd Font, monospace"
                  font.pixelSize: root.tokens.fontLabel
                  elide: Text.ElideMiddle
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: Model.formatBytes(root.syncInfo.local_size_bytes, root.locale)
                    + " · "
                    + (root.syncInfo.local_files !== null && root.syncInfo.local_files !== undefined
                      ? I18n.tn(root.syncInfo.local_files, "%d file", "%d files", [root.syncInfo.local_files], root.locale)
                      : I18n.t("N/D", null, root.locale))
                  color: root.tokens.textSecondary
                  font.family: root.tokens.fontFamily
                  font.pixelSize: root.tokens.fontLabel
                }
              }

              ActionButton {
                id: openLocalFolderBtn
                objectName: "openLocalFolderButton"
                compact: true
                iconName: "folder-open-symbolic"
                label: I18n.t("Open folder", null, root.locale)
                Layout.preferredWidth: Math.max(Style.space(104), implicitWidth)
                Layout.minimumWidth: implicitWidth
                disabled: !root.syncInfo.local_dir
                Accessible.name: I18n.t("Open local Drive folder", null, root.locale)
                onActiveFocusChanged: if (activeFocus) root.ensureItemVisible(openLocalFolderBtn)
                onActivated: root.openFolderRequested(root.syncInfo.local_dir)
              }
            }
          }

          Rectangle {
            objectName: "exportDirCard"
            visible: root.exportConfigured
            width: parent.width
            height: exportDirRow.implicitHeight + root.tokens.sp2 * 2
            radius: root.tokens.rowRadius
            color: root.tokens.raised
            border.color: root.tokens.outline
            border.width: 1

            RowLayout {
              id: exportDirRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: root.tokens.sp2
              spacing: root.tokens.sp2

              Column {
                Layout.fillWidth: true
                spacing: 2

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: I18n.t("Exported Docs folder", null, root.locale)
                  color: root.tokens.text
                  font.family: root.tokens.fontFamily
                  font.pixelSize: root.tokens.fontBody
                  font.bold: true
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.exportInfo.export_dir || I18n.t("N/D", null, root.locale)
                  color: root.tokens.textSecondary
                  font.family: "JetBrainsMono Nerd Font, monospace"
                  font.pixelSize: root.tokens.fontLabel
                  elide: Text.ElideMiddle
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: Model.formatBytes(root.exportInfo.export_size_bytes, root.locale)
                    + " · "
                    + (root.exportInfo.exported_files !== null && root.exportInfo.exported_files !== undefined
                      ? I18n.tn(root.exportInfo.exported_files, "%d file", "%d files", [root.exportInfo.exported_files], root.locale)
                      : I18n.t("N/D", null, root.locale))
                  color: root.tokens.textSecondary
                  font.family: root.tokens.fontFamily
                  font.pixelSize: root.tokens.fontLabel
                }
              }

              ActionButton {
                id: openExportFolderBtn
                objectName: "openExportFolderButton"
                compact: true
                iconName: "folder-open-symbolic"
                label: I18n.t("Open folder", null, root.locale)
                Layout.preferredWidth: Math.max(Style.space(104), implicitWidth)
                Layout.minimumWidth: implicitWidth
                disabled: !root.exportInfo.export_dir
                Accessible.name: I18n.t("Open exported Docs folder", null, root.locale)
                onActiveFocusChanged: if (activeFocus) root.ensureItemVisible(openExportFolderBtn)
                onActivated: root.openFolderRequested(root.exportInfo.export_dir)
              }
            }
          }

          Column {
            visible: !!root.diskInfo.mount
            width: parent.width
            spacing: root.tokens.sp1

            KeyValueRow {
              label: I18n.t("Disk (%s)", [root.diskInfo.mount || I18n.t("N/D", null, root.locale)], root.locale)
              mono: true
              value: I18n.t("%s free of %s (%s used)", [
                Model.formatBytes(root.diskInfo.free_bytes, root.locale),
                Model.formatBytes(root.diskInfo.total_bytes, root.locale),
                Model.formatPercent(root.diskInfo.used_percent, root.locale)
              ], root.locale)
            }

            Item {
              width: parent.width
              height: Style.space(6)
              readonly property real pct: Math.max(0, Math.min(100, Number(root.diskInfo.used_percent) || 0))
              readonly property color barColor: pct >= 90
                ? root.tokens.urgent
                : (pct >= 80 ? root.tokens.warning : root.tokens.accent)

              Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: root.tokens.alpha(root.tokens.text, 0.14)
              }

              Rectangle {
                height: parent.height
                radius: height / 2
                width: Math.round(parent.width * (parent.pct / 100.0))
                color: parent.barColor
              }
            }
          }
        }

        Divider { visible: root.anyConfigured; width: parent.width }

        // ---------------------------------------------------------
        // 5. Recent Log (hard-capped at 30 redacted entries)
        // ---------------------------------------------------------
        SectionBox {
          id: logSection
          objectName: "logSection"
          visible: root.anyConfigured
          width: parent.width
          title: I18n.t("RECENT LOG", null, root.locale)
          iconName: "terminal-log-symbolic"
          showStateChip: false
          rightLabel: I18n.tn(root.cappedLogEntries.length, "%d line", "%d lines", [root.cappedLogEntries.length], root.locale)
          expanded: root.logExpanded
          onToggled: root.logExpanded = !root.logExpanded

          Text {
            visible: root.cappedLogEntries.length > 0
            width: parent.width
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: I18n.t("Showing up to %d redacted entries", [Model.MAX_LOG_LINES], root.locale)
            color: root.tokens.textSecondary
            font.family: root.tokens.fontFamily
            font.pixelSize: root.tokens.fontLabel
          }

          Rectangle {
            objectName: "emptyLogBox"
            visible: root.cappedLogEntries.length === 0
            width: parent.width
            height: Style.space(36)
            radius: root.tokens.rowRadius
            color: root.tokens.raised
            border.color: root.tokens.outline
            border.width: 1

            Text {
              anchors.centerIn: parent
              width: parent.width - root.tokens.sp2 * 2
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
              text: I18n.t("No recent log entries.", null, root.locale)
              color: root.tokens.textSecondary
              font.family: root.tokens.fontFamily
              font.pixelSize: root.tokens.fontBody
            }
          }

          Column {
            id: logListColumn
            objectName: "logListColumn"
            width: parent.width
            spacing: root.tokens.sp1

            Repeater {
              id: logRepeater
              objectName: "logRepeater"
              model: root.cappedLogEntries.slice(0, Model.MAX_LOG_LINES)

              delegate: Rectangle {
                id: logRow
                required property var modelData
                width: logListColumn.width
                height: logRowLayout.implicitHeight + root.tokens.sp1 * 2
                radius: root.tokens.rowRadius
                readonly property string lvl: String(modelData.level || "INFO").toUpperCase()
                readonly property color lvlColor: lvl === "ERROR"
                  ? root.tokens.urgentText
                  : (lvl === "WARN" ? root.tokens.warningText : root.tokens.textSecondary)

                color: lvl === "ERROR" ? root.tokens.urgentTint : root.tokens.raised
                border.color: lvl === "ERROR" ? root.tokens.alpha(root.tokens.urgent, 0.35) : "transparent"
                border.width: lvl === "ERROR" ? 1 : 0

                RowLayout {
                  id: logRowLayout
                  anchors.left: parent.left
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.margins: root.tokens.sp1
                  spacing: root.tokens.sp2

                  Text {
                    Layout.alignment: Qt.AlignTop
                    textFormat: Text.PlainText
                    text: Model.formatLocalTime(logRow.modelData.ts, root.locale, undefined, true)
                    color: root.tokens.textSecondary
                    font.family: "JetBrainsMono Nerd Font, monospace"
                    font.pixelSize: root.tokens.fontLabel
                  }

                  Text {
                    Layout.alignment: Qt.AlignTop
                    textFormat: Text.PlainText
                    text: logRow.lvl
                    color: logRow.lvlColor
                    font.family: "JetBrainsMono Nerd Font, monospace"
                    font.pixelSize: root.tokens.fontLabel
                    font.bold: true
                  }

                  Text {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    textFormat: Text.PlainText
                    text: String(logRow.modelData.message || "")
                    color: root.tokens.text
                    font.family: root.tokens.fontFamily
                    font.pixelSize: root.tokens.fontLabel
                    wrapMode: Text.Wrap
                  }
                }
              }
            }
          }
        }
      }
    }

    // ---- Fixed Footer Actions ----
    Column {
      id: footerColumn
      objectName: "footerColumn"
      visible: root.syncConfigured || root.exportConfigured
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.bottom: parent.bottom
      spacing: root.tokens.sp2

      Divider { width: parent.width }

      RowLayout {
        width: parent.width
        spacing: root.tokens.sp2

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: I18n.t("Pause duration", null, root.locale)
          color: root.tokens.textSecondary
          font.family: root.tokens.fontFamily
          font.pixelSize: root.tokens.fontLabel
        }

        Row {
          spacing: root.tokens.sp1

          Repeater {
            model: Model.PAUSE_DURATIONS

            delegate: ActionButton {
              required property string modelData
              objectName: "pauseDur_" + modelData
              compact: true
              width: Style.space(44)
              label: I18n.t(modelData, null, root.locale)
              selected: root.selectedPauseDuration === modelData
              disabled: root.isPaused || root.isActing
              onActivated: root.selectedPauseDuration = modelData
            }
          }
        }
      }

      RowLayout {
        width: parent.width
        spacing: root.tokens.sp2

        ActionButton {
          id: syncNowBtn
          objectName: "syncNowButton"
          Layout.fillWidth: true
          Layout.preferredWidth: implicitWidth
          primary: !root.isPaused && !root.isSyncing
          iconName: "sync-now-symbolic"
          busy: root.actionRunningName === "sync-now"
          disabled: !root.syncConfigured || root.isSyncing || root.isActing
          label: root.actionRunningName === "sync-now"
            ? I18n.t("Starting sync...", null, root.locale)
            : I18n.t("Sync now", null, root.locale)
          onActivated: root.actionRequested("sync-now", root.selectedPauseDuration)
        }

        ActionButton {
          id: pauseBtn
          objectName: "pauseButton"
          Layout.fillWidth: true
          Layout.preferredWidth: implicitWidth
          iconName: "pause-symbolic"
          busy: root.actionRunningName === "pause"
          disabled: root.isPaused || root.isActing
          label: root.actionRunningName === "pause"
            ? I18n.t("Pausing...", null, root.locale)
            : I18n.t("Pause", null, root.locale)
          onActivated: root.actionRequested("pause", root.selectedPauseDuration)
        }

        ActionButton {
          id: resumeBtn
          objectName: "resumeButton"
          Layout.fillWidth: true
          Layout.preferredWidth: implicitWidth
          primary: root.isPaused
          iconName: "play-symbolic"
          busy: root.actionRunningName === "resume"
          disabled: !root.isPaused || root.isActing
          label: root.actionRunningName === "resume"
            ? I18n.t("Resuming...", null, root.locale)
            : I18n.t("Resume", null, root.locale)
          onActivated: root.actionRequested("resume", root.selectedPauseDuration)
        }
      }
    }
  }
}
