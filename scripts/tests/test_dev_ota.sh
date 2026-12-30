#!/bin/sh
# While ZLYME_DEV_VERSION exists, every OTA is a development candidate. It
# cannot arm the historical bootloader write or repeat the release
# clean-up. The release path is checked on a copy without that file.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
DEVPOST=$ROOT/board/my355/post-update-dev.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

release=$work/release
mkdir -p "$release/board"
cp -a "$ROOT/board/my355" "$release/board/"
cp "$ROOT/ZLYME_VERSION" "$release/"

fail() {
	echo "dev-ota: $*" >&2
	exit 1
}

seed_inputs() {
	dir=$1
	mkdir -p "$dir"
	for f in Image.gz rk3566-miyoo-flip.dtb zlyme idbloader.img u-boot.itb; do
		printf 'x\n' >"$dir/$f"
	done
}

# $1 is the source tree and $2 the binaries.
pack_one() {
	seed_inputs "$2"
	ZLYME_IMAGE_DATE=2026-12-19 bash "$1/board/my355/make-update-tar.sh" "$2" >"$2/pack.out"
	tar=$(awk '/^make-update-tar: / && /\.tar$/ && !/\.sha256$/ { print $2; exit }' "$2/pack.out")
	if [ -z "$tar" ] || [ ! -s "$tar" ]; then
		fail "packer did not write a tar in $2"
	fi
	printf '%s\n' "$tar"
}

extract_hook() {
	tar=$1
	dest=$2
	mkdir -p "$dest"
	tar -xf "$tar" -C "$dest" post-update.sh VERSION Image.gz rk3566-miyoo-flip.dtb zlyme idbloader.img u-boot.itb
}

product_ver=$(tr -d ' \t\r\n' <"$ROOT/ZLYME_VERSION")
dev_ver=$(tr -d ' \t\r\n' <"$ROOT/ZLYME_DEV_VERSION")
[ "$product_ver" = zlyme44.6 ] || fail "product version is $product_ver"
[ "$dev_ver" = zlyme21-dev ] || fail "development identity is $dev_ver"
[ "$dev_ver" != "$product_ver" ] || fail "development identity matches the product version"
[ "$dev_ver" != zlyme45 ] || fail "development identity is the reserved release name"

python3 - "$ROOT/scripts" "$dev_ver" <<'PY' || fail "release tooling accepted the development identity"
import sys
sys.path.insert(0, sys.argv[1])
import zlyme_release as rel
try:
    rel.parse_version(sys.argv[2])
except rel.ReleaseError:
    raise SystemExit(0)
raise SystemExit("parsed")
PY
python3 - "$ROOT/scripts" "$product_ver" <<'PY' || fail "release tooling rejected the product version"
import sys
sys.path.insert(0, sys.argv[1])
import zlyme_release as rel
rel.parse_version(sys.argv[2])
PY

# A 44.6 release still arms its migration.
product_tar=$(pack_one "$release" "$work/product")
extract_hook "$product_tar" "$work/product-x"
grep -qx 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/product-x/post-update.sh" \
	|| fail "product 44.6 pack lost the migration gate"
for member in Image.gz rk3566-miyoo-flip.dtb zlyme idbloader.img u-boot.itb VERSION post-update.sh; do
	[ -s "$work/product-x/$member" ] || fail "product tar is missing $member"
done

# A development pack leaves the archived hook empty of that assignment.
native_tar=$(pack_one "$ROOT" "$work/native")
extract_hook "$native_tar" "$work/native-x"
if grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/native-x/post-update.sh" >/dev/null; then
	fail "development tar still assigns ZLYME_UBOOT_MIGRATE=zlyme44.6"
fi
cmp "$DEVPOST" "$work/native-x/post-update.sh" >/dev/null \
	|| fail "development tar did not pack the development hook"
for member in Image.gz rk3566-miyoo-flip.dtb zlyme idbloader.img u-boot.itb VERSION post-update.sh; do
	[ -s "$work/native-x/$member" ] || fail "development tar is missing $member"
done

# The development hook does not schedule a write or delete persistent files.
root=$work/storage
mkdir -p "$root/.update/bootloader" "$root/Tools/my355/Autocal.pak" \
	"$root/.config/nextui/my355" "$root/.config/zlyme"
printf 'loader\n' >"$root/.update/bootloader/idbloader.img"
printf 'fit\n' >"$root/.update/bootloader/u-boot.itb"
printf 'keep\n' >"$root/Tools/my355/Autocal.pak/keep"
printf 'save\n' >"$root/.config/nextui/my355/settings"
ZLYME_STORAGE_ROOT=$root /bin/sh "$work/native-x/post-update.sh"
[ ! -e "$root/.update/uboot-migrate" ] || fail "development hook scheduled a U-Boot write"
[ -f "$root/Tools/my355/Autocal.pak/keep" ] || fail "development hook removed a Tools pak"
[ -f "$root/.config/nextui/my355/settings" ] || fail "development hook removed older settings"

# The product hook still schedules when the archived gate is baked.
prodroot=$work/prod-storage
mkdir -p "$prodroot/.update/bootloader"
printf 'loader\n' >"$prodroot/.update/bootloader/idbloader.img"
printf 'fit\n' >"$prodroot/.update/bootloader/u-boot.itb"
ZLYME_STORAGE_ROOT=$prodroot /bin/sh "$work/product-x/post-update.sh"
grep -qx zlyme44.6 "$prodroot/.update/uboot-migrate" \
	|| fail "product 44.6 hook did not schedule"

# shellcheck disable=SC1091
. "$ROOT/board/my355/image-version.sh"
[ "$(zlyme_image_version "$ROOT")" = "$dev_ver" ] || fail "a development image carries a release name"
[ "$(zlyme_image_version "$release")" = "$product_ver" ] || fail "a release image carries another name"
: > "$release/ZLYME_DEV_VERSION"
if zlyme_image_version "$release" >/dev/null 2>&1; then
	fail "an empty development version fell back to the release"
fi

# The installed version has to agree with the pack.
mkdir -p "$work/bad-ver-target/usr/share/zlyme"
printf 'zlyme44.6 (2026-12-19)\n' >"$work/bad-ver-target/usr/share/zlyme/version"
seed_inputs "$work/badver"
if ZLYME_IMAGE_DATE=2026-12-19 TARGET_DIR="$work/bad-ver-target" \
	bash "$ROOT/board/my355/make-update-tar.sh" "$work/badver" >/dev/null 2>&1; then
	fail "the packer accepted an image with another version"
fi

# A leftover request is not created by the development hook. An already
# queued request is a card inspection, not something this packer can see.
[ -x "$DEVPOST" ] || fail "development hook is not executable"
grep -qx 'exit 0' "$DEVPOST" || fail "development hook is not a no-op"
if grep -F 'remove ' "$DEVPOST" >/dev/null; then
	fail "development hook still contains persistent-state removal"
fi
grep -F '/usr/share/zlyme/version' "$ROOT/package/system/zlyme-ui/src/shell_view.cpp" >/dev/null \
	|| fail "native About does not read the stamped image version"
if grep -F '"/ZLYME_VERSION"' "$ROOT/package/system/zlyme-ui/src/shell_view.cpp" >/dev/null; then
	fail "native About still reads the uninstalled /ZLYME_VERSION path"
fi

echo "dev-ota ok"
