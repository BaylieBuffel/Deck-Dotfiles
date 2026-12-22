---- AUTOSTART ----
hl.on("hyprland.start", function()
	hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")
	-- Steam's Game Mode sets XDG_DESKTOP_PORTAL_DIR="" in the systemd user env (Plasma resets it,
	-- Hyprland doesn't). That hides every portal backend, so apps never get the dark colour-scheme
	-- preference from the Settings portal. Clear it, share the Qt theme and editor vars, restart the portal.
	hl.exec_cmd("systemctl --user unset-environment XDG_DESKTOP_PORTAL_DIR; systemctl --user import-environment QT_QPA_PLATFORMTHEME EDITOR VISUAL; systemctl --user restart xdg-desktop-portal")
	hl.exec_cmd("qs -c minimal")
	-- extest: Steam Input sends desktop mouse/keyboard via XTest, which Hyprland ignores
	hl.exec_cmd("env LD_PRELOAD=/usr/lib/libextest.so steam")
	hl.exec_cmd("wl-paste --watch cliphist store")
	hl.exec_cmd("spotifyd")
	hl.exec_cmd("easyeffects -w")
	hl.exec_cmd("hyprctl setcursor Bibata-Modern-Ice")
end)
