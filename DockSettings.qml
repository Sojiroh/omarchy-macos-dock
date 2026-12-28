import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons

// The dock's own settings: where it sits, when it is out, its background, how
// far the icons grow under the pointer, their size and window marks, which
// features are on, and the pinned apps. They live in a file of the dock's own,
// apart from the built-in dock's in shell.json, and a change to the file, from
// the dock or by hand, applies at once.
Item {
  id: root

  readonly property string path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/omarchy/macos-dock.json"

  // What the dock does until the file says otherwise.
  readonly property var defaults: ({
    position: "bottom",
    visibility: "always",
    background: "glassy",
    magnification: 1.6,
    iconSize: 36,
    indicators: "dots",
    windowPreviews: true,
    livePreviews: true,
    dodgeWindows: true,
    bounce: true,
    dragOffUnpin: true,
    badges: true,
    opticalNormalize: true,
    isolateWorkspace: false,
    separateRunning: true,
    stacks: true,
    scrollToCycle: true,
    clickActiveMinimizes: false,
    pinned: ["folio", "omarchy-browser", "omarchy-terminal", "omarchy-agent", "omacalc", "omawrite", "cliamp", "Game Vibes"]
  })

  // Only what has been set, as it stands in the file.
  property var stored: ({})
  // The settings in force: the defaults with what has been set on top.
  readonly property var values: Object.assign({}, defaults, stored)
  // False until the file has been read, so the dock does not start out with
  // the defaults and then jump to what was set.
  property bool ready: false
  // The file has text that is not settings. Saving would replace it, so
  // changes then last only for the session.
  property bool unreadable: false
  // The text last read or written, to tell the dock's own save from a change.
  property string storedText: ""

  function load(text) {
    var value = String(text || "")
    if (root.ready && value === root.storedText) return
    root.storedText = value
    var parsed = null
    try {
      parsed = JSON.parse(value)
    } catch (e) {
      parsed = null
    }
    root.unreadable = value.trim().length > 0 && !Util.isPlainObject(parsed)
    if (root.unreadable) console.warn("macos-dock.json is not a JSON object, using the defaults: " + root.path)
    root.stored = Util.isPlainObject(parsed) ? parsed : ({})
    root.ready = true
  }

  function set(key, value) {
    var next = Object.assign({}, root.stored)
    next[key] = value
    root.stored = next
    if (root.unreadable) {
      console.warn("macos-dock.json is unreadable, not overwriting it; fix it to save dock settings")
      return
    }
    root.storedText = JSON.stringify(next, null, 2) + "\n"
    file.setText(root.storedText)
  }

  FileView {
    id: file
    path: root.path
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: root.load(text())
    onLoadFailed: root.load("")
    onFileChanged: reload()
  }
}
