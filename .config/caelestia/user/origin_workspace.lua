-- Origin workspace
--
-- Open new windows on the workspace of the terminal whose process tree spawned
-- them, instead of on the workspace you happen to be looking at. Typical case:
-- an agent working in a terminal on workspace 1 starts an emulator or devtools
-- while you are on workspace 2.
--
-- How a window's origin is found (in order):
--   1. "process_tree": walk the window's parent PIDs until one owns a window.
--      Cheap and exact, but the chain is cut for daemonised or reparented
--      processes (the Android emulator has parent PID 1).
--   2. "process_tree" cgroup fallback: read the systemd scope the process lives
--      in. Ghostty puts every surface's shell in
--      app-ghostty-surface-transient-<shell pid>.scope and tmux puts every pane
--      in tmux-spawn-<uuid>.scope. Cgroup membership survives reparenting.
--      The shell's parent is the terminal process, which owns the window.
--      Needs one terminal process per window, i.e. ghostty with
--      `gtk-single-instance = false` and `linux-cgroup = always`.
--   3. "pairing": for a single-instance terminal (one process, many windows) the
--      parent PID is ambiguous. Instead, every new shell the terminal spawns is
--      paired with the terminal window that was focused when the shell started
--      (a new window is focused on map; tabs and splits open in the focused
--      window). Heuristic, and needs io.popen.
--
-- Debug log: $XDG_RUNTIME_DIR/hypr/origin-workspace.log (when debug = true).

local config = {
	enabled = true,

	-- Strategy 1 + 2: parent PIDs, then systemd cgroup scopes.
	process_tree = true,

	-- Follow processes inside tmux panes to the terminal window whose tmux
	-- client is attached to that session (most recently active client wins).
	-- Needs io.popen.
	tmux = true,

	-- Strategy 3: pair new shells with the focused terminal window.
	-- Only useful for a single-instance terminal. Needs io.popen.
	pairing = false,

	-- Windows are only redirected when the origin window's class matches one
	-- of these Lua patterns. Empty table = any origin window.
	terminal_classes = { "^com%.mitchellh%.ghostty$" },

	-- New windows whose class matches one of these Lua patterns are never
	-- redirected.
	ignore_classes = {},

	-- Write decisions to the debug log.
	debug = false,
}

---------------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------------

local runtime_dir = (os.getenv("XDG_RUNTIME_DIR") or "/tmp") .. "/hypr"
local log_path = runtime_dir .. "/origin-workspace.log"
local pairs_path = runtime_dir .. "/origin-workspace-pairs"
local history_path = runtime_dir .. "/origin-workspace-history"

local function log(fmt, ...)
	if not config.debug then
		return
	end
	local f = io.open(log_path, "a")
	if not f then
		return
	end
	f:write(os.date("%H:%M:%S "), string.format(fmt, ...), "\n")
	f:close()
end

local function read_file(path)
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local s = f:read("*a")
	f:close()
	return s
end

local has_popen = type(io.popen) == "function"

local function popen_lines(cmd)
	if not has_popen then
		return nil
	end
	local ok, p = pcall(io.popen, cmd, "r")
	if not ok or not p then
		has_popen = false
		log("io.popen unavailable: %s", tostring(p))
		return nil
	end
	local lines = {}
	for line in p:lines() do
		lines[#lines + 1] = line
	end
	p:close()
	return lines
end

local function matches_any(value, patterns)
	if not value then
		return false
	end
	for _, pat in ipairs(patterns) do
		if value:match(pat) then
			return true
		end
	end
	return false
end

local function real_monitor_present()
	for _, m in pairs(hl.get_monitors() or {}) do
		if m.name and m.name ~= "FALLBACK" then
			return true
		end
	end
	return false
end

local function is_terminal(w)
	return #config.terminal_classes == 0 or matches_any(w.class, config.terminal_classes)
end

---------------------------------------------------------------------------
-- /proc and cgroup access
---------------------------------------------------------------------------

local function ppid_of(pid)
	local s = read_file("/proc/" .. pid .. "/status")
	return s and tonumber(s:match("\nPPid:%s*(%d+)"))
end

local function pid_alive(pid)
	return read_file("/proc/" .. pid .. "/status") ~= nil
end

-- Returns the cgroup v2 path, e.g. "/user.slice/.../app-foo.scope"
local function cgroup_of(pid)
	local s = read_file("/proc/" .. pid .. "/cgroup")
	return s and s:match("0::(%S+)")
end

local function cgroup_pids(cgroup)
	local pids = {}
	local s = read_file("/sys/fs/cgroup" .. cgroup .. "/cgroup.procs")
	if s then
		for p in s:gmatch("%d+") do
			pids[#pids + 1] = tonumber(p)
		end
	end
	return pids
end

-- Seconds since boot at which the process started.
local function start_time(pid)
	local s = read_file("/proc/" .. pid .. "/stat")
	local rest = s and s:match("%)%s+(.*)$") -- everything after "(comm)"
	if not rest then
		return nil
	end
	local i, ticks = 0, nil
	for field in rest:gmatch("%S+") do
		i = i + 1
		if i == 20 then -- field 22 of stat: starttime in clock ticks
			ticks = tonumber(field)
			break
		end
	end
	return ticks and ticks / 100
end

local function uptime()
	local s = read_file("/proc/uptime")
	return s and tonumber(s:match("^(%S+)")) or 0
end

-- Child PIDs of a process, across all of its threads. Needs io.popen to list
-- /proc/<pid>/task.
local function children_of(pid)
	local out = {}
	local tids = popen_lines("ls /proc/" .. pid .. "/task 2>/dev/null")
	for _, tid in ipairs(tids or {}) do
		local s = read_file("/proc/" .. pid .. "/task/" .. tid .. "/children")
		if s then
			for c in s:gmatch("%d+") do
				out[#out + 1] = tonumber(c)
			end
		end
	end
	return out
end

---------------------------------------------------------------------------
-- Window lookup
---------------------------------------------------------------------------

-- pid -> { window = HL.Window, count = number of windows with that pid }
local function windows_by_pid()
	local map = {}
	for _, w in pairs(hl.get_windows() or {}) do
		if w.pid and w.pid > 0 then
			local e = map[w.pid]
			if e then
				e.count = e.count + 1
			else
				map[w.pid] = { window = w, count = 1 }
			end
		end
	end
	return map
end

-- Walk up the parent chain until a PID that owns exactly one window is found.
-- A PID owning several windows is ambiguous and yields nil.
local function window_up_tree(pid, by_pid, include_self)
	local cur = include_self and pid or ppid_of(pid)
	for _ = 1, 64 do
		if not cur or cur <= 1 then
			return nil
		end
		local e = by_pid[cur]
		if e then
			if e.count == 1 then
				return e.window
			end
			log("pid %d owns %d windows, ambiguous", cur, e.count)
			return nil
		end
		cur = ppid_of(cur)
	end
	return nil
end

---------------------------------------------------------------------------
-- tmux: pane cgroup -> session -> most recently active attached client
---------------------------------------------------------------------------

local function tmux_client_for(cgroup)
	local panes = popen_lines("tmux list-panes -a -F '#{pane_pid} #{session_name}' 2>/dev/null")
	if not panes or #panes == 0 then
		return nil
	end
	local session_by_pane = {}
	for _, line in ipairs(panes) do
		local p, s = line:match("^(%d+)%s+(.+)$")
		if p then
			session_by_pane[tonumber(p)] = s
		end
	end

	local session
	for _, p in ipairs(cgroup_pids(cgroup)) do
		if session_by_pane[p] then
			session = session_by_pane[p]
			break
		end
	end
	if not session then
		return nil
	end

	local clients = popen_lines("tmux list-clients -F '#{client_pid} #{client_activity} #{client_session}' 2>/dev/null")
	local best, best_activity
	for _, line in ipairs(clients or {}) do
		local p, t, s = line:match("^(%d+)%s+(%d+)%s+(.+)$")
		if s == session and (not best_activity or tonumber(t) > best_activity) then
			best, best_activity = tonumber(p), tonumber(t)
		end
	end
	log("tmux: session %q -> client pid %s", session, tostring(best))
	return best
end

---------------------------------------------------------------------------
-- Pairing: shell pid -> terminal window address
---------------------------------------------------------------------------

local pair_map = {} -- shell pid -> window address
local active_history = {} -- { address, from, to } intervals of focused terminal windows

local function load_pairs()
	local s = read_file(pairs_path)
	if not s then
		return
	end
	for pid, addr in s:gmatch("(%d+)%s+(%S+)") do
		pair_map[tonumber(pid)] = addr
	end
end

local function save_pairs()
	local f = io.open(pairs_path, "w")
	if not f then
		return
	end
	for pid, addr in pairs(pair_map) do
		f:write(pid, " ", addr, "\n")
	end
	f:close()
end

local function load_history()
	local s = read_file(history_path)
	if not s then
		return
	end
	for addr, from, to in s:gmatch("(%S+)%s+(%S+)%s+(%S+)") do
		active_history[#active_history + 1] = { address = addr, from = tonumber(from), to = tonumber(to) }
	end
end

local function save_history()
	local f = io.open(history_path, "w")
	if not f then
		return
	end
	for _, h in ipairs(active_history) do
		f:write(h.address, " ", h.from, " ", h.to or "inf", "\n")
	end
	f:close()
end

local function terminal_windows()
	local out = {}
	for _, w in pairs(hl.get_windows() or {}) do
		if is_terminal(w) and w.pid and w.pid > 0 then
			out[#out + 1] = w
		end
	end
	return out
end

local function record_active(w)
	local now = uptime()
	local last = active_history[#active_history]
	if last and not last.to then
		last.to = now
	end
	if w and is_terminal(w) then
		active_history[#active_history + 1] = { address = w.address, from = now }
		if #active_history > 32 then
			table.remove(active_history, 1)
		end
	end
	save_history()
end

local function window_active_at(t)
	for i = #active_history, 1, -1 do
		local h = active_history[i]
		if t >= h.from and (not h.to or t < h.to) then
			return h.address
		end
	end
	return nil
end

-- Assign every shell the terminal has spawned that is not paired yet.
local function pairing_sweep()
	if not config.pairing then
		return
	end

	local alive = {}
	local seen_pid = {}
	local unpaired = {}
	for _, w in ipairs(terminal_windows()) do
		alive[w.address] = true
		if not seen_pid[w.pid] then
			seen_pid[w.pid] = true
			for _, shell in ipairs(children_of(w.pid)) do
				if not pair_map[shell] then
					unpaired[#unpaired + 1] = { pid = shell, start = start_time(shell) or 0 }
				end
			end
		end
	end

	local changed = false
	for pid, addr in pairs(pair_map) do
		if not alive[addr] or not pid_alive(pid) then
			pair_map[pid] = nil
			changed = true
		end
	end

	-- Ghostty spawns a surface's shell only after the window is mapped and
	-- focused, so a shell's start time falls inside the interval during which
	-- its window was the active one (new windows get focus on map; tabs and
	-- splits are created in the focused window).
	for _, shell in ipairs(unpaired) do
		local addr = window_active_at(shell.start)
		if addr and alive[addr] then
			pair_map[shell.pid] = addr
			log("pairing: shell %d -> focused window %s", shell.pid, addr)
			changed = true
		end
	end

	if changed then
		save_pairs()
	end
end

---------------------------------------------------------------------------
-- Resolution
---------------------------------------------------------------------------

local function resolve_origin(pid, depth)
	depth = depth or 0
	if depth > 3 or not pid or pid <= 1 then
		return nil
	end

	local by_pid = windows_by_pid()

	if config.process_tree then
		local w = window_up_tree(pid, by_pid, false)
		if w then
			return w, "parent chain"
		end
	end

	local cgroup = cgroup_of(pid)
	local scope = cgroup and cgroup:match("([^/]+)$")
	if not scope then
		return nil
	end

	local shell = tonumber(scope:match("^app%-ghostty%-surface%-transient%-(%d+)%.scope$"))
	if shell then
		if config.pairing then
			pairing_sweep()
			local addr = pair_map[shell]
			local w = addr and hl.get_window("address:" .. addr)
			if w then
				return w, "pairing"
			end
		end
		if config.process_tree then
			local w = window_up_tree(shell, by_pid, true)
			if w then
				return w, "ghostty scope"
			end
		end
		return nil
	end

	if config.tmux and scope:match("^tmux%-spawn%-") then
		local client = tmux_client_for(cgroup)
		if client then
			return resolve_origin(client, depth + 1)
		end
		return nil
	end

	-- Generic per-launch app scope (app2unit, uwsm, systemd-run): a window
	-- owner inside it. Restricted to app-*.scope: the login session scope holds
	-- everything Hyprland itself ever launched and would match unrelated windows.
	if config.process_tree and scope:match("^app%-.*%.scope$") then
		for _, p in ipairs(cgroup_pids(cgroup)) do
			local e = by_pid[p]
			if e and e.count == 1 and p ~= pid then
				return e.window, "scope member"
			end
		end
	end

	return nil
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local function on_open(w)
	if not config.enabled or not w or not w.pid or w.pid <= 0 then
		return
	end

	if w.pinned or matches_any(w.class, config.ignore_classes) then
		return
	end

	local origin, how = resolve_origin(w.pid)
	if not origin or origin.address == w.address or not is_terminal(origin) then
		return
	end

	local target = origin.workspace
	if not target or target.special then
		return
	end

	-- Never move while the display is gone (e.g. the monitor dropped off
	-- DisplayPort after dpms off). Hyprland 0.56.2 segfaults in
	-- moveWindowToWorkspace when moving a floating window to a workspace without a
	-- real monitor; pcall cannot catch that, so check before dispatching.
	if not target.monitor or not w.workspace or not w.workspace.monitor or not real_monitor_present() then
		log("%s (pid %d): no usable monitor, not moving", tostring(w.class), w.pid)
		return
	end
	local current = w.workspace and w.workspace.id
	log("%s (pid %d) on workspace %s, origin %s on workspace %s via %s", tostring(w.class), w.pid,
		tostring(current), tostring(origin.class), tostring(target.id), how)
	if current == target.id then
		return
	end

	hl.dispatch(hl.dsp.window.move({ window = w, workspace = target.id, follow = false }))
end

if config.enabled then
	load_pairs()
	load_history()
	log("origin_workspace loaded: process_tree=%s tmux=%s pairing=%s popen=%s", tostring(config.process_tree),
		tostring(config.tmux), tostring(config.pairing), tostring(has_popen))

	hl.on("window.open", function(w)
		local ok, err = pcall(on_open, w)
		if not ok then
			log("error: %s", tostring(err))
		end
	end)

	if config.pairing then
		hl.on("window.active", function(w)
			pcall(record_active, w)
		end)
	end
end
