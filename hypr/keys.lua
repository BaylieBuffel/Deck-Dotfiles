---- KEYBINDS ----
local programs = require("programs")
local terminal = programs.terminal
local menu = programs.menu
local home = programs.home
local browser = programs.browser
local files = programs.files
local claude_desktop = programs.claude_desktop
local mod = "SUPER"

-- The keybinds menu (SUPER+/) saves its changes to this file and they win over the
-- defaults below. Delete the file to go back to exactly what is written here.
--   keys   = { [description] = { keys = "...", cmd = "...", off = true } }  changed built-in binds
--   custom = { { desc = "...", keys = "...", cmd = "..." } }               binds added in the menu
local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local ok, saved = pcall(dofile, state .. "/keybinds/overrides.lua")
if not ok or type(saved) ~= "table" then
	saved = {}
end
local changed = saved.keys or {}
local custom = saved.custom or {}
if not saved.keys and not saved.custom then -- first version of the file: { [description] = "keys" }
	for desc, keys in pairs(saved) do
		if type(keys) == "string" then
			changed[desc] = { keys = keys }
		end
	end
end

-- Every bind gets a unique description: the keybinds menu lists binds by it
-- (via `hyprctl binds -j`) and saves changes under it.
local function bind(keys, desc, dispatcher, opts)
	local c = changed[desc] or {}
	if c.off then
		return
	end
	local o = { description = desc }
	for k, v in pairs(opts or {}) do
		o[k] = v
	end
	hl.bind(c.keys or keys, c.cmd and hl.dsp.exec_cmd(c.cmd) or dispatcher, o)
end

bind(mod .. " + Return", "Open terminal", hl.dsp.exec_cmd(terminal))
bind(mod .. " + Q", "Close window", hl.dsp.window.close())
bind(mod .. " + SHIFT + Q", "Kill window", hl.dsp.window.kill())
bind(mod .. " + R", "Open launcher", hl.dsp.exec_cmd(menu))
bind(mod .. " + V", "Toggle floating", hl.dsp.window.float({ action = "toggle" }))
bind(mod .. " + J", "Toggle split", hl.dsp.layout("togglesplit"))
bind(mod .. " + SHIFT + M", "Switch to Plasma", hl.dsp.exec_cmd(home .. "/.local/bin/switch-to-plasma"))
bind(mod .. " + SHIFT + R", "Restart bar", hl.dsp.exec_cmd("pkill -x qs; qs -c minimal"))
bind(mod .. " + Space", "Start menu", hl.dsp.exec_cmd("qs -c minimal ipc call menu toggle"))
bind(mod .. " + SHIFT + V", "Clipboard history", hl.dsp.exec_cmd("qs -c minimal ipc call clipboard toggle"))
bind(mod .. " + slash", "Keybinds", hl.dsp.exec_cmd("qs -c minimal ipc call keybinds toggle"))
bind(mod .. " + W", "Open browser", hl.dsp.exec_cmd(browser))
bind(mod .. " + SHIFT + W", "Wallpaper picker", hl.dsp.exec_cmd("qs -c minimal ipc call wallpaper toggle"))
bind(mod .. " + C", "Open Claude", hl.dsp.exec_cmd(claude_desktop))
bind(mod .. " + E", "Open file manager", hl.dsp.exec_cmd(files))
bind(mod .. " + F", "Toggle fullscreen", hl.dsp.window.fullscreen({ action = "toggle" }))
bind(mod .. " + A", "Quick access menu", hl.dsp.exec_cmd("qs -c minimal ipc call quick toggle"))
bind(mod .. " + SHIFT + A", "Game Mode style menu", hl.dsp.exec_cmd("qs -c minimal ipc call deck toggle"))
bind(mod .. " + K", "On-screen keyboard", hl.dsp.exec_cmd("qs -c minimal ipc call keyboard toggle"))
bind(mod .. " + N", "Notifications", hl.dsp.exec_cmd("qs -c minimal ipc call notifications toggle"))
bind(mod .. " + SHIFT + N", "Do not disturb", hl.dsp.exec_cmd("qs -c minimal ipc call notifications dnd"))

-- Screenshots (scripts/screenshot): saved to ~/Pictures/Screenshots and copied
local screenshot = home .. "/.local/bin/screenshot "
bind("Print", "Screenshot region", hl.dsp.exec_cmd(screenshot .. "region"))
bind("SHIFT + Print", "Screenshot screen", hl.dsp.exec_cmd(screenshot .. "screen"))
bind("ALT + Print", "Screenshot window", hl.dsp.exec_cmd(screenshot .. "window"))
bind(mod .. " + SHIFT + S", "Screenshot menu", hl.dsp.exec_cmd("qs -c minimal ipc call screenshot toggle"))

for _, dir in ipairs({ "left", "right", "up", "down" }) do
	bind(mod .. " + " .. dir, "Focus " .. dir, hl.dsp.focus({ direction = dir }))
end

for i = 1, 10 do
	local key = i % 10
	bind(mod .. " + " .. key, "Go to workspace " .. i, hl.dsp.focus({ workspace = i }))
	bind(mod .. " + SHIFT + " .. key, "Move window to workspace " .. i, hl.dsp.window.move({ workspace = i }))
end

bind(mod .. " + mouse_down", "Next workspace", hl.dsp.focus({ workspace = "e+1" }))
bind(mod .. " + mouse_up", "Previous workspace", hl.dsp.focus({ workspace = "e-1" }))
bind(mod .. " + mouse:272", "Drag window", hl.dsp.window.drag(), { mouse = true })
bind(mod .. " + mouse:273", "Resize window", hl.dsp.window.resize(), { mouse = true })

-- Volume / brightness / media
local rep = { locked = true, repeating = true }
bind("XF86AudioRaiseVolume", "Volume up", hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+"), rep)
bind("XF86AudioLowerVolume", "Volume down", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-"), rep)
bind("XF86AudioMute", "Mute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), { locked = true })
bind("XF86MonBrightnessUp", "Brightness up", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+"), rep)
bind("XF86MonBrightnessDown", "Brightness down", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%-"), rep)
bind("XF86AudioPlay", "Play / pause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
bind("XF86AudioNext", "Next track", hl.dsp.exec_cmd("playerctl next"), { locked = true })
bind("XF86AudioPrev", "Previous track", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

-- Power button: CachyOS deckify sets logind's HandlePowerKey=ignore (Steam handles it in
-- Game Mode), so on this desktop nothing suspends unless Hyprland does it.
bind("XF86PowerOff", "Sleep (power button)", hl.dsp.exec_cmd("systemctl suspend"), { locked = true })

-- Binds added in the keybinds menu. pcall: one bad entry must not take the rest down.
for _, c in ipairs(custom) do
	if type(c.desc) == "string" and type(c.keys) == "string" and type(c.cmd) == "string" then
		pcall(hl.bind, c.keys, hl.dsp.exec_cmd(c.cmd), { description = c.desc })
	end
end

-- While the keybinds menu records a new key it switches to this empty submap, so
-- the key reaches the menu instead of running a bind. SUPER+SHIFT+Escape gets out
-- if the menu ever leaves it on.
hl.define_submap("keyrecord", function()
	hl.bind(mod .. " + SHIFT + Escape", hl.dsp.submap("reset"))
end)
