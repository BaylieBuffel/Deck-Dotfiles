---- WINDOW RULES ----
hl.window_rule({ name = "suppress-maximize", match = { class = ".*" }, suppress_event = "maximize" })
hl.window_rule({
	name = "fix-xwayland-drags",
	match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
	no_focus = true,
})

---- LAYER RULES ----
-- No fade-out for slurp's selection and the screenshot menu, or they end up in the screenshot
hl.layer_rule({ name = "screenshot-no-fade", match = { namespace = "^(selection|quickshell-screenshot)$" }, no_anim = true })
