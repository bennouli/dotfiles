-- https://wiki.hypr.land/Configuring/Variables/#animations
-- Default curves, see https://wiki.hypr.land/Configuring/Animations/#curves

hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 }, { 0.32, 1 } } })
hl.curve("easeInOutCubic", { type = "bezier", points = { { 0.65, 0.05 }, { 0.36, 1 } } })
hl.curve("linear", { type = "bezier", points = { { 0, 0 }, { 1, 1 } } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 }, { 0.75, 1 } } })
hl.curve("quick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })
hl.curve("smoothIn", { type = "bezier", points = { { 0.24, 0.09 }, { 0.81, 1 } } })

--------------------------------------------------------------------------
-- macOS / iOS motion
--
-- Apple describes every spring as (response, dampingFraction). Hyprland wants
-- (stiffness, dampening), and with mass = 1 the conversion is exact:
--     stiffness = (2*pi / response)^2
--     dampening = 4*pi * dampingFraction / response
-- dampingFraction 1.0 is critical damping: fastest possible settle with zero
-- overshoot. Below 1.0 you get overshoot, which is what "bouncy" means.
--
-- These are SwiftUI's own presets run through that conversion, so the feel is
-- ported rather than guessed at:
--   appleSmooth = .smooth  (response 0.50, damping 1.00) - no overshoot at all
--   appleSnappy = .snappy  (response 0.50, damping 0.85) - a faint settle
--   appleGentle = .spring  (response 0.55, damping 0.86) - presentation weight
--------------------------------------------------------------------------
hl.curve("appleSnappyAlt", { type = "spring", mass = 0.51, stiffness = 200, dampening = 19.7 })
hl.curve("appleSmooth", { type = "spring", mass = 1, stiffness = 158, dampening = 25.1 })
hl.curve("appleSnappy", { type = "spring", mass = 1, stiffness = 158, dampening = 21.4 })
hl.curve("appleGentle", { type = "spring", mass = 1, stiffness = 130, dampening = 19.7 })
-- Direct geometry changes (fullscreen, retile, resize) get a shorter response
-- than presentation does - the travel is screen-sized, so a 0.5 response spends
-- too long crawling through the last few percent. Still critically damped.
hl.curve("appleQuick", { type = "spring", mass = 1, stiffness = 322, dampening = 35.9 })

-- Opacity is not a spring on Apple platforms - it is a plain ease-out, because a
-- spring on alpha would overshoot past 1.0 and visibly flicker. easeOutCubic.
hl.curve("appleFade", { type = "bezier", points = { { 0.33, 1 }, { 0.68, 1 } } })

-- Springs derive their own duration from the physics, so `speed` mostly stops
-- mattering on spring leaves; it is still set to the spring's natural settle
-- time so the timing is sane either way. Bezier leaves use it literally
-- (deciseconds: 2 = 200ms).
hl.animation({ leaf = "global", enabled = true, speed = 5, spring = "appleSmooth" })

-- Windows. Opening scales up from 92% with a faint settle, the way an app window
-- or a sheet arrives. Closing is quicker and fully damped - Apple never bounces
-- something on its way out.
hl.animation({ leaf = "windows", enabled = true, speed = 3.5, spring = "appleQuick" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 5, spring = "appleSnappy", style = "popin 92%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2.5, bezier = "appleFade", style = "popin 95%" })
-- Retiling, resizing, and the SUPER+Return fullscreen toggle all animate here -
-- Hyprland has no separate fullscreen leaf.
hl.animation({ leaf = "windowsMove", enabled = true, speed = 3.5, spring = "appleQuick" })

-- Focus ring. A quick colour fade, never a slide.
hl.animation({ leaf = "border", enabled = true, speed = 2.5, bezier = "appleFade" })

-- Opacity. Consistently shorter than motion, so things fade in as they arrive
-- rather than lagging behind the movement.
hl.animation({ leaf = "fade", enabled = true, speed = 2, bezier = "appleFade" })
hl.animation({ leaf = "fadeIn", enabled = true, speed = 2, bezier = "appleFade" })
hl.animation({ leaf = "fadeOut", enabled = true, speed = 1.5, bezier = "appleFade" })

-- Layers: menus, rofi, notifications. Menus on macOS are near-instant fades with
-- a barely-there scale, so these stay the fastest things on screen.
hl.animation({ leaf = "layers", enabled = true, speed = 3, spring = "appleSnappy" })
hl.animation({ leaf = "layersIn", enabled = true, speed = 3, spring = "appleSnappy", style = "popin 95%" })
hl.animation({ leaf = "layersOut", enabled = true, speed = 1.8, bezier = "appleFade", style = "fade" })
hl.animation({ leaf = "fadeLayersIn", enabled = true, speed = 1.8, bezier = "appleFade" })
hl.animation({ leaf = "fadeLayersOut", enabled = true, speed = 1.5, bezier = "appleFade" })

-- Spaces. The signature one. Critically damped so it never overshoots or
-- rebounds, which is what makes a macOS space swipe feel like it is attached to
-- your fingers instead of being played back at you.
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, spring = "appleSnappyAlt", style = "slide" })
hl.animation({ leaf = "workspacesIn", enabled = true, speed = 5, spring = "appleSnappyAlt", style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true, speed = 5, spring = "appleSnappyAlt", style = "slide" })

-- Scratchpad (SUPER+S) reads as a sheet presentation, so it gets the heavier
-- presentation spring and slides from the bottom.
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5, spring = "appleGentle", style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceIn", enabled = true, speed = 5, spring = "appleGentle", style = "slidevert" })
hl.animation({ leaf = "specialWorkspaceOut", enabled = true, speed = 3.5, bezier = "appleFade", style = "slidevert" })

hl.animation({ leaf = "zoomFactor", enabled = true, speed = 4, spring = "appleSmooth" })
