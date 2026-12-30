#!/bin/sh
# MTP on the lower USB-C port for this visit only. The screen owns the
# transfer: MENU+START and a normal exit both stop it.
# Comment out to skip this pak's log (About → System logs).
[ -r /usr/share/zlyme/pak-log.sh ] && . /usr/share/zlyme/pak-log.sh
exec "${ZLYME_USB_NATIVE_LAUNCH:-/usr/lib/zlyme/usb-transfer-launch}"
