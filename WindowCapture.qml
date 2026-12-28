import QtQuick
import Quickshell.Wayland

// A window's thumbnail. Hyprland can drop a capture, or never deliver a first
// frame, when the window sits on another workspace or is being resized, so the
// source is let go and taken up again. The wait doubles each time and gives up
// after five tries, leaving a window that cannot be captured alone.
ScreencopyView {
  id: capture

  required property var source
  property bool restarting: false
  property int failures: 0

  captureSource: capture.restarting ? null : capture.source
  paintCursor: false

  function scheduleRestart() {
    if (capture.failures >= 5 || !capture.source) return
    restartTimer.interval = 250 * Math.pow(2, capture.failures)
    capture.failures++
    capture.restarting = true
    contentCheck.stop()
    restartTimer.restart()
  }

  onHasContentChanged: {
    if (capture.hasContent) {
      capture.failures = 0
      contentCheck.stop()
    } else if (!capture.restarting) {
      capture.scheduleRestart()
    }
  }

  onStopped: capture.scheduleRestart()
  Component.onCompleted: contentCheck.restart()

  onSourceChanged: {
    restartTimer.stop()
    capture.restarting = false
    capture.failures = 0
    if (capture.source) contentCheck.restart()
    else contentCheck.stop()
  }

  Timer {
    id: restartTimer
    onTriggered: {
      capture.restarting = false
      contentCheck.restart()
    }
  }

  Timer {
    id: contentCheck
    interval: 800
    onTriggered: {
      if (!capture.hasContent) capture.scheduleRestart()
    }
  }
}
