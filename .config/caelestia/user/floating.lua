-- Floating-first window management (GNOME/KDE style).
--
-- Hyprland keeps tiled windows in a layer below floating ones, so a tiled
-- window can never come in front of a floating one. Here every window floats
-- instead: all windows share one stack and whichever you focus comes to the
-- front. "Snapping" just gives a floating window an exact geometry; it is not
-- tiling.
--
-- Keys (replace upstream's SUPER+arrow focus and user/keybinds.lua's
-- SUPER+arrow move):
--   SUPER+Left / Right   left / right half (opposite key restores)
--   SUPER+Up             fill the screen (a normal floating window, unlike
--                        SUPER+Return's maximize, which uses fullscreen state)
--   SUPER+Down           restore the size/position from before snapping;
--                        centers a window that isn't snapped
--   from a half: SUPER+Up / Down -> top / bottom quarter, and back
--
-- To go back to tiling, remove require("user.floating") from hypr-user.lua.

local GAP = 10 -- px between neighbouring snapped windows
local EDGE_GAP = 0 -- px between snapped windows and the screen edges / bar
-- Hyprland draws the border just outside the window, so a window flush with the screen edge
-- loses it off-screen. Halves and quarters step in by the border width to keep it visible.
-- true: the SUPER+Up fill does the same.
local MAX_KEEPS_BORDER = false

---------------------------
--- FLOAT EVERY WINDOW ---
---------------------------

-- Only applies to newly opened windows; windows already tiled stay tiled until
-- reopened (a snap key floats them on demand).
hl.window_rule({
	name = "float-everything",
	match = { class = ".*" },
	float = true,
})

-- Magnetic edges while dragging floating windows. The gaps are how close a
-- window must get before it snaps; respect_gaps keeps gaps_in between them.
hl.config({
	general = {
		snap = {
			enabled = false,
			window_gap = 20,
			monitor_gap = 20,
			respect_gaps = true,
			border_overlap = false,
		},
	},
})

-----------------------
--- RAISE ON FOCUS ---
-----------------------

-- Hyprland raises a floating window when it is clicked, but not when it gets
-- focus from the keyboard (SUPER+Tab via hypr-winswitch, focus requests from
-- apps and notifications). Raise on every focus change, like GNOME/KDE.
-- input.follow_mouse = 2 keeps hovering from changing focus, so windows don't
-- jump to the front as the pointer passes over them.
hl.on("window.active", function(w)
	if not w or not w.floating or not w.mapped or not w.monitor then
		return
	end
	pcall(hl.dispatch, hl.dsp.window.alter_zorder({ window = w, mode = "top" }))
end)

---------------------
--- SNAP PRESETS ---
---------------------

-- Usable area of a monitor in layout (logical) coordinates: monitor width and
-- height are physical pixels, the reserved area (caelestia's bar) is logical.
-- Round, since the scale arrives as 1.2000000476837158 rather than 1.2.
local function work_area(mon)
	local w = math.floor(mon.width / mon.scale + 0.5)
	local h = math.floor(mon.height / mon.scale + 0.5)
	if mon.transform % 2 == 1 then
		w, h = h, w
	end
	local r = type(mon.reserved) == "table" and mon.reserved or {}
	local left, top = r.left or 0, r.top or 0
	local right, bottom = r.right or 0, r.bottom or 0
	return {
		x = mon.x + left + EDGE_GAP,
		y = mon.y + top + EDGE_GAP,
		w = w - left - right - 2 * EDGE_GAP,
		h = h - top - bottom - 2 * EDGE_GAP,
	}
end

-- { x, y, w, h } as fractions of the work area
local PRESETS = {
	left = { 0, 0, 0.5, 1 },
	right = { 0.5, 0, 0.5, 1 },
	max = { 0, 0, 1, 1 },
	topleft = { 0, 0, 0.5, 0.5 },
	topright = { 0.5, 0, 0.5, 0.5 },
	bottomleft = { 0, 0.5, 0.5, 0.5 },
	bottomright = { 0.5, 0.5, 0.5, 0.5 },
}

local function rect_for(name, area)
	local p = PRESETS[name]
	local x, y = area.x + p[1] * area.w, area.y + p[2] * area.h
	local w, h = p[3] * area.w, p[4] * area.h
	-- Edges shared with a neighbouring preset give up half a gap each, so two
	-- snapped windows end up exactly GAP apart.
	local half = GAP / 2
	-- Edges on the screen edge / bar step in by the border width instead (see MAX_KEEPS_BORDER).
	local edge = (name ~= "max" or MAX_KEEPS_BORDER) and (tonumber(hl.get_config("general.border_size")) or 0) or 0
	if p[1] > 0 then
		x, w = x + half, w - half
	else
		x, w = x + edge, w - edge
	end
	if p[1] + p[3] < 1 then
		w = w - half
	else
		w = w - edge
	end
	if p[2] > 0 then
		y, h = y + half, h - half
	else
		y, h = y + edge, h - edge
	end
	if p[2] + p[4] < 1 then
		h = h - half
	else
		h = h - edge
	end
	return { x = math.floor(x), y = math.floor(y), w = math.floor(w), h = math.floor(h) }
end

-----------------------------------
--- DEFAULT SIZE FOR NEW WINDOWS ---
-----------------------------------

-- Lua patterns, matched against the lower-cased window class
local GROWs = { ghostty = { w = 0.8, h = 0.9 }, nautilus = { w = 0.8, h = 0.9 }, claude = { w = 0.7, h = 0.8 } }

hl.window_rule({ name = "tag-dialogs", match = { modal = true }, tag = "+dialog" })

local function has_tag(w, name)
	local tags = w.tags
	if type(tags) == "table" then
		for _, t in pairs(tags) do
			if t == name or t == name .. "*" then
				return true
			end
		end
	elseif type(tags) == "string" then
		return tags:find(name, 1, true) ~= nil
	end
	return false
end

local function grow_new_window(w)
	if not w or not w.floating or w.pinned or w.fullscreen ~= 0 or not w.monitor then
		return
	end
	if has_tag(w, "dialog") then
		return
	end
	local class = (w.class or ""):lower()
	if w.xwayland and (class == "" or (w.title or "") == "") then
		return
	end
	for key, size in pairs(GROWs) do
		if class:find(key) then
			local area = work_area(w.monitor)
			local tw, th = math.floor(area.w * size.w), math.floor(area.h * size.h)
			if w.size.x >= tw or w.size.y >= th then
				return
			end
			hl.dispatch(hl.dsp.window.resize({ window = w, x = tw, y = th, relative = false }))
			hl.dispatch(hl.dsp.window.center({ window = w }))
		end
	end
end

hl.on("window.open", function(w)
	pcall(grow_new_window, w)
end)

-- NEXT[current state][key] -> preset name, "restore" or "center"
local NEXT = {
	free = { left = "left", right = "right", up = "max", down = "center" },
	left = { right = "restore", up = "topleft", down = "bottomleft" },
	right = { left = "restore", up = "topright", down = "bottomright" },
	max = { left = "left", right = "right", down = "restore" },
	topleft = { right = "topright", up = "max", down = "left" },
	topright = { left = "topleft", up = "max", down = "right" },
	bottomleft = { right = "bottomright", up = "left", down = "restore" },
	bottomright = { left = "bottomleft", up = "right", down = "restore" },
}

-- window address -> { state, rect, restore }
local snapped = {}

local function geometry(win)
	return { x = win.at.x, y = win.at.y, w = win.size.x, h = win.size.y }
end

-- Apps can round their size (e.g. to character cells), so allow some slack.
local function same_rect(a, b)
	local tol = 8
	return math.abs(a.x - b.x) <= tol
		and math.abs(a.y - b.y) <= tol
		and math.abs(a.w - b.w) <= tol
		and math.abs(a.h - b.h) <= tol
end

local function apply(rect)
	hl.dispatch(hl.dsp.window.resize({ x = rect.w, y = rect.h, relative = false }))
	hl.dispatch(hl.dsp.window.move({ x = rect.x, y = rect.y, relative = false }))
end

local function snap(dir)
	return function()
		local win = hl.get_active_window()
		if not win or not win.monitor or win.fullscreen ~= 0 then
			return
		end
		if not win.floating then
			hl.dispatch(hl.dsp.window.float({ action = "set" }))
		end

		local entry = snapped[win.address]
		-- A window moved or resized by hand since its snap counts as free again.
		if entry and not same_rect(geometry(win), entry.rect) then
			entry = nil
		end
		local target = NEXT[entry and entry.state or "free"][dir]
		if not target then
			return
		end

		if target == "center" then
			snapped[win.address] = nil
			hl.dispatch(hl.dsp.window.center())
		elseif target == "restore" then
			snapped[win.address] = nil
			apply(entry.restore)
		else
			local rect = rect_for(target, work_area(win.monitor))
			snapped[win.address] = {
				state = target,
				rect = rect,
				restore = entry and entry.restore or geometry(win),
			}
			apply(rect)
		end
	end
end

for _, dir in ipairs({ "left", "right", "up", "down" }) do
	hl.unbind("SUPER + " .. dir)
	hl.bind("SUPER + " .. dir, snap(dir))
end
