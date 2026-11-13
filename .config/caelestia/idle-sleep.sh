#!/bin/sh
# Idle sleep action for caelestia shell.
# Suspends (then hibernates) only when the active power profile is NOT performance.
profile=$(powerprofilesctl get 2>/dev/null)
case "$profile" in
    performance)
        exit 0 ;;
    *)
        [ -n "$IDLE_SLEEP_DRY_RUN" ] && { echo "would suspend (profile: $profile)"; exit 0; }
        exec /home/benno/.config/caelestia/lock-then-sleep.sh ;;
esac
