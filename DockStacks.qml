import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons

// What is behind the dock's Downloads and Trash: the two folders, their icons
// drawn in the theme's colors, and opening or emptying them. The folder models
// watch for changes themselves, so nothing here polls, and switched off (the
// item's own `enabled`) it watches and runs nothing.
Item {
  id: root

  property string sourceDir: ""
  property var appLibrary: null

  readonly property string home: Quickshell.env("HOME")
  readonly property string trashDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/Trash/files"
  readonly property string iconsDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/omarchy/sojiroh.dock/icons"

  // The download folder that was found to exist, and whether that has been
  // looked up yet.
  property string foundDownloads: ""
  property bool resolved: false

  readonly property string downloadsDir: foundDownloads || home + "/Downloads"
  readonly property var downloadsModel: downloads.item
  readonly property int downloadsCount: downloadsModel ? downloadsModel.rows : 0
  readonly property int trashCount: trash.item ? trash.item.rows : 0

  property string emptyError: ""
  readonly property string trashError: emptyError

  // Whether the icon set has drawn its own, and a count that goes on their
  // URLs so a redrawn file is loaded again.
  property bool rendered: false
  property int iconsRevision: 0
  property bool renderAgain: false

  readonly property string downloadsIcon: rendered ? renderedIcon("downloads")
    : themedIcon(["folder-download", "folder-downloads", "folder"])
  readonly property string trashIcon: rendered ? renderedIcon(trashCount > 0 ? "trash-full" : "trash-empty")
    : themedIcon(trashCount > 0 ? ["user-trash-full", "user-trash"] : ["user-trash"])

  signal opening()

  // `count` does not tell its bindings about every change (rows put in by a
  // sort arrive without it), so the rows are counted off the model's signals.
  component FolderRows: FolderListModel {
    property int rows: 0
    showDirs: true
    showDotAndDotDot: false
    onModelReset: rows = count
    onRowsInserted: rows = count
    onRowsRemoved: rows = count
  }

  function renderedIcon(name) {
    return Util.fileUrl(root.iconsDir + "/" + name + ".svg") + "?rev=" + root.iconsRevision
  }

  function themedIcon(candidates) {
    return root.appLibrary ? root.appLibrary.iconSource(candidates) : ""
  }

  function refresh() {
    if (root.enabled && !folders.running) folders.running = true
  }

  function render() {
    if (!root.enabled) return
    if (renderer.running) root.renderAgain = true
    else renderer.running = true
  }

  function start() {
    root.refresh()
    // Later, so that this and the revision file's first read make one run.
    Qt.callLater(root.render)
  }

  function launch(argv) {
    root.opening()
    Util.execArgv(argv)
  }

  function openDownload(path) {
    root.launch(["xdg-open", path])
  }

  function openDownloadsFolder() {
    root.launch(["xdg-open", root.downloadsDir])
  }

  function openTrash() {
    root.launch(["gio", "open", "trash:///"])
  }

  function emptyTrash() {
    if (emptier.running) return
    root.emptyError = ""
    errorClear.stop()
    emptier.running = true
  }

  onEnabledChanged: start()
  Component.onCompleted: start()

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Only a folder that exists is ever watched, since a folder model pointed at
  // a missing one lists the working directory instead. So the trash folder is
  // made if nothing has been thrown away yet, which also lets the first thing
  // that is show up.
  Process {
    id: folders
    command: ["sh", "-c", "(umask 077; mkdir -p \"$1\"); for dir in \"$(xdg-user-dir DOWNLOAD)\" \"$2\"; do [ -d \"$dir\" ] && printf %s \"$dir\" && break; done",
      "sh", root.trashDir, root.home + "/Downloads"]
    stdout: StdioCollector {
      onStreamFinished: {
        // Emptied first so that a refresh builds the model afresh even for the
        // same folder, which reads again the size of a file that has grown.
        root.foundDownloads = ""
        root.foundDownloads = text
        root.resolved = true
      }
    }
  }

  Loader {
    id: downloads
    active: root.enabled && root.foundDownloads !== ""
    sourceComponent: FolderRows {
      folder: Util.fileUrl(root.foundDownloads)
      showHidden: false
      sortField: FolderListModel.Time
    }
  }

  Loader {
    id: trash
    active: root.enabled && root.resolved
    sourceComponent: FolderRows {
      folder: Util.fileUrl(root.trashDir)
      showHidden: true
    }
  }

  // Omarchy bumps this file when the theme or the icon set changes.
  WatchedFile {
    path: root.enabled ? root.home + "/.local/state/omarchy/current/icons.revision" : ""
    onTextChanged: Qt.callLater(root.render)
  }

  Process {
    id: renderer
    // Exits with whether there are icons to show: a set may draw none.
    command: ["sh", "-c", "\"$1\"; test -f \"$2\"", "sh", root.sourceDir + "/icons/render-icons.sh", root.iconsDir + "/downloads.svg"]
    onExited: function(code) {
      if (root.renderAgain) {
        root.renderAgain = false
        renderer.running = true
        return
      }
      root.rendered = code === 0
      root.iconsRevision++
    }
  }

  Process {
    id: emptier
    command: ["gio", "trash", "--empty"]
    stderr: StdioCollector { id: emptierErrors }
    onExited: function(code) {
      if (code === 0) return
      var detail = emptierErrors.text.trim()
      root.emptyError = detail || strings.t("emptyTrashFailed")
      errorClear.restart()
      Util.execArgv(["omarchy-notification-send", "-u", "normal", strings.t("emptyTrashFailed"), detail])
    }
  }

  Timer {
    id: errorClear
    interval: 15000
    onTriggered: root.emptyError = ""
  }
}
