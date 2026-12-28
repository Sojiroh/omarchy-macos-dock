# macOS Dock for Omarchy

A dock for the [Omarchy](https://github.com/omacom/omarchy) shell that behaves like the one in macOS. It started as a fork of Omarchy's built-in dock and now stands apart from it: its own settings, its own app library, its own layers and its own commands. The two share nothing, so either can be on without the other.

- **Magnification**: icons grow under the pointer and push their neighbours apart.
- **Window previews**: resting on a running app's icon opens a card of its windows as live thumbnails, where a click brings one forward, the card minimizes or closes it, and `+` opens a new window; with live thumbnails off it is a plain list.
- **Running indicators**: a dot for each of an app's windows, up to four, dimmed when all of them are minimized; dashes or a single dot can be used instead.
- **Focused app**: a highlight stands behind the app that has the focus.
- **Badges**: an icon shows the notifications that arrived since the app was last looked at, a window asking for attention, and unread mail from Lumi.
- **Name labels**: the app's name appears by its icon on hover.
- **Bounce**: an app that is starting bounces until its window shows up, and one with a window asking for attention bounces too.
- **Divider**: pinned apps come first, then a line, then apps that are only there while they run.
- **Resizing**: drag a divider to size the icons from 24 to 72 px, or double-click it for the default.
- **Downloads and Trash**: both stand at the end of the dock, with themed icons for the Papercraft and Arcade icon sets; a click on Downloads lists the recent ones, and the Trash's menu empties it.
- **Drag to remove or keep**: drag an app off the dock to remove it, or a running one across the divider to keep it.
- **Scroll to cycle**: the wheel over a running app moves through its windows.
- **Room of its own**: with visibility `always`, tiled and maximized windows stop short of the dock.
- **Out of the way**: with visibility `floating`, the dock stays out on floating workspaces, tucking under windows that overlap it, and hides on tiled and scrolling ones until the pointer reaches the edge.
- **Right-click menus**: an app's menu lists its windows and its quick actions, and can minimize it.
- **Even icons**: icons drawn larger or smaller than the rest are evened out.

It also keeps what the built-in dock does: pins, drag to reorder, drag the apps button to move the dock to another edge, minimized windows (Super+M), and a grid of every app.

## Install

```bash
omarchy plugin add https://github.com/Sojiroh/omarchy-macos-dock.git --enable
omarchy plugin disable omarchy.dock    # the built-in dock, or you get both
```

Turn the built-in dock off with `omarchy plugin disable`, not with `omarchy dock visibility off`: Omarchy stops minimizing windows while that says off. Minimizing from this dock's card or menu does not depend on it. If this dock does not show up, run `omarchy restart shell`.

## The bar button

Enabling the plugin puts a dock button on the bar. A click opens a card with the dock's settings: visibility, position, background, magnification with its size, icon size, running indicators and the options. A right click opens the app grid.

```bash
omarchy bar move sojiroh.dock --after omarchy.monitor    # put it where you like
omarchy plugin enable sojiroh.dock right                 # add it after updating from 2.0
```

To open the card from the keyboard, bind it in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + D", "Dock settings", { panel = "sojiroh.dock" })
```

The button and the dock are one plugin, so `omarchy plugin disable sojiroh.dock` takes both away. For the dock without the button, take the `sojiroh.dock` entry out of `bar.layout` in `~/.config/omarchy/shell.json` and add `{"id": "sojiroh.dock"}` to its `plugins` list instead.

## Settings

The bar button's card holds the settings, and a right click on the apps button or on a divider opens the same choices, all but magnification, in a menu. From a terminal:

```bash
omarchy-shell sojiroh.dock set visibility floating    # always | floating | first-app | hidden
omarchy-shell sojiroh.dock set background glassy      # auto | glassy | none
omarchy-shell sojiroh.dock set position bottom        # top | bottom | left | right
omarchy-shell sojiroh.dock set magnification 1.6      # 1 (off) to 2.5
omarchy-shell sojiroh.dock set iconSize 48            # 24 to 72
omarchy-shell sojiroh.dock set indicators dashes      # dots | dashes | single
omarchy-shell sojiroh.dock set livePreviews off       # any on/off setting below
omarchy-shell sojiroh.dock pin <desktop-id>
omarchy-shell sojiroh.dock unpin <desktop-id>
omarchy-shell sojiroh.dock get pinned                 # or any setting above
omarchy-shell sojiroh.dock apps                       # toggle the app grid
```

| Setting | Values | Default | What it does |
| --- | --- | --- | --- |
| `position` | `top` `bottom` `left` `right` | `bottom` | The screen edge the dock is on |
| `visibility` | `always` `floating` `first-app` `hidden` | `always` | When the dock is out |
| `background` | `auto` `glassy` `none` | `glassy` | The shelf behind the icons |
| `magnification` | 1 (off) to 2.5 | `1.6` | How far icons grow under the pointer |
| `iconSize` | 24 to 72 | `36` | Icon size in px, before the font scale |
| `indicators` | `dots` `dashes` `single` | `dots` | How an app's windows are marked |
| `windowPreviews` | on, off | on | Window card on hover |
| `livePreviews` | on, off | on | Thumbnails in the card rather than a list |
| `dodgeWindows` | on, off | on | With `floating`, tuck under an overlapping window |
| `bounce` | on, off | on | Bounce on launch and for attention |
| `dragOffUnpin` | on, off | on | Dragging a pinned app off the dock removes it |
| `badges` | on, off | on | Notification, mail and attention badges |
| `opticalNormalize` | on, off | on | Even out how big icons look |
| `isolateWorkspace` | on, off | off | Running apps from this workspace only |
| `separateRunning` | on, off | on | Divider before running-only apps |
| `stacks` | on, off | on | Downloads and Trash |
| `scrollToCycle` | on, off | on | The wheel cycles an app's windows |
| `clickActiveMinimizes` | on, off | off | A click on the focused app minimizes its only window |
| `pinned` | list of desktop ids | Omarchy's usual apps | The apps kept in the dock, set with `pin` and `unpin` |

Settings are kept in `~/.config/omarchy/macos-dock.json` and apply as soon as the file changes, so it can be edited by hand or copied between machines. Anything not in it uses the default:

```json
{
  "position": "bottom",
  "visibility": "always",
  "background": "glassy",
  "magnification": 1.6,
  "iconSize": 48,
  "indicators": "dashes",
  "livePreviews": false,
  "pinned": ["folio", "omarchy-browser", "omarchy-terminal"]
}
```

`omarchy dock ...` and Appearance > Dock in the Omarchy menu belong to the built-in dock and do not reach this one.

## The Apps shortcut

Super+Alt+Space and the Apps row of the Omarchy menu open the built-in dock's app grid, which is not there while that dock is off. To point them at this dock's grid, add to `~/.config/hypr/bindings.lua`:

```lua
o.rebind("SUPER + ALT + SPACE", "Apps", { ipc = "sojiroh.dock.apps" })
```

and inside the braces of `~/.config/omarchy/extensions/omarchy-menu.jsonc` (the whole row, since an override that names only the action loses the icon, the label and the app search):

```jsonc
"apps": {"icon":"󰀻","label":"Apps","aliases":["app","applications"],"provider":"apps","action":"omarchy-shell sojiroh.dock apps"},
```

## Update and remove

```bash
omarchy plugin update sojiroh.dock
omarchy restart shell

omarchy plugin remove sojiroh.dock
omarchy plugin enable omarchy.dock     # the built-in dock back
```

Removing leaves `~/.config/omarchy/macos-dock.json` and the dock's state folder, `~/.local/state/omarchy/sojiroh.dock/`, behind; delete them too if you are not coming back.

## What it still needs

The Omarchy shell and its plugin kit (`qs.Commons`, `qs.Ui`) for the theme, fonts and menu rows, and Omarchy's commands for launching apps, workspace layouts and minimizing. It reads nothing of the built-in dock's. Made on Omarchy 4.6.1.

Evening out icon sizes needs `python3`, and `rsvg-convert` for SVG icons, which are left as they are without it. Downloads and Trash use `gio` and `xdg-open`. Live thumbnails use Hyprland's screencopy. The dock's state and caches live in `~/.local/state/omarchy/sojiroh.dock/`.

After editing the plugin's files, run `omarchy restart shell`: the shell does not pick up changed plugin code on its own.

## Merging a newer official dock

The `upstream` branch holds the untouched Omarchy files this dock grew from: the built-in dock and the app library. To bring in what Omarchy has changed since, work in a separate clone, not in the installed plugin folder, which the shell watches:

```bash
git clone https://github.com/Sojiroh/omarchy-macos-dock.git && cd omarchy-macos-dock
git switch upstream
cp -a /usr/share/omarchy/shell/plugins/dock/. .
cp /usr/share/omarchy/shell/services/{AppLibrary.qml,AppSearch.js,desktop-entries.sh} .
git add -A && git commit -m "Import the dock from Omarchy <version>"
git switch master
git merge upstream
```

Resolve any conflicts, keep this plugin's `manifest.json`, and push. Then `omarchy plugin update sojiroh.dock` and `omarchy restart shell` on each machine.

## Credits

The window previews, running indicators, badges, Downloads and Trash (with the SVG icon templates under `icons/`), optical icon sizing (`icons/optical-scales.py`) and the other behaviours added in version 2.2 come from Dandiccf's [Enhanced Dock](https://github.com/Dandiccf/omarchy-dock), MIT licensed.

## License

MIT, as Omarchy. See [LICENSE](LICENSE).
