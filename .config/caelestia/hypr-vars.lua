local scheme = require("scheme.current")

return {
	------------------
	---- HYPRLAND ----
	------------------

	-- Apps
	terminal = "ghostty",
	browser = "brave",
	editor = "neovim",
	fileExplorer = "nautilus",
	audioSettings = "pwvucontrol",

	-- Touchpad
	touchpadDisableTyping = true,
	touchpadScrollFactor = 0.3,
	gestureFingers = 3,
	workspaceSwipeFingers = 4,
	gestureFingersMore = 4,

	-- Blur
	blurEnabled = true,
	blurSpecialWs = false,
	blurPopups = true,
	blurInputMethods = true,
	blurSize = 8,
	blurPasses = 2,
	blurXray = false,

	-- Shadow
	shadowEnabled = false,
	shadowRange = 15,
	shadowRenderPower = 4,
	shadowColour = "rgba(" .. scheme.inversePrimary .. "10)",

	-- Gaps
	workspaceGaps = 5,
	windowGapsIn = 4,
	windowGapsOut = 4,
	singleWindowGapsOut = 0,

	-- Window styling
	windowOpacity = 1,
	windowRounding = 10,
	windowBorderSize = 2,
	activeWindowBorderColour = "rgba(" .. scheme.primary .. "e6)",
	inactiveWindowBorderColour = "rgba(" .. scheme.onSurfaceVariant .. "11)",

	-- Misc
	volumeStep = 5,
	volumeMax = 100,
	cursorTheme = "sweet-cursors",
	cursorSize = 24,
	sleepGestureCmd = "/home/benno/.config/caelestia/lock-then-sleep.sh",

	------------------
	---- KEYBINDS ----
	------------------

	-- Modifier only, the actual binds will be mod + 0-9. These should be strings and not arrays.
	kbGoToWs = "SUPER",
	kbGoToWsGroup = "CTRL + SUPER",
	kbMoveWinToWs = "SUPER + SHIFT",
	kbMoveWinToWsGroup = "CTRL + SUPER + ALT",

	-- All the following binds can be either an array of binds to bind multiple keys, or a single string.

	-- Workspaces
	kbMoveWinToWsSpecial = { "CTRL + SUPER + SHIFT + Up" },
	kbMoveWinFromWsSpecial = "CTRL + SUPER + SHIFT + Down",
	kbMoveWinToWsNext = { "SUPER + ALT + mouse_down", "SUPER + ALT + Page_Down", "CTRL + SUPER + SHIFT + Right" },
	kbMoveWinToWsPrev = { "SUPER + ALT + mouse_up", "SUPER + ALT + Page_Up", "CTRL + SUPER + SHIFT + Left" },
	kbNextWs = { "SUPER + mouse_down", "CTRL + SUPER + Right", "SUPER + Page_Down" },
	kbPrevWs = { "SUPER + mouse_up", "CTRL + SUPER + Left", "SUPER + Page_Up" },
	kbNextWsGroup = "CTRL + SUPER + mouse_down",
	kbPrevWsGroup = "CTRL + SUPER + mouse_up",

	-- Window Group
	kbWindowCycleNext = "SUPER + TAB",
	kbWindowCyclePrev = "SHIFT + SUPER + TAB",
	kbWindowGroupCycleNext = "CTRL + SUPER + TAB",
	kbWindowGroupCyclePrev = "CTRL + SHIFT + SUPER + TAB",
	kbUngroup = "SUPER + U",
	kbToggleGroup = "SUPER + Comma",
	kbGroupLockActive = "SUPER + SHIFT + Comma",

	-- Window Actions
	kbWindowDecreaseWidth = { "SUPER + Minus", "SUPER + ALT + Left" },
	kbWindowIncreaseWidth = { "SUPER + Equal", "SUPER + ALT + Right" },
	kbWindowDecreaseHeight = { "SUPER + SHIFT + Minus", "SUPER + ALT + Up" },
	kbWindowIncreaseHeight = { "SUPER + SHIFT + Equal", "SUPER + ALT + Down" },

	kbMoveWindow = "SUPER + Z",
	kbResizeWindow = "SUPER + X",
	kbCenterWindow = "CTRL + SUPER + Backslash",
	kbNormalizeWindow = "CTRL + SUPER + ALT + Backslash",
	kbWindowPip = "SUPER + ALT + Backslash",
	kbPinWindow = "SUPER + P",
	kbWindowFullscreen = "SUPER + F",
	kbWindowBorderedFullscreen = "SUPER + ALT + F",
	kbToggleWindowFloating = "SUPER + ALT + Space",
	kbCloseWindow = "SUPER + C",

	-- Special workspaces toggles
	kbSpecialWs = "SUPER + S",
	kbSystemMonitorWs = "CTRL + SHIFT + Escape",
	kbMusicWs = "SUPER + M",
	kbCommunicationWs = "SUPER + D",
	kbTodoWs = "SUPER + R",

	-- Apps
	kbTerminal = "SUPER + Q",
	kbBrowser = "SUPER + W",
	kbEditor = "SUPER + C",
	kbFileExplorer = "SUPER + E",
	kbAudioSettings = "CTRL + ALT + V",

	-- Utilities
	kbScreenshot = "Print",
	kbScreenshotFreeze = "SUPER + SHIFT + S",
	kbScreenshotRegion = "SUPER + SHIFT + ALT + S",
	kbRecord = "CTRL + ALT + R",
	kbRecordSound = "SUPER + ALT + R",
	kbRecordRegion = "SUPER + SHIFT + ALT + R",
	kbColorPicker = "SUPER + SHIFT + C",

	-- Media
	kbMediaToggle = "CTRL + SUPER + Space",
	kbMediaNext = "CTRL + SUPER + Equal",
	kbMediaPrev = "CTRL + SUPER + Minus",
	kbMediaStop = "CTRL + SUPER + Backspace",
	kbVolumeMute = "SUPER + SHIFT + M",

	-- Misc
	kbLauncher = "SUPER + Space",
	kbSession = "CTRL + ALT + Delete",
	kbShowSidebar = "SUPER + N",
	kbClearNotifs = "CTRL + ALT + C",
	kbShowPanels = "SUPER + K",
	kbLock = "SUPER + L",
	kbRestoreLock = "SUPER + ALT + L",
	kbSleep = "SUPER + SHIFT + L",

	-- Clipboard and emoji picker
	kbClipboard = "SUPER + V",
	kbClipboardDel = "SUPER + ALT + V",
	kbClipboardPasteLatest = "CTRL + SHIFT + ALT + V",
	kbEmoji = "SUPER + Period",
}
