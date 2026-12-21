---- AUTOSTART ----
hl.on("hyprland.start", function()
	hl.exec_cmd("/usr/lib/polkit-kde-authentication-agent-1")
	hl.exec_cmd("qs -c minimal")
	-- extest: Steam Input sends desktop mouse/keyboard via XTest, which Hyprland ignores
	hl.exec_cmd("env LD_PRELOAD=/usr/lib/libextest.so steam")
	hl.exec_cmd("wl-paste --watch cliphist store")
	hl.exec_cmd("spotifyd")
	hl.exec_cmd("easyeffects -w")
	hl.exec_cmd("hyprctl setcursor Bibata-Modern-Ice")
end)
