import QtQuick
import Quickshell
import qs.Commons
import qs.Ui
import "GDriveModel.js" as Model
import "I18n.js" as I18n

// Panel.qml — KeyboardPanel flyout wrapper for orbital.gdrive.
Panel {
  id: root
  moduleName: "orbital.gdrive"
  ipcTarget: "orbital.gdrive"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  property double panelNow: Date.now()

  function open() {
    panelNow = Date.now()
    root.controller.show()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) close()
    else open()
  }

  Timer {
    interval: 5000
    running: root.opened
    repeat: true
    onTriggered: root.panelNow = Date.now()
  }

  PopupTokens {
    id: tokens
    fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
  }

  readonly property int panelEdgeInset: Math.round(Style.space(16))
  readonly property int configuredWidth: Math.max(Style.space(380), Number(setting("panelWidth", tokens.cardWidth)) || tokens.cardWidth)

  function maxPanelHeight() {
    var barPos = panel.barPos || "top"
    var barT = (barPos === "top" || barPos === "bottom") ? Math.max(0, Number(panel.barThickness) || 0) : 0
    return Model.maxPanelHeight(panel.screenH, barT, root.panelEdgeInset)
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: panelContent
    margin: root.panelEdgeInset
    gap: root.panelEdgeInset
    padding: 0

    contentWidth: panel.fittedContentWidth(root.configuredWidth)
    contentHeight: panel.fittedContentHeight(panelContent.naturalHeight, root.maxPanelHeight())

    PanelContent {
      id: panelContent
      anchors.fill: parent
      tokens: tokens
      statusData: root.hostWidget ? root.hostWidget.gdriveStatus : ({})
      statusValid: root.hostWidget ? root.hostWidget.statusValid : false
      hasInitialRead: root.hostWidget ? root.hostWidget.hasInitialRead : false
      futureSchema: root.hostWidget ? root.hostWidget.futureSchema : false
      schemaVersion: root.hostWidget ? root.hostWidget.schemaVersion : null
      statusError: root.hostWidget ? root.hostWidget.statusError : ""
      lastReadMs: root.hostWidget ? root.hostWidget.lastReadMs : 0
      actionRunningName: root.hostWidget ? root.hostWidget.actionRunningName : ""
      actionMessage: root.hostWidget ? root.hostWidget.actionMessage : ""
      actionOk: root.hostWidget ? root.hostWidget.actionOk : false
      refreshing: root.hostWidget ? root.hostWidget.refreshing : false
      panelNow: root.panelNow
      locale: I18n.detectLocale()

      onRefreshRequested: if (root.hostWidget && typeof root.hostWidget.refresh === "function") root.hostWidget.refresh()
      onActionRequested: function(name, dur) {
        if (root.hostWidget && typeof root.hostWidget.runAction === "function") root.hostWidget.runAction(name, dur)
      }
      onOpenFolderRequested: function(dirPath) {
        if (root.hostWidget && typeof root.hostWidget.openFolder === "function") root.hostWidget.openFolder(dirPath)
      }
      onOpenDocRequested: function(docPath) {
        if (root.hostWidget && typeof root.hostWidget.openDoc === "function") root.hostWidget.openDoc(docPath)
      }
      onCloseRequested: root.close()
    }
  }
}
