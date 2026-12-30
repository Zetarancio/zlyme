#!/bin/sh
# Packed-rootfs checks. Fixtures are scratch squashfs archives. They are
# not firmware.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "input-rootfs-mode: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# shellcheck source=scripts/tests/input_rootfs_fixture.sh
. "$ROOT/scripts/tests/input_rootfs_fixture.sh"

image=$work/image.squashfs
accept() {
	pack "$work/tree" "$image"
	TARGET_DIR=$work/tree HOST_DIR=$host "$check" "$image" >/dev/null 2>"$work/err" ||
		fail "$1 was rejected: $(cat "$work/err")"
}
# $1 is what the image has wrong. $2 has to be in the message.
refuse() {
	pack "$work/tree" "$image"
	if TARGET_DIR=$work/tree HOST_DIR=$host "$check" "$image" >/dev/null 2>"$work/err"; then
		fail "an image $1 was accepted"
	fi
	grep -q "$2" "$work/err" || fail "an image $1 was refused without naming $2: $(cat "$work/err")"
}

fixture_tree "$work/tree"
accept "the complete fixture"

for path in usr/bin/timeout bin/stat usr/bin/flock usr/bin/zlyme-ui usr/sbin/zlyme-session \
	usr/sbin/zlyme-migrate-45 usr/lib/zlyme/moonlight/zlyme-moonlight-ui; do
	mv "$work/tree/$path" "$work/kept"
	refuse "without $path" "$path"
	mv "$work/kept" "$work/tree/$path"
done

# An incremental build can leave files of the retired frontend.
for path in usr/bin/nextui.elf usr/bin/settings.elf usr/bin/show.elf usr/bin/minui-list \
	usr/lib/libmsettings.so usr/sbin/nextui-session etc/init.d/S28minui usr/share/nextui/res/font1.ttf; do
	mkdir -p "$(dirname "$work/tree/$path")"
	printf 'old\n' > "$work/tree/$path"
	refuse "with $path" "$path"
	rm -f "$work/tree/$path"
	rm -rf "$work/tree/usr/share/nextui"
done
printf 'old\n' >> "$work/tree/usr/sbin/zlyme-migrate-45"
refuse "with a stale migration tool" zlyme-migrate-45
cp "$ROOT/package/system/zlyme-migrate-45/zlyme-migrate-45" "$work/tree/usr/sbin/zlyme-migrate-45"
accept "the restored fixture"

echo "input rootfs mode ok"
