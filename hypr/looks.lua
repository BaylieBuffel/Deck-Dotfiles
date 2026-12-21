---- LOOK AND FEEL ----
-- Border colours follow the wallpaper: `wallcolors` writes them to this file
-- and reloads Hyprland. Falls back to Catppuccin blue if it doesn't exist yet.
local state = os.getenv("XDG_STATE_HOME") or (os.getenv("HOME") .. "/.local/state")
local ok, wall = pcall(dofile, state .. "/wallcolors/hypr.lua")
if not ok or type(wall) ~= "table" then
	wall = { active = "rgba(89b4faee)", inactive = "rgba(31324488)" }
end

hl.config({
	general = {
		gaps_in = 4,
		gaps_out = 8,
		border_size = 2,
		col = {
			active_border = wall.active,
			inactive_border = wall.inactive,
		},
		layout = "dwindle",
	},
	decoration = {
		rounding = 8,
		shadow = { enabled = false },
		blur = { enabled = false }, -- saves battery/GPU on the Deck
	},
	animations = { enabled = true },
	dwindle = { preserve_split = true },
	misc = {
		force_default_wallpaper = 0,
		disable_hyprland_logo = true,
	},
})

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.animation({ leaf = "global", enabled = true, speed = 6, bezier = "easeOutQuint" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "easeOutQuint", style = "slide" })
