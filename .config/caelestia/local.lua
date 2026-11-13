hl.monitor({
	output = "",
	mode = "3840x2860@144",
	position = "0x0",
	scale = 1,
})

hl.window_rule({
	name = "obsidian",
	match = {
		class = "md.Obsidian",
	},
	float = true,
	size = { "monitor_w * 0.5", "monitor_h * 0.75" },
})

hl.config({
	render = {
		-- Don't flip the Dell G3223Q (HDR400) into HDR when a fullscreen app
		-- (browser/YouTube) asks for it: causes a multi-second black modeset,
		-- a dim picture, and the "wide color gamut ... not in 10 bit" warning.
		cm_auto_hdr = 0,
	},
})
