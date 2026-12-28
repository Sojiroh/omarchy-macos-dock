import QtQuick
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The card for a running app's windows: live thumbnails, or a list of titles
// when those are turned off. The dock window places it and shows it.
BorderSurface {
  id: root

  property var dock: null
  property var item: null
  property string title: ""
  property url iconSource: ""
  property int workspaceId: -1
  property bool vertical: false
  property real maxWidth: 0
  property bool open: false
  readonly property var windows: item ? item.windows : []
  readonly property bool live: !!dock && dock.livePreviews
  readonly property bool hovered: surfaceHover.hovered
  signal dismissed()

  readonly property real frameWidth: contentLeftInset + contentRightInset
  readonly property real availableWidth: maxWidth > 0 ? maxWidth - frameWidth : Infinity
  readonly property real gap: Style.spacing.xs

  readonly property real cardWidth: Math.min(Style.space(192), availableWidth)
  readonly property real cardHeight: Style.space(140)
  readonly property int columns: Math.max(1, Math.min(windows.length, vertical ? 2 : 4,
    Math.floor((availableWidth + gap) / (cardWidth + gap))))
  readonly property real gridWidth: columns * cardWidth + (columns - 1) * gap

  readonly property real rowHeight: Math.max(Style.spacing.popupRowHeight, Style.space(30))
  // As wide as the longest title asks, within the list's limits.
  readonly property real listWidth: {
    var widest = 0
    if (open && !live) {
      for (var i = 0; i < windows.length; i++)
        widest = Math.max(widest, titleMetrics.advanceWidth(titleOf(windows[i])))
    }
    var chrome = Style.spacing.controlPaddingX + Style.space(6) + gap * 3 + Style.space(48)
    return Math.max(Style.space(240), Math.min(Style.space(320), Math.ceil(widest) + chrome))
  }
  readonly property real bodyWidth: Math.min(availableWidth,
    live ? Math.max(Style.space(220), gridWidth) : listWidth)

  function titleOf(record) {
    return record.toplevel.title || root.title
  }

  // A window that has just closed still has its delegate for a moment, so it
  // gets a blank record to read until the model drops it.
  function recordFor(toplevel) {
    return windows.find(function(record) { return record.toplevel === toplevel })
      || { toplevel: toplevel, minimized: false, workspaceId: -1, workspaceName: "" }
  }

  function focusWindow(record) {
    dock.bringForward(record)
    dismissed()
  }

  width: bodyWidth + frameWidth
  height: body.implicitHeight + contentTopInset + contentBottomInset
  radius: Style.cornerRadius
  color: Commons.Color.popups.background
  borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
  padding: Style.spacing.sm

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  HoverHandler { id: surfaceHover }

  FontMetrics {
    id: titleMetrics
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
  }

  // Keyed on the windows themselves, so a rebuilt item keeps the thumbnails it
  // already has. Empty while closed: nothing is captured for a hidden card.
  ScriptModel {
    id: shownWindows
    values: root.open ? root.windows.map(function(record) { return record.toplevel }) : []
  }

  component Pill: Rectangle {
    id: pill

    property string label: ""
    property bool accented: false

    width: pillText.implicitWidth + Style.spacing.xs * 2
    height: pillText.implicitHeight + Style.space(2)
    radius: Style.cornerRadius
    color: pill.accented ? Util.alpha(Commons.Color.accent, 0.2) : Util.alpha(Commons.Color.popups.text, 0.1)

    Text {
      id: pillText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: pill.label
      color: pill.accented ? Commons.Color.accent : Commons.Color.muted
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }

  component GlyphButton: Rectangle {
    id: button

    property string glyph: ""
    property bool destructive: false
    signal clicked()

    width: Style.space(22)
    height: Style.space(22)
    radius: Style.cornerRadius
    color: !buttonMouse.containsMouse ? "transparent"
      : button.destructive ? Util.alpha(Commons.Color.urgent, 0.25)
      : Style.hoverFill

    Text {
      anchors.centerIn: parent
      textFormat: Text.PlainText
      text: button.glyph
      color: button.destructive && buttonMouse.containsMouse ? Commons.Color.urgent : Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      font.weight: Font.Medium
    }

    MouseArea {
      id: buttonMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: button.clicked()
    }
  }

  // Where a window is, giving way to its buttons under the pointer.
  component WindowControls: Row {
    id: controls

    property string label: ""
    property bool accented: false
    property bool hovered: false
    property bool minimized: false
    signal minimizeRequested()
    signal closeRequested()

    height: Style.space(22)
    spacing: Style.space(2)

    Pill {
      visible: !controls.hovered && controls.label !== ""
      anchors.verticalCenter: parent.verticalCenter
      label: controls.label
      accented: controls.accented
    }

    GlyphButton {
      visible: controls.hovered && !controls.minimized
      glyph: "–"
      onClicked: controls.minimizeRequested()
    }

    GlyphButton {
      visible: controls.hovered
      glyph: "×"
      destructive: true
      onClicked: controls.closeRequested()
    }
  }

  Column {
    id: body
    x: root.contentLeftInset
    y: root.contentTopInset
    width: root.bodyWidth
    spacing: root.gap

    Item {
      width: parent.width
      height: Style.space(22) + Style.spacing.xxs * 2

      Text {
        id: heading
        anchors.left: parent.left
        anchors.leftMargin: Style.spacing.controlPaddingX
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, parent.width - Style.spacing.controlPaddingX
          - (count.visible ? count.width + root.gap : 0)
          - (newWindow.visible ? newWindow.width + root.gap : 0))
        textFormat: Text.PlainText
        text: root.title
        color: Commons.Color.popups.text
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.weight: Font.Medium
        elide: Text.ElideRight
      }

      Pill {
        id: count
        visible: root.windows.length > 1
        anchors.left: heading.right
        anchors.leftMargin: root.gap
        anchors.verticalCenter: parent.verticalCenter
        radius: height / 2
        label: Commons.I18n.formatNumber(root.windows.length)
        accented: true
      }

      GlyphButton {
        id: newWindow
        visible: !!root.item && !!root.dock && !!root.dock.entryFor(root.item)
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        glyph: "+"
        onClicked: {
          root.dock.launch(root.item)
          root.dismissed()
        }
      }
    }

    Rectangle {
      width: parent.width
      height: 1
      color: Util.alpha(Commons.Color.popups.border, 0.45)
    }

    Flickable {
      visible: root.live
      width: parent.width
      height: Math.min(contentHeight, root.cardHeight * 2 + root.gap)
      contentWidth: width
      contentHeight: grid.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height
      onContentHeightChanged: returnToBounds()

      Grid {
        id: grid
        anchors.horizontalCenter: parent.horizontalCenter
        columns: root.columns
        spacing: root.gap

        Repeater {
          model: root.live ? shownWindows : []

          delegate: Rectangle {
            id: card

            required property var modelData
            readonly property var record: root.recordFor(modelData)
            readonly property bool focused: modelData.activated

            width: root.cardWidth
            height: root.cardHeight
            radius: Style.cornerRadius
            color: card.focused ? Util.alpha(Commons.Color.accent, 0.12)
              : cardHover.hovered ? Style.hoverFill
              : Util.alpha(Commons.Color.background, 0.45)
            border.width: card.focused ? 2 : 1
            border.color: card.focused ? Commons.Color.accent
              : cardHover.hovered ? Util.alpha(Commons.Color.popups.text, 0.35)
              : Util.alpha(Commons.Color.popups.border, 0.45)

            HoverHandler { id: cardHover }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.focusWindow(card.record)
            }

            Item {
              id: strip
              anchors.top: parent.top
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.margins: Style.space(4)
              height: Style.space(22)

              Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(4)
                anchors.right: cardControls.left
                anchors.rightMargin: Style.space(4)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: root.titleOf(card.record)
                color: card.record.minimized ? Commons.Color.muted : Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.weight: card.focused ? Font.Medium : Font.Normal
                elide: Text.ElideRight
              }

              WindowControls {
                id: cardControls
                anchors.right: parent.right
                label: card.record.minimized ? strings.t("windowMinimized") : card.record.workspaceName
                accented: !card.record.minimized && card.record.workspaceId === root.workspaceId
                hovered: cardHover.hovered
                minimized: card.record.minimized
                onMinimizeRequested: root.dock.minimizeWindow(card.record)
                onCloseRequested: root.dock.closeWindow(card.record)
              }
            }

            Rectangle {
              anchors.top: strip.bottom
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              anchors.topMargin: Style.space(2)
              anchors.leftMargin: Style.space(5)
              anchors.rightMargin: Style.space(5)
              anchors.bottomMargin: Style.space(5)
              radius: Math.max(0, Style.cornerRadius - 2)
              color: Util.alpha(Commons.Color.background, 0.7)
              clip: true

              Image {
                visible: !capture.hasContent
                anchors.centerIn: parent
                width: Style.space(32)
                height: Style.space(32)
                sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                source: root.iconSource
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                opacity: 0.7
              }

              WindowCapture {
                id: capture
                // Sized by the view to the window's own shape, as large as fits.
                anchors.centerIn: parent
                constraintSize: Qt.size(parent.width, parent.height)
                source: card.modelData
                live: root.open && root.live
              }
            }
          }
        }
      }
    }

    Flickable {
      visible: !root.live
      width: parent.width
      height: Math.min(contentHeight, root.rowHeight * 7 + list.spacing * 6)
      contentWidth: width
      contentHeight: list.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      interactive: contentHeight > height
      onContentHeightChanged: returnToBounds()

      Column {
        id: list
        width: parent.width
        spacing: Style.space(2)

        Repeater {
          model: root.live ? [] : shownWindows

          delegate: Rectangle {
            id: row

            required property var modelData
            readonly property var record: root.recordFor(modelData)
            readonly property bool focused: modelData.activated

            width: list.width
            height: root.rowHeight
            radius: Style.cornerRadius
            color: rowHover.hovered ? Style.hoverFill
              : row.focused ? Util.alpha(Commons.Color.accent, 0.12)
              : "transparent"

            HoverHandler { id: rowHover }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.focusWindow(row.record)
            }

            Rectangle {
              id: dot
              anchors.left: parent.left
              anchors.leftMargin: Style.spacing.controlPaddingX
              anchors.verticalCenter: parent.verticalCenter
              width: Style.space(6)
              height: width
              radius: width / 2
              color: row.focused ? Commons.Color.accent
                : Util.alpha(Commons.Color.popups.text, row.record.minimized ? 0.25 : 0.55)
            }

            Text {
              anchors.left: dot.right
              anchors.leftMargin: root.gap
              anchors.right: rowControls.left
              anchors.rightMargin: root.gap
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: root.titleOf(row.record)
              color: row.record.minimized ? Commons.Color.muted : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.weight: row.focused ? Font.Medium : Font.Normal
              elide: Text.ElideRight
            }

            WindowControls {
              id: rowControls
              anchors.right: parent.right
              anchors.rightMargin: root.gap
              anchors.verticalCenter: parent.verticalCenter
              label: row.record.minimized ? strings.t("windowMinimized") : row.record.workspaceName
              accented: !row.record.minimized && row.record.workspaceId === root.workspaceId
              hovered: rowHover.hovered
              minimized: row.record.minimized
              onMinimizeRequested: root.dock.minimizeWindow(row.record)
              onCloseRequested: root.dock.closeWindow(row.record)
            }
          }
        }
      }
    }
  }
}
