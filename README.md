# macOS Dock for Omarchy

A dock for the [Omarchy](https://github.com/omacom/omarchy) shell that behaves like the one in macOS. It started as a fork of Omarchy's built-in dock and now stands apart from it: its own settings, its own app library, its own layers and its own commands. The two share nothing, so either can be on without the other.

- **Magnification**: icons grow under the pointer and push their neighbours apart.
- **Running dots**: a dot under every app that has a window.
- **Name labels**: the app's name appears by its icon on hover.
- **Launch bounce**: an app that is starting bounces until its window shows up.
- **Divider**: pinned apps come first, then a line, then apps that are only there while they run.
- **Room of its own**: with visibility `always`, tiled and maximized windows stop short of the dock.

It also keeps what the built-in dock does: pins, drag to reorder, drag the apps button to move the dock to another edge, minimized windows (Super+M), right-click menus, and a grid of every app.

## Install

```bash
omarchy plugin add https://github.com/Sojiroh/omarchy-macos-dock.git --enable
omarchy plugin disable omarchy.dock    # the built-in dock, or you get both
```

Turn the built-in dock off with `omarchy plugin disable`, not with `omarchy dock visibility off`: Omarchy stops minimizing windows while that says off. If this dock does not show up, run `omarchy restart shell`.

## The bar button

Enabling the plugin puts a dock button on the bar. A click opens a card with the dock's settings: visibility, position, background, and magnification with its size. A right click opens the app grid.

```bash
omarchy bar move sojiroh.dock --after omarchy.monitor    # put it where you like
omarchy plugin enable sojiroh.dock right                 # add it after updating from 2.0
```

To open the card from the keyboard, bind it in `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + CTRL + D", "Dock settings", { panel = "sojiroh.dock" })
```

The button and the dock are one plugin, so `omarchy plugin disable sojiroh.dock` takes both away. For the dock without the button, take the `sojiroh.dock` entry out of `bar.layout` in `~/.config/omarchy/shell.json` and add `{"id": "sojiroh.dock"}` to its `plugins` list instead.

## Settings

The bar button's card, or a right-click on the dock's apps button, covers position, visibility and background. The same and more from a terminal:

```bash
omarchy-shell sojiroh.dock set visibility hidden      # always | first-app | hidden
omarchy-shell sojiroh.dock set background glassy      # auto | glassy | none
omarchy-shell sojiroh.dock set position bottom        # top | bottom | left | right
omarchy-shell sojiroh.dock set magnification 1.6      # 1 (off) to 2.5
omarchy-shell sojiroh.dock pin <desktop-id>
omarchy-shell sojiroh.dock unpin <desktop-id>
omarchy-shell sojiroh.dock get pinned                 # or any setting above
omarchy-shell sojiroh.dock apps                       # toggle the app grid
```

Settings are kept in `~/.config/omarchy/macos-dock.json` and apply as soon as the file changes, so it can be edited by hand or copied between machines. Anything not in it uses the default:

```json
{
  "position": "bottom",
  "visibility": "always",
  "background": "glassy",
  "magnification": 1.6,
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

Removing leaves `~/.config/omarchy/macos-dock.json` behind; delete it too if you are not coming back.

## What it still needs

The Omarchy shell and its plugin kit (`qs.Commons`, `qs.Ui`) for the theme, fonts and menu rows, and Omarchy's commands for launching apps, workspace layouts and minimizing. It reads nothing of the built-in dock's. Made on Omarchy 4.6.1.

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

## License

MIT, as Omarchy. See [LICENSE](LICENSE).
