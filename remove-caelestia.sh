#!/usr/bin/env bash
# Removes Caelestia shell. Nothing is deleted: every file is moved into
# ~/caelestia-backup-<timestamp>, so `rm -rf` that folder once you're sure.
set -euo pipefail

say() { printf '\e[1;34m::\e[0m %s\n' "$*"; }
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
BAK="$HOME/caelestia-backup-$(date +%Y%m%d-%H%M%S)"

# Services (cliphist.service ran caelestia's clipboard script; Hyprland now runs cliphist itself)
UNITS=(caelestia-shell.service caelestia-update-checker.timer caelestia-update-checker.service cliphist.service)
for u in "${UNITS[@]}"; do
    systemctl --user disable --now "$u" &>/dev/null || true
done
pkill -f "quickshell/caelestia" 2>/dev/null || true

stash() {  # move a path into the backup, keeping its location relative to $HOME
    local p="$1"
    [[ -e "$p" || -L "$p" ]] || return 0
    local rel="${p#"$HOME"/}"
    mkdir -p "$BAK/$(dirname "$rel")"
    mv "$p" "$BAK/$rel"
    say "Moved ~/$rel"
}

for u in "${UNITS[@]}"; do stash "$CFG/systemd/user/$u"; done
systemctl --user daemon-reload

stash "$CFG/environment.d/caelestia.conf"
stash "$CFG/quickshell/caelestia"
stash "$CFG/caelestia"
stash "$HOME/.local/lib/caelestia"
stash "$HOME/.local/share/caelestia"
stash "$HOME/.local/state/caelestia"
stash "$HOME/.cache/caelestia"
stash "$HOME/.local/lib/qt6/qml/Caelestia"
stash "$HOME/.local/lib/qt6/qml/M3Shapes"
for f in "$HOME"/.local/bin/caelestia*; do stash "$f"; done

# Fish config: drop the two lines that read Caelestia files
FISH="$CFG/fish/config.fish"
if [[ -f "$FISH" ]] && grep -q caelestia "$FISH"; then
    mkdir -p "$BAK/.config/fish"
    cp "$FISH" "$BAK/.config/fish/config.fish"
    sed -i '/cat ~\/.cache\/caelestia\/terminal-sequences/d; /source ~\/.config\/caelestia\/user-config.fish/d' "$FISH"
    say "Removed Caelestia lines from $FISH (original in backup)"
fi

# QML2_IMPORT_PATH etc. stay set in the current session until you log out
say "Caelestia removed. Backup: $BAK"
say "Log out and back in to clear its environment variables."
