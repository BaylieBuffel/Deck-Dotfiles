#!/usr/bin/env bash
# Installs the minimal Hyprland + Quickshell config on a CachyOS Steam Deck.
# Existing files are backed up, never deleted. Configs are symlinked back to
# this repo, so editing the files here changes the live config.
set -euo pipefail

DOTS="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
STAMP="$(date +%Y%m%d-%H%M%S)"

say() { printf '\e[1;34m::\e[0m %s\n' "$*"; }

# 1. Packages (only the missing ones get installed)
PKGS=(quickshell kitty brightnessctl playerctl spotifyd wireplumber upower
      grim slurp wl-clipboard cliphist ttf-jetbrains-mono-nerd polkit-kde-agent
      matugen openrgb python-pyusb cava fastfetch
      bluez bluez-utils python-gobject python-websockets python-evdev
      neovim
      # screenshots (scripts/screenshot)
      libnotify satty jq xdg-user-dirs
      # quick access menu: Wi-Fi, power mode, night light
      networkmanager power-profiles-daemon hyprsunset
      # dark theme for apps (section "Dark theme" below)
      xdg-desktop-portal-gtk adw-gtk-theme breeze plasma-integration kconfig
      papirus-icon-theme bibata-cursor-theme
      # file manager (luciole/)
      luciole
      # to rebuild Quickshell after Qt upgrades (scripts/qs-rebuild)
      base-devel git cli11 cmake ninja qt6-shadertools spirv-tools vulkan-headers wayland-protocols)
MISSING=()
for p in "${PKGS[@]}"; do pacman -Qq "$p" &>/dev/null || MISSING+=("$p"); done
if ((${#MISSING[@]})); then
    say "Installing: ${MISSING[*]}"
    sudo pacman -S --needed --noconfirm "${MISSING[@]}"
else
    say "All packages already installed"
fi

# AUR: extest turns Steam Input's XTest mouse/keyboard events into uinput, so
# the Deck's controls work in Hyprland (autostart.lua preloads it into Steam).
if ! pacman -Qq extest &>/dev/null; then
    say "Installing extest from the AUR"
    paru -S --needed --noconfirm extest
fi

# 2. Link a file/dir from the repo into place, backing up whatever is there
link() {
    local src="$1" dst="$2"
    mkdir -p "$(dirname "$dst")"
    if [[ -L "$dst" && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
        say "Already linked: $dst"; return
    fi
    if [[ -e "$dst" || -L "$dst" ]]; then
        mv "$dst" "$dst.bak-$STAMP"
        say "Backed up $dst -> $dst.bak-$STAMP"
    fi
    ln -s "$src" "$dst"
    say "Linked $dst"
}

# Hyprland config is split into hypr/*.lua (hyprland.lua requires the rest)
for f in "$DOTS"/hypr/*.lua; do
    link "$f" "$CFG/hypr/$(basename "$f")"
done
link "$DOTS/quickshell/minimal"    "$CFG/quickshell/minimal"
link "$DOTS/fastfetch"             "$CFG/fastfetch"
link "$DOTS/fetch"                 "$CFG/fetch"   # config for fetch-git (AUR, not installed here)
link "$DOTS/luciole/config.toml"   "$CFG/luciole/config.toml"
link "$DOTS/scripts/wallcolors"     "$HOME/.local/bin/wallcolors"
link "$DOTS/scripts/btagent"        "$HOME/.local/bin/btagent"
link "$DOTS/scripts/steamradial"    "$HOME/.local/bin/steamradial"
link "$DOTS/scripts/vkeys"          "$HOME/.local/bin/vkeys"
link "$DOTS/scripts/deckbuttons"    "$HOME/.local/bin/deckbuttons"
link "$DOTS/scripts/screenshot"     "$HOME/.local/bin/screenshot"
link "$DOTS/scripts/spotifyctl"     "$HOME/.local/bin/spotifyctl"

# Terminal colours from the wallpaper (written by wallcolors)
KITTY_INC='include ~/.local/state/wallcolors/kitty.conf'
if [[ -f "$CFG/kitty/kitty.conf" ]] && ! grep -qxF "$KITTY_INC" "$CFG/kitty/kitty.conf"; then
    printf '\n# wallpaper colours (wallcolors)\n%s\n' "$KITTY_INC" >> "$CFG/kitty/kitty.conf"
    say "Added wallpaper colours to kitty.conf"
fi

# Dark theme for apps. GTK 4/libadwaita and portal-aware apps read the colour-scheme
# preference (gsettings, served by xdg-desktop-portal-gtk); GTK 3 gets
# adw-gtk3-dark, and both take their colours from the wallpaper (gtk/*.css, wallcolors); Qt uses the KDE platform theme (QT_QPA_PLATFORMTHEME=kde in hypr/env.lua), which
# reads its colours from kdeglobals. An existing colour scheme there is kept (the old
# Matugen one is dark); without one, Breeze Dark is applied.
gsettings set org.gnome.desktop.interface color-scheme prefer-dark
gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark
gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark
gsettings set org.gnome.desktop.interface cursor-theme Bibata-Modern-Ice
gsettings set org.gnome.desktop.interface cursor-size 24
for v in 3.0 4.0; do
    kwriteconfig6 --file "$CFG/gtk-$v/settings.ini" --group Settings --key gtk-application-prefer-dark-theme true
    kwriteconfig6 --file "$CFG/gtk-$v/settings.ini" --group Settings --key gtk-icon-theme-name Papirus-Dark
    kwriteconfig6 --file "$CFG/gtk-$v/settings.ini" --group Settings --key gtk-cursor-theme-name Bibata-Modern-Ice
    link "$DOTS/gtk/gtk${v%.0}.css" "$CFG/gtk-$v/gtk.css"
    link "$STATE/wallcolors/gtk${v%.0}.css" "$CFG/gtk-$v/wallcolors.css"
done
kwriteconfig6 --file "$CFG/gtk-3.0/settings.ini" --group Settings --key gtk-theme-name adw-gtk3-dark
SCHEME="$(kreadconfig6 --file kdeglobals --group General --key ColorScheme)"
if [[ -z "$SCHEME" ]] || ! [[ -f "$HOME/.local/share/color-schemes/$SCHEME.colors" || -f "/usr/share/color-schemes/$SCHEME.colors" ]]; then
    if ! plasma-apply-colorscheme BreezeDark >/dev/null 2>&1; then
        [[ -e "$CFG/kdeglobals" ]] && mv "$CFG/kdeglobals" "$CFG/kdeglobals.bak-$STAMP"
        cp /usr/share/color-schemes/BreezeDark.colors "$CFG/kdeglobals"
    fi
    say "Applied Breeze Dark colours for Qt apps"
fi
say "Dark theme set for GTK and Qt apps"

# Firefox / LibreWolf: tabs in Sidebery instead of on top, wallpaper colours. Sidebery reads its
# settings from the managed-storage file, which both browsers look for in /usr/lib/mozilla.
# (Not in ~/.librewolf or ~/.mozilla: creating those can make the browser look for its profiles there.)
SIDEBERY="/usr/lib/mozilla/managed-storage/{3c078156-979c-498b-8990-85f7987dd929}.json"
if [[ "$(readlink "$SIDEBERY" 2>/dev/null)" != "$DOTS/browser/sidebery.json" ]]; then
    sudo mkdir -p "$(dirname "$SIDEBERY")"
    sudo ln -sfn "$DOTS/browser/sidebery.json" "$SIDEBERY"
    say "Linked the Sidebery settings"
fi
"$DOTS/browser/setup.sh"
xdg-mime default dev.noctalia.luciole.desktop inode/directory

# Default editor: nvim. hypr/env.lua sets EDITOR/VISUAL for the Hyprland session; the fish
# universal variables cover shells started outside it (SSH, TTY, Plasma). Programs that
# ignore both run "vi", which Arch's vim package doesn't provide, so point that at nvim too.
if command -v fish &>/dev/null; then
    fish -c 'set -Ux EDITOR /usr/bin/nvim; set -Ux VISUAL /usr/bin/nvim'
fi
if ! command -v vi &>/dev/null; then
    sudo ln -s /usr/bin/nvim /usr/local/bin/vi
    say "Linked vi to nvim"
fi

# Steam start menu entry that preloads extest (same reason as in autostart.lua).
# Generated from the system entry, so rerunning picks up Steam's own changes.
STEAM_DESKTOP="$HOME/.local/share/applications/steam.desktop"
if [[ -f /usr/share/applications/steam.desktop ]]; then
    NEW_ENTRY="$(sed 's|^Exec=/usr/bin/steam|Exec=env LD_PRELOAD=/usr/lib/libextest.so /usr/bin/steam|' /usr/share/applications/steam.desktop)"
    if [[ "$(cat "$STEAM_DESKTOP" 2>/dev/null)" != "$NEW_ENTRY" ]]; then
        if [[ -e "$STEAM_DESKTOP" ]] && ! grep -q libextest "$STEAM_DESKTOP"; then
            mv "$STEAM_DESKTOP" "$STEAM_DESKTOP.bak-$STAMP"
        fi
        mkdir -p "$(dirname "$STEAM_DESKTOP")"
        printf '%s\n' "$NEW_ENTRY" > "$STEAM_DESKTOP"
        say "Wrote Steam start menu entry with extest"
    fi
fi

# Womier SK80 keyboard RGB: driver from github.com/BaylieBuffel/womier-sk80 + its udev rule
SK80="$HOME/.local/src/womier-sk80"
[[ -d "$SK80" ]] || git clone --depth 1 https://github.com/BaylieBuffel/womier-sk80 "$SK80"
link "$SK80/bin/sk80ctl" "$HOME/.local/bin/sk80ctl"
if ! cmp -s "$SK80/udev/99-womier-sk80.rules" /etc/udev/rules.d/99-womier-sk80.rules; then
    sudo install -Dm644 "$SK80/udev/99-womier-sk80.rules" /etc/udev/rules.d/99-womier-sk80.rules
    sudo udevadm control --reload-rules && sudo udevadm trigger --attr-match=idVendor=05ac
    say "Installed SK80 udev rule"
fi

# Rebuild Quickshell automatically after Qt upgrades (a Quickshell built against an older
# Qt can crash). Copied, not linked: the hook runs it as root, so it must be root-owned.
# Rerun install.sh after editing scripts/qs-rebuild.
QS_HOOK="[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = qt6-base
Target = quickshell

[Action]
Description = Checking whether Quickshell needs a rebuild for the new Qt...
When = PostTransaction
Exec = /usr/local/bin/qs-rebuild --hook $USER"
if ! cmp -s "$DOTS/scripts/qs-rebuild" /usr/local/bin/qs-rebuild \
   || [[ "$(cat /etc/pacman.d/hooks/quickshell-rebuild.hook 2>/dev/null)" != "$QS_HOOK" ]]; then
    sudo install -Dm755 "$DOTS/scripts/qs-rebuild" /usr/local/bin/qs-rebuild
    printf '%s\n' "$QS_HOOK" | sudo install -Dm644 /dev/stdin /etc/pacman.d/hooks/quickshell-rebuild.hook
    say "Installed Quickshell rebuild hook"
fi

# 3. Remove Caelestia if it's still around
if [[ -d "$CFG/quickshell/caelestia" ]] || systemctl --user cat caelestia-shell.service &>/dev/null; then
    "$DOTS/remove-caelestia.sh"
fi

# 4. Apply now if we're inside Hyprland
if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hyprctl reload >/dev/null && say "Reloaded Hyprland"
    pkill -x qs 2>/dev/null || true
    setsid -f qs -c minimal >/dev/null 2>&1
    say "Started Quickshell"
fi

say "Done. SUPER+Return terminal, SUPER+R launcher, SUPER+Space start menu, SUPER+Q close, SUPER+C Claude, SUPER+SHIFT+V clipboard (Quickshell), SUPER+SHIFT+W wallpaper, SUPER+SHIFT+R restart bar, SUPER+/ keybinds."
