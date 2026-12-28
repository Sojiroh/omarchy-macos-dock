import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Commons
import "DockModel.js" as DockModel

// An app dock in the manner of macOS: pinned apps, running apps, and a grid of
// every app, on every workspace, and where minimized windows wait. It also
// badges apps with something waiting, shows their windows and keeps Downloads
// and Trash at its end. It began as Omarchy's built-in dock and stands apart
// from it: it has its own settings, its own app library, its own layers and its
// own IPC target, so the two neither share nor fight over anything.
Item {
  id: root

  property var shell: null
  property var manifest: null

  DockSettings { id: settings }

  // The scripts the library and the services run sit beside the dock's own
  // files.
  readonly property string sourceDir: root.manifest && root.manifest.__sourceDir ? String(root.manifest.__sourceDir) : ""

  AppLibrary {
    id: library
    sourceDir: root.sourceDir
  }

  readonly property var appLibrary: library
  readonly property var dockConfig: settings.values
  readonly property var defaultDockConfig: settings.defaults
  readonly property string position: DockModel.normalizePosition(dockConfig.position)
  readonly property bool vertical: DockModel.isVertical(position)
  readonly property string visibility: DockModel.normalizeVisibility(dockConfig.visibility)
  readonly property string background: DockModel.normalizeBackground(dockConfig.background)
  readonly property real magnification: DockModel.normalizeMagnification(dockConfig.magnification)
  readonly property string indicators: DockModel.normalizeIndicators(dockConfig.indicators)
  readonly property bool windowPreviews: DockModel.normalizeFlag("windowPreviews", dockConfig.windowPreviews)
  readonly property bool livePreviews: DockModel.normalizeFlag("livePreviews", dockConfig.livePreviews)
  readonly property bool dodgeWindows: DockModel.normalizeFlag("dodgeWindows", dockConfig.dodgeWindows)
  readonly property bool bounce: DockModel.normalizeFlag("bounce", dockConfig.bounce)
  readonly property bool dragOffUnpin: DockModel.normalizeFlag("dragOffUnpin", dockConfig.dragOffUnpin)
  readonly property bool badges: DockModel.normalizeFlag("badges", dockConfig.badges)
  readonly property bool opticalNormalize: DockModel.normalizeFlag("opticalNormalize", dockConfig.opticalNormalize)
  readonly property bool isolateWorkspace: DockModel.normalizeFlag("isolateWorkspace", dockConfig.isolateWorkspace)
  readonly property bool separateRunning: DockModel.normalizeFlag("separateRunning", dockConfig.separateRunning)
  readonly property bool stacks: DockModel.normalizeFlag("stacks", dockConfig.stacks)
  readonly property bool scrollToCycle: DockModel.normalizeFlag("scrollToCycle", dockConfig.scrollToCycle)
  readonly property bool clickActiveMinimizes: DockModel.normalizeFlag("clickActiveMinimizes", dockConfig.clickActiveMinimizes)

  // While a divider is dragged the icons follow the pointer, and the size is
  // saved only once it lets go.
  readonly property int savedIconSize: DockModel.normalizeIconSize(dockConfig.iconSize)
  property real liveIconSize: 0
  readonly property real iconSize: liveIconSize >= DockModel.MIN_ICON_SIZE && liveIconSize <= DockModel.MAX_ICON_SIZE
    ? liveIconSize : savedIconSize

  function commitIconSize() {
    if (root.liveIconSize > 0) {
      var size = Math.round(Math.max(DockModel.MIN_ICON_SIZE, Math.min(DockModel.MAX_ICON_SIZE, root.liveIconSize)))
      if (size !== root.savedIconSize) settings.set("iconSize", size)
    }
    root.liveIconSize = 0
  }

  function toggleSetting(key) {
    if (DockModel.FLAGS.hasOwnProperty(key)) settings.set(key, !root[key])
  }

  // Saves a setting given as text, by the dock's menu or its IPC; says why
  // when it cannot be one.
  function setSetting(key, text) {
    var parsed = DockModel.parseSetting(String(key || ""), text)
    if (parsed.error) return "error: " + parsed.error
    settings.set(key, parsed.value)
    return "ok"
  }

  // Hyprland's part in how the dock looks: its layers come and go without the
  // compositor animating them, and what is behind the shelf is blurred. The
  // rules are named, so setting them again replaces them rather than piling
  // up. Hyprland forgets them when it reloads its config, so they are set
  // again after each reload. A glassy shelf also needs blur turned on at
  // all, which Omarchy's glass helper does where the session can afford it.
  property bool rulesApplied: false

  function applyLayerRules() {
    var lua = 'hl.layer_rule({ name = "macos-dock", match = { namespace = "^macos-dock$" }, no_anim = true, animation = "none", blur = true, ignore_alpha = 0.3 }) '
      + 'hl.layer_rule({ name = "macos-dock-overlays", match = { namespace = "^macos-dock-(preview|apps)$" }, no_anim = true, animation = "none" })'
    if (root.background !== "none") lua += ' pcall(function() require("default.hypr.glass")() end)'
    layerRules.exec(["hyprctl", "eval", lua])
  }

  Process {
    id: layerRules
    onExited: root.rulesApplied = true
  }

  // A hyprctl that cannot be run never exits, and the dock is not kept back
  // for it.
  Timer {
    interval: 500
    running: root.settingsReady && !root.rulesApplied
    onTriggered: root.rulesApplied = true
  }

  // The dock comes out once its settings are read and Hyprland has its rules:
  // before the first it would start in the wrong place, and before the second
  // its layer would be mapped without them.
  readonly property bool ready: settings.ready && rulesApplied
  readonly property bool settingsReady: settings.ready
  onSettingsReadyChanged: if (settingsReady) applyLayerRules()
  onBackgroundChanged: if (settingsReady) applyLayerRules()

  // A dock being dragged by its apps button: the screen it is on, the edge it
  // would land on, and its size, for the outline that previews the move.
  property var moveScreen: null
  property string moveEdge: ""
  property real moveLength: 0
  property real moveThickness: 0

  // The dock's order for the session, as desktop ids, set when the user moves
  // an app: a drag moves it, and keeping it in the dock puts it at the end. An
  // app the order does not know yet goes at the end. Pins are saved in this
  // order.
  property var order: []

  // A reorder shows at once rather than when the saved config comes back.
  // Pins saved from outside the dock in another order, such as a reset to the
  // defaults, take over from the session's order.
  property var pendingPins: null
  onDockConfigChanged: {
    if (!pendingPins && !DockModel.orderKeepsPins(order, DockModel.pinnedIds(dockConfig, defaultDockConfig))) order = []
    pendingPins = null
  }

  // Entries that can claim a terminal app's window: those run in a terminal,
  // and those that hand the terminal an app id of their own.
  readonly property var terminalEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (entry.runInTerminal || String(entry.execString || "").indexOf("--app-id=") >= 0)
        out.push({ id: entry.id, execString: entry.execString, command: entry.command, runInTerminal: entry.runInTerminal })
    }
    return out
  }

  // Entries that name a web app's window, which can claim that app's other
  // windows.
  readonly property var webAppEntries: {
    var values = DesktopEntries.applications.values
    var out = []
    for (var i = 0; i < values.length; i++) {
      var entry = values[i]
      if (String(entry.startupClass || "").indexOf("chrome-") === 0)
        out.push({ id: entry.id, startupClass: entry.startupClass })
    }
    return out
  }

  function entryForAppId(appId) {
    var entry = DesktopEntries.heuristicLookup(appId)
    if (entry) return entry
    var id = DockModel.claimingEntryId(appId, root.terminalEntries) || DockModel.webAppEntryId(appId, root.webAppEntries)
    return id ? DesktopEntries.byId(id) : null
  }

  readonly property int activeWorkspaceId: {
    var monitor = Hyprland.focusedMonitor
    return monitor && monitor.activeWorkspace ? monitor.activeWorkspace.id : -1
  }

  // Hyprland's window list does not say when a window moves or resizes, so it
  // is read again shortly after the events that may have done so.
  property int geometryRevision: 0

  Timer {
    id: geometryTimer
    interval: 80
    onTriggered: {
      Hyprland.refreshToplevels()
      root.geometryRevision++
    }
  }

  // A pinned app that is not installed has nothing to launch, so it is left
  // out until it is. Windows are matched to the desktop entry that claims them.
  readonly property var orderedItems: {
    var appsRevision = DesktopEntries.applications.values.length
    // Urgency comes with each read of the window list.
    var windowsRevision = root.geometryRevision
    var pinned = (root.pendingPins || DockModel.pinnedIds(dockConfig, defaultDockConfig)).filter(function(id) {
      return !!DesktopEntries.byId(id)
    })

    var windows = []
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i].wayland
      if (!toplevel || !toplevel.appId) continue
      var workspace = toplevels[i].workspace
      var minimized = !!workspace && DockModel.isMinimizedWorkspace(workspace.name)
      // A dialog belongs to its parent's window and has no place of its own,
      // unless it is minimized: the dock is then the only way back to it.
      if (toplevel.parent && !minimized) continue
      var entry = root.entryForAppId(toplevel.appId)
      var ipc = toplevels[i].lastIpcObject
      windows.push({
        key: entry ? DockModel.standInKey(entry.id, entry.categories, pinned) : toplevel.appId,
        hasEntry: !!entry && !entry.noDisplay,
        workspaceId: workspace ? workspace.id : -1,
        workspaceName: workspace ? String(workspace.name || workspace.id) : "",
        minimized: minimized,
        urgent: !!(ipc && ipc.urgent),
        address: toplevels[i].address,
        toplevel: toplevel
      })
    }

    return DockModel.pinnedFirst(DockModel.orderItems(DockModel.buildItems(pinned, windows), root.order))
  }

  // The items on the dock: all of them, or those the workspace keeps.
  readonly property var items: root.isolateWorkspace
    ? DockModel.isolateItems(root.orderedItems, root.activeWorkspaceId) : root.orderedItems

  // How many of the items are pinned: they come first, and the dock draws a
  // line after them.
  readonly property int pinnedCount: {
    var count = 0
    while (count < root.items.length && root.items[count].pinned) count++
    return count
  }

  readonly property var itemsByKey: {
    var byKey = {}
    for (var i = 0; i < root.items.length; i++) byKey[root.items[i].key] = root.items[i]
    return byKey
  }

  function itemFor(key) {
    return root.itemsByKey[key] || null
  }

  // The dock's slots follow this model rather than the items list itself, so
  // a slot survives a window opening or closing instead of being rebuilt
  // under the pointer, and a reorder moves slots rather than replacing them.
  property alias itemModel: itemModel

  ListModel { id: itemModel }

  onItemsChanged: syncItemModel()

  function shownKeys() {
    return root.items.map(function(item) { return item.key })
  }

  function syncItemModel() {
    var keys = root.items.map(function(item) { return item.key })
    for (var i = 0; i < keys.length; i++) {
      if (i < itemModel.count && itemModel.get(i).key === keys[i]) continue
      var found = -1
      for (var j = i + 1; j < itemModel.count; j++) {
        if (itemModel.get(j).key === keys[i]) { found = j; break }
      }
      if (found >= 0) itemModel.move(found, i, 1)
      else itemModel.insert(i, { key: keys[i] })
    }
    if (itemModel.count > keys.length) itemModel.remove(keys.length, itemModel.count - keys.length)
    root.settleLaunches()
  }

  // An app launched from the dock bounces until a new window of it shows up
  // or ten seconds pass.
  property var launches: ({})
  readonly property int launchTimeout: 10000

  function isLaunching(key) {
    return root.launches[key] !== undefined
  }

  function settleLaunches() {
    var next = {}
    var changed = false
    var now = Date.now()
    for (var key in root.launches) {
      var launch = root.launches[key]
      var item = root.itemsByKey[key]
      var windows = item ? item.windows.length : 0
      if (windows > launch.windows || now - launch.at > root.launchTimeout) changed = true
      else next[key] = launch
    }
    if (!changed) return
    root.launches = next
    // With the last one in, its hold ends a moment past its window, so that a
    // late focus does not warp the pointer. Other holds run their course.
    if (Object.keys(next).length === 0) {
      root.launchHeldUntil = Math.min(root.launchHeldUntil, now + 350)
      if (root.noWarpHeld) root.timeNoWarp()
    }
  }

  Timer {
    interval: 1000
    repeat: true
    running: Object.keys(root.launches).length > 0
    onTriggered: root.settleLaunches()
  }

  function entryFor(item) {
    return item ? DesktopEntries.byId(item.key) : null
  }

  function iconFor(item) {
    var entry = entryFor(item)
    var candidates = DockModel.iconCandidates(entry ? entry.icon : "", item ? item.key : "")
    if (root.appLibrary) return root.appLibrary.iconSource(candidates)
    for (var i = 0; i < candidates.length; i++) {
      var themed = Quickshell.iconPath(candidates[i], true)
      if (themed.length > 0) return themed
    }
    return Quickshell.iconPath("application-x-executable", true)
  }

  function displayNameFor(item) {
    if (!item) return ""
    var entry = entryFor(item)
    return entry && entry.name ? String(entry.name) : DockModel.fallbackName(item.key)
  }

  function actionsFor(item) {
    var entry = entryFor(item)
    var actions = entry && entry.actions ? entry.actions : []
    var out = []
    for (var i = 0; i < actions.length; i++) {
      if (actions[i] && actions[i].name) out.push(actions[i])
    }
    return out
  }

  function runAction(action) {
    if (!action) return
    root.holdNoWarp(2500)
    try {
      action.execute()
    } catch (e) {
      console.warn("dock: desktop action failed:", e)
    }
  }

  DockBadges {
    id: badgeService
    dock: root
    enabled: root.settingsReady && root.badges
  }

  DockStacks {
    id: stackService
    enabled: root.settingsReady && root.stacks
    sourceDir: root.sourceDir
    appLibrary: library
    onOpening: root.holdNoWarp(1800)
  }

  readonly property var stackModel: stackService

  // Every icon on the dock, as one string so that the list is only handed on
  // when an icon changes, not each time a window does.
  readonly property string iconUrls: {
    var urls = root.items.map(function(item) { return String(root.iconFor(item)) })
    if (root.stacks) urls.push(stackService.downloadsIcon, stackService.trashIcon)
    return urls.join("\n")
  }

  DockOptical {
    id: opticalService
    enabled: root.settingsReady && root.opticalNormalize
    vertical: root.vertical
    sourceDir: root.sourceDir
    sources: root.iconUrls.split("\n")
  }

  function badgeCountFor(item) {
    return badgeService.countFor(item)
  }

  function isUrgent(item) {
    return badgeService.isUrgent(item)
  }

  function opticalScaleFor(url) {
    return opticalService.scaleFor(url)
  }

  // A click keeps an auto-hiding dock out for a moment, so it stays under the
  // pointer while the workspace changes.
  property double keepRevealedUntil: 0

  function launch(item) {
    var entry = entryFor(item)
    if (!entry) return
    root.keepRevealedUntil = Date.now() + 800
    var next = Object.assign({}, root.launches)
    next[item.key] = { at: Date.now(), windows: item.windows.length }
    root.launches = next
    root.launchHeldUntil = Date.now() + root.launchTimeout
    root.timeNoWarp()
    root.appLibrary.launch(entry.id, entry.name)
  }

  function launchEntry(entry) {
    if (!entry || !root.appLibrary) return
    root.holdNoWarp(root.launchTimeout)
    root.appLibrary.launch(entry.id, entry.name)
  }

  // The windows as the model's picking functions read them.
  function pickable(windows) {
    return windows.map(function(window) {
      return { workspaceId: window.workspaceId, minimized: window.minimized, activated: window.toplevel.activated }
    })
  }

  function activate(item) {
    if (!item) return
    badgeService.markSeen(item.key)
    var only = item.windows.length === 1 ? item.windows[0] : null
    if (root.clickActiveMinimizes && only && !only.minimized && only.toplevel.activated) {
      root.minimizeWindow(only)
      return
    }
    var mode = root.appLibrary ? root.appLibrary.dockClickMode(item.key) : ""
    if (!mode && root.isolateWorkspace) mode = "workspace"
    var index = DockModel.pickClickWindow(mode, pickable(item.windows), root.activeWorkspaceId)
    if (index < 0) {
      root.launch(item)
      return
    }
    root.bringForward(item.windows[index])
  }

  function cycleWindow(item, delta) {
    if (!item) return
    var index = DockModel.cycleWindow(pickable(item.windows), delta)
    if (index >= 0) root.bringForward(item.windows[index])
  }

  // Hyprland warps the cursor into a window that takes focus, which would pull
  // it off the dock. Warping is turned off while the dock launches or focuses,
  // and then put back the way it was.
  property bool noWarpHeld: false
  // When the hold for the dock's own launches ends, and when the longest of
  // the other holds does: kept apart, since only the first can end early.
  property double launchHeldUntil: 0
  property double heldUntil: 0

  function holdNoWarp(ms) {
    root.heldUntil = Math.max(root.heldUntil, Date.now() + ms)
    root.timeNoWarp()
  }

  // Turns warping off, if it is not already, until the later of the two ends.
  function timeNoWarp() {
    if (!root.noWarpHeld) {
      root.noWarpHeld = true
      Hyprland.dispatch(`function()
        if _G._macos_dock_prev_no_warps == nil then
          _G._macos_dock_prev_no_warps = hl.get_config("cursor.no_warps")
        end
        hl.config({ cursor = { no_warps = true } })
      end`)
    }
    noWarpTimer.interval = Math.max(0, Math.max(root.launchHeldUntil, root.heldUntil) - Date.now())
    noWarpTimer.restart()
  }

  function releaseNoWarp() {
    noWarpTimer.stop()
    root.noWarpHeld = false
    Hyprland.dispatch(`function()
      if _G._macos_dock_prev_no_warps ~= nil then
        hl.config({ cursor = { no_warps = _G._macos_dock_prev_no_warps } })
        _G._macos_dock_prev_no_warps = nil
      end
    end`)
  }

  Timer {
    id: noWarpTimer
    onTriggered: root.releaseNoWarp()
  }

  property var pendingNoAnimUnsets: []

  function scheduleNoAnimUnset(address) {
    if (pendingNoAnimUnsets.indexOf(address) < 0)
      pendingNoAnimUnsets = pendingNoAnimUnsets.concat([address])
    noAnimUnsetTimer.restart()
  }

  function flushNoAnimUnsets() {
    noAnimUnsetTimer.stop()
    var addresses = pendingNoAnimUnsets
    pendingNoAnimUnsets = []
    for (var i = 0; i < addresses.length; i++)
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"unset\", window = \"address:" + addresses[i] + "\" })")
  }

  // If the dock is disabled or reloaded within 400ms of restoring a minimized
  // window, flush pending resets immediately so no_anim isn't left stuck on,
  // and do not leave the cursor held either.
  Component.onDestruction: {
    flushNoAnimUnsets()
    releaseNoWarp()
  }

  Timer {
    id: noAnimUnsetTimer
    interval: 400
    repeat: false
    onTriggered: root.flushNoAnimUnsets()
  }

  // A window's address as Hyprland's dispatchers take it, or "" without one.
  function addressOf(window) {
    var address = String(window.address || "").trim()
    if (address && address.indexOf("0x") !== 0) address = "0x" + address
    return /^0x[0-9a-f]+$/i.test(address) ? address : ""
  }

  // A window the dock brings forward lands on top of the others, focused; a
  // minimized one first comes back to the workspace in front of the user.
  function bringForward(window) {
    root.keepRevealedUntil = Date.now() + 800
    badgeService.markSeen(window.key)
    badgeService.clearUrgent(window.address)
    var address = addressOf(window)
    if (!address) {
      root.holdNoWarp(350)
      window.toplevel.activate()
      return
    }
    if (window.minimized && !(root.activeWorkspaceId >= 1)) return
    root.holdNoWarp(350)
    var target = "window = \"address:" + address + "\""
    if (window.minimized) {
      // A restored window is simply there again, without animating in.
      Hyprland.dispatch("hl.dsp.window.set_prop({ prop = \"no_anim\", value = \"1\", " + target + " })")
      Hyprland.dispatch("hl.dsp.window.move({ workspace = \"" + root.activeWorkspaceId + "\", " + target + " })")
      scheduleNoAnimUnset(address)
    }
    Hyprland.dispatch("hl.dsp.focus({ " + target + " })")
    Hyprland.dispatch("hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })")
  }

  // The tags Hyprland had on a window when its list was last read.
  function tagsOf(address) {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].address !== address) continue
      var ipc = toplevels[i].lastIpcObject
      return ipc && ipc.tags ? ipc.tags : []
    }
    return []
  }

  // Does what omarchy-hyprland-window-minimize does, but stays on this
  // workspace: the script ends on the window's own, and several at once would
  // race. Omarchy reads the tag to restore a window where it came from.
  function minimizeWindow(window) {
    if (window.minimized) return
    var address = addressOf(window)
    if (!address) return
    var target = "window = \"address:" + address + "\""
    if (window.workspaceId >= 1) {
      var tag = "omarchy-minimized-from-" + window.workspaceId
      var tags = tagsOf(window.address)
      for (var i = 0; i < tags.length; i++) {
        if (/^omarchy-minimized-from-[0-9]+$/.test(tags[i]) && tags[i] !== tag)
          Hyprland.dispatch("hl.dsp.window.tag({ tag = \"-" + tags[i] + "\", " + target + " })")
      }
      Hyprland.dispatch("hl.dsp.window.tag({ tag = \"+" + tag + "\", " + target + " })")
    }
    var inFront = window.workspaceId === root.activeWorkspaceId
    if (inFront) root.holdNoWarp(350)
    Hyprland.dispatch("hl.dsp.window.move({ workspace = \"special:minimized\", follow = false, " + target + " })")
    // Focus would otherwise stay with the minimized window, and the next one
    // opened would join it on the hidden workspace.
    if (inFront) Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + window.workspaceId + "\" })")
  }

  function minimizeAll(item) {
    if (!item) return
    for (var i = 0; i < item.windows.length; i++) root.minimizeWindow(item.windows[i])
  }

  function closeWindow(window) {
    window.toplevel.close()
  }

  function quit(item) {
    if (!item) return
    var windows = item.windows.slice()
    for (var i = 0; i < windows.length; i++) windows[i].toplevel.close()
  }

  function openApps() {
    appGrid.open()
  }

  readonly property var pinnedKeys: root.pendingPins || DockModel.pinnedIds(root.dockConfig, root.defaultDockConfig)

  function isPinned(key) {
    return root.pinnedKeys.indexOf(key) >= 0
  }

  // The order with an app moved to a slot on the dock. It is built on every
  // app's place, so those another workspace hides keep theirs.
  function orderWith(key, index) {
    var keys = root.orderedItems.map(function(item) { return item.key })
    return DockModel.orderWithKeyAmong(keys, root.shownKeys(), key, index)
  }

  // Moves an app to a slot in the dock's order, pinning it there; the pins are
  // saved in the new order. The index counts the slots once the app has left
  // its own.
  function placeAt(key, index) {
    if (!key) return
    root.order = root.orderWith(key, index)
    var pinned = {}
    root.pinnedKeys.forEach(function(other) { pinned[other] = true })
    pinned[key] = true
    root.savePins(DockModel.pinsInOrder(root.order, pinned, root.pinnedKeys))
  }

  // A reorder shows at once, in the order the dock already has.
  function savePins(pins) {
    root.pendingPins = pins
    settings.set("pinned", pins)
  }

  // A pinned app moves only among the pinned ones. A running one is pinned when
  // asked to be or when it lands among them, and otherwise only changes its
  // place for the session.
  function moveItem(fromIndex, toIndex, pin) {
    var keys = root.shownKeys()
    var key = keys[fromIndex]
    if (!key) return
    var count = root.pinnedCount
    if (fromIndex < count) {
      if (fromIndex !== toIndex) root.placeAt(key, Math.max(0, Math.min(count - 1, toIndex)))
    } else if (pin || toIndex < count) {
      root.placeAt(key, Math.max(0, Math.min(count, toIndex)))
    } else if (fromIndex !== toIndex) {
      root.order = root.orderWith(key, toIndex)
    }
  }

  // An app dropped before the slot at index, counted as the slots stand, and
  // no further than the end of the pinned apps.
  function pinAt(key, index) {
    var from = root.shownKeys().indexOf(key)
    root.placeAt(key, Math.min(root.pinnedCount, from >= 0 && from < index ? index - 1 : index))
  }

  // Keeping an app in the dock puts it at the end of the pinned apps; taking
  // one out moves it past the line, among the running ones, while it still runs.
  function setPinned(key, pinned) {
    if (!key) return
    if (pinned) {
      root.placeAt(key, root.pinnedCount)
    } else {
      root.savePins(root.pinnedKeys.filter(function(other) { return other !== key }))
    }
  }

  // Each workspace's layout is read once and cached. It only changes through
  // the layout commands, which ask the dock to refresh, or a config reload.
  // A refresh reads every layout again but keeps the old ones until the new
  // ones arrive: a theme switch reloads the config, and clearing them would
  // hide the dock in the middle of the switch.
  property var modes: ({})
  property var readModes: ({})
  property var pendingModes: []
  property int modeGeneration: 0
  property int modeProcWorkspace: -1
  property int modeProcGeneration: 0

  function isFloating(workspaceId) {
    return root.modes[workspaceId] === "floating"
  }

  function readMode(workspaceId) {
    if (!(workspaceId >= 1) || root.readModes[workspaceId]) return
    root.readModes[workspaceId] = true
    root.pendingModes.push(workspaceId)
    root.readNextMode()
  }

  // The layout commands tell the built-in dock when a workspace's layout
  // changes, not this one, so a workspace's layout is read again whenever
  // the menu is about to show it.
  function rereadMode(workspaceId) {
    if (!(workspaceId >= 1)) return
    delete root.readModes[workspaceId]
    root.readMode(workspaceId)
  }

  function readNextMode() {
    if (modeProc.running || root.pendingModes.length === 0) return
    root.modeProcWorkspace = root.pendingModes.shift()
    root.modeProcGeneration = root.modeGeneration
    modeProc.command = ["omarchy-hyprland-workspace-layout-current", String(root.modeProcWorkspace)]
    modeProc.running = true
  }

  function refresh() {
    root.readModes = ({})
    root.pendingModes = []
    root.modeGeneration++
    var monitors = Hyprland.monitors.values
    for (var i = 0; i < monitors.length; i++) {
      if (monitors[i].activeWorkspace) root.readMode(monitors[i].activeWorkspace.id)
    }
    // Read the rest ahead of time, so the dock shows or hides the moment the
    // user switches to one.
    var workspaces = Hyprland.workspaces.values
    for (var j = 0; j < workspaces.length; j++) root.readMode(workspaces[j].id)
  }

  Component.onCompleted: {
    // A shell that died while holding the cursor left it held.
    releaseNoWarp()
    refresh()
    syncItemModel()
  }

  Process {
    id: modeProc
    stdout: StdioCollector {
      onStreamFinished: {
        var mode = text.trim()
        // A read that started before a refresh may predate the change.
        if (root.modeProcGeneration !== root.modeGeneration) return
        // A failed read is tried again the next time it is asked for.
        if (!mode) {
          delete root.readModes[root.modeProcWorkspace]
          return
        }
        var next = Object.assign({}, root.modes)
        next[root.modeProcWorkspace] = mode
        root.modes = next
      }
    }
    // Deferred: the process still reports running while it signals exit.
    onExited: Qt.callLater(root.readNextMode)
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "configreloaded") {
        root.refresh()
        if (root.settingsReady) root.applyLayerRules()
      }
      // Hyprland's window and workspace lists do not follow fullscreen on
      // their own.
      else if (name === "fullscreen") {
        Hyprland.refreshWorkspaces()
        Hyprland.refreshToplevels()
      } else if (["openwindow", "closewindow", "movewindow", "movewindowv2", "changefloatingmode",
                  "workspacev2", "activewindowv2", "urgent"].indexOf(name) >= 0) {
        geometryTimer.restart()
      }
    }
  }

  // The dock's commands: omarchy-shell sojiroh.dock <command> [args].
  ShellIpc {
    target: "sojiroh.dock"

    function apps(): void { appGrid.toggle() }

    // Any setting as it is in force; pinned lists the pinned desktop ids, one
    // per line.
    function get(key: string): string {
      if (key === "pinned") return root.pinnedKeys.join("\n")
      if (DockModel.SETTINGS.indexOf(key) >= 0) return String(root[key])
      return "error: unknown setting: " + key + " (" + DockModel.SETTINGS.join(", ") + ", pinned)"
    }

    function set(key: string, value: string): string { return root.setSetting(key, value) }

    function pin(id: string): string {
      var key = DockModel.normalizeId(id)
      if (!key) return "error: a desktop id is required"
      if (!root.isPinned(key)) root.setPinned(key, true)
      return "ok"
    }

    function unpin(id: string): string {
      var key = DockModel.normalizeId(id)
      if (!key) return "error: a desktop id is required"
      if (root.isPinned(key)) root.setPinned(key, false)
      return "ok"
    }
  }

  // An app dragged out of the app grid: the grid holds the pointer and
  // reports where it is, and the dock on that screen shows where it would land.
  function dockOn(screen) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) return windows[i]
    }
    return null
  }

  function moveExternalDrag(screen, x, y) {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) {
      if (windows[i].screen === screen) windows[i].moveExternalDrag(x, y)
      else windows[i].endExternalDrag()
    }
  }

  function dropExternalDrag(screen, x, y, key) {
    var target = root.dockOn(screen)
    if (target) target.dropExternalDrag(x, y, key)
    root.endExternalDrag()
  }

  function endExternalDrag() {
    var windows = docks.instances
    for (var i = 0; i < windows.length; i++) windows[i].endExternalDrag()
  }

  Variants {
    id: docks
    model: Quickshell.screens

    delegate: Component {
      DockWindow {
        required property var modelData

        screen: modelData
        dock: root
      }
    }
  }

  Variants {
    model: Quickshell.screens

    delegate: Component {
      DockMovePreview {
        required property var modelData

        screen: modelData
        showOn: modelData
        dock: root
      }
    }
  }

  AppGrid {
    id: appGrid
    appLibrary: root.appLibrary
    dock: root
  }
}
