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

# A queued tar with no pending root can be cancelled. The bytes stay
# under a name that S18 and is_queued ignore.
printf 'queued-tar\n' >"$storage/.update/zlyme-my355-update.tar"
printf '%s\n' "$storage/.update/zlyme-my355-update.tar" >"$storage/.update/WANT"
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=yes' || fail "queued tar was not reported"
run cancel
[ ! -e "$storage/.update/WANT" ] || fail "cancel left WANT"
[ ! -e "$storage/.update/zlyme-my355-update.tar" ] || fail "cancel left a queued tar name"
[ -f "$storage/.update/zlyme-my355-update.tar.cancelled" ] || fail "cancel did not keep the tar bytes"
grep -qx 'queued-tar' "$storage/.update/zlyme-my355-update.tar.cancelled" || fail "cancelled tar bytes changed"
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=no' || fail "cancelled tar still counted as queued"

# A second cancel must not overwrite the existing cancelled archive.
printf 'second-tar\n' >"$storage/.update/zlyme-my355-update.tar"
printf '%s\n' "$storage/.update/zlyme-my355-update.tar" >"$storage/.update/WANT"
if run cancel 2>"$work/collision.err"; then
	fail "cancel overwrote an existing cancelled archive"
fi
grep -q 'cancelled archive already exists' "$work/collision.err" || fail "collision diagnostic missing"
grep -qx 'queued-tar' "$storage/.update/zlyme-my355-update.tar.cancelled" || fail "collision changed the cancelled archive"
grep -qx 'second-tar' "$storage/.update/zlyme-my355-update.tar" || fail "collision removed the queued tar"
[ -f "$storage/.update/WANT" ] || fail "collision removed WANT"

# Repeated cancel of an already cancelled queue is a no-op on the archive.
rm -f "$storage/.update/zlyme-my355-update.tar" "$storage/.update/WANT"
run cancel
grep -qx 'queued-tar' "$storage/.update/zlyme-my355-update.tar.cancelled" || fail "repeat cancel changed the cancelled archive"

# A staged pending root awaiting commit is refused. Cancel must not delete it.
mkdir -p "$storage/.update/pending"
printf 'ver\n' >"$storage/.update/pending/VERSION"
printf 'pending-root\n' >"$storage/.update/pending/zlyme"
printf 'new-kernel\n' >"$boot/Image.gz"
status=$(run status)
printf '%s\n' "$status" | grep -q 'pending/zlyme=yes' || fail "staged pending was not reported"
if run cancel; then
	fail "cancel deleted a staged pending root"
fi
[ -f "$storage/.update/pending/zlyme" ] || fail "refused cancel removed the staged root"
[ -f "$boot/Image.gz" ] || fail "refused cancel changed the temporary boot tree"
rm -rf "$storage/.update/pending"

# A held lock refuses cancel of a valid queued update with no pending root.
printf 'lock-tar\n' >"$storage/.update/zlyme-my355-update.tar"
printf '%s\n' "$storage/.update/zlyme-my355-update.tar" >"$storage/.update/WANT"
exec 8>"$storage/.update/update.lock"
flock -n 8 || fail "could not hold the update lock"
if run cancel 2>"$work/lock.err"; then
	fail "cancel ran while the update lock was held"
fi
grep -q 'another update operation is running' "$work/lock.err" || fail "lock diagnostic missing"
grep -qx 'lock-tar' "$storage/.update/zlyme-my355-update.tar" || fail "locked cancel changed the queued tar"
[ -f "$storage/.update/WANT" ] || fail "locked cancel removed WANT"
flock -u 8

echo "update-cancel helper ok"
