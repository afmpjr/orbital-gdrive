import QtQuick
import QtQuick.Effects
import "GDriveModel.js" as Model

// Pure vector SVG renderer tinted via MultiEffect alpha mask so icons adapt
// cleanly across dark and light Orbital themes without external plugin deps.
Item {
  id: root

  property int size: 16
  property string name: ""
  property color tint: "#ffffff"

  implicitWidth: size
  implicitHeight: size
  width: size
  height: size

  readonly property bool knownIcon: Model.LOCAL_ICONS.indexOf(name) !== -1
  readonly property url iconSource: knownIcon ? Qt.resolvedUrl("icons/" + name + ".svg") : ""

  Image {
    id: sourceImage
    anchors.fill: parent
    fillMode: Image.PreserveAspectFit
    sourceSize.width: Math.max(1, Math.round(root.width * Screen.devicePixelRatio))
    sourceSize.height: Math.max(1, Math.round(root.height * Screen.devicePixelRatio))
    source: root.iconSource
    visible: false
    layer.enabled: root.knownIcon
    smooth: true
  }

  Rectangle {
    anchors.fill: sourceImage
    color: root.tint
    visible: root.knownIcon
    layer.enabled: root.knownIcon
    layer.effect: MultiEffect {
      maskEnabled: true
      maskSource: sourceImage
      maskThresholdMin: 0.45
      maskSpreadAtMin: 1.0
    }
  }
}
