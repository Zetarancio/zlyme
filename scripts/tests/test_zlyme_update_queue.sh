#!/bin/sh
# Isolated queue publication. A .queueing copy must not appear as a queued
# tar. Uses temporary storage. Does not touch a card or /boot.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
UPDATE="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-update"
fail() { echo "update-queue: $*" >&2; exit 1; }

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

if [ -x "$ROOT/output/host/bin/mksquashfs" ]; then
	MKSQ=$ROOT/output/host/bin/mksquashfs
elif command -v mksquashfs >/dev/null 2>&1; then
	MKSQ=$(command -v mksquashfs)
else
	fail "mksquashfs is required"
fi

src=$work/tree
mkdir -p "$src/dir"
printf 'root\n' >"$src/dir/file"
"$MKSQ" "$src" "$work/zlyme" -comp zstd -all-root -noappend >/dev/null
stage=$work/stage
mkdir -p "$stage"
printf 'kernel' >"$stage/Image.gz"
printf 'dtb' >"$stage/rk3566-miyoo-flip.dtb"
cp "$work/zlyme" "$stage/zlyme"
printf 'zlyme45\n' >"$stage/VERSION"
tar -C "$stage" -cf "$work/good.tar" Image.gz rk3566-miyoo-flip.dtb zlyme VERSION

# A leftover publication temp is not a queued update.
printf 'partial\n' >"$storage/.update/zlyme-my355-update.tar.queueing"
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=no' || fail "a .queueing file counted as queued"

cp "$work/good.tar" "$work/good.tar.part"
run queue "$work/good.tar.part"
[ -f "$storage/.update/zlyme-my355-update.tar" ] || fail "queue did not publish the tar"
[ ! -e "$storage/.update/zlyme-my355-update.tar.queueing" ] || fail "queue left the publication temp"
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=yes' || fail "published tar was not queued"
cmp -s "$work/good.tar" "$storage/.update/zlyme-my355-update.tar" || fail "queued bytes changed"

# An incomplete source must not replace the published tar.
printf 'short\n' >"$work/bad.tar.part"
if run queue "$work/bad.tar.part"; then
	fail "queue accepted an incomplete archive"
fi
cmp -s "$work/good.tar" "$storage/.update/zlyme-my355-update.tar" || fail "failed queue replaced the published tar"
status=$(run status)
printf '%s\n' "$status" | grep -qx 'queued=yes' || fail "failed queue cleared the published tar"

echo "update-queue ok"
