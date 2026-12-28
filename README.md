# macOS Dock for Omarchy

A fork of the dock built into [Omarchy](https://github.com/omacom/omarchy) that behaves like the one in macOS. It replaces the built-in dock while it is enabled.

- **Magnification**: icons grow under the pointer and push their neighbours apart.
- **Running dots**: a dot under every app that has a window.
- **Name labels**: the app's name appears by its icon on hover.
- **Launch bounce**: an app that is starting bounces until its window shows up.
- **Divider**: pinned apps come first, then a line, then apps that are only there while they run.
- **Room of its own**: with visibility `always`, tiled and maximized windows stop short of the dock.

Everything else is the stock dock: pins, drag to reorder, minimize to the dock, the right-click menus and the app grid.

## Install

```bash
omarchy plugin add https://github.com/Sojiroh/omarchy-macos-dock.git --enable
```

This turns the built-in dock off and this one on. If the dock does not show up, run `omarchy restart shell`.

## Settings

The dock reads the same `dock` settings as the built-in one, so the usual commands apply:

```bash
omarchy dock visibility always     # always out, windows keep clear of it
omarchy dock visibility hidden     # auto-hide, shown at the screen edge
omarchy dock background glassy
omarchy dock position bottom
omarchy dock pin <desktop-id>
```

How far icons grow, how wide the lens reaches and how high a launching icon bounces are `maxZoom`, `magnifyReach` and `bounceHeight` at the top of `DockWindow.qml`. Run `omarchy restart shell` after editing the plugin's files.

## Update and remove

```bash
omarchy plugin update sojiroh.dock
omarchy restart shell

omarchy plugin remove sojiroh.dock   # back to the built-in dock
```

If the built-in dock does not come back after removing, run `omarchy plugin enable omarchy.dock`.

## Compatibility

Forked from the dock in Omarchy 4.6.1. The shell hands plugins neither its config nor its app library, so this dock reads `shell.json` itself and creates its own `AppLibrary` from the shell's `qs.services` module. An Omarchy update that changes those can break it; removing the plugin brings the built-in dock back.

## Merging a newer official dock

The `upstream` branch holds the untouched official dock this fork is based on. To bring in a newer one, work in a separate clone of this repo, not in the installed plugin folder, which the shell watches:

```bash
git clone https://github.com/Sojiroh/omarchy-macos-dock.git && cd omarchy-macos-dock
git switch upstream
cp -a /usr/share/omarchy/shell/plugins/dock/. .
git add -A && git commit -m "Import the dock from Omarchy <version>"
git switch master
git merge upstream
```

Resolve any conflicts (most will be in `DockWindow.qml`), keep this plugin's `manifest.json`, and push. Then `omarchy plugin update sojiroh.dock` and `omarchy restart shell` on each machine.

## License

MIT, as Omarchy. See [LICENSE](LICENSE).
