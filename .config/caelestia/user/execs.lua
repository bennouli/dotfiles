-----------------
--- AUTOSTART ---
-----------------

-- Autostart necessary processes (like notifications daemons, status bars, etc.)
-- Or execute your favorite apps at launch like this:

-- exec-once = terminal
-- exec-once = nm-applet &
hl.on("hyprland.start", function()
	-- hl.exec_cmd("hypridle & waybar & hyprpaper & dunst & hyprpolkitagent & kanshi & ")
	hl.exec_cmd("hyprland-per-window-layout")
	hl.exec_cmd("kanshi")
	hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
	hl.exec_cmd("systemctl --user import-environment WAYLAND_DISPLAY XDG_CURRENT_DESKTOP")
	hl.exec_cmd("systemctl --user start hyprpolkitagent")
	hl.exec_cmd("1password --silent")
	hl.exec_cmd("easyeffects --gapplication-service")
	-- alt-tab window switcher daemon. WINSWITCH_DEBUG=1 logs every switch and
	-- focus event to ~/.cache/hypr-winswitch.log (debugging focus order; drop
	-- the env and redirect once done).
	hl.exec_cmd("WINSWITCH_DEBUG=1 " .. os.getenv("HOME") .. "/.local/bin/hypr-winswitch 2>>" .. os.getenv("HOME") .. "/.cache/hypr-winswitch.log")
	hl.exec_cmd("xhost +si:localuser:root")
end)

hl.exec_cmd("gsettings set org.gnome.desktop.interface gtk-theme 'WhiteSur-Dark'") -- for GTK3 apps
hl.exec_cmd("gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' ") -- for GTK4 apps
