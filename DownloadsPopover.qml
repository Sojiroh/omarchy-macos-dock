import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The Downloads stack opened up: the newest things in the folder, each a click
// from opening.
BorderSurface {
  id: root

  property var stacks: null
  property bool open: false
  signal dismissed()

  // How many rows there are: the newest dozen at most.
  readonly property int shown: stacks ? Math.min(12, stacks.downloadsCount) : 0

  width: Style.space(280)
  height: column.implicitHeight + contentTopInset + contentBottomInset
  radius: Style.cornerRadius
  color: Commons.Color.popups.background
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
  padding: Style.spacing.sm

  // There may have been no folder to list when last looked, and a browser
  // makes one with its first download.
  onOpenChanged: if (open && stacks && !stacks.downloadsModel) stacks.refresh()

  function sizeText(bytes) {
    var units = ["B", "KB", "MB", "GB"]
    var value = bytes
    var unit = 0
    while (value >= 1024 && unit < units.length - 1) {
      value /= 1024
      unit++
    }
    return Commons.I18n.formatNumber(value, unit < 2 ? 0 : 1) + " " + units[unit]
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Column {
    id: column
    x: root.contentLeftInset
    y: root.contentTopInset
    width: root.width - root.contentLeftInset - root.contentRightInset
    spacing: Style.spacing.xs

    Item {
      width: parent.width
      height: Style.spacing.popupRowHeight

      Text {
        anchors.left: parent.left
        anchors.leftMargin: Style.spacing.controlPaddingX
        anchors.right: openButton.left
        anchors.rightMargin: Style.spacing.sm
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: strings.t("downloads")
        elide: Text.ElideRight
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.weight: Font.Medium
      }

      Rectangle {
        id: openButton
        anchors.right: parent.right
        width: openLabel.implicitWidth + Style.spacing.controlPaddingX * 2
        height: parent.height
        radius: Style.cornerRadius
        color: openMouse.containsMouse ? Style.hoverFill : "transparent"

        Text {
          id: openLabel
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: strings.t("openDownloads")
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        MouseArea {
          id: openMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.stacks.openDownloadsFolder()
            root.dismissed()
          }
        }
      }
    }

    Rectangle {
      width: parent.width
      height: 1
      color: Util.alpha(Commons.Color.popups.border, 0.45)
    }

    Text {
      visible: root.shown === 0
      width: parent.width
      height: Style.spacing.popupRowHeight
      horizontalAlignment: Text.AlignHCenter
      verticalAlignment: Text.AlignVCenter
      textFormat: Text.PlainText
      text: strings.t("downloadsEmpty")
      elide: Text.ElideRight
      color: Commons.Color.muted
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    // Cut to the rows shown, so only those are built however full the folder is.
    ListView {
      id: list
      visible: root.shown > 0
      width: parent.width
      height: root.shown * Style.spacing.popupRowHeight
      interactive: false
      clip: true
      cacheBuffer: 0
      model: root.open && root.stacks ? root.stacks.downloadsModel : null

      delegate: Rectangle {
        id: entry

        required property string fileName
        required property string filePath
        required property bool fileIsDir
        required property real fileSize

        width: list.width
        height: Style.spacing.popupRowHeight
        radius: Style.cornerRadius
        color: entryMouse.containsMouse ? Style.hoverFill : "transparent"

        Text {
          anchors.left: parent.left
          anchors.leftMargin: Style.spacing.controlPaddingX
          anchors.right: size.left
          anchors.rightMargin: Style.spacing.sm
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: entry.fileIsDir ? entry.fileName + "/" : entry.fileName
          elide: Text.ElideMiddle
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          id: size
          anchors.right: parent.right
          anchors.rightMargin: Style.spacing.controlPaddingX
          anchors.verticalCenter: parent.verticalCenter
          textFormat: Text.PlainText
          text: entry.fileIsDir ? "" : root.sizeText(entry.fileSize)
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        MouseArea {
          id: entryMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.stacks.openDownload(entry.filePath)
            root.dismissed()
          }
        }
      }
    }
  }
}
