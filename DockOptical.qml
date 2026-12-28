import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// Icons fill their canvas by very different amounts, so a full-bleed PNG looks
// a size larger than a compact glyph beside it. Each icon's opaque bounds are
// measured once, and the dock scales it so they all carry the same weight.
Item {
  id: root

  // `enabled` is Item's own, which already means what it should here.
  property bool vertical: false
  property string sourceDir: ""
  property var sources: []

  // token -> scale. Replaced rather than mutated, so bindings on scaleFor
  // re-evaluate as measurements arrive.
  property var scales: ({})

  // Outside the plugin folder: the shell watches that and would reload on
  // every write.
  readonly property string cachePath: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
    + "/omarchy/sojiroh.dock/optical-scales.json"

  // What the script measures by: a file's path, or a themed icon's name.
  function tokenFor(url) {
    var raw = String(url || "").split("?")[0].trim()
    if (raw.indexOf("file://") === 0) return decoded(raw.slice(7))
    if (raw.indexOf("image://icon/") === 0) {
      var name = decoded(raw.slice(13))
      return name ? "icon:" + name : ""
    }
    return raw.charAt(0) === "/" ? raw : ""
  }

  // A literal % in a file name is not an escape, and decoding it throws.
  function decoded(text) {
    try {
      return decodeURIComponent(text)
    } catch (e) {
      return text
    }
  }

  function scaleFor(url) {
    if (!enabled) return 1
    var token = tokenFor(url)
    if (!token) return 1
    var scale = scales[token]
    return typeof scale === "number" && isFinite(scale) && scale >= 0.75 && scale <= 1.2 ? scale : 1
  }

  // The icons changed under the same names, or are measured along the other
  // axis now. A probe already running is answering the old question.
  function forget() {
    scales = ({})
    probe.stale = probe.running
    queueProbe()
  }

  // Several changes tend to land together; one run covers them all.
  function queueProbe() {
    if (enabled) delay.restart()
  }

  function runProbe() {
    if (!enabled) return
    if (probe.running) {
      probe.again = true
      return
    }
    var seen = ({})
    var missing = []
    for (var i = 0; i < sources.length; i++) {
      var token = tokenFor(sources[i])
      if (!token || seen[token] || scales[token] !== undefined) continue
      seen[token] = true
      missing.push(token)
    }
    if (missing.length === 0) return
    probe.stale = false
    probe.command = ["python3", sourceDir + "/icons/optical-scales.py", cachePath, vertical ? "v" : "h"].concat(missing)
    probe.running = true
  }

  onSourcesChanged: queueProbe()
  onEnabledChanged: queueProbe()
  onVerticalChanged: forget()

  Timer {
    id: delay
    interval: 35
    onTriggered: root.runProbe()
  }

  Process {
    id: probe

    property bool again: false
    property bool stale: false

    stdout: StdioCollector {
      onStreamFinished: {
        if (probe.stale) return
        var measured = null
        try {
          measured = JSON.parse(text)
        } catch (e) {
          return
        }
        if (!measured || typeof measured !== "object" || Array.isArray(measured)) return
        if (Object.keys(measured).length > 0) root.scales = Object.assign({}, root.scales, measured)
      }
    }

    onExited: {
      if (!again) return
      again = false
      root.queueProbe()
    }
  }

  // A theme or icon set switch redraws the icons.
  WatchedFile {
    path: Quickshell.env("HOME") + "/.local/state/omarchy/current/icons.revision"
    onTextChanged: root.forget()
  }
}
