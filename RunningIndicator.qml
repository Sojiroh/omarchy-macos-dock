import QtQuick
import qs.Commons
import "DockModel.js" as DockModel

// The marks under a running app: a dot or a dash per window, laid along the
// dock. An app with none to count can still show a single dot.
Item {
  id: root

  property string style: "dots"
  property int count: 0
  property bool dimmed: false
  property bool faint: false
  property bool pulsing: false
  property bool vertical: false
  property real unit: 3
  property color color

  readonly property int windowMarks: DockModel.indicatorCount(style, count)
  readonly property int marks: windowMarks > 0 ? windowMarks : pulsing || faint ? 1 : 0
  // A stand-in for a window that is not there is always a dot.
  readonly property real along: style === "dashes" && windowMarks > 0 ? snap(unit * 2.4) : unit
  readonly property real spacing: snap(unit * 0.6)
  readonly property real extent: Math.max(unit, marks * along + (marks - 1) * spacing)
  property real pulse: 0.3

  // Snapped to device pixels, so the marks stay sharp on a scaled display.
  function snap(value) {
    return Math.round(value * Screen.devicePixelRatio) / Screen.devicePixelRatio
  }

  implicitWidth: vertical ? unit : extent
  implicitHeight: vertical ? extent : unit

  Behavior on color { ColorAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }

  Grid {
    anchors.centerIn: parent
    columns: root.vertical ? 1 : Math.max(1, root.marks)
    spacing: root.spacing

    Repeater {
      model: root.marks

      delegate: Rectangle {
        width: root.vertical ? root.unit : root.along
        height: root.vertical ? root.along : root.unit
        radius: root.unit / 2
        color: root.color
        opacity: root.windowMarks > 0 ? (root.dimmed ? 0.35 : 0.8)
          : !root.pulsing ? 0.3
          : Style.reduceMotion ? 0.6 : root.pulse
      }
    }
  }

  SequentialAnimation {
    running: root.pulsing && root.windowMarks === 0 && !Style.reduceMotion
    loops: Animation.Infinite

    NumberAnimation { target: root; property: "pulse"; from: 0.3; to: 0.9; duration: Style.duration(280); easing.type: Easing.InOutQuad }
    NumberAnimation { target: root; property: "pulse"; from: 0.9; to: 0.3; duration: Style.duration(280); easing.type: Easing.InOutQuad }
  }
}
