-------------
--- INPUT ---
-------------

-- https://wiki.hypr.land/Configuring/Variables/#input
hl.config({
	input = {
		kb_layout = "us,de",
		kb_variant = "",
		kb_model = "",
		kb_options = "caps:ctrl_modifier, compose:ralt",
		kb_rules = "",

		repeat_rate = 65,
		repeat_delay = 250,

		follow_mouse = 2, -- 4 is not a real value but for some reason it has the only intended behaviour

		sensitivity = 0, -- -1.0 - 1.0, 0 means no modification.,

		touchpad = {
			natural_scroll = true,
		},
	},
})

-- Don't warp the cursor to the focused window when focus changes
hl.config({
	cursor = {
		no_warps = true,
	},
})

-- See https://wiki.hypr.land/Configuring/Gestures
hl.gesture({
	fingers = 3,
	direction = "horizontal",
	action = "workspace",
})

-- Example per-device config
-- See https://wiki.hypr.land/Configuring/Keywords/#per-device-input-configs for more
hl.device({
	name = "epic-mouse-v1",
	sensitivity = -0.5,
})

-- Hyprland emits one `activelayout` event per keyboard device, and caelestia
-- toasts on each one -- so a single Alt+Shift produced 8 toasts. These five
-- devices cannot send letter keys (power/system/consumer/brightness only, see
-- `B: KEY=` in /proc/bus/input/devices), so they have no use for a second
-- layout. Pinning them to one layout takes them out of the switch entirely.
for _, name in ipairs({
	"power-button",
	"power-button-1",
	"video-bus",
	"keychron-keychron-k6-pro-system-control",
	"keychron-keychron-k6-pro-consumer-control",
	"cherry-mc-2.1-mouse-keyboard", -- a mouse; its HID keyboard interface never types
	"keychron-keychron-k6-pro-keyboard", -- the K6 Pro's NKRO interface; idle in
	-- the current firmware mode (measured: 24 keystrokes on -k6-pro, 0 here).
	-- If you ever flip the keyboard into NKRO mode, typing moves to this
	-- interface and you would want to swap which of the two is pinned.
}) do
	hl.device({ name = name, kb_layout = "us" })
end
