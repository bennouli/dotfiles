-- Regression test for the border-drag resize in hyprland/keybinds.lua: loads the real file
-- against a fake `hl` API and drives the plain LMB press/release binds.
-- usage: lua ~/.config/hypr/tests/test_border_resize.lua [keybinds.lua] [count-only]
local target, mode = arg[1] or (os.getenv("HOME") .. "/.config/hypr/hyprland/keybinds.lua"), arg[2]

-- keep the handler's error log out of the real ~/.cache
local logdir = os.tmpname()
os.remove(logdir)
os.execute("mkdir -p '" .. logdir .. "'")
local real_getenv = os.getenv
os.getenv = function(k) if k == "XDG_CACHE_HOME" then return logdir end return real_getenv(k) end

local S -- scenario state
local function reset()
    S = {
        cursor = { x = 0, y = 0 },
        wins = {}, active = nil, layers = {},
        cfg = { ["general.resize_on_border"] = true, ["general.border_size"] = 2, ["general.extend_border_grab_area"] = 20 },
        cfg_calls = {}, dispatched = {}, timer_on = false, anim = {},
        monitor = { x = 0, y = 0, width = 3840, height = 2160, scale = 1.2000000476837158, transform = 0,
            reserved = { left = 56.0, top = 0.0, right = 0.0, bottom = 0.0 } },
    }
end
reset()

local binds, timer_cb = {}, nil
local function dsp_proxy(path)
    return setmetatable({}, {
        __index = function(_, k) return dsp_proxy(path .. "." .. k) end,
        __call = function(_, a) return { dsp = path, args = a } end,
    })
end

hl = {
    bind = function(key, fn, opts) binds[#binds + 1] = { key = key, fn = fn, opts = opts or {} } return {} end,
    unbind = function() end,
    dsp = dsp_proxy("dsp"),
    dispatch = function(d) S.dispatched[#S.dispatched + 1] = d end,
    timer = function(cb) timer_cb = cb return { set_enabled = function(_, on) S.timer_on = on end } end,
    animation = function(a) S.anim[#S.anim + 1] = a end,
    config = function(c)
        S.cfg_calls[#S.cfg_calls + 1] = c
        if c.general and c.general.resize_on_border ~= nil then S.cfg["general.resize_on_border"] = c.general.resize_on_border end
    end,
    get_config = function(k) return S.cfg[k] end,
    get_cursor_pos = function() return S.cursor end,
    get_windows = function() return S.wins end,
    get_active_window = function() return S.active end,
    get_active_workspace = function() return { id = 1 } end,
    get_layers = function() if S.layers_error then error("boom") end return S.layers end,
    get_monitor_at_cursor = function() return S.monitor end,
    on = function() end, window_rule = function() return {} end, layer_rule = function() return {} end,
}

-- permissive stand-ins for the config's own modules
-- the real variables module (plain data), so every bind in the file gets registered
package.path = os.getenv("HOME") .. "/.config/hypr/?.lua;" .. os.getenv("HOME") .. "/.config/caelestia/?.lua;" .. package.path
package.preload["utils.functions"] = function()
    return setmetatable({}, { __index = function() return function() return function() end end end })
end

dofile(target)

local press, release, rmb = nil, nil, 0
for _, b in ipairs(binds) do
    local k = b.key:gsub("%s+", ""):lower()
    if k == "mouse:272" and type(b.fn) == "function" then
        if b.opts.release then release = b else press = b end
    end
    if k:find("mouse:273", 1, true) then rmb = rmb + 1 end
end
if mode == "count-only" then
    print(#binds)
    os.exit(0)
end
assert(press and release, "plain mouse:272 press/release binds missing")
assert(not press.opts.non_consuming, "press bind must stay consuming")
assert(release.opts.non_consuming, "release bind must be non-consuming")
assert(rmb == 2, "SUPER+RMB press/release binds missing")

local fails, total = 0, 0
local function check(name, cond, extra)
    total = total + 1
    if not cond then fails = fails + 1 end
    print((cond and "ok   " or "FAIL ") .. name .. ((not cond and extra) and (" -> " .. extra) or ""))
end

local function win(addr, x, y, w, h, o)
    o = o or {}
    return { address = addr, mapped = true, hidden = false, floating = o.floating ~= false, pinned = o.pinned or false,
        fullscreen = o.fullscreen or 0, workspace = { id = 1 }, at = { x = x, y = y }, size = { x = w, y = h } }
end
local function layer(ns, lvl, kb, x, y, w, h)
    return { namespace = ns, layer = lvl, keyboard_interactivity = kb, mapped = true, x = x or 0, y = y or 0, w = w or 3200, h = h or 1800 }
end
local function idle_layers()
    return { layer("caelestia-background", 0, 0), layer("caelestia-drawers", 2, 0), layer("quickshell", 2, 0, 1628, 900, 1, 1), layer("winswitch", 3, 0) }
end

-- desktop: inactive B below, active A on top
local function desk()
    reset()
    local B, A = win("0xb", 300, 300, 600, 400), win("0xa", 1000, 300, 800, 600)
    S.wins, S.active, S.layers = { B, A }, A, idle_layers()
    return A, B
end
local function do_press(x, y)
    S.cursor = { x = x, y = y }
    local r = press.fn()
    return (type(r) == "table" and r.pass_event) and "pass" or "consume"
end
local function native() return S.cfg["general.resize_on_border"] end
local function last_resize()
    for i = #S.dispatched, 1, -1 do
        if S.dispatched[i].dsp == "dsp.window.resize" then return S.dispatched[i].args end
    end
end
local function last_move()
    for i = #S.dispatched, 1, -1 do
        if S.dispatched[i].dsp == "dsp.window.move" then return S.dispatched[i].args end
    end
end

-- 0. baseline: active window's right edge resizes width only
desk()
check("active right edge: claimed", do_press(1810, 600) == "consume" and S.timer_on and native() == false)
S.cursor = { x = 1860, y = 700 } timer_cb()
local r = last_resize()
check("active right edge: width only", r and r.x == 850 and r.y == 600, r and (r.x .. "x" .. r.y))
release.fn()
check("release: drag stopped, native grab back on", not S.timer_on and native() == true)

desk()
do_press(990, 600) S.cursor = { x = 940, y = 650 } timer_cb()
local r2, m2 = last_resize(), last_move()
check("active left edge: grows left, right edge fixed", r2 and r2.x == 850 and r2.y == 600 and m2 and m2.x == 950 and m2.y == 300)
release.fn()

desk()
do_press(1400, 905) S.cursor = { x = 1500, y = 955 } timer_cb()
r = last_resize()
check("active bottom edge: height only", r and r.x == 800 and r.y == 650, r and (r.x .. "x" .. r.y))
release.fn()

desk()
do_press(1805, 290) S.cursor = { x = 1825, y = 270 } timer_cb()
r = last_resize()
check("active top-right corner: both axes", r and r.x == 820 and r.y == 620, r and (r.x .. "x" .. r.y))
release.fn()

desk()
do_press(1805, 320) S.cursor = { x = 1825, y = 300 } timer_cb()
r = last_resize()
check("right edge near top corner: both axes", r and r.x == 820 and r.y == 620, r and (r.x .. "x" .. r.y))
release.fn()

desk()
check("outer 22px reached (x1+21): claimed", do_press(1821, 600) == "consume")
release.fn()
desk()
check("beyond grab area (x1+22): untouched", do_press(1822, 600) == "pass" and #S.cfg_calls == 0 and not S.timer_on)

-- 1. screenshot pickers on top
for _, p in ipairs({ { "slurp", layer("selection", 3, 1) }, { "area picker", layer("caelestia-area-picker", 3, 1) },
    { "hyprpicker (no kb focus)", layer("hyprpicker", 3, 0) } }) do
    desk()
    S.layers[#S.layers + 1] = p[2]
    check(p[1] .. " over active border: passed, no resize", do_press(1810, 600) == "pass" and not S.timer_on and #S.cfg_calls == 0)
end
desk()
S.layers[#S.layers + 1] = layer("notif", 2, 0, 1790, 580, 300, 80)
check("small top layer over active border: passed", do_press(1810, 600) == "pass" and not S.timer_on and #S.cfg_calls == 0)
desk()
S.layers[#S.layers + 1] = layer("notif", 2, 0, 2500, 100, 300, 80)
check("small top layer elsewhere: still claimed", do_press(1810, 600) == "consume")
release.fn()
desk()
S.layers[2].keyboard_interactivity = 2
check("launcher open (drawers take keyboard): passed", do_press(1810, 600) == "pass" and not S.timer_on and #S.cfg_calls == 0)

-- 2/3. maximized window (SUPER+Up): fills the work area, edges on the screen edges / bar
local function maxed()
    reset()
    local M = win("0xm", 56, 0, 3144, 1800)
    S.wins, S.active, S.layers = { M }, M, idle_layers()
end
for _, p in ipairs({ { "top screen edge", 1500, 0 }, { "top edge +1", 1500, 1 }, { "top edge +2", 1500, 2 }, { "right screen edge", 3199, 900 },
    { "right edge -2", 3197, 900 }, { "bottom screen edge", 1500, 1799 }, { "left edge at the bar", 56, 900 }, { "left edge +2", 58, 900 },
    { "on the bar", 40, 900 }, { "top-right corner", 3199, 0 } }) do
    maxed()
    check("maximized, " .. p[1] .. ": passed, no resize", do_press(p[2], p[3]) == "pass" and not S.timer_on and #S.cfg_calls == 0)
end

-- window close to, not on, the top screen edge
local function near_top()
    reset()
    local A = win("0xa", 1000, 10, 800, 600)
    S.wins, S.active, S.layers = { A }, A, idle_layers()
end
near_top()
check("shell edge strip above a window (y=1): passed", do_press(1200, 1) == "pass" and not S.timer_on and #S.cfg_calls == 0)
near_top()
check("just below the strip (y=5): claimed", do_press(1200, 5) == "consume" and S.timer_on)
release.fn()
reset()
do local A = win("0xa", 70, 300, 800, 600) S.wins, S.active, S.layers = { A }, A, idle_layers() end
check("window's left grab area over the bar (x=50): passed", do_press(50, 600) == "pass" and not S.timer_on and #S.cfg_calls == 0)
reset()
do local A = win("0xa", 70, 300, 800, 600) S.wins, S.active, S.layers = { A }, A, idle_layers() end
check("same window, right of the bar (x=60): claimed", do_press(60, 600) == "consume")
release.fn()

-- 4. inactive windows never resize
-- A passed press would reach whatever holds pointer focus, and hovering a grab area puts pointer
-- focus on that window. So over empty desktop (or the focused window's body) the press is
-- swallowed; over another unfocused window it is passed with the native grab off, because there
-- Hyprland re-runs its hit test.
local function desk_c() -- desk() plus an unfocused window C under B's left grab area
    local A, B = desk()
    local C = win("0xc", 100, 250, 400, 500)
    S.wins = { C, B, A }
    return A, B, C
end
desk()
check("inactive border over empty desktop: swallowed, no resize",
    do_press(290, 500) == "consume" and not S.timer_on and #S.cfg_calls == 0 and #S.dispatched == 0)
release.fn()
check("inactive border over empty desktop: nothing changed at release", native() == true and #S.dispatched == 0)
desk_c()
check("inactive border over another unfocused window: passed, native grab off", do_press(290, 500) == "pass" and not S.timer_on and native() == false)
release.fn()
check("inactive border over another window: native grab back on at release", native() == true)
desk()
S.layers[#S.layers + 1] = layer("selection", 3, 1)
check("inactive border under slurp: passed, native off", do_press(290, 500) == "pass" and not S.timer_on and native() == false)
release.fn()
do
    local A, B = desk()
    B.at.x, B.at.y = 300, 10 -- B's top grab area reaches the shell's edge strip
    check("inactive border on the shell edge strip: passed, native off", do_press(600, 1) == "pass" and not S.timer_on and native() == false)
    release.fn()
end
desk()
S.active = nil
check("no focused window, desktop underneath: swallowed", do_press(1810, 600) == "consume" and not S.timer_on and #S.cfg_calls == 0)
release.fn()
desk_c()
S.active = nil
check("no focused window, a window underneath: passed, native off", do_press(290, 500) == "pass" and not S.timer_on and native() == false)
release.fn()
do
    local A, B = desk()
    B.pinned = true -- pinned inactive window above the active one
    B.at.x, B.at.y = 1500, 100 -- its bottom grab area overlaps A's body
    check("inactive pinned window's border over the focused body: swallowed", do_press(1600, 510) == "consume" and not S.timer_on and #S.cfg_calls == 0)
    release.fn()
end
do
    local A, B = desk()
    B.floating = false -- an unfocused tiled window keeps the stock border resize
    check("unfocused tiled window: untouched", do_press(290, 500) == "pass" and #S.cfg_calls == 0 and not S.timer_on)
end

-- normal clicks stay normal
desk()
check("click on active body: untouched", do_press(1200, 500) == "pass" and #S.cfg_calls == 0 and not S.timer_on)
desk()
check("click on active inner edge pixel (scrollbar): untouched", do_press(1799, 500) == "pass" and #S.cfg_calls == 0 and not S.timer_on)
desk()
check("click on inactive body: untouched", do_press(500, 500) == "pass" and #S.cfg_calls == 0)
desk()
check("click on empty desktop: untouched", do_press(2500, 1200) == "pass" and #S.cfg_calls == 0)
do
    local A = desk()
    A.fullscreen = 2
    check("fullscreen active: untouched", do_press(1810, 600) == "pass" and #S.cfg_calls == 0)
end
do
    local A = desk()
    A.floating = false
    check("tiled active: left to stock resize", do_press(1810, 600) == "pass" and #S.cfg_calls == 0 and not S.timer_on)
end
desk()
S.cfg["general.resize_on_border"] = false
check("resize_on_border disabled in config: untouched", do_press(1810, 600) == "pass" and #S.cfg_calls == 0 and not S.timer_on)

-- robustness
desk()
do_press(1810, 600) -- claimed, release never arrives
check("missed release heals on next press", do_press(1200, 500) == "pass" and not S.timer_on and native() == true)
desk_c()
do_press(290, 500) -- native off, release never arrives
check("missed release (inactive case) heals on next press", native() == false and do_press(1200, 500) == "pass" and native() == true)
desk()
S.layers_error = true
check("handler error: press still passed", do_press(1810, 600) == "pass" and not S.timer_on)
local lf = io.open(logdir .. "/hypr-border-resize.log")
check("handler error: logged", lf ~= nil and lf:read("a"):find("boom", 1, true) ~= nil)
if lf then lf:close() end
os.remove(logdir .. "/hypr-border-resize.log")
os.remove(logdir)
release.fn()
check("after error: native grab on", native() == true)

print(string.format("%d/%d passed", total - fails, total))
os.exit(fails == 0 and 0 or 1)
