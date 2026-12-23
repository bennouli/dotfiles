local vars = require("variables")
local fn   = require("utils.functions")


-- Flags
local locked           = { locked = true }
local mouse            = { mouse = true }
local release          = { release = true }
local repeating        = { repeating = true }
local locked_repeating = { locked = true, repeating = true }

local function normalise_keybind(key)
    return key:gsub("%s+", ""):lower()
end

local function valid_keybind(key)
    return type(key) == "string" and key:match("%S") ~= nil
end

local function repeating_unless_mouse(key)
    return not normalise_keybind(key):find("mouse", 1, true) and repeating or nil
end

local function flatten_keybinds(keybinds, keys)
    keys = keys or {}

    if type(keybinds) == "table" then
        for _, keybind in pairs(keybinds) do
            flatten_keybinds(keybind, keys)
        end
    elseif valid_keybind(keybinds) then
        keys[#keys + 1] = keybinds
    end

    return keys
end

local function create_bind(keybinds, action, flags)
    local get_flags = type(flags) == "function" and flags or function()
        return flags
    end

    for _, key in ipairs(flatten_keybinds(keybinds)) do
        hl.bind(key, action, get_flags(key))
    end
end

local function extend_keybind(base, suffix)
    return valid_keybind(base) and base .. " + " .. suffix or nil
end

-- Launcher
local launcher_default = normalise_keybind("SUPER + SUPER_L")
create_bind(
    vars.kbLauncher,
    hl.dsp.global("caelestia:launcher"),
    function(key)
        return normalise_keybind(key) == launcher_default and release or nil
    end
)

-- Misc
create_bind(vars.kbSession, hl.dsp.global("caelestia:session"))
create_bind(vars.kbShowSidebar, hl.dsp.global("caelestia:sidebar"))
create_bind(vars.kbClearNotifs, hl.dsp.global("caelestia:clearNotifs"), locked)
create_bind(vars.kbShowPanels, hl.dsp.global("caelestia:showall"))
create_bind(vars.kbLock, hl.dsp.global("caelestia:lock"))

-- Restore lock
create_bind(vars.kbRestoreLock, function()
    hl.dispatch(hl.dsp.exec_cmd("caelestia shell -d"))
    hl.dispatch(hl.dsp.global("caelestia:lock"))
end, locked)

-- Kill/restart
create_bind("CTRL + SUPER + SHIFT + R", hl.dsp.exec_cmd("caelestia shell -k"), release)
create_bind("CTRL + SUPER + ALT + R", hl.dsp.exec_cmd("caelestia shell -r -d"), release)

for i = 1, 10 do
    local key = i % 10 -- 10 maps to key 0
    create_bind(extend_keybind(vars.kbGoToWs, key), fn.wsaction("focus", "", i))
    create_bind(extend_keybind(vars.kbMoveWinToWs, key), fn.wsaction("move", "", i))
    create_bind(extend_keybind(vars.kbGoToWsGroup, key), fn.wsaction("focus", "group", i))
    create_bind(extend_keybind(vars.kbMoveWinToWsGroup, key), fn.wsaction("move", "group", i))
    create_bind(extend_keybind(vars.kbMoveWinToWsSilent, key), fn.wsaction("move_silent", "", i))
end

-- Go to workspace -1/+1
create_bind(vars.kbPrevWs, hl.dsp.focus({ workspace = "-1" }), repeating_unless_mouse)
create_bind(vars.kbNextWs, hl.dsp.focus({ workspace = "+1" }), repeating_unless_mouse)

-- Go to workspace group -1/+1
create_bind(vars.kbPrevWsGroup, hl.dsp.focus({ workspace = "-10" }), repeating_unless_mouse)
create_bind(vars.kbNextWsGroup, hl.dsp.focus({ workspace = "+10" }), repeating_unless_mouse)

-- Move window to workspace -1/+1
create_bind(vars.kbMoveWinToWsNext, hl.dsp.window.move({ workspace = "+1" }), repeating_unless_mouse)
create_bind(vars.kbMoveWinToWsPrev, hl.dsp.window.move({ workspace = "-1" }), repeating_unless_mouse)

-- Move window to/from special workspace
create_bind(vars.kbMoveWinToWsSpecial, hl.dsp.window.move({ workspace = "special:special" }))
create_bind(vars.kbMoveWinFromWsSpecial, hl.dsp.window.move({ workspace = "e+0" }))

-- Window groups
create_bind(vars.kbWindowCycleNext, hl.dsp.window.cycle_next(), repeating)
create_bind(vars.kbWindowCyclePrev, hl.dsp.window.cycle_next({ next = false }), repeating)
create_bind(vars.kbWindowGroupCycleNext, hl.dsp.group.next(), repeating)
create_bind(vars.kbWindowGroupCyclePrev, hl.dsp.group.prev(), repeating)
create_bind(vars.kbToggleGroup, hl.dsp.group.toggle())
create_bind(vars.kbUngroup, hl.dsp.window.move({ out_of_group = true }))
create_bind(vars.kbGroupLockActive, hl.dsp.group.lock())

-- Window actions
for _, dir in ipairs({ "left", "right", "up", "down" }) do
    create_bind("SUPER + " .. dir, hl.dsp.focus({ direction = dir }))
    create_bind("SUPER + SHIFT + " .. dir, hl.dsp.window.move({ direction = dir }))
end

create_bind(vars.kbWindowDecreaseWidth, fn.resize_active_window(-10, 0), repeating)
create_bind(vars.kbWindowIncreaseWidth, fn.resize_active_window(10, 0), repeating)
create_bind(vars.kbWindowDecreaseHeight, fn.resize_active_window(0, -10), repeating)
create_bind(vars.kbWindowIncreaseHeight, fn.resize_active_window(0, 10), repeating)

create_bind({ vars.kbMoveWindow, "SUPER + mouse:272" }, hl.dsp.window.drag(), mouse)

-- Axis-aware SUPER+RMB resize: grab near a window's left/right edge -> width only,
-- top/bottom edge -> height only, near a corner (or the centre) -> both axes.
local EDGE_ZONE, MIN_SIZE = 0.25, 100
local rz -- active resize state

-- Topmost window at (cx, cy), mirroring Hyprland's own hit test (desktop/state/ViewHitTester.cpp):
-- hl.get_windows() is ordered bottom->top, and pinned floating > floating > tiled.
-- `pad` grows each box (the border grab area); `floating_only` skips the tiled pass.
local function rz_top_window(cx, cy, pad, floating_only)
    local ws = hl.get_active_workspace()
    local wins = hl.get_windows()
    local function hit(w, pass)
        if not (w.mapped and not w.hidden and w.at and w.size) then return false end
        if pass == 1 then
            if not (w.floating and w.pinned) then return false end
        else
            if not (ws and w.workspace and w.workspace.id == ws.id) then return false end
            if pass == 2 and not (w.floating and not w.pinned) then return false end
            if pass == 3 and w.floating then return false end
        end
        return cx >= w.at.x - pad and cx < w.at.x + w.size.x + pad
            and cy >= w.at.y - pad and cy < w.at.y + w.size.y + pad
    end
    for pass = 1, floating_only and 2 or 3 do
        for i = #wins, 1, -1 do
            if hit(wins[i], pass) then return wins[i] end
        end
    end
end

local function rz_find_window(cx, cy)
    return rz_top_window(cx, cy, 0, false)
end

-- -1 = grabbed the low (left/top) side, 1 = high side, 0 = middle (axis locked)
local function rz_zone(u)
    if u < EDGE_ZONE then return -1 end
    if u > 1 - EDGE_ZONE then return 1 end
    return 0
end

local rz_timer = hl.timer(function()
    if not rz then return end
    -- click-focus can land on whatever sits beside the border *after* the bind ran; re-assert
    local act = hl.get_active_window()
    if not act or tostring(act) ~= tostring(rz.win) then
        hl.dispatch(hl.dsp.focus({ window = rz.win }))
    end
    local c = hl.get_cursor_pos()
    local dx, dy = (c.x - rz.cx) * rz.ax, (c.y - rz.cy) * rz.ay
    if rz.floating then
        local w = math.max(MIN_SIZE, rz.w + dx * rz.sx)
        local h = math.max(MIN_SIZE, rz.h + dy * rz.sy)
        local x = rz.sx < 0 and rz.x + rz.w - w or rz.x
        local y = rz.sy < 0 and rz.y + rz.h - h or rz.y
        hl.dispatch(hl.dsp.window.resize({ window = rz.win, x = w, y = h, relative = false }))
        hl.dispatch(hl.dsp.window.move({ window = rz.win, x = x, y = y, relative = false }))
    else
        -- tiled: feed incremental deltas to the layout
        local ix, iy = dx * rz.sx - rz.px, dy * rz.sy - rz.py
        rz.px, rz.py = dx * rz.sx, dy * rz.sy
        if ix ~= 0 or iy ~= 0 then
            hl.dispatch(hl.dsp.window.resize({ window = rz.win, x = ix, y = iy, relative = true }))
        end
    end
end, { timeout = 8, type = "repeat" })
rz_timer:set_enabled(false)

-- windowsMove animation would lag every per-tick resize/move; off while dragging.
-- Keep the restore values in sync with user/animations.lua.
local function rz_set_anim(on)
    if on then
        hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.5, spring = "appleQuick" })
    else
        hl.animation({ leaf = "windowsMove", enabled = false })
    end
end

-- Hyprland's own border grab. Switched off for a press that must not start it, back on at
-- release (and again at the next press, in case a release was missed).
local rz_native_off = false
local function rz_native(on)
    if rz_native_off == not on then return end
    hl.config({ general = { resize_on_border = on } })
    rz_native_off = not on
end

local function rz_stop()
    rz_timer:set_enabled(false)
    if rz then rz_set_anim(true) end
    rz_native(true)
    rz = nil
end

local function rz_begin(win, c, zx, zy, ax, ay, src)
    rz = {
        win = win, floating = win.floating, cx = c.x, cy = c.y, src = src,
        x = win.at.x, y = win.at.y, w = win.size.x, h = win.size.y,
        sx = zx, sy = zy, ax = ax, ay = ay, px = 0, py = 0,
    }
    -- the click may have landed on whatever is beside the border; keep focus on this window
    hl.dispatch(hl.dsp.focus({ window = win }))
    rz_set_anim(false)
    rz_timer:set_enabled(true)
end

local function rz_start()
    local c = hl.get_cursor_pos()
    local win = rz_find_window(c.x, c.y)
    if not win or (win.fullscreen or 0) ~= 0 then return end
    local u, v = (c.x - win.at.x) / win.size.x, (c.y - win.at.y) / win.size.y
    local zx, zy = rz_zone(u), rz_zone(v)
    local ax, ay = 1, 1
    if zx ~= 0 and zy == 0 then ay = 0 end -- left/right edge: width only
    if zy ~= 0 and zx == 0 then ax = 0 end -- top/bottom edge: height only
    if zx == 0 then zx = u < 0.5 and -1 or 1 end -- centre: nearest corner, like stock
    if zy == 0 then zy = v < 0.5 and -1 or 1 end
    rz_begin(win, c, zx, zy, ax, ay, "super")
end

for _, key in ipairs(flatten_keybinds({ vars.kbResizeWindow, "SUPER + mouse:273" })) do
    hl.bind(key, rz_start)
    hl.bind(key, rz_stop, release)
end

-- Plain left-drag on the focused floating window's border. Hyprland's resize_on_border supplies
-- the hover cursor and the grab area; this handler takes the drag over to pin the unwanted axis
-- (edge -> one axis, corner -> both). It claims a press only where Hyprland shows the resize
-- cursor: outside the window rect, within border_size + extend_border_grab_area of it. Presses
-- on the window itself always reach the app (scrollbars and tabs on its edge pixels).
local CORNER_LEN = 28
-- The shell keeps a strip this wide on every screen edge to open its drawers
-- (Caelestia: max(border.thickness, 2); a thicker border is covered by the reserved area).
local SHELL_EDGE = 2
-- Full-screen layers that let clicks through while idle. Any other top/overlay layer under the
-- cursor owns the click: slurp, the area picker, hyprpicker, menus, notifications.
local CLICK_THROUGH = { ["caelestia-drawers"] = true, ["winswitch"] = true }

-- A bind runs before Hyprland's own hit test and hl.get_layers() has no input regions, so a
-- layer above the windows counts as soon as its box holds the cursor. The click-through ones
-- only count while they take keyboard focus (launcher or session menu open).
local function rz_layer_at(cx, cy)
    for _, l in ipairs(hl.get_layers()) do
        if l.mapped and (l.layer or 0) >= 2
            and cx >= l.x and cx < l.x + l.w and cy >= l.y and cy < l.y + l.h
            and (not CLICK_THROUGH[l.namespace] or (l.keyboard_interactivity or 0) ~= 0) then
            return true
        end
    end
    return false
end

-- The shell's own frame: the bar's reserved area plus the SHELL_EDGE strip on every screen edge.
local function rz_on_shell_frame(cx, cy)
    local m = hl.get_monitor_at_cursor()
    if not m then return false end
    -- monitor width/height are physical pixels, everything else is in layout coordinates
    local w, h = math.floor(m.width / m.scale + 0.5), math.floor(m.height / m.scale + 0.5)
    if (m.transform or 0) % 2 == 1 then w, h = h, w end
    local r = type(m.reserved) == "table" and m.reserved or {}
    local function pad(v) return math.max(v or 0, SHELL_EDGE) end
    return cx < m.x + pad(r.left) or cx >= m.x + w - pad(r.right)
        or cy < m.y + pad(r.top) or cy >= m.y + h - pad(r.bottom)
end

-- Returns "consume" when it claims the press. A claimed press lies outside the window rect, and
-- passing it on would make Hyprland click-focus (and click) whatever lies beside the border,
-- i.e. the focus flash. Returning nothing passes the press on.
local function border_start()
    -- a missed release must not leave a drag running or the native grab off
    if rz and rz.src == "border" then rz_stop() end
    rz_native(true)
    if hl.get_config("general.resize_on_border") ~= true then return end

    local c = hl.get_cursor_pos()
    local grab = (hl.get_config("general.border_size") or 0) + (hl.get_config("general.extend_border_grab_area") or 0)
    -- only the window that is on top at the cursor may be grabbed; a border hidden behind
    -- another window belongs to that window's body (or its own grab area), not to the one below
    -- (floating only: tiled windows keep the stock border resize)
    local win = rz_top_window(c.x, c.y, grab, true)
    if not win or (win.fullscreen or 0) ~= 0 then return end
    local x0, y0, x1, y1 = win.at.x, win.at.y, win.at.x + win.size.x, win.at.y + win.size.y
    local zx = c.x < x0 and -1 or c.x >= x1 and 1 or 0
    local zy = c.y < y0 and -1 or c.y >= y1 and 1 or 0
    if zx == 0 and zy == 0 then return end -- on the window itself: a normal click

    -- From here on the press is in win's border grab area.
    local on_shell = rz_on_shell_frame(c.x, c.y) or rz_layer_at(c.x, c.y)
    local act = hl.get_active_window()
    if not act or act.address ~= win.address then
        -- Only the focused window resizes by its border; Hyprland would resize this one too.
        local under = not on_shell and rz_top_window(c.x, c.y, 0, false) or nil
        if on_shell or (under and (not act or under.address ~= act.address)) then
            -- The shell, a picker or another unfocused window is under the cursor: pass the
            -- press with Hyprland's grab off, and the click lands there (for a window Hyprland
            -- re-runs its hit test, because that window is not the focused one).
            rz_native(false)
            return
        end
        -- Nothing, or only the focused window, is really under the cursor. Hyprland would not
        -- re-run its hit test then, and pointer focus still sits on `win` from hovering its
        -- grab area, so a passed press would raise and click `win`. Swallow it instead.
        return "consume"
    end
    -- On the shell's frame or under a picker the press is not ours; Hyprland's own grab skips
    -- layer surfaces, so staying out is enough.
    if on_shell then return end

    local nl, nr, nt, nb = c.x - x0, x1 - c.x, c.y - y0, y1 - c.y
    if zx ~= 0 and zy == 0 then
        if nt < CORNER_LEN then zy = -1 elseif nb < CORNER_LEN then zy = 1 end
    elseif zy ~= 0 and zx == 0 then
        if nl < CORNER_LEN then zx = -1 elseif nr < CORNER_LEN then zx = 1 end
    end
    -- stop the built-in border resize from also acting on this drag (restored in rz_stop)
    rz_native(false)
    rz_begin(win, c, zx ~= 0 and zx or 1, zy ~= 0 and zy or 1, zx ~= 0 and 1 or 0, zy ~= 0 and 1 or 0, "border")
    return "consume"
end

-- Errors would otherwise vanish inside the pcall below and silently kill border resizing.
local rz_errors = 0
local function rz_log(err)
    rz_errors = rz_errors + 1
    if rz_errors > 20 then return end
    local dir = os.getenv("XDG_CACHE_HOME") or ((os.getenv("HOME") or "") .. "/.cache")
    local f = io.open(dir .. "/hypr-border-resize.log", "a")
    if f then
        f:write(os.date("%Y-%m-%d %H:%M:%S "), tostring(err), "\n")
        f:close()
    end
end

-- Consuming bind that passes every press it doesn't claim. Passing is the default on purpose:
-- if border_start errors, a consuming LMB bind would otherwise swallow every left click.
hl.bind("mouse:272", function()
    local ok, res = pcall(border_start)
    if not ok then pcall(rz_log, res) end
    if ok and res == "consume" then return end
    return { pass_event = true }
end)
hl.bind("mouse:272", function()
    if rz and rz.src == "border" then rz_stop() end
    rz_native(true)
end, { release = true, non_consuming = true })

-- Window actions (continued)
create_bind(vars.kbCenterWindow, hl.dsp.window.center())
create_bind(vars.kbNormalizeWindow, function()
    hl.dispatch(hl.dsp.window.resize(fn.resize_by_screen(55, 70)))
    hl.dispatch(hl.dsp.window.center())
end)
create_bind(vars.kbWindowPip, function()
    local a = hl.get_active_window()
    if a then
        local pip = fn.move_actions(a) or {}
        if not a.floating then table.insert(pip, 1, hl.dsp.window.float()) end
        table.insert(pip, hl.dsp.window.pin({ action = "on", window = "address:" .. a.address }))

        for _, x in ipairs(pip) do
            hl.dispatch(x)
        end
    end
end)
create_bind(vars.kbPinWindow, hl.dsp.window.pin())
create_bind(vars.kbWindowFullscreen, hl.dsp.window.fullscreen({ mode = "fullscreen" }))
create_bind(vars.kbWindowBorderedFullscreen, hl.dsp.window.fullscreen({ mode = "maximized" }))
create_bind(vars.kbToggleWindowFloating, hl.dsp.window.float())
create_bind(vars.kbCloseWindow, hl.dsp.window.close())

-- Special workspace toggles
create_bind(vars.kbSpecialWs, fn.toggle("specialws"))
create_bind(vars.kbSystemMonitorWs, fn.toggle("sysmon"))
create_bind(vars.kbMusicWs, fn.toggle("music"))
create_bind(vars.kbCommunicationWs, fn.toggle("communication"))
create_bind(vars.kbTodoWs, fn.toggle("todo"))

-- Apps
create_bind(vars.kbTerminal, hl.dsp.exec_cmd(vars.terminal))
create_bind(vars.kbBrowser, hl.dsp.exec_cmd(vars.browser))
create_bind(vars.kbEditor, hl.dsp.exec_cmd(vars.editor))
create_bind(vars.kbFileExplorer, hl.dsp.exec_cmd(vars.fileExplorer))
create_bind(vars.kbAudioSettings, hl.dsp.exec_cmd(vars.audioSettings))

-- Utilities
create_bind(vars.kbScreenshot, hl.dsp.exec_cmd("caelestia screenshot"), locked)
create_bind(vars.kbScreenshotFreeze, hl.dsp.global("caelestia:screenshotFreeze"))
create_bind(vars.kbScreenshotRegion, hl.dsp.global("caelestia:screenshot"))
create_bind(vars.kbRecord, hl.dsp.exec_cmd("caelestia record"))
create_bind(vars.kbRecordSound, hl.dsp.exec_cmd("caelestia record -s"))
create_bind(vars.kbRecordRegion, hl.dsp.exec_cmd("caelestia record -r"))
create_bind(vars.kbColorPicker, hl.dsp.exec_cmd("hyprpicker -a"))

-- Brightness
create_bind("XF86MonBrightnessUp", hl.dsp.global("caelestia:brightnessUp"), locked)
create_bind("XF86MonBrightnessDown", hl.dsp.global("caelestia:brightnessDown"), locked)

-- Media
create_bind({ vars.kbMediaToggle, "XF86AudioPlay", "XF86AudioPause" }, hl.dsp.global("caelestia:mediaToggle"), locked)
create_bind({ vars.kbMediaNext, "XF86AudioNext" }, hl.dsp.global("caelestia:mediaNext"), locked)
create_bind({ vars.kbMediaPrev, "XF86AudioPrev" }, hl.dsp.global("caelestia:mediaPrev"), locked)
create_bind({ vars.kbMediaStop, "XF86AudioStop" }, hl.dsp.global("caelestia:mediaStop"), locked)

-- Volume
create_bind({ vars.kbVolumeMute, "XF86AudioMute" }, hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"), locked)
create_bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"), locked)
create_bind(
    "XF86AudioRaiseVolume",
    hl.dsp.exec_cmd(
        "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume -l " ..
        (vars.volumeMax / 100) .. " @DEFAULT_AUDIO_SINK@ " .. vars.volumeStep .. "%+"
    ),
    locked_repeating
)
create_bind(
    "XF86AudioLowerVolume",
    hl.dsp.exec_cmd(
        "wpctl set-mute @DEFAULT_AUDIO_SINK@ 0; wpctl set-volume @DEFAULT_AUDIO_SINK@ " .. vars.volumeStep .. "%-"
    ),
    locked_repeating
)

-- Sleep
create_bind(vars.kbSleep, hl.dsp.exec_cmd(vars.sleepGestureCmd), locked)

-- Clipboard and emoji picker
create_bind(vars.kbClipboard, hl.dsp.exec_cmd("pkill fuzzel || caelestia clipboard"))
create_bind(vars.kbClipboardDel, hl.dsp.exec_cmd("pkill fuzzel || caelestia clipboard -d"))
create_bind(vars.kbEmoji, hl.dsp.exec_cmd("pkill fuzzel || caelestia emoji -p"))
create_bind(
    vars.kbClipboardPasteLatest,
    hl.dsp.exec_cmd('sleep 0.5s && ydotool type -d 1 "$(cliphist list | head -1 | cliphist decode)"'),
    locked
)

-- Testing
create_bind(
    "SUPER + ALT + F12",
    hl.dsp.exec_cmd(
        "notify-send -u low -i dialog-information-symbolic 'Test notification' " ..
        [["Here's a really long message to test truncation and wrapping\nYou can middle click or flick this notification to dismiss it!"]] ..
        " -a 'Shell' -A 'Test1=I got it!' -A 'Test2=Another action'"
    )
)
