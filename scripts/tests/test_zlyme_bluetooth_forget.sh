#!/bin/sh
# Isolated checks for zlyme-bluetooth forget. Removal uses the confirmed
# address and leaves unrelated pairings. No host radio is used.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
BT="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth"
fail() { echo "bluetooth-forget: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/hci0"
store=$work/paired
printf '%s\n' 'AA:BB:CC:DD:EE:01' 'AA:BB:CC:DD:EE:02' >"$store"

cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
path=
prop=
while [ $# -gt 0 ]; do
	case "$1" in
		/org/bluez/*) path=$1 ;;
		string:Paired|string:Connected|string:Trusted|string:Name) prop=${1#string:} ;;
	esac
	shift
done
addr=$(printf '%s\n' "$path" | sed -n 's|.*/dev_||;s/_/:/g;p' | tr 'a-f' 'A-F')
case "$prop" in
	Paired)
		if grep -qx "$addr" "$ZLYME_BT_STORE"; then
			printf '   variant       boolean true\n'
		else
			printf '   variant       boolean false\n'
		fi
		;;
	*)
		printf '   variant       boolean false\n'
		;;
esac
EOF
cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
if [ "$1" = remove ]; then
	addr=$(printf '%s\n' "$2" | tr 'a-f' 'A-F')
	grep -vx "$addr" "$ZLYME_BT_STORE" > "$ZLYME_BT_STORE.next" || true
	mv "$ZLYME_BT_STORE.next" "$ZLYME_BT_STORE"
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/bin/dbus-send" "$work/bin/bluetoothctl"

run_bt() {
	ZLYME_BT_HCI="$work/hci0" ZLYME_BT_STORE="$store" \
		ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
		"$BT" "$@"
}

if run_bt forget AA:BB:CC:DD:EE:99; then
	fail "forget accepted an unpaired address"
fi
grep -qx 'AA:BB:CC:DD:EE:01' "$store" || fail "unpaired forget changed the store"

run_bt forget AA:BB:CC:DD:EE:01 || fail "forget refused the selected paired device"
grep -qx 'AA:BB:CC:DD:EE:01' "$store" && fail "selected pairing remained"
grep -qx 'AA:BB:CC:DD:EE:02' "$store" || fail "unrelated pairing was removed"

if run_bt forget not-an-address; then
	fail "forget accepted a malformed address"
fi
echo "bluetooth-forget ok"
