import QtQuick
import qs.Commons
import qs.Commons as Commons
import "GDriveModel.js" as Model

// Self-contained Orbital theme tokens for orbital.gdrive so the plugin works
// independently of orbital.ui and adapts WCAG AA contrast across dark and light themes.
QtObject {
  id: tokens

  property string fontFamily: Style.font.family
  property color cardColor: Commons.Color.popups.background
  property color textColor: Commons.Color.popups.text
  property color accentColor: Commons.Color.accent
  property color urgentColor: Commons.Color.urgent

  readonly property int sp1: Style.space(4)
  readonly property int sp2: Style.space(8)
  readonly property int sp3: Style.space(12)
  readonly property int sp4: Style.space(16)
  readonly property int padding: Style.space(16)

  readonly property int floorTitle: 14
  readonly property int floorName: 13
  readonly property int floorBody: 12
  readonly property int floorLabel: 11
  readonly property int fontTitle: Model.textPixels(Style.font.title, floorTitle)
  readonly property int fontName: Model.textPixels(Style.font.subtitle, floorName)
  readonly property int fontBody: Model.textPixels(Style.font.body, floorBody)
  readonly property int fontLabel: Model.textPixels(Style.font.bodySmall, floorLabel)
  readonly property real labelLetterSpacing: fontLabel * 0.06
  readonly property real lineHeightFactor: Model.LINE_HEIGHT_FACTOR

  readonly property int cardWidth: Style.space(460)
  readonly property int pillHeight: Math.max(Style.space(24), Math.ceil(fontBody * 1.6))
  readonly property int buttonHeight: Math.max(28, Style.space(30))
  readonly property int miniHeight: Math.max(24, Style.space(26))
  readonly property int cardRadius: Style.cornerRadius
  readonly property int rowRadius: Math.max(Style.space(6), Style.cornerRadius - Style.space(2))
  readonly property int controlRadius: Style.space(8)
  readonly property int ringWidth: Math.max(2, Math.round(sp2 / 4))
  readonly property int outlineWidth: 1

  readonly property int hoverMs: 90

  function rgba(color) { return { r: color.r, g: color.g, b: color.b, a: color.a } }
  function toColor(value) { return Qt.rgba(value.r, value.g, value.b, value.a === undefined ? 1 : value.a) }
  function tint(color, alpha) { return Qt.rgba(color.r, color.g, color.b, alpha) }
  function alpha(color, a) { return Qt.rgba(color.r, color.g, color.b, a) }

  readonly property var palette: Model.derivePalette(rgba(cardColor), rgba(textColor), rgba(accentColor), rgba(urgentColor))

  readonly property color text: toColor(Model.readableColor(rgba(textColor), rgba(cardColor), 4.5))
  readonly property color textSecondary: tint(text, palette.secondaryAlpha)
  readonly property color accent: toColor(palette.accent)
  readonly property color accentText: toColor(palette.accentText)
  readonly property color urgent: toColor(palette.urgentGlyph)
  readonly property color urgentText: toColor(palette.urgentText)
  readonly property color warning: toColor(palette.warning)
  readonly property color warningText: toColor(palette.warningText)
  readonly property color success: toColor(palette.success)
  readonly property color successText: toColor(palette.successText)
  readonly property color dangerBase: urgent
  readonly property color dangerText: urgentText
  readonly property color surface: toColor(rgba(cardColor))

  readonly property color raised: tint(text, Model.RAISED_ALPHA)
  readonly property color hover: tint(text, Model.HOVER_ALPHA)
  readonly property color pressed: tint(text, Model.PRESSED_ALPHA)
  readonly property color outline: tint(text, Model.OUTLINE_ALPHA)
  readonly property color divider: tint(text, 0.28)
  readonly property color highlight: tint(text, Model.HIGHLIGHT_ALPHA)
  readonly property color accentTint: tint(accent, Model.ACCENT_TINT_ALPHA)
  readonly property color urgentTint: tint(urgent, Model.URGENT_ROW_ALPHA)
}
