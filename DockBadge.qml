import QtQuick
import qs.Commons
import qs.Commons as Commons

// A count on the corner of an icon.
Rectangle {
  id: root

  property int count: 0
  property real size: 14

  visible: count > 0
  height: size
  width: count < 10 ? size : Math.max(size, Math.ceil(label.implicitWidth + size * 0.5))
  radius: height / 2
  color: Commons.Color.urgent
  // An outline keeps the pill apart from an icon of much the same colour.
  border.width: 1
  border.color: Util.alpha(Commons.Color.background, 0.6)

  Text {
    id: label

    anchors.centerIn: parent
    textFormat: Text.PlainText
    text: root.count > 99 ? "99+" : Commons.I18n.formatNumber(root.count)
    color: Commons.Color.background
    font.family: Style.font.family
    font.pixelSize: Math.round(root.size * (root.count > 99 ? 0.54 : 0.62))
    font.bold: true
  }
}
