import QtQuick
import qs.Commons
import qs.Commons as Commons

// The line between two sections of the dock. Dragging it away from the screen
// edge grows the dock, and toward the edge shrinks it, as on macOS.
Item {
  id: root

  property string edge: "bottom"
  property real lineLength
  property bool resizable: true
  readonly property bool resizing: area.dragging

  signal resizeStarted()
  signal resizeMoved(real delta)
  signal resizeEnded(bool canceled)
  signal resetRequested()
  signal menuRequested()

  readonly property bool sideDock: edge === "left" || edge === "right"
  readonly property bool lit: resizable && area.containsMouse

  Rectangle {
    readonly property int thickness: root.resizing ? 3 : root.lit ? 2 : 1

    width: root.sideDock ? root.lineLength : thickness
    height: root.sideDock ? thickness : root.lineLength
    x: Math.round((root.width - width) / 2)
    y: Math.round((root.height - height) / 2)
    radius: thickness / 2
    color: root.resizing ? Commons.Color.accent : Util.alpha(Commons.Color.bar.text, root.lit ? 0.65 : 0.3)

    Behavior on color { ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }
  }

  MouseArea {
    id: area

    property bool dragging: false
    // Where the drag began, in the scene: the line itself moves as the dock
    // resizes under the pointer.
    property point origin

    function finish(canceled) {
      if (!dragging) return
      dragging = false
      root.resizeEnded(canceled)
    }

    anchors.fill: parent
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: !root.resizable ? Qt.ArrowCursor : root.sideDock ? Qt.SizeHorCursor : Qt.SizeVerCursor

    onPressed: function(event) {
      if (event.button !== Qt.LeftButton || !root.resizable) return
      origin = mapToItem(null, event.x, event.y)
      dragging = true
      root.resizeStarted()
    }

    onPositionChanged: function(event) {
      if (!dragging) return
      var at = mapToItem(null, event.x, event.y)
      root.resizeMoved(root.edge === "bottom" ? origin.y - at.y
        : root.edge === "top" ? at.y - origin.y
        : root.edge === "left" ? at.x - origin.x
        : origin.x - at.x)
    }

    onReleased: function(event) {
      if (event.button === Qt.LeftButton) finish(false)
    }

    onCanceled: finish(true)

    onClicked: function(event) {
      if (event.button === Qt.RightButton) root.menuRequested()
    }

    // The second press has already started a drag; drop it before resetting.
    onDoubleClicked: function(event) {
      if (event.button !== Qt.LeftButton) return
      finish(true)
      root.resetRequested()
    }
  }
}
