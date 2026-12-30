# shellcheck shell=sh
# shellcheck disable=SC2154 # work comes from test.sh
# Stand-ins in $work/bin for the USB suites: the MTP responder, mount and umount
# over a table in a file, and a frontend that only stays. ZLYME_FAKE_* make one
# of them fail or wait.
mkdir -p "$work/bin"
cat > "$work/bin/umtprd" << 'EOF'
#!/bin/sh
conf=
while [ $# -gt 0 ]; do
	if [ "$1" = "-conf" ]; then
		conf=$2
		shift 2
	else
		shift
	fi
done
	mode=${ZLYME_FAKE_UMTP:-ready}
child=
trap 'if [ -n "$child" ]; then kill -s TERM "$child" 2>/dev/null || true; fi; exit 0' TERM INT
case "$mode" in
	exit) exit 1 ;;
	noready) ;;
	ready)
		ep=$(sed -n 's/^usb_epin_path[[:space:]]*"\(.*\)".*/\1/p' "$conf")
		dir=$(dirname "$ep")
		: > "$dir/ep1"
		: > "$dir/ep2"
		: > "$dir/ep3"
		;;
	*) exit 1 ;;
esac
while :; do
	sleep 30 &
	child=$!
	wait "$child" || true
done
EOF
cat > "$work/bin/mount" << 'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "${ZLYME_USB_MOUNT_LOG:-/dev/null}"
typ=
prev=
dest=
for a in "$@"; do
	if [ "$prev" = "-t" ]; then
		typ=$a
	fi
	case "$a" in
		-*) ;;
		*) dest=$a ;;
	esac
	prev=$a
done
[ -n "$dest" ] || exit 1
case "$typ" in
	configfs)
		if [ "${ZLYME_FAKE_CONFIGFS_FAIL:-}" = 1 ]; then
			exit 1
		fi
		mkdir -p "$dest/usb_gadget"
		printf '%s %s %s %s %s %s\n' configfs "$dest" configfs rw 0 0 >> "$ZLYME_USB_MOUNTS"
		;;
	functionfs)
		if [ "${ZLYME_FAKE_MOUNT_FAIL:-}" = 1 ]; then
			exit 1
		fi
		if [ "${ZLYME_FAKE_BIND_FAIL:-}" = 1 ]; then
			chmod a-w "$ZLYME_USB_CONFIGFS/usb_gadget/zlyme-mtp/UDC" 2>/dev/null || true
		fi
		mkdir -p "$dest"
		: > "$dest/ep0"
		printf '%s %s %s %s %s %s\n' ffs "$dest" functionfs rw 0 0 >> "$ZLYME_USB_MOUNTS"
		;;
	*)
		exit 1
		;;
esac
EOF
cat > "$work/bin/umount" << 'EOF'
#!/bin/sh
dest=
for a in "$@"; do
	dest=$a
done
if [ -n "${ZLYME_FAKE_UMOUNT_DELAY:-}" ] && [ "$dest" = "${ZLYME_USB_FFS:-}" ]; then
	if [ -n "${ZLYME_FAKE_UMOUNT_MARK:-}" ]; then
		printf '%s\n' delay > "$ZLYME_FAKE_UMOUNT_MARK"
	fi
	sleep "$ZLYME_FAKE_UMOUNT_DELAY"
fi
tmp=$(mktemp)
if [ -f "$ZLYME_USB_MOUNTS" ]; then
	grep -F -v " ${dest} " "$ZLYME_USB_MOUNTS" > "$tmp" || true
else
	: > "$tmp"
fi
mv "$tmp" "$ZLYME_USB_MOUNTS"
# The configfs mountpoint is a directory that stays after umount.
# FunctionFS is created for the session and can go away with it.
if [ "$dest" != "${ZLYME_USB_CONFIGFS:-}" ]; then
	rm -rf "$dest"
fi
EOF
chmod 755 "$work/bin/umtprd" "$work/bin/mount" "$work/bin/umount"
cat > "$work/bin/hold-ui" << 'EOF'
#!/bin/sh
"$ZLYME_USB_TRANSFER" start-owned || exit 1
sleep 60
EOF
chmod 755 "$work/bin/hold-ui"
