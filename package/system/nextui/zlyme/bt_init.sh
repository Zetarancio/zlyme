#!/bin/sh
# NextUI settings.elf calls $SYSTEM_PATH/etc/bluetooth/bt_init.sh.
# RTL8733BU is btusb after WiFi, not stock rtk_btusb / hciattach ttyS1.
# zlyme-bluetooth enable and disable own hardware, BlueZ, adapter state,
# and the saved Bluetooth flag.
. /etc/zlyme.conf

start_bt() {
	[ -x /usr/sbin/zlyme-bluetooth ] || return 1
	/usr/sbin/zlyme-bluetooth enable || return 1
}

stop_bt() {
	[ -x /usr/sbin/zlyme-bluetooth ] || return 1
	/usr/sbin/zlyme-bluetooth disable || return 1
}

case "$1" in
	start) start_bt ;;
	stop) stop_bt ;;
	restart) stop_bt; start_bt ;;
	*) echo "Usage: $0 {start|stop|restart}" >&2; exit 1 ;;
esac
