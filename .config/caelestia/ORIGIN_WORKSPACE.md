# Origin workspace

Windows spawned by a process tree open on the workspace of the terminal that
started them, not on the workspace you are currently looking at.

Typical case: an agent working in a terminal on workspace 1 starts the Android
emulator or React Native DevTools while you are on workspace 2. Without this,
those windows land on workspace 2.

## Files changed

| File | Change |
|---|---|
| `~/.config/caelestia/user/origin_workspace.lua` | New. The module, with its config table at the top. |
| `~/.config/caelestia/hypr-user.lua` | Added `require("user.origin_workspace")`. |
| `~/.config/ghostty/config.ghostty` | Added `gtk-single-instance = false` and `linux-cgroup = always`. |

Runtime files (per boot, in `$XDG_RUNTIME_DIR/hypr/`):

| File | Purpose |
|---|---|
| `origin-workspace.log` | Decisions, only when `debug = true`. |
| `origin-workspace-pairs` | Shell PID to window address map, only with `pairing = true`. |
| `origin-workspace-history` | Focus intervals of terminal windows, only with `pairing = true`. |

## How it works

The module runs inside Hyprland's Lua config. It listens to the `window.open`
event, resolves the origin terminal window for the new window's PID, and moves
the window there with `hl.dsp.window.move({ follow = false })`. Focus stays on
your current workspace. No daemon, no socket polling.

Resolution order for a new window with PID `p`:

1. **Parent chain.** Walk `PPid` from `/proc/<pid>/status` until a PID that
   owns exactly one Hyprland window. Cheap and exact, but the chain is cut for
   daemonised or reparented processes. The Android emulator ends up with
   parent PID 1.
2. **Cgroup scope.** Read `/proc/<pid>/cgroup`. Cgroup membership is
   inherited and survives reparenting.
   - `app-ghostty-surface-transient-<shell pid>.scope`: ghostty puts every
     surface's shell in its own scope. The shell's parent is the ghostty
     process, which owns the window.
   - `tmux-spawn-<uuid>.scope`: tmux puts every pane in its own scope. The
     pane PID maps to a session, the session to its attached clients, and the
     most recently active client is resolved recursively.
   - Any other `app-*.scope` (app2unit, uwsm, systemd-run): a window owner
     inside the scope. The login session scope is deliberately excluded
     because it holds everything Hyprland itself ever launched.
3. **Pairing** (off by default). For a single-instance terminal, one process
   owns many windows, so step 1 and 2 are ambiguous. Instead, every new shell
   the terminal spawns is paired with the terminal window that was focused when
   the shell started. Ghostty spawns a surface's shell only after the window
   is mapped and focused, and tabs and splits are created in the focused
   window, so the shell's start time falls inside that window's focus interval.
   Heuristic, but hard to fool in practice.

A window is only redirected when the resolved origin's class matches
`terminal_classes`, the target workspace is not a special workspace, the new
window is not pinned, and its class does not match `ignore_classes`.

## Why ghostty runs one process per window now

Ghostty defaults to a single process for all windows, so every window reports
the same PID and Hyprland cannot tell them apart. With
`gtk-single-instance = false` each window is its own process, and
`linux-cgroup = always` keeps the per-surface scopes that step 2 relies on.
This makes resolution deterministic at the cost of memory per window. The
alternative, the pairing heuristic, is implemented but disabled.

Terminals opened before this change still belong to the old single-instance
process. Anything spawned from them is ambiguous and left alone. Reopen those
terminals to get the new behaviour.

## Configuration

Edit the `config` table at the top of `origin_workspace.lua` and run
`hyprctl reload`. The reload applies asynchronously, allow a few seconds.

| Key | Default | Meaning |
|---|---|---|
| `enabled` | `true` | Master switch. |
| `process_tree` | `true` | Steps 1 and 2. Needs one terminal process per window. |
| `tmux` | `true` | Resolve tmux panes to the attached client. Needs `io.popen`. |
| `pairing` | `false` | Step 3, for a single-instance terminal. Needs `io.popen`. |
| `terminal_classes` | ghostty | Lua patterns. Redirect only when the origin window's class matches. Empty = any origin. |
| `ignore_classes` | `{}` | Lua patterns. New windows matching these are never redirected. |
| `debug` | `false` | Write decisions to the log. |

To go back to single-instance ghostty, remove the two lines from
`config.ghostty`, set `process_tree = false` and `pairing = true`.

## Known limitations

- No moves while there is no real display (the target workspace or the new
  window's workspace has no monitor, or only Hyprland's `FALLBACK` output
  exists). Hyprland 0.56.2 segfaults in `moveWindowToWorkspace` when a
  floating window is moved to a workspace without a monitor. This happened
  twice (2026-10-02 19:27 and 2026-10-04 14:29) when the Android emulator
  opened while the monitor had dropped off DisplayPort after `dpms off`. The
  crash restarted Hyprland in safe mode, which took the lock screen with it.
- The window is mapped before the module can move it, so it shows on your
  current workspace for a frame or two before it jumps. External code has no
  pre-map hook.
- A tmux session attached from several terminal windows resolves to the most
  recently active client.
- Pairing state is per boot. Shells that started before the module was first
  loaded on a boot have no focus history and stay unpaired.

## Debugging

Set `debug = true`, reload, reproduce, then read
`$XDG_RUNTIME_DIR/hypr/origin-workspace.log`. Each decision logs the new
window's class and PID, the origin window and workspace, and which strategy
resolved it. Errors inside the handler are caught and logged there too.

Useful checks:

```sh
hyprctl clients -j | jq '.[] | {pid, class, workspace: .workspace.id}'
cat /proc/<pid>/cgroup
systemctl --user list-units 'app-ghostty-surface-transient-*'
tmux list-panes -a -F '#{pane_pid} #{session_name}'
tmux list-clients -F '#{client_pid} #{client_activity} #{client_session}'
```

Hyprland's `hyprctl dispatch` takes Lua. To open a terminal on a hidden
workspace for testing:

```sh
hyprctl dispatch "hl.dsp.exec_cmd([[ghostty -e sleep 60]], { workspace = \"9 silent\" })"
```

Note that ghostty starts a surface's command only once the window is visible,
so a terminal opened on a hidden workspace has no shell until you look at it.
