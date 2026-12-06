require("user.general")
require("user.execs")
-- require("user.env")
require("user.animations")
require("user.rules")
require("user.layout")
require("user.misc")
require("user.input")
require("user.keybinds")
require("user.floating") -- floating-first, GNOME-style snapping; must come after keybinds
require("user.origin_workspace")

require("local")

-- local mainMod = "SUPER"
-- local terminal = "wezterm"
-- hl.unbind(mainMod .. " + Q")
-- hl.bind(mainMod .. " + Q", hl.dsp.exec_cmd(terminal))
hl.config({
	-- general = {
	-- 	gaps_in = 2,
	-- 	gaps_out = 0,
	-- 	border_size = 2,
	-- 	col = {
	-- 		-- active_border = { colors = { "rgba(FFFFFF00)", "rgba(FFFFFF00)" }, angle = 45 },
	-- 		inactive_border = "rgba(00000000)",
	-- 	},
	-- },
	input = {
		sensitivity = -0.95, -- -1.0 - 1.0, 0 means no modification.
		-- accel_profile = custom 200 0.0 0.5 1.5
		accel_profile = "adaptive", -- "1.0722387528 0.000 0.442 0.884 1.548 2.212 2.877 3.601 4.611 5.621 6.631 7.641 8.650 9.660 10.670 11.680 12.690 13.700 14.709 15.719 17.806",
	},
	-- decoration = {
	-- 	rounding = 12,
	-- },
})

-- Monday-first calendar (Qt reads first day of week from LC_TIME)
hl.env("LC_TIME", "de_DE.UTF-8")

-- Steam is XWayland and force_zero_scaling renders it at 1x. Its scale is set in-app:
-- Steam > Settings > Accessibility > UI Scale (accessibility_desktop_ui_scale) = 1.2.
-- STEAM_FORCE_DESKTOPUI_SCALING / -forcedesktopscaling are no longer read by the client.
