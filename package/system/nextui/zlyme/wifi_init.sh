#!/bin/sh
# NextUI settings.elf calls $SYSTEM_PATH/etc/wifi/wifi_init.sh.
# Drive Zlyme wifi, not stock Miyoo RTL8189 / dhcpcd.
. /etc/zlyme.conf

case "$1" in
	start)
		[ -x /usr/sbin/zlyme-wifi ] || exit 1
		/usr/sbin/zlyme-wifi enable
		;;
	stop)
		[ -x /usr/sbin/zlyme-wifi ] || exit 1
		/usr/sbin/zlyme-wifi disable
		;;
	*)
		echo "Usage: $0 {start|stop}" >&2
		exit 1
		;;
esac
