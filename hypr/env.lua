---- ENV ----
hl.env("HYPRCURSOR_THEME", "Bibata-Modern-Ice")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QS_ICON_THEME", "Papirus-Dark") -- app icons in the Quickshell start menu
-- Qt apps use KDE's platform theme, so they follow the dark colour scheme and Breeze/Darkly
-- style in ~/.config/kdeglobals (set up by install.sh) instead of plain light Fusion
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("EDITOR", "/usr/bin/nvim")
hl.env("VISUAL", "/usr/bin/nvim") -- some programs check this one first
