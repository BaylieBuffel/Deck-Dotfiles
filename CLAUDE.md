# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Minimal Hyprland + Quickshell desktop for a Steam Deck running CachyOS (it replaced the Caelestia shell). There is no build step and no test suite.

## Live config: edit in place

Edit config files in this repo directly, since they are symlinked into the live config. `install.sh` creates the links (backing up anything already there as `*.bak-<timestamp>`, never deleting):

| Repo path | Linked to |
|---|---|
| `hypr/*.lua` (each file separately) | `~/.config/hypr/` |
| `quickshell/minimal/` (whole dir) | `~/.config/quickshell/minimal` |
| `scripts/wallcolors`, `scripts/btagent`, `scripts/steamradial`, `scripts/screenshot` | `~/.local/bin/` |

Consequences: a new QML file in `quickshell/minimal/` is live immediately, but a new `hypr/*.lua` file needs `./install.sh` re-run, and a new script needs its own `link` line added to `install.sh`. A new runtime dependency belongs in the `PKGS` array in `install.sh` (pacman packages).

Exception: `scripts/qs-rebuild` is copied (root-owned) to `/usr/local/bin/qs-rebuild`, because the pacman hook `/etc/pacman.d/hooks/quickshell-rebuild.hook` runs it as root after any `qt6-base` or `quickshell` upgrade. Rerun `./install.sh` after editing it. When the Qt version Quickshell was built against differs from the installed `qt6-base`, it builds Arch's quickshell PKGBUILD (in `~/.local/src/quickshell-pkg`, pkgrel `N.99`) as the user in a background `qs-rebuild` systemd unit, installs it and sends a notification. Logs: `journalctl -u qs-rebuild`; by hand: `qs-rebuild` / `qs-rebuild --check`.

`install.sh` is idempotent and is the full setup: installs missing packages, links files, clones the Womier SK80 keyboard driver to `~/.local/src/womier-sk80` and installs its udev rule, runs `remove-caelestia.sh` if Caelestia is still present, then reloads Hyprland and restarts Quickshell.

## Applying and checking changes

- Hyprland: `hyprctl reload` (Lua errors show up in `hyprctl` / Hyprland's notification).
- Quickshell: `pkill -x qs; qs -c minimal` (bound to SUPER+SHIFT+R). Run `qs -c minimal` in a terminal to see QML errors and `console.log` output.
- Quickshell IPC, handy for testing popups without keybinds: `qs -c minimal ipc call <target> <fn>`. Targets: `menu`, `keybinds`, `clipboard`, `wallpaper` (also `set <path>`, `random`, `get`), `bluetooth` (also `power`, `connect <name>`), `media` (`playPause`, `nextTrack`, `previousTrack`), `audio`, `notifications` (also `dnd`, `clearAll`), `brightness` (only `set <percent>`, `get`), `screenshot`, `quick`, `wifi`. Don't name an IPC function `next` or `previous`: that breaks Quickshell's IPC entirely.
- Theme from a wallpaper by hand: `wallcolors [IMAGE]`.
- Stuck in the `keyrecord` submap (keybinds menu crashed mid-recording): SUPER+SHIFT+Escape.

## Hyprland config is Lua, not hyprlang

`hypr/hyprland.lua` only `require`s the section files (`monitors`, `env`, `autostart`, `looks`, `input`, `keys`, `rules`). Everything uses Hyprland's Lua API (`hl.config`, `hl.bind`, `hl.dsp.*`, `hl.window_rule`, `hl.on("hyprland.start", …)`), with type stubs from `/usr/share/hypr/stubs` (see `hypr/.luarc.json`). `programs.lua` is a shared module returning program names, required by `keys.lua`.

In `keys.lua`, every bind goes through the local `bind(keys, description, dispatcher, opts)` helper and needs a unique description: the keybinds menu (SUPER+/, `KeybindsMenu.qml`) lists binds by description from `hyprctl binds -j`. Its changes live in `~/.local/state/keybinds/overrides.lua`, which `keys.lua` reads: `keys[description] = { keys, cmd, off }` changes, replaces (with a shell command) or turns off a built-in bind, and `custom = { { desc, keys, cmd } }` are binds added in the menu. `overrides.json` is the menu's own copy, with each bind's default keys. Renaming a description orphans its override. While recording keys the menu switches Hyprland to the empty `keyrecord` submap so keys reach it instead of running binds.

Deck-specific: the built-in panel `eDP-1` is portrait and rotated with `transform = 3`; the touchscreen uses the same transform in `input.lua`. Blur and shadows are off to save battery.

## Wallpaper-driven theming (spans several files)

1. Quickshell (`shell.qml`) draws the wallpaper itself (`Wallpaper.qml`, Background layer; no hyprpaper/swww). Images come from `$QS_WALLPAPER_DIR` or `~/Pictures/Wallpapers`; the choice is saved in `~/.local/state/quickshell-minimal/wallpaper` and restored at startup.
2. On every wallpaper change (and at startup) `shell.qml` runs `~/.local/bin/wallcolors <path>` detached.
3. `wallcolors` (Python) gets a Material You palette from `matugen` and writes to `~/.local/state/wallcolors/`:
   - `colors.json` is watched live by `shell.qml` (`FileView`) and becomes the shell theme;
   - `kitty.conf` is included from the user's kitty.conf, and kitty is reloaded with SIGUSR1;
   - `hypr.lua` is `dofile`d by `hypr/looks.lua` for border colours, then `hyprctl reload`;
   - the accent is also sent to the mouse via OpenRGB and the SK80 keyboard via `sk80ctl`.
   It holds a file lock so rapid wallpaper changes queue up, and only rewrites files whose content changed.
4. Every consumer has a Catppuccin Mocha fallback for when the generated files don't exist yet; keep those fallbacks when changing colour handling.

## Dark theme for apps

`install.sh` sets the freedesktop colour-scheme to `prefer-dark` (gsettings, served to apps by `xdg-desktop-portal-gtk`), GTK 3 to `Breeze-Dark`, and Qt to KDE's platform theme (`QT_QPA_PLATFORMTHEME=kde` in `env.lua`), which takes colours from `~/.config/kdeglobals` (Breeze Dark only if no colour scheme is set there). Gotcha: Steam's Game Mode session leaves `XDG_DESKTOP_PORTAL_DIR=""` in the systemd user env, which hides every portal backend; `autostart.lua` unsets it and restarts the portal. Check with `gdbus call --session -d org.freedesktop.portal.Desktop -o /org/freedesktop/portal/desktop -m org.freedesktop.portal.Settings.ReadOne org.freedesktop.appearance color-scheme` (1 = dark).

## Default editor

nvim, set in three places: `EDITOR`/`VISUAL` in `hypr/env.lua` (imported into the systemd user env by `autostart.lua`), fish universal variables (set by `install.sh`, for shells outside Hyprland), and a `/usr/local/bin/vi` link to nvim for programs that run `vi` directly.

## Quickshell structure

`shell.qml` is the `ShellRoot` and owns all shared state: the palette, wallpaper, the active MPRIS player, and a single `popup`/`popupScreen` pair (only one popup is open at a time). Per screen (`Variants` over `Quickshell.screens`) it creates the bar plus each popup component (`StartMenu`, `WallpaperPicker`, `ClipboardMenu`, `TrayMenu`, `BluetoothMenu`, `MediaPanel`, `AudioMenu`, `NotificationPanel`, `ScreenshotMenu`, `QuickMenu`, `WifiMenu`). Each popup is a `PanelWindow` that receives `theme: root` (colours, font, helpers like `fileUrl`) and `bar`, uses `HyprlandFocusGrab` to close on outside clicks, and emits `closeRequested()` instead of changing state itself. Follow that pattern for new popups and add an `IpcHandler` in `shell.qml` if it needs a keybind.

Helper processes started by `shell.qml`:
- `btagent` (Python, python-gobject): BlueZ "NoInputNoOutput" default pairing agent, since Quickshell can start pairings but can't answer them. Restarted after 5 s if it exits, and dies with its parent via `PR_SET_PDEATHSIG`. It only authorises services for trusted devices; `BluetoothMenu` marks a device trusted before pairing.
- `steamradial` (Python, python-websockets): Steam only draws Steam Input radial menus inside games and Big Picture, so with the desktop layout they work but are invisible. This hooks the menu class in Steam's UI through its local debugging port (127.0.0.1:8080, open because Decky Loader creates `~/.steam/steam/.cef-enable-remote-debugging`) and prints the menu state as JSON lines; `RadialMenu.qml` draws it, click-through. It only reports, Steam still handles the input. A Steam update can break it (look for `steamradial: attached to Steam` in the `qs -c minimal` output); touch menus and hotbars aren't drawn.
- `cava -p cava.conf`, only while music plays, feeding `Visualizer.qml` (14 bars, values 0 to 100 separated by `;`).
- `cliphist` for `ClipboardMenu` (Hyprland's autostart runs `wl-paste --watch cliphist store`).

Notifications: `shell.qml` holds the `NotificationServer`, so Quickshell is the desktop's notification daemon (don't install mako/dunst). Every notification stays in `trackedNotifications` as the history until dismissed or closed by its app (max 100, lost when Quickshell restarts); `toastIds` are the ones also shown as popups by `NotificationPopups`. Both views draw `NotificationCard`. Do not disturb only lets urgent ones pop up and is saved in `~/.local/state/quickshell-minimal/dnd`. `expireTimeout` is in milliseconds, although Quickshell's docs say seconds.

Brightness: percentages use brightnessctl's `-e4` curve in both `shell.qml` and `keys.lua`; keep them the same. The slider in `QuickMenu` follows the sysfs file, so key presses show up too.

Quick access menu (`QuickMenu`, SUPER+A): tiles for Wi-Fi, Bluetooth, power profile, do not disturb, night light and screenshots, wallpapers, brightness and volume sliders (the volume arrow opens `AudioMenu`), and power buttons (all but Sleep ask for a second tap). Night light is `hyprsunset`, run by `shell.qml`; its tile only shows when that is installed. Sliders use `LevelSlider`. The Wi-Fi tile opens `WifiMenu` (Quickshell.Networking on NetworkManager), which scans only while open; a new network that fails to connect is forgotten again, because NetworkManager saves it before trying. WPA/WPA2/WPA3 passwords and open networks only, no enterprise or hidden ones.

Screenshots: `scripts/screenshot region|window|screen [DELAY]` (grim, slurp) saves to `~/Pictures/Screenshots`, copies, and sends a notification whose buttons it waits for (Edit opens satty). `ScreenshotMenu` just runs it. The layer rule in `hypr/rules.lua` turns off fade-outs that would otherwise end up in the picture.

`StartMenu` sorts apps by launch count, stored via `Quickshell.statePath("app-usage.json")`. App icons use the `QS_ICON_THEME` env var set in `hypr/env.lua`.
