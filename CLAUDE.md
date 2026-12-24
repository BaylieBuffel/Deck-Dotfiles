# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Minimal Hyprland + Quickshell desktop for a Steam Deck running CachyOS (it replaced the Caelestia shell). There is no build step and no test suite.

## Live config: edit in place

Edit config files in this repo directly, since they are symlinked into the live config. `install.sh` creates the links (backing up anything already there as `*.bak-<timestamp>`, never deleting):

| Repo path | Linked to |
|---|---|
| `hypr/*.lua` (each file separately) | `~/.config/hypr/` |
| `quickshell/minimal/` (whole dir) | `~/.config/quickshell/minimal` |
| `fastfetch/` (whole dir) | `~/.config/fastfetch` |
| `fetch/` (whole dir; for the AUR `fetch-git`, which `install.sh` doesn't install) | `~/.config/fetch` |
| `luciole/config.toml` | `~/.config/luciole/config.toml` |
| `gtk/gtk3.css`, `gtk/gtk4.css` | `~/.config/gtk-3.0/gtk.css`, `~/.config/gtk-4.0/gtk.css` |
| `browser/user.js`, `browser/userChrome.css` | the default Firefox/LibreWolf profile (by `browser/setup.sh`) |
| `browser/sidebery.json` | `/usr/lib/mozilla/managed-storage/{3c078156-979c-498b-8990-85f7987dd929}.json` |
| `scripts/wallcolors`, `scripts/btagent`, `scripts/steamradial`, `scripts/vkeys`, `scripts/deckbuttons`, `scripts/screenshot`, `scripts/spotifyctl` | `~/.local/bin/` |

Consequences: a new QML file in `quickshell/minimal/` is live immediately, but a new `hypr/*.lua` file needs `./install.sh` re-run, and a new script needs its own `link` line added to `install.sh`. A new runtime dependency belongs in the `PKGS` array in `install.sh` (pacman packages).

Exception: `scripts/qs-rebuild` is copied (root-owned) to `/usr/local/bin/qs-rebuild`, because the pacman hook `/etc/pacman.d/hooks/quickshell-rebuild.hook` runs it as root after any `qt6-base` or `quickshell` upgrade. Rerun `./install.sh` after editing it. When the Qt version Quickshell was built against differs from the installed `qt6-base`, it builds Arch's quickshell PKGBUILD (in `~/.local/src/quickshell-pkg`, pkgrel `N.99`) as the user in a background `qs-rebuild` systemd unit, installs it and sends a notification. Logs: `journalctl -u qs-rebuild`; by hand: `qs-rebuild` / `qs-rebuild --check`.

`install.sh` is idempotent and is the full setup: installs missing packages, links files, clones the Womier SK80 keyboard driver to `~/.local/src/womier-sk80` and installs its udev rule, runs `remove-caelestia.sh` if Caelestia is still present, then reloads Hyprland and restarts Quickshell.

## Applying and checking changes

- Hyprland: `hyprctl reload` (Lua errors show up in `hyprctl` / Hyprland's notification).
- Quickshell: `pkill -x qs; qs -c minimal` (bound to SUPER+SHIFT+R). Run `qs -c minimal` in a terminal to see QML errors and `console.log` output.
- Quickshell IPC, handy for testing popups without keybinds: `qs -c minimal ipc call <target> <fn>`. Targets: `menu`, `keybinds`, `clipboard`, `wallpaper` (also `set <path>`, `random`, `get`), `bluetooth` (also `power`, `connect <name>`), `media` (`playPause`, `nextTrack`, `previousTrack`), `spotify` (also `resume`), `audio`, `notifications` (also `dnd`, `clearAll`), `brightness` (only `set <percent>`, `get`), `screenshot`, `quick`, `deck`, `wifi`, `keyboard`. Don't name an IPC function `next` or `previous`: that breaks Quickshell's IPC entirely.
- Theme from a wallpaper by hand: `wallcolors [IMAGE]`.
- Stuck in the `keyrecord` submap (keybinds menu crashed mid-recording): SUPER+SHIFT+Escape.

## Hyprland config is Lua, not hyprlang

`hypr/hyprland.lua` only `require`s the section files (`monitors`, `env`, `autostart`, `looks`, `input`, `keys`, `rules`). Everything uses Hyprland's Lua API (`hl.config`, `hl.bind`, `hl.dsp.*`, `hl.window_rule`, `hl.on("hyprland.start", …)`), with type stubs from `/usr/share/hypr/stubs` (see `hypr/.luarc.json`). `programs.lua` is a shared module returning program names, required by `keys.lua`.

In `keys.lua`, every bind goes through the local `bind(keys, description, dispatcher, opts)` helper and needs a unique description: the keybinds menu (SUPER+/, `KeybindsMenu.qml`) lists binds by description from `hyprctl binds -j`. Its changes live in `~/.local/state/keybinds/overrides.lua`, which `keys.lua` reads: `keys[description] = { keys, cmd, off }` changes, replaces (with a shell command) or turns off a built-in bind, and `custom = { { desc, keys, cmd } }` are binds added in the menu. `overrides.json` is the menu's own copy, with each bind's default keys. Renaming a description orphans its override. While recording keys the menu switches Hyprland to the empty `keyrecord` submap so keys reach it instead of running binds.

Deck-specific: the built-in panel `eDP-1` is portrait and rotated with `transform = 3`; the touchscreen uses the same transform in `input.lua`. Blur and shadows are off to save battery.

The desktop PC has its own variant (github.com/BaylieBuffel/Desktop-Dotfiles). Left out here on purpose when syncing from it: monitor layout, case fan and DDC monitor brightness (`monbright`, the OpenRGB server), flat mouse acceleration, LibreWolf as default browser, qt6ct, Deskflow autostart (on the Deck its Decky plugin starts the client; the app's own client fails under Hyprland), and fastfetch's `hideType` (the Deck's only GPU is integrated).

## Wallpaper-driven theming (spans several files)

1. Quickshell (`shell.qml`) draws the wallpaper itself (`Wallpaper.qml`, Background layer; no hyprpaper/swww), with the background audio visualizer on top of it. Images come from `$QS_WALLPAPER_DIR` or `~/Pictures/Wallpapers`; the choice is saved in `~/.local/state/quickshell-minimal/wallpaper` and restored at startup.
2. On every wallpaper change (and at startup) `shell.qml` runs `~/.local/bin/wallcolors <path>` detached.
3. `wallcolors` (Python) gets a Material You palette from `matugen` and writes to `~/.local/state/wallcolors/`:
   - `colors.json` is watched live by `shell.qml` (`FileView`) and becomes the shell theme;
   - `kitty.conf` is included from the user's kitty.conf, and kitty is reloaded with SIGUSR1;
   - `hypr.lua` is `dofile`d by `hypr/looks.lua` for border colours, then `hyprctl reload`;
   - the accent is also sent to the mouse via OpenRGB and the SK80 keyboard via `sk80ctl`;
   - app themes: `gtk3.css`/`gtk4.css` (imported by `gtk/*.css`, read when an app starts), `firefox.css` and `userContent.css` (read when the browser starts), and outside that folder `~/.config/luciole/colors.toml` (picked up live).
   It holds a file lock so rapid wallpaper changes queue up, and only rewrites files whose content changed.
4. Every consumer has a Catppuccin Mocha fallback for when the generated files don't exist yet; keep those fallbacks when changing colour handling.

## Square corners

Nothing is rounded: `rounding = 0` in `hypr/looks.lua`, `radius: 0` in the QML files, `border-radius: 0` in `gtk/*.css` and `browser/*.css`, `corner_radius_scale = 0.0` in `luciole/config.toml`. Keep new UI square. Exception: `RadialMenu.qml` is a wheel. (Qt apps use Breeze, which rounds its own corners.)


## Dark theme for apps

`install.sh` sets the freedesktop colour-scheme to `prefer-dark` (gsettings, served to apps by `xdg-desktop-portal-gtk`), GTK 3 to `adw-gtk3-dark`, icons to Papirus-Dark, the cursor to Bibata-Modern-Ice, and Qt to KDE's platform theme (`QT_QPA_PLATFORMTHEME=kde` in `env.lua`), which takes colours from `~/.config/kdeglobals` (Breeze Dark only if no colour scheme is set there), so Qt apps do not follow the wallpaper. Plasma's GTK settings sync can rewrite `~/.config/gtk-*/` (the theme name, `gtk.css`) in a Plasma session; rerun `./install.sh` and check `git diff gtk/` if GTK apps lose their colours. Gotcha: Steam's Game Mode session leaves `XDG_DESKTOP_PORTAL_DIR=""` in the systemd user env, which hides every portal backend; `autostart.lua` unsets it and restarts the portal. Check with `gdbus call --session -d org.freedesktop.portal.Desktop -o /org/freedesktop/portal/desktop -m org.freedesktop.portal.Settings.ReadOne org.freedesktop.appearance color-scheme` (1 = dark).

## File manager

Luciole (`programs.lua`, SUPER+E's `files`; from noctalia-dev, not the font of that name). `luciole/config.toml` is the base; its Settings window saves to `~/.config/luciole/settings.toml`, which wins and isn't in the repo. Check edits with `luciole config validate luciole/config.toml`.


## Browser (Firefox / LibreWolf)

Tabs are in the Sidebery extension's sidebar and the top tab strip is hidden. `browser/setup.sh` (run by `install.sh`; rerun it after creating a profile) links the files into each browser's default profile, but only once Sidebery is installed there (otherwise no tabs would be visible). All changes need a browser restart.
- `userChrome.css`: the browser window. It `@import`s `wallcolors.css` (the generated `firefox.css`).
- `userContent.css`: Sidebery's look (its `--s-*` and `--tabs-*` variables) and the new tab page. `@import` doesn't work in this file, so the profile links to the copy `wallcolors` writes with the colours on top: run `wallcolors` after editing it.
- `sidebery.json`: Sidebery's settings, read through `storage.managed`. They win over its own settings page, so change them here; settings not listed stay editable there. Don't put it in `~/.librewolf` or `~/.mozilla`: creating those can make the browser look for its profiles there.
- `user.js` reopens Sidebery at each start through `sidebar.backupState`. If the sidebar is closed there are no tabs in sight: Ctrl+E (Sidebery's default) toggles it.


## Default editor

nvim, set in three places: `EDITOR`/`VISUAL` in `hypr/env.lua` (imported into the systemd user env by `autostart.lua`), fish universal variables (set by `install.sh`, for shells outside Hyprland), and a `/usr/local/bin/vi` link to nvim for programs that run `vi` directly.

## Quickshell structure

`shell.qml` is the `ShellRoot` and owns all shared state: the palette, wallpaper, the active MPRIS player, and a single `popup`/`popupScreen` pair (only one popup is open at a time). Per screen (`Variants` over `Quickshell.screens`) it creates the bar plus each popup component (`StartMenu`, `WallpaperPicker`, `ClipboardMenu`, `TrayMenu`, `BluetoothMenu`, `MediaPanel`, `SpotifyMenu`, `AudioMenu`, `NotificationPanel`, `ScreenshotMenu`, `QuickMenu`, `DeckMenu`, `WifiMenu`). Each popup is a `PanelWindow` that receives `theme: root` (colours, font, helpers like `fileUrl`) and `bar`, uses `HyprlandFocusGrab` to close on outside clicks, and emits `closeRequested()` instead of changing state itself. Follow that pattern for new popups and add an `IpcHandler` in `shell.qml` if it needs a keybind.

Helper processes started by `shell.qml`:
- `btagent` (Python, python-gobject): BlueZ "NoInputNoOutput" default pairing agent, since Quickshell can start pairings but can't answer them. Restarted after 5 s if it exits, and dies with its parent via `PR_SET_PDEATHSIG`. It only authorises services for trusted devices; `BluetoothMenu` marks a device trusted before pairing.
- `steamradial` (Python, python-websockets): Steam only draws Steam Input radial menus inside games and Big Picture, so with the desktop layout they work but are invisible. This hooks the menu class in Steam's UI through its local debugging port (127.0.0.1:8080, open because Decky Loader creates `~/.steam/steam/.cef-enable-remote-debugging`) and prints the menu state as JSON lines; `RadialMenu.qml` draws it, click-through. It only reports, Steam still handles the input. A Steam update can break it (look for `steamradial: attached to Steam` in the `qs -c minimal` output); touch menus and hotbars aren't drawn. It also takes over Steam's desktop keyboard: it hides the keyboard window Steam asks its UI for (Steam+X) and reports `{"keyboard": true}`, which toggles `OnScreenKeyboard` (`steamradial: took over Steam's keyboard` in the output). Steam's own keyboard comes back when the script stops; games and Big Picture keep theirs.
- `vkeys` (Python, python-evdev): the virtual keyboard device (`/dev/uinput`) the on-screen keyboard types with; takes `1 KEY_A`, `0 KEY_A` and `reset` lines on stdin.
- `deckbuttons` (Python): prints `quick`, `l1` and `r1` when the Deck's "..." button and bumpers are pressed, read from the controller's hidraw reports (Steam doesn't pass "..." to the desktop). It only listens. `quick` is left out while Big Picture or a game started by Steam has focus, since Steam opens its own menu there.
- `cava -p cava.conf`, only while music plays, feeding `Visualizer.qml` (14 bars, values 0 to 100 separated by `;`).
- A second `cava -p cava-bg.conf` (stereo, 64 bars = 32 per channel, 60 fps), also only while music plays, feeding `BackgroundVisualizer.qml`: drawn inside `Wallpaper.qml` on top of the image (so behind every window), flush with the bottom and side edges, 30% of the screen tall, in the accent colour at 55% opacity, fading in and out with playback. Left half = left channel, right half = right channel; cava puts the bass in the centre, so `level()` reverses each half to put the bass at the screen edges and the highs in the middle.
- `cliphist` for `ClipboardMenu` (Hyprland's autostart runs `wl-paste --watch cliphist store`).

On-screen keyboard (`OnScreenKeyboard.qml`; Steam+X, SUPER+K, quick access tile): not one of the popups but its own `keyboardScreen` state, so it can stay open while typing in them. It never takes focus and reserves its height, so windows move up. Every popup's `HyprlandFocusGrab` must list `bar.keyboard`, or tapping a key closes the popup, and tall popups limit their height with `theme.popupRoom(screen)`. Labels are for the US layout. Modifiers are only sent around the keys they apply to, because a held Super would turn a trackpad click on a key into the "Drag window" bind.

Notifications: `shell.qml` holds the `NotificationServer`, so Quickshell is the desktop's notification daemon (don't install mako/dunst). Every notification stays in `trackedNotifications` as the history until dismissed or closed by its app (max 100, lost when Quickshell restarts); `toastIds` are the ones also shown as popups by `NotificationPopups`. Both views draw `NotificationCard`. Do not disturb only lets urgent ones pop up and is saved in `~/.local/state/quickshell-minimal/dnd`. `expireTimeout` is in milliseconds, although Quickshell's docs say seconds.

Brightness: percentages use brightnessctl's `-e4` curve in both `shell.qml` and `keys.lua`; keep them the same. The slider in `QuickMenu` follows the sysfs file, so key presses show up too.

Quick access menu (`QuickMenu`, SUPER+A): tiles for Wi-Fi, Bluetooth, power profile, do not disturb, night light and screenshots, wallpapers, brightness and volume sliders (the volume arrow opens `AudioMenu`), and power buttons (all but Sleep ask for a second tap). Night light is `hyprsunset`, run by `shell.qml`; its tile only shows when that is installed. Sliders use `LevelSlider`. The Wi-Fi tile opens `WifiMenu` (Quickshell.Networking on NetworkManager), which scans only while open; a new network that fails to connect is forgotten again, because NetworkManager saves it before trying. WPA/WPA2/WPA3 passwords and open networks only, no enterprise or hidden ones.

Game Mode style menu (`DeckMenu`; the "..." button, SUPER+SHIFT+A): right-hand panel with tabs for notifications, settings, performance and music. It is moved through with keys, which the Steam desktop layout sends for the D-pad (arrows), A (Return) and B (Escape); L1/R1 come from `deckbuttons`. New rows should be a `SwitchRow` or `SliderRow` (both `BaseRow`), so the D-pad can reach them. TDP, GPU clock and CPU boost go through `steamosctl` (no root needed) and are hidden when SteamOS Manager isn't running. Don't name a QML property `on` + capital letter: QML takes it for a signal handler.

Spotify: the bar's Spotify button opens `SpotifyMenu` (recently played, playlists, search); the play button next to it, shown while there is no MPRIS player, resumes. `SpotifyMenu` and the music tab of `DeckMenu` also show and control what plays on any device of the account (phone, desktop), through the shared `SpotifyRemote` (`theme.spotify`), which polls `spotifyctl player` while either is open; picked songs play on the highlighted device chip (the one playing now, else this one), and picking another device moves playing music there. All of it runs `scripts/spotifyctl` (Web API, PKCE login with the user's own client ID, saved in `~/.local/state/spotifyctl/auth.json`; never commit it), where the device `local` is the local `spotifyd`, found by its device name. Logins last about 180 days; the menu then shows its setup page again. Songs are played inside their playlist or album so music continues after them.

Screenshots: `scripts/screenshot region|window|screen [DELAY]` (grim, slurp) saves to `~/Pictures/Screenshots`, copies, and sends a notification whose buttons it waits for (Edit opens satty). `ScreenshotMenu` just runs it. The layer rule in `hypr/rules.lua` turns off fade-outs that would otherwise end up in the picture.

`StartMenu` sorts apps by launch count, stored via `Quickshell.statePath("app-usage.json")`. App icons use the `QS_ICON_THEME` env var set in `hypr/env.lua`.
