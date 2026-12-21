#!/bin/sh
# Isolated checks for zlyme-update cancel. Uses temporary storage and boot
# directories. Does not touch live /storage/.update, /boot, or a handheld.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
UPDATE="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-update"
fail() { echo "update-cancel: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
conf=$work/device.conf
cat >"$conf" <<'EOF'
ZLYME_UPDATE_PREFIX=zlyme-my355
ZLYME_DTB=rk3566-miyoo-flip.dtb
ZLYME_DEVICE_ID=my355
EOF
boot=$work/boot
storage=$work/storage
mkdir -p "$boot" "$storage/.update"
printf 'live\n' >"$boot/zlyme"

run() {
	ZLYME_UPDATE_TEST=1 \
	ZLYME_DEVICE_CONF="$conf" \
	ZLYME_STORAGE="$storage" \
	ZLYME_BOOT="$boot" \
		"$UPDATE" "$@"
}

# A queued tar with no pending root can be cancelled. The tar stays.
printf 'queued-tar\n' >"$storage/.update/zlyme-my355-update.tar"
printf '%s\n' "$storage/.update/zlyme-my355-update.tar" >"$storage/.update/WANT"
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=yes' || fail "queued tar was not reported"
run cancel
[ ! -e "$storage/.update/WANT" ] || fail "cancel left WANT"
[ -f "$storage/.update/zlyme-my355-update.tar" ] || fail "cancel removed the tar"
# The leftover tar still counts as queued. That is the helper contract.
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=yes' || fail "leftover tar stopped counting as queued"

# A staged pending root awaiting commit is also removed by cancel.
mkdir -p "$storage/.update/pending"
printf 'ver\n' >"$storage/.update/pending/VERSION"
printf 'pending-root\n' >"$storage/.update/pending/zlyme"
printf 'new-kernel\n' >"$boot/Image.gz"
status=$(run status)
printf '%s\n' "$status" | grep -q 'pending/zlyme=yes' || fail "staged pending was not reported"
run cancel
[ ! -e "$storage/.update/pending" ] || fail "cancel left a staged pending root"
[ -f "$boot/Image.gz" ] || fail "cancel unexpectedly changed the temporary boot tree"
# After pending is gone, the leftover tar still reports queued=yes.
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=yes' || fail "status after pending cancel was not queued"

echo "update-cancel helper ok"
