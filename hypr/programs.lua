-- Shared program names, used by autostart.lua and keys.lua
local home = os.getenv("HOME")

return {
	home = home,
	terminal = "kitty",
	menu = "qs -c minimal ipc call menu toggle", -- SUPER+R opens the Quickshell start menu
	browser = "firefox",
	files = "luciole",
	claude_desktop = "claude-desktop",
}
