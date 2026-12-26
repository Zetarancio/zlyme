#!/bin/sh
# Keep the native UI as the zlyme-pak-spawn session leader. The USB
# owner's detached reaper watches this identity after a crash or kill.
exec /usr/bin/zlyme-ui --shell --usb-transfer
