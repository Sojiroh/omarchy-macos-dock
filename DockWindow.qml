import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "DockModel.js" as DockModel

// One screen's dock: the apps button, the apps, and Downloads and Trash, with
// the names, window cards and menus that stand on them. It stays mapped where
// it hides, tucked past its edge. Under a fullscreen window it stays as it was,
// since the compositor keeps it out of sight: mapping it again would bring the
// dock in several frames late on the way back to a workspace that shows it.
PanelWindow {
  id: window
  visible: window.present
  // Right-to-left languages read this window mirrored.
  Binding { target: window.contentItem; property: "LayoutMirroring.enabled"; value: Commons.I18n.rightToLeft }
  Binding { target: window.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }


  property var dock: null

  readonly property string position: dock ? dock.position : "bottom"
  readonly property bool vertical: dock ? dock.vertical : false
  readonly property var monitor: Hyprland.monitorFor(screen)
  readonly property var workspace: monitor ? monitor.activeWorkspace : null
  readonly property int workspaceId: workspace ? workspace.id : -1
  // The most fullscreen window on the workspace, as Hyprland counts it: 1 is
  // maximized, and 2 or 3 fullscreen.
  readonly property int fullscreenMode: currentFullscreenMode()

  function currentFullscreenMode() {
    var mode = 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var toplevel = toplevels[i]
      if (!toplevel.workspace || toplevel.workspace.id !== workspaceId) continue
      var ipc = toplevel.lastIpcObject
      mode = Math.max(mode, ipc && ipc.fullscreen ? ipc.fullscreen : 0)
    }
    return mode
  }

  // Whether a fullscreen window is over the dock, worked out afresh: asked in
  // the middle of a switch of workspace, the properties above may not have
  // caught up with it yet.
  function covered() {
    return currentFullscreenMode() >= 2
  }
  readonly property bool floating: !!dock && dock.isFloating(workspaceId)
  // Whether the workspace has a window on it. One minimized to the dock waits
  // on a workspace of its own, so it does not count.
  readonly property bool occupied: {
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (toplevels[i].workspace && toplevels[i].workspace.id === workspaceId) return true
    }
    return false
  }
  // A tick of the poll below, for the overlap to be looked at again.
  property int dodgeTick: 0
  // Whether a window on the workspace lies over where the shelf rests with the
  // dock out, for a floating dock to make way. It goes by that place rather
  // than where the shelf is now, so a tucked dock does not come straight back.
  readonly property bool windowOverlapsDock: {
    // Read first, for this to be worked out again when windows may have moved.
    var revision = (dock ? dock.geometryRevision : 0) + dodgeTick
    if (!dock || dock.visibility !== "floating" || !dock.dodgeWindows || !floating || !screen) return false

    var reserved = reservedEdges()
    var width = body.width
    var height = body.height
    var x = position === "left" ? reserved[0]
      : position === "right" ? screen.width - reserved[2] - width
      : reserved[0] + (screen.width - reserved[0] - reserved[2] - width) / 2
    var y = position === "top" ? reserved[1]
      : position === "bottom" ? screen.height - reserved[3] - height
      : reserved[1] + (screen.height - reserved[1] - reserved[3] - height) / 2
    if (vertical) {
      x += leftInset
      width = slotSize
    } else {
      y += topInset + (position === "bottom" ? shelfInset : 0)
      height = slotSize - shelfInset
    }

    // Windows are listed where they are on the whole desktop.
    var screenX = (monitor.lastIpcObject && monitor.lastIpcObject.x) || 0
    var screenY = (monitor.lastIpcObject && monitor.lastIpcObject.y) || 0
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      if (!toplevels[i].workspace || toplevels[i].workspace.id !== workspaceId) continue
      var ipc = toplevels[i].lastIpcObject
      if (!ipc || !ipc.at || !ipc.size || ipc.hidden || ipc.mapped === false) continue
      if (DockModel.rectsOverlap(x, y, width, height, ipc.at[0] - screenX, ipc.at[1] - screenY, ipc.size[0], ipc.size[1])) return true
    }
    return false
  }

  // Hyprland does not say when a window is dragged, so while one could be
  // dragged over the dock the list is read again a few times a second.
  Timer {
    interval: 300
    repeat: true
    running: window.shown && window.dock.visibility === "floating" && window.dock.dodgeWindows && window.floating && window.occupied && !window.resizingDock
    onTriggered: {
      // The monitors say what is reserved, which changes as a dock that was
      // always out gives up its room.
      Hyprland.refreshMonitors()
      Hyprland.refreshToplevels()
      window.dodgeTick++
    }
  }
  // An auto dock is glassy once its workspace has a window, and clear on
  // the wallpaper of an empty one.
  readonly property bool glassy: !!dock && (dock.background === "glassy" || (dock.background === "auto" && occupied))
  readonly property bool present: !!dock && dock.ready && (floating || !!workspace)
  readonly property bool shown: present && fullscreenMode < 2
  // A hidden dock waits off screen until the pointer reaches its edge, and
  // stays while the pointer, a menu, or a drag still needs it. As it comes, the
  // dock stays out always. It can also be set to stay out on floating
  // workspaces only, making way there for a window laid over it; to stay out
  // on an empty workspace, where it is the way to start something, and hide
  // once the workspace has a window; or to hide always. A maximized window
  // hides it too, so it can still be called up, unless the dock keeps room of
  // its own.
  readonly property bool autohide: !!dock && (dock.visibility === "hidden" || (fullscreenMode === 1 && !reserving)
    || (dock.visibility === "floating" && (!floating || windowOverlapsDock))
    || (dock.visibility === "first-app" && occupied))
  // A dock that is always out keeps its strip of the screen to itself, as
  // macOS's does: tiled and maximized windows stop short of it. Floating
  // windows still go where they are put.
  readonly property bool reserving: !!dock && dock.visibility === "always"
  readonly property int reserve: reserving ? gap + savedIconSize + iconInset * 2 : 0
  property bool revealed: false
  readonly property bool menuOpen: menuItem !== null || settingsMenu || stackMenu !== "" || downloadsOpen
  readonly property bool tucked: autohide && !(revealed || menuOpen || previewing || dragging || movingDock || resizingDock || holdOpen || insertIndex >= 0)
  readonly property bool contentShown: shown && !tucked

  readonly property int gap: Style.spacing.xs
  readonly property int iconSize: Math.round((dock ? dock.iconSize : DockModel.DEFAULT_ICON_SIZE) * Style.fontScale)
  // The size saved, which the room the dock keeps and the icons' images go by,
  // so that neither changes until a dragged divider is let go.
  readonly property int savedIconSize: Math.round((dock ? dock.savedIconSize : DockModel.DEFAULT_ICON_SIZE) * Style.fontScale)
  // The largest the icons can be dragged to, which the window is sized for
  // throughout: a layer surface changing size under the pointer would jitter.
  readonly property int maxIconSize: Math.round(DockModel.MAX_ICON_SIZE * Style.fontScale)
  // Each slot includes the gap at the screen edge. These offsets keep the
  // icons and shelf inset when the extra space comes before them.
  readonly property int iconInset: Style.spacing.md
  readonly property int slotSize: iconSize + iconInset * 2
  readonly property int maxSlotSize: maxIconSize + iconInset * 2
  // How far the shelf stands inside the slots, on the side away from the
  // screen edge.
  readonly property int shelfInset: iconInset - Style.spacing.sm
  readonly property int leftInset: position === "left" ? gap : 0
  readonly property int topInset: position === "top" ? gap : 0
  // An app that is starting bounces this far off the screen edge.
  readonly property real bounceHeight: iconSize * 0.45
  // Which way is inward, off the screen edge.
  readonly property int inwardX: position === "left" ? 1 : position === "right" ? -1 : 0
  readonly property int inwardY: position === "top" ? 1 : position === "bottom" ? -1 : 0

  // Magnification, as on macOS: a lens follows the pointer along the dock.
  // The icon under it grows to maxZoom, those within reach grow less the
  // further off they are, and each is pushed aside by what the ones between
  // it and the pointer have grown. The slots and their pointer handling stay
  // put; only what is drawn moves. The spot under the pointer is never
  // pushed, so the icon drawn there is the one whose slot the pointer is in.
  readonly property real maxZoom: dock ? dock.magnification : 1
  readonly property real magnifyReach: slotSize * 2.5
  // Where the pointer is along the dock, in the body's coordinates. It keeps
  // its last place once the pointer leaves, for the lens to close there.
  property real pointerAlong: 0
  readonly property bool magnifying: bodyHover.hovered && contentShown && !hoverStale && !dragging && !movingDock && !resizingDock && !menuOpen && insertIndex < 0
  // How much the icon under the pointer has grown, eased in and out.
  property real magnify: magnifying ? maxZoom - 1 : 0
  Behavior on magnify { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

  // The lens at a distance along the dock from the pointer: 1 under it,
  // falling to 0 at its reach.
  function lensAt(distance) {
    var cos = Math.cos(Math.PI * Math.min(1, Math.abs(distance) / magnifyReach) / 2)
    return cos * cos
  }

  // How far a spot at that distance is pushed for each unit of magnify: the
  // lens summed from the pointer to it, so icons grow without overlapping.
  function pushAt(distance) {
    var within = Math.max(-magnifyReach, Math.min(magnifyReach, distance))
    return within / 2 + magnifyReach / (2 * Math.PI) * Math.sin(Math.PI * within / magnifyReach)
  }

  // The slot under the pointer, whose name the label shows.
  property Item labelSlot: null
  // The slot whose window card is up, and the running app's slot under the
  // pointer, whose card is up or about to be. The dock stays out for either.
  property Item previewSlot: null
  property Item pendingSlot: null
  readonly property bool previewing: previewSlot !== null || pendingSlot !== null
  // How far the card stands off the icons: clear of one grown to the lens's
  // fullest, and fixed, so it does not ride up and down as the lens breathes.
  readonly property real previewClearance: iconSize * (maxZoom - 1) + gap * 2
  // Where the line between the pinned apps and the ones only there while
  // they run falls, counted in apps, or -1 with only one kind in the dock or
  // the two not kept apart.
  readonly property int dividerIndex: {
    var pinned = dock && dock.separateRunning ? dock.pinnedCount : 0
    return pinned > 0 && pinned < dock.items.length ? pinned : -1
  }
  // Whether the dock ends in Downloads and Trash.
  readonly property bool stacks: !!dock && dock.stacks

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
  // The most windows, and the most actions, an app's menu lists.
  readonly property int menuListLimit: 6
  // The widest a menu's rows get before their labels are cut short.
  readonly property int menuMaxWidth: Style.space(280)
  readonly property int separatorHeight: Style.spacing.xs * 2 + 1
  // Room inward of the dock for its popups: the tallest is an app's menu, with
  // all the windows and actions it lists and four rows under them.
  readonly property int popupRoom: Style.spacing.popupRowHeight * (menuListLimit * 2 + 4) + separatorHeight * 2 + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2
  // A side dock has them beside it, so there it is their width that counts.
  readonly property int menuRoom: menuMaxWidth + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap * 2
  // A submenu opens beside the menu, which a vertical dock needs the width for.
  // It is as wide as the widest choice any of the submenus holds, so none is
  // clipped by the window, and the window does not resize as one opens.
  readonly property int submenuRoom: Math.max(Style.space(140), Math.ceil(submenu.widestOf(false))) + Style.spacing.sm * 2 + Style.normalBorderWidth * 2 + gap
  // The deepest the window card gets: two thumbnails side by side on a side
  // dock, and otherwise two rows of them or seven of the list's under its
  // header.
  readonly property real previewDepth: vertical ? previewCard.frameWidth + Math.max(Style.space(192) * 2 + previewCard.gap, Style.space(320))
    : previewCard.contentTopInset + previewCard.contentBottomInset + Style.space(22) + Style.spacing.xxs * 2 + 1 + previewCard.gap * 2
      + Math.max(previewCard.cardHeight * 2 + previewCard.gap, previewCard.rowHeight * 7 + Style.space(2) * 6)
  // Room inward of the dock for that card, past the slot its clearance starts in.
  readonly property int previewRoom: dock && dock.windowPreviews ? Math.ceil(maxIconSize * (maxZoom - 1) + gap * 2 - iconInset + previewDepth) + gap : 0
  // Icons pop away from the screen edge.
  readonly property int popOrigin: position === "top" ? Item.Top
    : position === "left" ? Item.Left
    : position === "right" ? Item.Right
    : Item.Bottom

  // The app being dragged along the dock, how far the pointer has taken it,
  // and the slot it would land in.
  property int dragIndex: -1
  property int dropIndex: -1
  property real dragOffset: 0
  readonly property bool dragging: dragIndex >= 0
  // How far a pinned app has been pulled off the dock, and whether that is far
  // enough for letting go to remove it.
  property real dragAcross: 0
  readonly property bool removing: dragAcross > slotSize * 1.1
  // A running app stays in the dock once removed, past the pinned ones, so
  // only one that is not running has its place closed up.
  property bool dragStays: false
  readonly property bool closingUp: removing && !dragStays
  // Whether the running app being dragged has crossed in among the pinned
  // ones, to be kept there.
  property bool dragPins: false
  // The divider being dragged to resize the dock, and the saved size the drag
  // began from.
  property Item resizingDivider: null
  property int resizeFrom: 0
  readonly property bool resizingDock: resizingDivider !== null
  // Off while a drop resets the slots: they snap to where the reorder puts
  // them rather than sliding back from where they stepped aside. Set before
  // the drag state changes, so the slots never see the reset animated.
  property bool animateShifts: true
  // After a drop the slots have moved under a pointer that has not, so what
  // they think is hovered is stale until it moves again.
  property bool hoverStale: false
  property point dropPoint
  // Where an app dragged in from the app grid would land, or -1.
  property int insertIndex: -1
  // The apps button dragged toward another screen edge moves the dock there,
  // to any edge but the bar's.
  property bool movingDock: false
  // A dock that has just moved stays out a moment, auto-hide or not, so it is
  // seen to have arrived rather than vanishing as it lands.
  property bool holdOpen: false

  function holdOpenBriefly() {
    window.holdOpen = true
    holdTimer.restart()
  }

  // A move asked for here: by the drag or the Position menu. The saved
  // position lands a moment later, so the dock is held open from the request
  // and again from its arrival. A position that arrives unasked, as the saved
  // one does at startup, holds nothing open.
  property bool moveRequested: false

  function moveTo(edge) {
    window.moveRequested = true
    window.holdOpenBriefly()
    if (window.dock) window.dock.setSetting("position", edge)
  }

  onPositionChanged: {
    if (!window.moveRequested) return
    window.moveRequested = false
    window.holdOpenBriefly()
  }

  Timer {
    id: holdTimer
    interval: 1000
    onTriggered: {
      window.holdOpen = false
      if (window.autohide) hideTimer.restart()
    }
  }

  // The edge the pointer is nearest while the dock is dragged, shown by the
  // outline that previews the move.
  function trackMove(point) {
    if (!window.dock) return
    window.dock.moveScreen = window.screen
    window.dock.moveLength = window.vertical ? body.height : body.width
    window.dock.moveThickness = window.slotSize
    window.dock.moveEdge = DockModel.nearestEdge(point.x, point.y, window.screen.width, window.screen.height, window.barEdge)
  }

  function endMove() {
    window.movingDock = false
    if (!window.dock) return
    window.dock.moveEdge = ""
    window.dock.moveScreen = null
  }
  // The bar's edge, which the dock keeps off. A hidden bar holds none.
  readonly property string barEdge: dock && dock.shell && dock.shell.bar && !dock.shell.bar.barHidden ? String(dock.shell.bar.position || "top") : ""

  // The space other surfaces such as the bar reserve on this screen, as
  // Hyprland lists it: left, top, right, bottom. The room the dock keeps for
  // itself is in there too, on its own edge, and is left out.
  function reservedEdges() {
    var reserved = monitor && monitor.lastIpcObject && monitor.lastIpcObject.reserved ? monitor.lastIpcObject.reserved : [0, 0, 0, 0]
    return ["left", "top", "right", "bottom"].map(function(edge, index) {
      return Math.max(0, (reserved[index] || 0) - (window.position === edge ? window.reserve : 0))
    })
  }

  // Where this window sits on its screen, which a point from the app grid's
  // fullscreen surface is given in: against its edge, clear of what is
  // reserved.
  function origin() {
    var reserved = window.reservedEdges()
    var x = window.position === "right" ? screen.width - reserved[2] - window.width : reserved[0]
    var y = window.position === "bottom" ? screen.height - reserved[3] - window.height : reserved[1]
    return Qt.point(x, y)
  }

  // An app from the app grid lands where the pointer is, once it is over the
  // dock or close to it on the inward side.
  function moveExternalDrag(screenX, screenY) {
    window.clearPreview()
    var at = window.origin()
    var point = Qt.point(screenX - at.x - body.x, screenY - at.y - body.y)
    var reach = window.slotSize
    var along = window.vertical ? point.y : point.x
    var across = window.vertical ? point.x : point.y
    var length = window.vertical ? body.height : body.width
    var depth = window.vertical ? body.width : body.height
    var near = along >= -window.slotSize && along <= length + window.slotSize && across >= -reach && across <= depth + reach
    if (window.shown && window.autohide && near) window.revealed = true
    window.insertIndex = window.shown && near ? window.slotIndexAt(point) : -1
  }

  function dropExternalDrag(screenX, screenY, key) {
    window.moveExternalDrag(screenX, screenY)
    window.settleShifts()
    if (window.insertIndex >= 0 && key && window.dock) window.dock.pinAt(key, window.insertIndex)
    window.endExternalDrag()
  }

  function endExternalDrag() {
    window.insertIndex = -1
    if (window.autohide) hideTimer.restart()
  }

  // The slot a point along the dock falls before, counting from the first app,
  // which comes after the apps button.
  function slotIndexAt(point) {
    var along = window.vertical ? point.y : point.x
    var first = window.slotSize
    // It is pinned where it lands, so no further than the end of those.
    var count = window.dock ? window.dock.pinnedCount : 0
    return Math.max(0, Math.min(count, Math.round((along - first) / window.slotSize)))
  }
  property var menuItem: null
  // What the menu, or the Downloads list, stands on: a slot or a divider.
  property Item menuSlot: null
  // Where that is along the dock, in the window.
  readonly property real menuAlong: {
    if (!menuSlot) return 0
    var center = menuSlot.mapToItem(window.contentItem, menuSlot.width / 2, menuSlot.height / 2)
    return vertical ? center.y : center.x
  }
  // The menu of Downloads or Trash: "downloads", "trash", or "".
  property string stackMenu: ""
  property bool downloadsOpen: false
  // Emptying the Trash is asked for twice, the second time within a few
  // seconds of the first.
  property bool confirmingEmpty: false
  // The dock's settings menu, from the apps button or a divider. Each of its
  // rows opens that setting's choices in a submenu beside it, on hover as a
  // menu bar's do, or on a click.
  property bool settingsMenu: false
  property string openSubmenu: ""
  // The settings menu's rows, each with its submenu.
  readonly property var submenuNames: ["position", "layout", "visibility", "background", "iconSize", "indicators", "options"]
  // Whether the submenu opens on the near side of the menu, for the rows'
  // marks to point that way.
  readonly property bool submenuBefore: submenu.x < menu.x

  onWorkspaceIdChanged: if (dock) dock.readMode(workspaceId)
  onShownChanged: {
    if (shown) return
    closeMenu()
    clearPreview()
    endMove()
    window.resetRevealed()
  }
  Component.onCompleted: if (dock) dock.readMode(workspaceId)

  // The card opens once the pointer has rested on a running app, and moves to
  // the next one at once while it is up.
  function schedulePreview(slot) {
    if (window.menuOpen || !window.dock.windowPreviews) return
    previewCloseTimer.stop()
    window.pendingSlot = slot
    if (window.previewSlot) window.previewSlot = slot
    else previewOpenTimer.restart()
  }

  // A short grace, for the pointer to get from the icon to the card.
  function schedulePreviewClose() {
    previewOpenTimer.stop()
    window.pendingSlot = null
    previewCloseTimer.restart()
  }

  function clearPreview() {
    previewOpenTimer.stop()
    previewCloseTimer.stop()
    window.pendingSlot = null
    window.previewSlot = null
  }

  // The pointer coming onto the card or the way to it, or leaving.
  function previewHover(hovered) {
    if (hovered) previewCloseTimer.stop()
    else previewCloseTimer.restart()
  }

  // The card keeps the slot it last had, to fade as it was. A card can also go
  // with its app's slot, so the dock is let go from here.
  onPreviewSlotChanged: {
    if (previewSlot) previewCard.anchor = previewSlot
    else if (autohide) hideTimer.restart()
  }

  Timer {
    id: previewOpenTimer
    interval: 150
    onTriggered: window.previewSlot = window.pendingSlot
  }

  Timer {
    id: previewCloseTimer
    interval: 220
    onTriggered: if (!previewCard.hovered && !bridgeHover.hovered && !window.pendingSlot) window.clearPreview()
  }

  // Whether a click just now still keeps an auto-hiding dock out: what it
  // launched or focused can switch workspace or set the dock to hiding before
  // the pointer has had its say. It is looked at again once that runs out.
  function keptByClick() {
    var left = window.dock ? window.dock.keepRevealedUntil - Date.now() : 0
    if (left <= 0) return false
    clickHoldTimer.interval = left
    clickHoldTimer.restart()
    return true
  }

  // Puts the dock away again, unless it was out under the pointer for a click.
  function resetRevealed() {
    window.revealed = window.keptByClick() && (window.revealed || bodyHover.hovered || edgeHover.hovered)
  }

  Timer {
    id: clickHoldTimer
    onTriggered: if (window.autohide) hideTimer.restart()
  }

  function openMenu(item, slot) {
    window.clearPreview()
    window.closeMenu()
    window.menuSlot = slot
    window.menuItem = item
  }

  function openSettingsMenu(slot) {
    window.clearPreview()
    window.closeMenu()
    if (window.dock) window.dock.rereadMode(window.workspaceId)
    window.menuSlot = slot
    window.settingsMenu = true
  }

  function openStackMenu(kind, slot) {
    window.clearPreview()
    window.closeMenu()
    window.menuSlot = slot
    window.stackMenu = kind
  }

  function toggleDownloads(slot) {
    var open = window.downloadsOpen
    window.clearPreview()
    window.closeMenu()
    if (open) return
    window.menuSlot = slot
    window.downloadsOpen = true
  }

  function startResize(divider) {
    window.closeMenu()
    window.clearPreview()
    window.resizeFrom = window.dock.savedIconSize
    window.resizingDivider = divider
  }

  function resizeBy(delta) {
    window.dock.liveIconSize = Math.max(DockModel.MIN_ICON_SIZE, Math.min(DockModel.MAX_ICON_SIZE, window.resizeFrom + delta / Style.fontScale))
  }

  // The pointer is most likely still on the dock, so an auto-hiding one is out
  // until it is found not to be.
  function endResize(canceled) {
    if (canceled) window.dock.liveIconSize = 0
    else window.dock.commitIconSize()
    window.resizingDivider = null
    if (window.autohide) {
      window.revealed = true
      hideTimer.restart()
    }
  }

  // How far a slot standing still steps aside during a drag: apart from the
  // place an app from the grid would land in, or in toward the place of one
  // about to be removed. before: whether the slot comes ahead of that place.
  function steppedAside(before) {
    var shift = window.insertIndex >= 0 ? -window.slotSize / 2 : window.closingUp ? window.slotSize / 2 : 0
    return before ? shift : -shift
  }

  // The layout picked here goes to the workspace the dock is on and becomes
  // the default every workspace uses, as under Appearance > Workspace Layout.
  // Other workspaces with windows on them keep the layout they have. The
  // layout commands act on the focused workspace, so a choice on another
  // screen's dock focuses that screen first. The default is saved only when
  // it changes, as saving it reloads Hyprland, and not at all for a workspace
  // that cannot take a layout, such as a named one.
  function setLayout(mode) {
    var command = "omarchy-hyprland-workspace-layout-toggle " + mode
      + " && if [[ $(omarchy-hyprland-workspace-layout-default) != \"" + mode + "\" ]]; then omarchy-hyprland-workspace-layout-default " + mode + "; fi"
    if (window.monitor && !window.monitor.focused)
      command = "hyprctl dispatch " + Util.shellQuote("hl.dsp.focus({ monitor = \"" + window.monitor.name + "\" })") + " >/dev/null && { " + command + "; }"
    Util.execDetached(command)
  }

  function settleShifts() {
    window.animateShifts = false
    Qt.callLater(function() { window.animateShifts = true })
  }

  function endDrag() {
    window.settleShifts()
    window.hoverStale = true
    window.dragIndex = -1
    window.dropIndex = -1
    window.dragOffset = 0
    window.dragAcross = 0
    window.dragPins = false
  }

  // Closes whichever popup is up: a menu or the Downloads list.
  function closeMenu() {
    window.menuItem = null
    window.settingsMenu = false
    window.stackMenu = ""
    window.downloadsOpen = false
    window.confirmingEmpty = false
    window.openSubmenu = ""
    window.menuSlot = null
    if (window.autohide) hideTimer.restart()
  }

  Timer {
    interval: 4000
    running: window.confirmingEmpty
    onTriggered: window.confirmingEmpty = false
  }

  // Places a popup inward of the dock, centered on a point along it.
  function popupX(center, popup) {
    if (window.position === "left") return body.x + body.width + window.gap
    if (window.position === "right") return body.x - window.gap - popup.width
    return Math.max(window.gap, Math.min(window.width - popup.width - window.gap, center - popup.width / 2))
  }

  // A submenu sits beside the menu, away from the dock, with its first row
  // level with the row that opened it, as far as the room inward of the dock
  // allows. It overlaps the menu by a border, as macOS's do, so the two share
  // one edge rather than standing a sliver apart.
  function submenuX(popup) {
    var after = menu.x + menu.width - Style.normalBorderWidth
    var before = menu.x - popup.width + Style.normalBorderWidth
    if (window.position === "left") return after
    if (window.position === "right") return before
    if (Commons.I18n.rightToLeft) return before >= window.gap ? before : after
    return after + popup.width <= window.width - window.gap ? after : before
  }

  function submenuY(row, popup) {
    if (!row) return 0
    var top = menu.y + menuColumn.y + row.y - popup.contentTopInset
    var low = window.position === "top" ? body.y + body.height + window.gap : window.gap
    var high = window.position === "bottom" ? body.y - window.gap - popup.height : window.height - popup.height - window.gap
    return Math.max(low, Math.min(high, top))
  }

  function popupY(center, popup) {
    if (window.position === "top") return body.y + body.height + window.gap
    if (window.position === "bottom") return body.y - window.gap - popup.height
    return Math.max(window.gap, Math.min(window.height - popup.height - window.gap, center - popup.height / 2))
  }

  color: "transparent"
  WlrLayershell.namespace: "macos-dock"
  WlrLayershell.layer: WlrLayer.Top
  WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
  // Kept clear of the bar's reserved edge. It reserves one of its own only
  // while it is always out.
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: window.reserve

  anchors {
    top: window.position !== "bottom"
    bottom: window.position !== "top"
    left: window.position !== "right"
    right: window.position !== "left"
  }

  implicitWidth: window.vertical ? window.gap + window.maxSlotSize + Math.max(window.menuRoom + window.submenuRoom, window.previewRoom) : 0
  implicitHeight: window.vertical ? 0 : window.gap + window.maxSlotSize + Math.max(window.popupRoom, window.previewRoom)

  mask: Region {
    item: window.contentShown ? body : null

    Region { item: window.shown && window.autohide ? edgeTrigger : null }
    Region { item: menu.visible ? menu : null }
    Region { item: submenu.visible ? submenu : null }
    Region { item: downloadsCard.visible ? downloadsCard : null }
    Region { item: previewCard.visible ? previewCard : null }
    Region { item: previewBridge.visible ? previewBridge : null }
  }

  onAutohideChanged: window.resetRevealed()

  Timer {
    id: hideTimer
    // Long enough to cross a gap between the edge and the icons, no longer.
    interval: 150
    onTriggered: {
      if (!bodyHover.hovered && !edgeHover.hovered && !window.menuOpen && !window.previewing && !window.dragging && !window.movingDock && !window.resizingDock && !window.holdOpen && !window.keptByClick()) window.revealed = false
    }
  }

  // The zone that brings an auto-hidden dock back and keeps it out. Tucked, it
  // is a strip along the screen edge, running past both ends of the dock so a
  // pointer aimed at the last icon still lands in it. Out, it reaches around
  // the dock by half its depth, so a pointer straying just off the icons does
  // not send the dock away.
  Item {
    id: edgeTrigger

    readonly property int margin: Math.round((window.slotSize + window.gap) / 2)
    readonly property int depth: window.tucked ? (window.gap + Style.spacing.xxs) * 2 : window.gap + window.slotSize + margin
    readonly property int length: (window.vertical ? body.height : body.width) + margin * 2

    x: window.position === "left" ? 0 : window.position === "right" ? window.width - depth : body.x - margin
    y: window.position === "top" ? 0 : window.position === "bottom" ? window.height - depth : body.y - margin
    width: window.vertical ? depth : length
    height: window.vertical ? length : depth

    HoverHandler {
      id: edgeHover
      onHoveredChanged: {
        if (hovered) window.revealed = true
        else hideTimer.restart()
      }
    }
  }

  HyprlandFocusGrab {
    active: window.menuOpen
    windows: [window]
    onCleared: window.closeMenu()
  }

  // A glassy dock stands its icons on a see-through shelf of the theme's
  // background, which Hyprland blurs behind (the dock-glassy toggle, as for a
  // glassy bar); a clear one leaves them bare on whatever is under them. An
  // auto dock goes by its workspace having a window and not by what the
  // dock is over: any choice made by that was wrong on some window.
  //
  // The shelf belongs to the dock, and slides and dims with it. It wraps the
  // icons and not the slots the icons sit in, so it is slim and stands clear
  // of the screen edge, with more room past the ends than across: equal
  // room looks tighter at the ends, where the icons' own shapes fall away.
  // Along a side it is as wide as the slots: icons are as wide as they get
  // more often than as tall, and a slim shelf pinches them. Toward the screen
  // edge it reaches the slots' own edge, which leaves room under the icons
  // for the marks of the running apps. It stretches with the icons the lens
  // pushes apart.
  Rectangle {
    readonly property int past: Style.spacing.xxs
    readonly property real startPush: window.magnify > 0 ? window.magnify * window.pushAt(-window.pointerAlong) : 0
    readonly property real endPush: window.magnify > 0 ? window.magnify * window.pushAt((window.vertical ? body.height : body.width) - window.pointerAlong) : 0

    id: shelf

    // The window that makes an auto dock glassy can also send the dock
    // off, and the shelf would flash onto it as it left. A dock on its way out
    // stays as it was, and has the shelf the next time it comes. Asked once
    // everything the window changes has settled, in whichever order the
    // bindings update.
    property bool on: false
    readonly property bool leaving: window.tucked && body.tuck < body.tuckTarget

    function place() {
      if (!(window.glassy && leaving)) on = window.glassy
    }

    onLeavingChanged: place()
    Component.onCompleted: place()

    Connections {
      target: window
      function onGlassyChanged() { Qt.callLater(shelf.place) }
    }

    visible: on && window.present && body.tuck < window.slotSize + window.gap
    opacity: body.opacity
    color: Util.alpha(Commons.Color.background, 0.35)
    radius: Math.round(window.slotSize * 0.2)
    x: window.vertical ? body.x + window.leftInset : body.x - past + startPush
    y: window.vertical ? body.y - past + startPush : body.y + window.topInset + (window.position === "bottom" ? window.shelfInset : 0)
    width: window.vertical ? window.slotSize : body.width + past * 2 + endPush - startPush
    height: window.vertical ? body.height + past * 2 + endPush - startPush : window.slotSize - window.shelfInset
  }

  Item {
    id: body

    // Dimmed while the dock is being dragged to another edge.
    opacity: window.movingDock ? 0.45 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    // The strip keeps its order in every language, like the bar: drags and
    // drops reckon slots along x from the first app. Only the menu mirrors.
    LayoutMirroring.enabled: false
    LayoutMirroring.childrenInherit: true

    width: slots.implicitWidth
    height: slots.implicitHeight
    // How far the dock is tucked past its edge. Auto-hide slides it, but only
    // on the workspace it was already out on: a dock that was not shown, or
    // one arriving with a switch of workspace, is where it belongs at once.
    // Switching happens all day, and a dock sliding off as the windows come
    // in says nothing about where either went.
    readonly property real tuckTarget: window.tucked ? window.slotSize + window.gap : 0
    property real tuck: 0
    // The workspace the dock has been placed on. It follows a switch only
    // once everything the switch changes has settled, so whatever comes of
    // the switch finds the two apart, in whichever order the bindings update.
    property int tuckWorkspace: -1

    // Under a fullscreen window the dock is out of sight and stays where it
    // was on the workspace before. The compositor brings a layer it hid back
    // as last drawn, some frames before the shell can draw it again, and the
    // workspace gone back to is most often the one just left: tucked here, the
    // wallpaper would stand without its dock for those frames.
    function placeTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      if (window.present && tuckWorkspace === window.workspaceId) {
        tuckMotion.to = tuckTarget
        tuckMotion.start()
      } else {
        tuck = tuckTarget
      }
    }

    function catchUpTuck() {
      if (window.covered()) return
      tuckMotion.stop()
      tuck = tuckTarget
    }

    function settleWorkspace() {
      tuckWorkspace = window.workspaceId
    }

    onTuckTargetChanged: placeTuck()
    Component.onCompleted: {
      settleWorkspace()
      tuck = tuckTarget
    }

    Connections {
      target: window
      function onWorkspaceIdChanged() { Qt.callLater(body.settleWorkspace) }
      function onShownChanged() { body.catchUpTuck() }
    }

    // Tucking away is quicker than coming back, though not so quick that the
    // dock seems to vanish rather than slide off. A gentler curve than
    // Style.easeOut, which crosses the short slide in a frame or two.
    NumberAnimation {
      id: tuckMotion
      target: body
      property: "tuck"
      duration: Style.duration(tuckMotion.to > 0 ? 156 : 180)
      easing.type: Easing.OutCubic
    }

    x: window.position === "left" ? -tuck
      : window.position === "right" ? window.width - width + tuck
      : Math.round((window.width - width) / 2)
    y: window.position === "top" ? -tuck
      : window.position === "bottom" ? window.height - height + tuck
      : Math.round((window.height - height) / 2)

    HoverHandler {
      id: bodyHover
      onHoveredChanged: if (!hovered && window.autohide) hideTimer.restart()
      // Only a real move clears it: the release itself reports the pointer too.
      onPointChanged: {
        var at = point.position
        // A pointer that has left reports no place worth following.
        if (hovered && !window.dragging && !window.resizingDock) window.pointerAlong = window.vertical ? at.y : at.x
        if (!window.hoverStale || window.dragging) return
        if (Math.hypot(at.x - window.dropPoint.x, at.y - window.dropPoint.y) > Style.space(4)) window.hoverStale = false
      }
    }

    Grid {
      id: slots
      anchors.centerIn: parent
      columns: window.vertical ? 1 : appRepeater.count + 1 + stackRepeater.count

      AppsSlot {}

      Repeater {
        id: appRepeater
        model: window.dock ? window.dock.itemModel : null

        delegate: AppSlot {}
      }

      Repeater {
        id: stackRepeater
        model: window.stacks ? ["downloads", "trash"] : []

        delegate: StackSlot {}
      }
    }

    // Between the pinned apps and those only there while they run.
    Divider {
      wanted: window.dividerIndex > 0
      slotsBefore: window.dividerIndex + 1
    }

    // Between the apps and Downloads and Trash.
    Divider {
      wanted: window.stacks
      slotsBefore: appRepeater.count + 1
    }
  }

  // The name of the app under the pointer, inward of its icon, as macOS shows
  // it. It is there at once and follows the pointer from icon to icon; as it
  // fades it keeps the place and the name it had.
  BorderSurface {
    id: nameTag

    property Item anchor: null
    // An app whose window card is up has its name on the card.
    readonly property bool on: !!window.labelSlot && window.labelSlot !== window.previewSlot && window.labelSlot.title !== "" && window.magnifying
    readonly property var spec: Border.surfaceSpec("tooltip", "border", Commons.Color.tooltip.border, Style.normalBorderWidth)
    // How far the icon has grown inward, which the label stays clear of.
    readonly property real rise: anchor ? window.iconSize * (anchor.zoom - 1) : 0
    readonly property real clearance: window.gap * 2
    // The middle of the icon along the dock, where the lens has pushed it.
    readonly property real center: !anchor ? 0
      : window.vertical ? body.y + slots.y + anchor.y + anchor.height / 2 + anchor.push
      : body.x + slots.x + anchor.x + anchor.width / 2 + anchor.push

    Connections {
      target: window
      function onLabelSlotChanged() { if (window.labelSlot) nameTag.anchor = window.labelSlot }
    }

    visible: opacity > 0
    opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(nameTag.on ? 120 : 80); easing.type: Easing.OutCubic } }

    color: Commons.Color.tooltip.background
    borderSpec: spec
    radius: Style.cornerRadius
    width: labelText.width
    height: labelText.height
    x: Math.round(window.position === "left" ? body.x + window.leftInset + window.iconInset + window.iconSize + rise + clearance
      : window.position === "right" ? body.x + window.iconInset - rise - clearance - width
      : Math.max(window.gap, Math.min(window.width - width - window.gap, center - width / 2)))
    y: Math.round(window.position === "top" ? body.y + window.topInset + window.iconInset + window.iconSize + rise + clearance
      : window.position === "bottom" ? body.y + window.iconInset - rise - clearance - height
      : Math.max(window.gap, Math.min(window.height - height - window.gap, center - height / 2)))

    Text {
      id: labelText
      textFormat: Text.PlainText
      text: nameTag.anchor ? nameTag.anchor.title : ""
      color: Commons.Color.tooltip.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
      elide: Text.ElideRight
      width: Math.min(implicitWidth, Style.space(260))
      leftPadding: Border.left(nameTag.spec) + Style.spacing.controlPaddingX
      rightPadding: Border.right(nameTag.spec) + Style.spacing.controlPaddingX
      topPadding: Border.top(nameTag.spec) + Style.spacing.controlPaddingY
      bottomPadding: Border.bottom(nameTag.spec) + Style.spacing.controlPaddingY
    }
  }

  // The windows of the running app the pointer rests on, inward of its icon.
  // As it fades it keeps the app and the place it had.
  WindowPreviews {
    id: previewCard

    property Item anchor: null
    readonly property bool on: !!window.previewSlot
    // The middle of the app's slot along the dock, without the lens's push,
    // for the card to hold still while the pointer is on the icon.
    readonly property real center: !anchor ? 0
      : window.vertical ? body.y + slots.y + anchor.y + anchor.height / 2
      : body.x + slots.x + anchor.x + anchor.width / 2

    dock: window.dock
    item: anchor ? anchor.modelData : null
    title: item ? window.dock.displayNameFor(item) : ""
    iconSource: item ? window.dock.iconFor(item) : ""
    workspaceId: window.workspaceId
    vertical: window.vertical
    maxWidth: window.vertical ? window.width - window.slotSize - window.gap * 2 + window.iconInset - window.previewClearance
      : window.width - window.gap * 2
    open: on || opacity > 0
    onDismissed: window.clearPreview()
    onHoveredChanged: window.previewHover(hovered)

    visible: !!anchor && opacity > 0
    opacity: on ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Style.duration(previewCard.on ? 150 : 100); easing.type: Easing.OutCubic } }

    x: Math.round(window.position === "left" ? body.x + window.leftInset + window.iconInset + window.iconSize + window.previewClearance
      : window.position === "right" ? body.x + window.iconInset - window.previewClearance - width
      : Math.max(window.gap, Math.min(window.width - width - window.gap, center - width / 2)))
    y: Math.round(window.position === "top" ? body.y + window.topInset + window.iconInset + window.iconSize + window.previewClearance
      : window.position === "bottom" ? body.y + window.iconInset - window.previewClearance - height
      : Math.max(window.gap, Math.min(window.height - height - window.gap, center - height / 2)))
  }

  // The strip between the dock and the card, so the pointer can cross from
  // the icon to the card without the card closing.
  Item {
    id: previewBridge

    visible: previewCard.on
    x: window.position === "left" ? body.x + body.width
      : window.position === "right" ? previewCard.x + previewCard.width
      : previewCard.x
    y: window.position === "top" ? body.y + body.height
      : window.position === "bottom" ? previewCard.y + previewCard.height
      : previewCard.y
    width: window.position === "left" ? previewCard.x - x
      : window.position === "right" ? body.x - x
      : previewCard.width
    height: window.position === "top" ? previewCard.y - y
      : window.position === "bottom" ? body.y - y
      : previewCard.height

    HoverHandler {
      id: bridgeHover
      onHoveredChanged: window.previewHover(hovered)
    }
  }

  // A few words on what a drag is doing, beside what is dragged.
  component DragTag: BorderSurface {
    property alias text: tagText.text
    property alias textColor: tagText.color

    width: tagText.implicitWidth + Style.spacing.controlPaddingX * 2
    height: tagText.implicitHeight + Style.spacing.controlPaddingY * 2
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)

    Text {
      id: tagText
      anchors.centerIn: parent
      textFormat: Text.PlainText
      color: Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }

  // The size a divider has been dragged to, beside it.
  DragTag {
    id: sizeTag

    readonly property Item divider: window.resizingDivider
    // Worked out from where the divider is, which moves as the dock resizes.
    readonly property real center: !divider ? 0
      : window.vertical ? body.y + divider.y + divider.height / 2
      : body.x + divider.x + divider.width / 2

    visible: window.contentShown && window.resizingDock
    text: window.dock ? Commons.I18n.formatNumber(Math.round(window.dock.iconSize)) + " px" : ""
    x: Math.round(window.popupX(center, sizeTag))
    y: Math.round(window.popupY(center, sizeTag))
  }

  // What letting go of a pinned app pulled off the dock does, inward of its
  // icon.
  DragTag {
    // The middle of the dragged icon, in the window.
    readonly property real along: (window.dragIndex + 1.5) * window.slotSize + window.dragOffset
    readonly property real iconX: body.x + (window.vertical ? window.leftInset + window.iconInset + window.iconSize / 2 : along) + window.inwardX * window.dragAcross
    readonly property real iconY: body.y + (window.vertical ? along : window.topInset + window.iconInset + window.iconSize / 2) + window.inwardY * window.dragAcross
    // Clear of the icon, which stands a little larger while lifted.
    readonly property real reach: window.iconSize * 0.65 + window.gap * 2

    visible: window.contentShown && window.removing
    text: strings.t("releaseToRemove")
    textColor: Commons.Color.urgent
    borderSpec: Border.flat(Commons.Color.urgent, Style.normalBorderWidth)
    x: Math.round(Math.max(window.gap, Math.min(window.width - width - window.gap,
      window.inwardX > 0 ? iconX + reach : window.inwardX < 0 ? iconX - reach - width : iconX - width / 2)))
    y: Math.round(Math.max(window.gap, Math.min(window.height - height - window.gap,
      window.inwardY > 0 ? iconY + reach : window.inwardY < 0 ? iconY - reach - height : iconY - height / 2)))
  }

  // The line on the boundary between two sections of the dock. It has no room
  // of its own: it stands over the two slots, pushed by the lens as their
  // icons are, and steps out while a drag moves them.
  component Divider: DockDivider {
    id: divider

    property bool wanted: false
    // How many slots come ahead of the line.
    property int slotsBefore: 0
    readonly property real at: slotsBefore * window.slotSize
    readonly property real push: window.magnify > 0 ? window.magnify * window.pushAt(at - window.pointerAlong) : 0
    readonly property int reach: Style.space(12)

    // Hiding it lets go of a drag, so one cannot outlast the dock being shown.
    visible: wanted && window.shown && !window.dragging && window.insertIndex < 0
    edge: window.position
    lineLength: window.iconSize - Style.spacing.sm * 2
    x: slots.x + (window.vertical ? window.leftInset : at + push - width / 2)
    y: slots.y + (window.vertical ? at + push - height / 2 : window.topInset)
    width: window.vertical ? window.slotSize : reach
    height: window.vertical ? reach : window.slotSize

    onResizeStarted: window.startResize(divider)
    onResizeMoved: function(delta) { window.resizeBy(delta) }
    onResizeEnded: function(canceled) { window.endResize(canceled) }
    onResetRequested: window.dock.setSetting("iconSize", String(DockModel.DEFAULT_ICON_SIZE))
    onMenuRequested: window.openSettingsMenu(divider)
  }

  component Slot: Item {
    id: slot

    // Only the dragged icon is lifted while a drag is on; none of the others
    // pop as it passes over them.
    property bool hovered: mouse.containsMouse && !window.hoverStale && !window.dragging && !window.resizingDock
    property alias mouse: mouse
    // The name shown by the icon while the pointer is on it.
    property string title: ""
    // How far along the dock the slot's middle is from the pointer, and what
    // the lens makes of that: the icon's size, and how far it is pushed.
    readonly property real along: (window.vertical ? slots.y + y + height / 2 : slots.x + x + width / 2) - window.pointerAlong
    readonly property real zoom: window.magnify > 0 ? 1 + window.magnify * window.lensAt(along) : 1
    readonly property real push: window.magnify > 0 ? window.magnify * window.pushAt(along) : 0

    onHoveredChanged: {
      if (hovered) window.labelSlot = slot
      else if (window.labelSlot === slot) window.labelSlot = null
    }

    width: window.slotSize + (window.vertical ? window.gap : 0)
    height: window.slotSize + (window.vertical ? 0 : window.gap)

    MouseArea {
      id: mouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    }
  }

  component AppsSlot: Slot {
    id: appsSlot

    property real displayedShift: window.steppedAside(true)
    property point pressPoint
    property bool dragged: false

    title: strings.t("apps")
    mouse.cursorShape: window.movingDock ? Qt.ClosedHandCursor : Qt.PointingHandCursor

    // Where the pointer is on the screen, which the dock's edge is chosen by.
    function screenPoint(event) {
      var at = window.origin()
      var point = appsSlot.mapToItem(window.contentItem, event.x, event.y)
      return Qt.point(at.x + point.x, at.y + point.y)
    }

    // Only the left button drags; another pressed meanwhile is no part of it.
    // A drag dropped away from the button is followed by no click to clear
    // its mark, so any press outside a drag starts clean.
    mouse.onPressed: function(event) {
      if (!window.movingDock) appsSlot.dragged = false
      if (event.button === Qt.LeftButton) appsSlot.pressPoint = Qt.point(event.x, event.y)
    }

    // Past a short way from where it was pressed, the press is a move of the
    // whole dock rather than a click. From then on the dock dims and an
    // outline shows the edge it would land on.
    mouse.onPositionChanged: function(event) {
      if (!(appsSlot.mouse.pressedButtons & Qt.LeftButton)) return
      if (!window.movingDock) {
        if (Math.hypot(event.x - appsSlot.pressPoint.x, event.y - appsSlot.pressPoint.y) < Style.space(6)) return
        window.closeMenu()
        window.clearPreview()
        appsSlot.dragged = true
        window.movingDock = true
      }
      window.trackMove(appsSlot.screenPoint(event))
    }

    mouse.onReleased: function(event) {
      if (!window.movingDock || event.button !== Qt.LeftButton) return
      window.trackMove(appsSlot.screenPoint(event))
      var edge = window.dock ? window.dock.moveEdge : ""
      window.endMove()
      if (edge && edge !== window.position) window.moveTo(edge)
      else if (window.autohide) hideTimer.restart()
    }

    mouse.onCanceled: {
      window.endMove()
      if (window.autohide) hideTimer.restart()
    }

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    transform: Translate {
      x: window.vertical ? 0 : appsSlot.displayedShift
      y: window.vertical ? appsSlot.displayedShift : 0
    }

    mouse.onClicked: function(event) {
      // A drag ends in a release over the button, which is not a click on it.
      if (appsSlot.dragged) {
        appsSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openSettingsMenu(appsSlot)
        return
      }
      window.closeMenu()
      window.clearPreview()
      if (window.dock) window.dock.openApps()
    }

    // A grid of app squares reads as "all apps" in any icon theme. Drawn
    // rather than taken from a font, so its edges stay crisp on the
    // transparent dock and it fills its slot like the app icons beside it.
    Item {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset
      width: window.iconSize
      height: window.iconSize
      scale: appsSlot.zoom
      transformOrigin: window.popOrigin
      transform: Translate {
        x: window.vertical ? 0 : appsSlot.push
        y: window.vertical ? appsSlot.push : 0
      }

      Grid {
        // Snapped to device pixels, so a scaled display can use its half steps.
        readonly property real square: Math.round(window.iconSize * 0.185 * Screen.devicePixelRatio) / Screen.devicePixelRatio
        // A theme change fades it with the bar's palette.
        property color tint: Commons.Color.bar.text

        Behavior on tint { ColorAnimation { duration: Style.duration(250); easing.type: Easing.OutCubic } }

        anchors.centerIn: parent
        columns: 3
        spacing: Math.round(window.iconSize * 0.09)

        Repeater {
          model: 9

          delegate: Rectangle {
            width: parent.square
            height: parent.square
            radius: Math.max(1, Math.round(parent.square * 0.2))
            color: parent.tint
          }
        }
      }
    }
  }

  component AppSlot: Slot {
    id: appSlot

    required property int index
    required property string key
    readonly property var modelData: window.dock ? window.dock.itemFor(key) : null
    readonly property bool launching: !!window.dock && window.dock.isLaunching(key)
    readonly property bool urgent: !!window.dock && !!modelData && window.dock.isUrgent(modelData)
    // Starting up, or with a window asking for attention.
    readonly property bool calling: launching || urgent
    readonly property bool running: !!modelData && modelData.windows.length > 0
    readonly property bool focused: running && modelData.windows.some(function(record) { return record.toplevel.activated })
    // The windows the marks under the icon stand for: all of them, or with the
    // dock keeping to one workspace, those on it or minimized to the dock.
    readonly property var countedWindows: {
      var windows = modelData ? modelData.windows : []
      if (!window.dock || !window.dock.isolateWorkspace) return windows
      return windows.filter(function(record) { return record.minimized || record.workspaceId === window.workspaceId })
    }
    // Whether this slot's press began the drag that is on. The drag is ended
    // by this, as the slot's place can change under it.
    property bool lifted: false
    readonly property bool pinned: !!modelData && modelData.pinned
    // How far the lifted icon has been pulled off the dock.
    readonly property real across: lifted ? window.dragAcross : 0
    property point pressPoint
    property bool dragged: false
    property double wheeledAt: 0
    // How high the icon is in its bounce, from 0 on the shelf to 1.
    property real bounce: 0
    // The icon's opacity, which pulses in place of a bounce turned off.
    property real pulse: 1
    // The dragged icon stands a little larger than the rest.
    property real lift: lifted ? 0.15 : 0

    Behavior on lift { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

    title: window.dock && modelData ? window.dock.displayNameFor(modelData) : ""

    // An app that quits or drops out before this one moves it along.
    onIndexChanged: if (lifted) window.dragIndex = index
    Component.onDestruction: if (lifted) window.endDrag()

    onHoveredChanged: {
      if (hovered && running) window.schedulePreview(appSlot)
      else if (!hovered && (window.previewSlot === appSlot || window.pendingSlot === appSlot)) window.schedulePreviewClose()
    }

    onRunningChanged: if (!running && (window.previewSlot === appSlot || window.pendingSlot === appSlot)) window.clearPreview()

    // Slots between where the dragged app was and where it would land step
    // aside to make room; the dragged one follows the pointer. With it about
    // to be removed, the others close up its place instead.
    readonly property real shift: window.insertIndex >= 0 ? window.steppedAside(index < window.insertIndex)
      : !window.dragging ? 0
      : lifted ? window.dragOffset
      : window.closingUp ? window.steppedAside(index < window.dragIndex)
      : (window.dragIndex < index && index <= window.dropIndex) ? -window.slotSize
      : (window.dropIndex <= index && index < window.dragIndex) ? window.slotSize
      : 0
    property real displayedShift: shift

    // Only while dragging: once the drop reorders the slots, they are already
    // where they were shown.
    Behavior on displayedShift {
      enabled: window.animateShifts && ((window.dragging && !appSlot.lifted) || window.insertIndex >= 0)
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    z: lifted ? 1 : 0

    // The slot, and the pointer handling in it, stays where it is; only the
    // icon moves. Reading the pointer through a slot that moves with it would
    // feed each move back into the next.
    function bodyPoint(event) {
      return appSlot.mapToItem(body, event.x, event.y)
    }

    mouse.onPressed: function(event) {
      appSlot.dragged = false
      if (event.button === Qt.LeftButton) appSlot.pressPoint = appSlot.bodyPoint(event)
    }

    mouse.onPositionChanged: function(event) {
      if (!(appSlot.mouse.pressedButtons & Qt.LeftButton)) return
      var point = appSlot.bodyPoint(event)
      var dx = point.x - appSlot.pressPoint.x
      var dy = point.y - appSlot.pressPoint.y
      var delta = window.vertical ? dy : dx
      // How far the pointer has gone off the screen edge, which pulls a pinned
      // app off the dock once it is clearly meant.
      var inward = dx * window.inwardX + dy * window.inwardY
      var pulling = appSlot.pinned && window.dock.dragOffUnpin && inward > Style.space(16)
      // A press that wanders is a drag in the making, not a click.
      if (Math.hypot(dx, dy) > Style.space(4)) appSlot.dragged = true
      // The app has left the dock with the button still down.
      if (appSlot.index < 0) return
      if (!window.dragging) {
        if (Math.abs(delta) < Style.space(6) && !pulling) return
        window.closeMenu()
        window.clearPreview()
        // The landing slot first: with the dragged slot set and no landing
        // slot yet, every slot before it would count as in between and step
        // aside for a moment.
        window.dropIndex = appSlot.index
        window.dragIndex = appSlot.index
        appSlot.lifted = true
      }
      if (!appSlot.lifted) return
      window.dragOffset = delta
      window.dragStays = appSlot.running
      // No further than the window can draw it.
      window.dragAcross = pulling ? Math.min(inward, (window.vertical ? window.width : window.height) - window.gap - window.slotSize) : 0

      // A pinned app keeps among the pinned ones. A running one keeps among
      // the running ones until its middle, counted in apps, crosses the
      // divider, and only an app with a desktop entry can be kept.
      var pinnedCount = window.dock.pinnedCount
      if (appSlot.pinned) {
        // A running one about to be removed goes to just past the pinned.
        window.dropIndex = window.removing && appSlot.running ? pinnedCount - 1
          : DockModel.dropIndex(appSlot.index, delta, window.slotSize, pinnedCount)
        return
      }
      var middle = appSlot.index + 0.5 + delta / window.slotSize
      var landing = DockModel.dropIndex(appSlot.index, delta, window.slotSize, appRepeater.count)
      window.dragPins = pinnedCount > 0 && middle < pinnedCount && !!window.dock.entryFor(appSlot.modelData)
      // The last half slot before the divider keeps it at the end of the
      // pinned apps.
      window.dropIndex = !window.dragPins ? Math.max(pinnedCount, landing)
        : middle > pinnedCount - 0.5 ? pinnedCount
        : landing
    }

    mouse.onReleased: function(event) {
      if (!appSlot.lifted) return
      window.dropPoint = appSlot.mapToItem(body, event.x, event.y)
      var from = appSlot.index
      var to = window.dropIndex
      var pin = window.dragPins
      var remove = window.removing
      var key = appSlot.key
      appSlot.dragged = true
      window.endDrag()
      appSlot.lifted = false
      if (from < 0) return
      if (remove) window.dock.setPinned(key, false)
      else window.dock.moveItem(from, to, pin)
    }

    mouse.onCanceled: {
      if (!appSlot.lifted) return
      window.endDrag()
      appSlot.lifted = false
    }

    mouse.onClicked: function(event) {
      // A drag ends in a release over the app, which is not a click on it.
      if (appSlot.dragged) {
        appSlot.dragged = false
        return
      }
      if (event.button === Qt.RightButton) {
        window.openMenu(appSlot.modelData, appSlot)
        return
      }
      window.closeMenu()
      window.clearPreview()
      if (event.button === Qt.MiddleButton) window.dock.launch(appSlot.modelData)
      else window.dock.activate(appSlot.modelData)
    }

    // The wheel steps through a running app's windows, one for each notch or
    // flick rather than for each of the many events a touchpad sends.
    mouse.onWheel: function(wheel) {
      if (!window.dock.scrollToCycle || !appSlot.running) return
      var delta = wheel.angleDelta.y || wheel.angleDelta.x
      if (!delta || Date.now() - appSlot.wheeledAt < 180) return
      appSlot.wheeledAt = Date.now()
      window.clearPreview()
      window.dock.cycleWindow(appSlot.modelData, delta > 0 ? -1 : 1)
    }

    // Apps are drawn in full, running or not. The lens sizes and pushes the
    // icon, and one that is starting or calling bounces off the screen edge.
    // What goes with the icon is sized and moved along with it.
    Item {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset
      width: window.iconSize
      height: window.iconSize
      transform: Translate {
        x: (window.vertical ? 0 : appSlot.displayedShift + appSlot.push) + window.inwardX * (appSlot.bounce * window.bounceHeight + appSlot.across)
        y: (window.vertical ? appSlot.displayedShift + appSlot.push : 0) + window.inwardY * (appSlot.bounce * window.bounceHeight + appSlot.across)
      }
      scale: Math.max(appSlot.zoom, 1 + appSlot.lift)
      transformOrigin: window.popOrigin
      // Dimmed once letting go would remove the app.
      opacity: appSlot.lifted && window.removing ? 0.6 : 1
      Behavior on opacity { NumberAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic } }

      // A faint tile behind the app that has the focused window.
      Rectangle {
        anchors.fill: parent
        anchors.margins: -Style.space(2)
        radius: Math.round(window.iconSize * 0.22)
        color: Util.alpha(Commons.Color.bar.text, 0.10)
        visible: opacity > 0
        opacity: appSlot.focused ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }
      }

      AppIcon {
        anchors.fill: parent
        source: window.dock && appSlot.modelData ? window.dock.iconFor(appSlot.modelData) : ""
        opacity: appSlot.pulse
      }

      // On the corner away from the screen edge.
      DockBadge {
        readonly property real overhang: Math.round(size * 0.2)

        size: Math.round(window.iconSize * 0.42 * Screen.devicePixelRatio) / Screen.devicePixelRatio
        count: window.dock && appSlot.modelData ? window.dock.badgeCountFor(appSlot.modelData) : 0
        x: window.position === "right" ? -overhang : parent.width - width + overhang
        y: window.position === "top" ? parent.height - height + overhang : -overhang
      }
    }

    // A running app is marked between its icon and the screen edge. The marks
    // move along the dock with the icon, and stay down while the icon bounces.
    RunningIndicator {
      readonly property real reach: (window.iconSize + window.iconInset) / 2

      // An icon pulled off the dock leaves no marks behind among the others.
      visible: appSlot.across === 0
      style: window.dock ? window.dock.indicators : "dots"
      count: appSlot.countedWindows.length
      dimmed: appSlot.countedWindows.every(function(record) { return record.minimized })
      faint: appSlot.running && appSlot.countedWindows.length === 0
      pulsing: appSlot.launching && !appSlot.running
      vertical: window.vertical
      // Snapped to device pixels, so a scaled display can use its half steps.
      unit: Math.round(Math.max(3, window.iconSize * 0.085) * Screen.devicePixelRatio) / Screen.devicePixelRatio
      color: Commons.Color.bar.text
      x: window.leftInset + window.iconInset + window.iconSize / 2 - window.inwardX * reach - width / 2
      y: window.topInset + window.iconInset + window.iconSize / 2 - window.inwardY * reach - height / 2
      transform: Translate {
        x: window.vertical ? 0 : appSlot.displayedShift + appSlot.push
        y: window.vertical ? appSlot.displayedShift + appSlot.push : 0
      }
    }

    // The bounce rises quickly and falls as a thrown thing does. With
    // animations off the icon holds still rather than spinning through
    // zero-length steps. One cut short comes down from where it was.
    SequentialAnimation {
      running: appSlot.calling && window.dock.bounce && !Style.reduceMotion
      loops: Animation.Infinite
      onRunningChanged: {
        if (running) land.stop()
        else land.start()
      }

      NumberAnimation { target: appSlot; property: "bounce"; to: 1; duration: Style.duration(280); easing.type: Easing.OutQuad }
      NumberAnimation { target: appSlot; property: "bounce"; to: 0; duration: Style.duration(280); easing.type: Easing.InQuad }
    }

    NumberAnimation { id: land; target: appSlot; property: "bounce"; to: 0; duration: Style.duration(140); easing.type: Easing.InQuad }

    // With bouncing turned off, the icon fades down and back instead.
    SequentialAnimation {
      running: appSlot.calling && !window.dock.bounce && !Style.reduceMotion
      loops: Animation.Infinite
      onRunningChanged: if (!running) appSlot.pulse = 1

      NumberAnimation { target: appSlot; property: "pulse"; to: 0.55; duration: Style.duration(450); easing.type: Easing.InOutSine }
      NumberAnimation { target: appSlot; property: "pulse"; to: 1; duration: Style.duration(450); easing.type: Easing.InOutSine }
    }
  }

  // Downloads or Trash, at the end of the dock: under the lens like any icon,
  // but with no windows to show and no place to be dragged to.
  component StackSlot: Slot {
    id: stackSlot

    required property string modelData
    readonly property bool downloads: modelData === "downloads"
    property real displayedShift: window.steppedAside(false)

    title: strings.t(modelData)

    Behavior on displayedShift {
      enabled: window.animateShifts
      NumberAnimation { duration: Style.duration(150); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut }
    }

    mouse.onClicked: function(event) {
      if (event.button === Qt.RightButton) {
        window.openStackMenu(stackSlot.modelData, stackSlot)
      } else if (stackSlot.downloads && event.button === Qt.LeftButton) {
        window.toggleDownloads(stackSlot)
      } else if (stackSlot.downloads || event.button === Qt.LeftButton) {
        window.closeMenu()
        window.clearPreview()
        if (stackSlot.downloads) window.dock.stackModel.openDownloadsFolder()
        else window.dock.stackModel.openTrash()
      }
    }

    AppIcon {
      x: window.leftInset + window.iconInset
      y: window.topInset + window.iconInset
      width: window.iconSize
      height: window.iconSize
      source: stackSlot.downloads ? window.dock.stackModel.downloadsIcon : window.dock.stackModel.trashIcon
      scale: stackSlot.zoom
      transformOrigin: window.popOrigin
      transform: Translate {
        x: window.vertical ? 0 : stackSlot.displayedShift + stackSlot.push
        y: window.vertical ? stackSlot.displayedShift + stackSlot.push : 0
      }
    }
  }

  // A theme switch redraws Omarchy's app icons. The icon on screen stays until
  // its successor has loaded, rather than blanking while it loads, and the new
  // one fades in over it like the bar's palette.
  component AppIcon: Item {
    id: appIcon

    property url source

    function reveal() {
      if (current.status !== Image.Loading && previous.source.toString() !== "") fadeIn.restart()
    }

    onSourceChanged: {
      fadeIn.stop()
      // Set while the current image still holds it, so it comes from the
      // cache. One still loading leaves the icon on screen where it is.
      if (current.status === Image.Ready) previous.source = current.source
      current.opacity = previous.source.toString() !== "" ? 0 : 1
      current.source = appIcon.source
      appIcon.reveal()
    }
    Component.onCompleted: current.source = appIcon.source

    // Each image is evened out by its own art's size, under whatever scale the
    // lens gives the icon as a whole.
    Image {
      id: previous
      anchors.fill: parent
      scale: window.dock ? window.dock.opticalScaleFor(source) : 1
      sourceSize: current.sourceSize
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
    }

    Image {
      id: current
      anchors.fill: parent
      scale: window.dock ? window.dock.opticalScaleFor(source) : 1
      // Large enough to stay sharp at the lens's fullest, on this screen. Drawn
      // again only for a saved size, and kept up while it is, so a drag of a
      // divider does not blank the icons.
      sourceSize: Qt.size(Math.ceil(window.savedIconSize * window.maxZoom * Screen.devicePixelRatio), Math.ceil(window.savedIconSize * window.maxZoom * Screen.devicePixelRatio))
      retainWhileLoading: true
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      smooth: true
      mipmap: true
      onStatusChanged: appIcon.reveal()
    }

    NumberAnimation {
      id: fadeIn
      target: current
      property: "opacity"
      to: 1
      duration: Style.duration(250)
      easing.type: Easing.OutCubic
      onFinished: previous.source = ""
    }
  }

  // A menu row for a label that can run long, such as a window's title: cut
  // short with an ellipsis where a plain row would let it run past the menu.
  component TitleRow: PopupMenuRow {
    id: titleRow

    property string caption: ""
    property color captionColor: Commons.Color.popups.text
    // The width the whole label asks for, as contentWidth is for a plain row.
    readonly property real labelWidth: captionText.implicitWidth + Style.spacing.controlPaddingX * 3 + Style.font.body

    Text {
      id: captionText
      anchors.verticalCenter: parent.verticalCenter
      anchors.left: parent.left
      anchors.leftMargin: Style.spacing.controlPaddingX
      anchors.right: parent.right
      anchors.rightMargin: Style.spacing.controlPaddingX * 2 + Style.font.body
      textFormat: Text.PlainText
      text: titleRow.caption
      elide: Text.ElideRight
      color: titleRow.captionColor
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }
  }

  component Separator: Item {
    width: parent ? parent.width : 0
    height: window.separatorHeight

    Rectangle {
      anchors.centerIn: parent
      width: parent.width
      height: 1
      color: Util.alpha(Commons.Color.popups.border, 0.45)
    }
  }

  BorderSurface {
    id: menu

    // The app as it is now, since its windows come and go under an open menu.
    readonly property var item: window.menuItem ? window.dock.itemFor(window.menuItem.key) : null
    readonly property bool hasEntry: !!item && !!window.dock && !!window.dock.entryFor(item)
    readonly property var windows: item ? item.windows : []
    readonly property bool running: windows.length > 0
    readonly property int unminimized: windows.filter(function(record) { return !record.minimized }).length
    readonly property var actions: item ? window.dock.actionsFor(item).slice(0, window.menuListLimit) : []

    onItemChanged: if (!item && window.menuItem) window.closeMenu()

    // The widest row showing, which a title or a translation can make wider
    // than a menu usually is.
    function widestRow() {
      var width = 0
      for (var i = 0; i < menuColumn.children.length; i++) {
        var row = menuColumn.children[i]
        // A row that cuts its label short says what the whole of it takes.
        if (row.visible) width = Math.max(width, row.labelWidth || row.contentWidth || 0)
      }
      return width
    }

    visible: window.contentShown && (!!item || window.settingsMenu || window.stackMenu !== "")
    width: Math.max(Style.space(140), Math.min(window.menuMaxWidth, Math.ceil(widestRow()))) + contentLeftInset + contentRightInset
    height: menuColumn.implicitHeight + contentTopInset + contentBottomInset
    x: window.popupX(window.menuAlong, menu)
    y: window.popupY(window.menuAlong, menu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    // Keyed on the windows and actions themselves, so a rebuilt item keeps the
    // rows it has, and the one under the pointer stays lit.
    ScriptModel {
      id: menuWindows
      values: menu.windows.slice(0, window.menuListLimit).map(function(record) { return record.toplevel })
    }

    ScriptModel {
      id: menuActions
      values: menu.actions
    }

    Column {
      id: menuColumn
      x: menu.contentLeftInset
      y: menu.contentTopInset
      width: menu.width - menu.contentLeftInset - menu.contentRightInset

      Repeater {
        id: settingRows
        model: window.submenuNames

        delegate: PopupMenuRow {
          required property string modelData

          visible: window.settingsMenu
          text: strings.t(modelData)
          submenu: true
          submenuBefore: window.submenuBefore
          highlighted: window.openSubmenu === modelData
          onHoveredChanged: if (hovered) window.openSubmenu = modelData
          onTriggered: window.openSubmenu = modelData
        }
      }

      Repeater {
        model: menuWindows

        delegate: TitleRow {
          required property var modelData
          readonly property var record: menu.windows.find(function(record) { return record.toplevel === modelData })

          caption: modelData.title || window.dock.displayNameFor(menu.item)
          captionColor: record && record.minimized ? Commons.Color.muted : Commons.Color.popups.text
          checked: modelData.activated
          onTriggered: {
            window.dock.bringForward(record)
            window.closeMenu()
          }
        }
      }

      Separator { visible: menu.running }

      Repeater {
        model: menuActions

        delegate: TitleRow {
          required property var modelData

          caption: modelData.name
          onTriggered: {
            window.dock.runAction(modelData)
            window.closeMenu()
          }
        }
      }

      Separator { visible: menu.actions.length > 0 }

      PopupMenuRow {
        visible: menu.hasEntry && menu.running
        text: strings.t("newWindow")
        onTriggered: {
          window.dock.launch(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.unminimized > 0
        text: menu.unminimized === 1 ? strings.t("minimize") : strings.t("minimizeAll")
        onTriggered: {
          window.dock.minimizeAll(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.hasEntry
        text: menu.item && menu.item.pinned ? strings.t("removeFromDock") : strings.t("keepInDock")
        onTriggered: {
          window.dock.setPinned(menu.item.key, !menu.item.pinned)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: menu.running
        text: strings.t("quit")
        onTriggered: {
          window.dock.quit(menu.item)
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.stackMenu === "downloads"
        text: strings.t("openDownloads")
        onTriggered: {
          window.dock.stackModel.openDownloadsFolder()
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.stackMenu === "downloads"
        text: strings.t("refresh")
        onTriggered: {
          window.dock.stackModel.refresh()
          window.closeMenu()
        }
      }

      PopupMenuRow {
        visible: window.stackMenu === "trash"
        text: strings.t("openTrash")
        onTriggered: {
          window.dock.stackModel.openTrash()
          window.closeMenu()
        }
      }

      TitleRow {
        visible: window.stackMenu === "trash" && window.dock.stackModel.trashCount > 0
        highlighted: window.confirmingEmpty
        caption: window.confirmingEmpty
          ? strings.tn("emptyTrashConfirm", window.dock.stackModel.trashCount).arg(Commons.I18n.formatNumber(window.dock.stackModel.trashCount))
          : strings.t("emptyTrash")
        onTriggered: {
          if (!window.confirmingEmpty) {
            window.confirmingEmpty = true
            return
          }
          window.dock.stackModel.emptyTrash()
          window.closeMenu()
        }
      }

      Text {
        readonly property real labelWidth: implicitWidth

        visible: window.stackMenu === "trash" && window.dock.stackModel.trashError !== ""
        width: parent.width
        height: Style.spacing.popupRowHeight
        leftPadding: Style.spacing.controlPaddingX
        rightPadding: Style.spacing.controlPaddingX
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: strings.t("emptyTrashFailed")
        elide: Text.ElideRight
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  BorderSurface {
    id: submenu

    // Wide enough for its longest choice with its tick, which a translation
    // can make longer than any in English: of the choices showing, or of every
    // submenu's.
    function widestOf(showing) {
      var width = 0
      for (var i = 0; i < submenuColumn.children.length; i++) {
        var choice = submenuColumn.children[i]
        if ((choice.visible || !showing) && choice.contentWidth > width) width = choice.contentWidth
      }
      return width
    }
    readonly property Item row: settingRows.itemAt(window.submenuNames.indexOf(window.openSubmenu))

    visible: menu.visible && window.settingsMenu && !!row
    width: Math.max(Style.space(140), Math.ceil(widestOf(true))) + padding * 2
    height: submenuColumn.implicitHeight + padding * 2
    x: window.submenuX(submenu)
    y: window.submenuY(row, submenu)
    radius: Style.cornerRadius
    color: Commons.Color.popups.background
    borderSpec: Border.surfaceSpec("popups", "border", Commons.Color.popups.border, Style.normalBorderWidth)
    padding: Style.spacing.sm

    Column {
      id: submenuColumn
      x: submenu.contentLeftInset
      y: submenu.contentTopInset
      width: submenu.width - submenu.contentLeftInset - submenu.contentRightInset

      Repeater {
        model: [["top", strings.t("positionTop")], ["bottom", strings.t("positionBottom")], ["left", strings.t("positionLeft")], ["right", strings.t("positionRight")]]

        // Each row acts, then closes the menu: the actions read its item.
        delegate: PopupMenuRow {
          required property var modelData

          // The bar's edge is no place for the dock, so it isn't offered.
          visible: window.openSubmenu === "position" && modelData[0] !== window.barEdge
          text: modelData[1]
          checked: window.position === modelData[0]
          onTriggered: {
            if (modelData[0] !== window.position) window.moveTo(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["dwindle", strings.t("layoutTiling")], ["floating", strings.t("layoutFloating")], ["scrolling", strings.t("layoutScrolling")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "layout"
          text: modelData[1]
          // The layout of the workspace being looked at, which picking one
          // switches along with the default.
          checked: !!window.dock && (window.dock.modes[window.workspaceId] || "dwindle") === modelData[0]
          onTriggered: {
            window.setLayout(modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["always", strings.t("visibilityAlways")], ["floating", strings.t("visibilityFloating")], ["first-app", strings.t("visibilityFirstApp")], ["hidden", strings.t("visibilityHidden")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "visibility"
          text: modelData[1]
          checked: !!window.dock && window.dock.visibility === modelData[0]
          onTriggered: {
            window.dock.setSetting("visibility", modelData[0])
            window.closeMenu()
          }
        }
      }

      Repeater {
        model: [["auto", strings.t("backgroundAuto")], ["glassy", strings.t("backgroundGlassy")], ["none", strings.t("backgroundClear")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "background"
          text: modelData[1]
          checked: !!window.dock && window.dock.background === modelData[0]
          onTriggered: {
            window.dock.setSetting("background", modelData[0])
            window.closeMenu()
          }
        }
      }

      // The named sizes, in the order of the model's presets.
      Repeater {
        model: [strings.t("iconSizeSmall"), strings.t("iconSizeMedium"), strings.t("iconSizeLarge"), strings.t("iconSizeExtraLarge")]

        delegate: PopupMenuRow {
          required property string modelData
          required property int index

          visible: window.openSubmenu === "iconSize"
          text: modelData
          checked: !!window.dock && window.dock.savedIconSize === DockModel.ICON_SIZE_PRESETS[index]
          onTriggered: {
            window.dock.setSetting("iconSize", String(DockModel.ICON_SIZE_PRESETS[index]))
            window.closeMenu()
          }
        }
      }

      // A size dragged to, when it is none of those.
      PopupMenuRow {
        visible: window.openSubmenu === "iconSize" && DockModel.ICON_SIZE_PRESETS.indexOf(window.dock.savedIconSize) < 0
        text: window.dock ? strings.t("iconSizeCustom").arg(Commons.I18n.formatNumber(window.dock.savedIconSize)) : ""
        checked: true
        onTriggered: window.closeMenu()
      }

      Repeater {
        model: [["dots", strings.t("indicatorsDots")], ["dashes", strings.t("indicatorsDashes")], ["single", strings.t("indicatorsSingle")]]

        delegate: PopupMenuRow {
          required property var modelData

          visible: window.openSubmenu === "indicators"
          text: modelData[1]
          checked: !!window.dock && window.dock.indicators === modelData[0]
          onTriggered: {
            window.dock.setSetting("indicators", modelData[0])
            window.closeMenu()
          }
        }
      }

      // The menu stays for these, as several may be switched in one visit.
      Repeater {
        model: Object.keys(DockModel.FLAGS)

        delegate: PopupMenuRow {
          required property string modelData

          visible: window.openSubmenu === "options"
          text: strings.t("option" + modelData.charAt(0).toUpperCase() + modelData.slice(1))
          checked: !!window.dock && window.dock[modelData]
          onTriggered: window.dock.toggleSetting(modelData)
        }
      }
    }
  }

  // The newest downloads, standing on their slot as a menu does.
  Loader {
    id: downloadsCard

    active: window.downloadsOpen
    visible: active && window.contentShown
    x: window.popupX(window.menuAlong, downloadsCard)
    y: window.popupY(window.menuAlong, downloadsCard)

    sourceComponent: DownloadsPopover {
      stacks: window.dock.stackModel
      open: true
      onDismissed: window.closeMenu()
    }
  }
}
