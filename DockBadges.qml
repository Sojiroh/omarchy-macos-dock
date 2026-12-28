import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.Commons
import "DockModel.js" as DockModel

// What each icon has waiting: unread mail, notifications since the app was last
// looked at, and windows asking for attention. Badges are switched off through
// Item's own `enabled`, which leaves urgency answering for the bounce.
Item {
  id: root

  property var dock: null

  readonly property string notificationsDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/omarchy/notifications"
  // Notifications from before the shell started count as already seen.
  readonly property double startedAt: Date.now() / 1000
  // Item key -> when its app was last focused, in epoch seconds.
  property var seenAt: ({})
  property var urgentAddresses: ({})
  // The window that has focus, and the item it belongs to.
  property string focusedAddress: ""
  property string focusedKey: ""

  WatchedFile {
    id: liveFile
    path: root.notificationsDir + "/live.json"
  }

  WatchedFile {
    id: historyFile
    path: root.notificationsDir + "/history.json"
  }

  // The newest 200 of both files, without the ones they share. Any app can
  // send notifications, so the list is bounded.
  readonly property var notifications: {
    var all = parseList(liveFile.text).concat(parseList(historyFile.text))
    var keys = Object.create(null)
    var out = []
    for (var i = 0; i < all.length; i++) {
      var notification = all[i]
      if (!notification) continue
      var key = String(notification.key || (notification.app + ":" + notification.ts))
      if (keys[key]) continue
      keys[key] = true
      out.push(notification)
    }
    out.sort(function(a, b) { return (Number(b.ts) || 0) - (Number(a.ts) || 0) })
    return out.slice(0, 200)
  }

  // Lumi publishes its unread mail through its tray menu, which is exact where
  // counting notifications is not.
  readonly property string mailKey: "io.github.Dandiccf.Lumi"
  readonly property var mailTrayItem: {
    var items = SystemTray.items.values
    for (var i = 0; i < items.length; i++) {
      if (items[i] && items[i].id === root.mailKey) return items[i]
    }
    return null
  }

  QsMenuOpener {
    id: mailMenu
    menu: root.mailTrayItem ? root.mailTrayItem.menu : null
  }

  readonly property int mailCount: {
    if (!root.mailTrayItem) return 0
    var children = mailMenu.children ? mailMenu.children.values : []
    var groups = [[]]
    var limit = Math.min(children.length, 64)
    for (var i = 0; i < limit; i++) {
      var entry = children[i]
      if (!entry) continue
      if (entry.isSeparator) groups.push([])
      else groups[groups.length - 1].push(entry)
    }
    var tip = firstNumber(root.mailTrayItem.tooltipDescription || root.mailTrayItem.tooltipTitle)
    // The second of the menu's groups is the mail: a summary line, disabled
    // when there is nothing unread, then the messages.
    var mail = groups.length >= 4 ? groups[1] : []
    var summary = mail[0]
    if (!summary) return tip
    if (summary.enabled !== true) return 0
    var match = withoutGrouping(summary.text).match(/[0-9]+/)
    if (match) return Math.max(1, Number(match[0]))
    return tip > 0 ? tip : Math.max(1, mail.length - 1)
  }

  // Thousands separators would otherwise cut a count short.
  function withoutGrouping(text) {
    return String(text || "").replace(/[.,\s](?=[0-9]{3}\b)/g, "")
  }

  function firstNumber(text) {
    var match = withoutGrouping(text).match(/[0-9]+/)
    return match ? Number(match[0]) : 0
  }

  function parseList(text) {
    try {
      var list = JSON.parse(text)
      return Array.isArray(list) ? list : []
    } catch (e) {
      return []
    }
  }

  function normalizeToken(value) {
    return String(value || "").trim().toLowerCase().replace(/\.desktop$/, "")
  }

  function normalizeAddress(address) {
    return String(address || "").trim().replace(/^0x/i, "").toLowerCase()
  }

  // The names a notification might call this app by. A stand-in pin such as
  // Browser owns another app's windows, so those are asked for their names too.
  function tokensFor(item) {
    var tokens = []
    function add(value) {
      var token = normalizeToken(value)
      if (token && tokens.indexOf(token) < 0) tokens.push(token)
    }
    function addApp(id, entry) {
      var name = normalizeToken(id)
      add(name)
      add(name.slice(name.lastIndexOf(".") + 1))
      if (!entry) return
      add(entry.name)
      add(entry.icon)
      add(entry.startupClass)
    }
    addApp(item.key, root.dock.entryFor(item))
    for (var i = 0; i < item.windows.length; i++) {
      var appId = item.windows[i].toplevel.appId
      addApp(appId, root.dock.entryForAppId(appId))
    }
    return tokens
  }

  function notificationCount(item) {
    // What arrives while the app is in front has been seen.
    for (var w = 0; w < item.windows.length; w++) {
      if (item.windows[w].toplevel.activated) return 0
    }
    var since = Math.max(root.startedAt, Number(root.seenAt[item.key]) || 0)
    var tokens = tokensFor(item)
    var list = root.notifications
    var count = 0
    for (var i = 0; i < list.length; i++) {
      var notification = list[i]
      if (!(Number(notification.ts) > since)) continue
      var group = normalizeToken(notification.groupKey).replace(/^app:/, "")
      if (tokens.indexOf(group) >= 0
          || tokens.indexOf(normalizeToken(notification.app)) >= 0
          || tokens.indexOf(normalizeToken(notification.appIcon)) >= 0) count++
    }
    return count
  }

  function countFor(item) {
    if (!root.enabled || !item) return 0
    if (item.key === root.mailKey && root.mailTrayItem) return root.mailCount
    return notificationCount(item) || (isUrgent(item) ? 1 : 0)
  }

  function isUrgent(item) {
    if (!item) return false
    for (var i = 0; i < item.windows.length; i++) {
      var window = item.windows[i]
      if (window.urgent || root.urgentAddresses[normalizeAddress(window.address)]) return true
    }
    return false
  }

  function markSeen(key) {
    if (!key) return
    var next = Object.assign({}, root.seenAt)
    next[key] = Date.now() / 1000
    root.seenAt = next
  }

  function clearUrgent(address) {
    var normalized = normalizeAddress(address)
    if (!root.urgentAddresses[normalized]) return
    var next = Object.assign({}, root.urgentAddresses)
    delete next[normalized]
    root.urgentAddresses = next
  }

  function keyForAddress(address) {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (normalizeAddress(toplevels[i].address) !== address) continue
      var toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) return ""
      var entry = root.dock.entryForAppId(toplevel.appId)
      return entry ? DockModel.standInKey(entry.id, entry.categories, root.dock.pinnedKeys) : toplevel.appId
    }
    return ""
  }

  // Focusing a window answers its call for attention and reads its app, and so
  // does leaving it, for what arrived while it was in front.
  function focused(address) {
    clearUrgent(address)
    // A window that had only just opened may not have had an app id yet.
    markSeen(root.focusedKey || keyForAddress(root.focusedAddress))
    root.focusedAddress = normalizeAddress(address)
    root.focusedKey = keyForAddress(root.focusedAddress)
    markSeen(root.focusedKey)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      if (event.name === "activewindowv2") {
        root.focused(event.data)
      } else if (event.name === "closewindow") {
        root.clearUrgent(event.data)
      } else if (event.name === "urgent") {
        var address = root.normalizeAddress(event.data)
        if (!address) return
        var next = Object.assign({}, root.urgentAddresses)
        next[address] = true
        root.urgentAddresses = next
      }
    }
  }
}
