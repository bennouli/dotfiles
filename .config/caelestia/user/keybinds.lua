local terminal = "ghostty"
-- local fileManager = "nautilus"
-- local menu = "rofi -show drun -show-icons -theme current"

-------------------
--- KEYBINDINGS ---
-------------------

-- See https://wiki.hypr.land/Configuring/Keywords/
local mainMod = "SUPER" -- Sets "Windows" key as main modifier
hl.bind("SHIFT + CTRL + 4", hl.dsp.exec_cmd('grim -g "$(slurp)" - | swappy -f -'))
hl.bind(mainMod .. " + SHIFT + CTRL + 4", hl.dsp.exec_cmd('grim -g "$(slurp -d)" - | wl-copy'))

-- Example binds, see https://wiki.hypr.land/Configuring/Binds/ for more

hl.bind(mainMod .. " + right", hl.dsp.window.move({ direction = "right", group_aware = true }))
hl.bind(mainMod .. " + left", hl.dsp.window.move({ direction = "left", group_aware = true }))
hl.bind(mainMod .. " + up", hl.dsp.window.move({ direction = "up", group_aware = true }))
hl.bind(mainMod .. " + down", hl.dsp.window.move({ direction = "down", group_aware = true }))

-- Maximize the focused window (any app, not just the terminal)
hl.bind(mainMod .. " + return", hl.dsp.window.fullscreen_state({ internal = 1, client = 0, action = "toggle" }))

-- -- Move active window to a workspace with mainMod + SHIFT + [0-9]
-- for i = 1, 10 do
-- 	local key = i % 10 -- 10 maps to key 0
-- 	hl.bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }))
-- 	hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }))
-- end

-- Example special workspace (scratchpad)
hl.bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }))

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }))
hl.bind(mainMod .. " + mouse_up", hl.dsp.focus({ workspace = "e-1" }))

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true })
-- SUPER+RMB resize is handled by the axis-aware version in hypr/hyprland/keybinds.lua
-- hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true })

-- switch input language
hl.bind("SUPER + Space", hl.dsp.exec_cmd("hyprctl switchxkblayout all next"))

-- Windows-style window switching (see ~/.local/bin/hypr-winswitch):
-- most-recently-used order on the current workspace, the selection is
-- committed when the modifier is released. Uses the keys from
-- kbWindowCycleNext/Prev (see ~/.config/caelestia/hypr-vars.lua).
local vars = require("variables")
local function parse_switch_keys(bind)
	if type(bind) ~= "string" then
		return nil
	end
	local tokens = {}
	for tok in bind:gmatch("[^+%s]+") do
		tokens[#tokens + 1] = tok:upper()
	end
	table.remove(tokens) -- the key itself
	for _, m in ipairs(tokens) do
		if m ~= "SHIFT" then
			return m
		end
	end
end
local mod_keysyms = { SUPER = "Super", ALT = "Alt", CTRL = "Control", CONTROL = "Control" }
local switchMod = parse_switch_keys(vars.kbWindowCycleNext)
if switchMod and mod_keysyms[switchMod] and type(vars.kbWindowCyclePrev) == "string" then
	local fifo = os.getenv("XDG_RUNTIME_DIR") .. "/hypr-winswitch.fifo"
	local function winswitch(cmd, fallback)
		local send = string.format("test -p %s && timeout 0.5 sh -c 'echo %s > %s'", fifo, cmd, fifo)
		return hl.dsp.exec_cmd(fallback and (send .. " || " .. fallback) or send)
	end
	hl.unbind(vars.kbWindowCycleNext)
	hl.unbind(vars.kbWindowCyclePrev)
	hl.bind(
		vars.kbWindowCycleNext,
		winswitch("next", 'hyprctl dispatch "hl.dsp.window.cycle_next()"'),
		{ repeating = true }
	)
	hl.bind(
		vars.kbWindowCyclePrev,
		winswitch("prev", 'hyprctl dispatch "hl.dsp.window.cycle_next({ next = false })"'),
		{ repeating = true }
	)
	-- Commit on modifier release. transparent = cannot be shadowed by the Tab
	-- bind above; ignore_mods = also fires if Shift is still held.
	-- non_consuming = the modifier key itself still reaches the focused window
	-- (a consuming release bind also swallows the press, so games could not
	-- bind bare Alt).
	for _, side in ipairs({ "_L", "_R" }) do
		hl.bind(
			switchMod .. " + " .. mod_keysyms[switchMod] .. side,
			winswitch("commit"),
			{ release = true, transparent = true, ignore_mods = true, non_consuming = true }
		)
	end
	-- Debug: drop a "=== MARK ===" line into ~/.cache/hypr-winswitch.log
	-- (daemon must run with WINSWITCH_DEBUG=1, see execs.lua). Press it the
	-- moment the alt-tab order feels wrong.
	hl.bind("SUPER + ALT + M", winswitch("mark", "notify-send hypr-winswitch 'daemon not running'"))
end

-- Launcher: caelestia's "launcher" global shortcut only toggles in onReleased
-- (see /etc/xdg/quickshell/caelestia/modules/Shortcuts.qml), which assumes the
-- upstream SUPER+SUPER_L release bind. With a mod+key bind the release event is
-- only delivered while SUPER is still held, so releasing SUPER first swallows
-- the toggle. Drive the drawer over IPC instead, which fires on press.
hl.unbind(vars.kbLauncher)
hl.bind(vars.kbLauncher, hl.dsp.exec_cmd("qs -c caelestia ipc call drawers toggle launcher"))

-- Restore a dead lock screen. Upstream binds this without the `locked` flag,
-- so it never fires while the session is locked (exactly when it's needed).
hl.unbind(mainMod .. " + ALT + L")
hl.bind(mainMod .. " + ALT + L", function()
	hl.dispatch(hl.dsp.exec_cmd("caelestia shell -d"))
	hl.dispatch(hl.dsp.global("caelestia:lock"))
end, { locked = true })

-- XP-Pen Deco LW: pad button 1 (OTD sends F13 = XF86Tools) toggles pen/mouse mode
hl.bind("XF86Tools", hl.dsp.exec_cmd("~/.local/bin/otd-toggle-mode"))
