#!/bin/sh
# Lock the session, give the lock surface time to render, then sleep.
# Caelestia holds no logind delay inhibitor, so locking from PrepareForSleep
# races the GPU going down; lock first instead. Usage: lock-then-sleep.sh [systemctl verb]
qs -c caelestia ipc call lock lock >/dev/null 2>&1
sleep 2
exec systemctl "${1:-suspend-then-hibernate}"
