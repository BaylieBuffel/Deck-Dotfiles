---- INPUT ----
hl.config({
	input = {
		kb_layout = "us",
		follow_mouse = 1,
		-- rotate the touchscreen to match the rotated display
		touchdevice = { transform = 3, output = "eDP-1" },
		touchpad = { natural_scroll = false },
	},
})

hl.gesture({ fingers = 3, direction = "horizontal", action = "workspace" })
