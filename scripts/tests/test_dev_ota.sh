#!/bin/sh
# Native development OTAs keep the product 44.6 release path and cannot
# arm the historical bootloader write or repeat persistent-state cleanup.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
PACK=$ROOT/board/my355/make-update-tar.sh
DEVPOST=$ROOT/board/my355/post-update-dev.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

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

pack_one() {
	dir=$1
	shift
	seed_inputs "$dir"
	# The packer reads the repository version files. The caller sets the
	# development identity through the environment.
	env -u ZLYME_DEFCONFIG -u BR2_CONFIG ZLYME_IMAGE_DATE=2026-12-19 "$@" \
		bash "$PACK" "$dir" >"$dir/pack.out"
	tar=$(awk '/^make-update-tar: / && /\.tar$/ && !/\.sha256$/ { print $2; exit }' "$dir/pack.out")
	if [ -z "$tar" ] || [ ! -s "$tar" ]; then
		fail "packer did not write a tar in $dir"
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

# Product pack, with no development defconfig, still arms 44.6.
product_tar=$(pack_one "$work/product")
extract_hook "$product_tar" "$work/product-x"
grep -qx 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/product-x/post-update.sh" \
	|| fail "product 44.6 pack lost the migration gate"
for member in Image.gz rk3566-miyoo-flip.dtb zlyme idbloader.img u-boot.itb VERSION post-update.sh; do
	[ -s "$work/product-x/$member" ] || fail "product tar is missing $member"
done

# Native development pack leaves the archived hook empty of that assignment.
native_tar=$(pack_one "$work/native" ZLYME_DEFCONFIG=zlyme_my355_native_defconfig)
extract_hook "$native_tar" "$work/native-x"
if grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/native-x/post-update.sh" >/dev/null; then
	fail "native development tar still assigns ZLYME_UBOOT_MIGRATE=zlyme44.6"
fi
cmp "$DEVPOST" "$work/native-x/post-update.sh" >/dev/null \
	|| fail "native development tar did not pack the development hook"
for member in Image.gz rk3566-miyoo-flip.dtb zlyme idbloader.img u-boot.itb VERSION post-update.sh; do
	[ -s "$work/native-x/$member" ] || fail "native tar is missing $member"
done

# A recorded native defconfig, without the environment name, is the same gate.
mkdir -p "$work/cfg"
printf '%s\n' zlyme_my355_native_defconfig >"$work/cfg/.zlyme-defconfig"
: >"$work/cfg/.config"
recorded_tar=$(pack_one "$work/recorded" BR2_CONFIG="$work/cfg/.config")
extract_hook "$recorded_tar" "$work/recorded-x"
if grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/recorded-x/post-update.sh" >/dev/null; then
	fail "recorded native defconfig still armed the 44.6 write"
fi

# The configured native tree wins when the environment name is wrong.
# A mismatch fails closed instead of baking the 44.6 write.
mkdir -p "$work/native-cfg"
printf '%s\n' 'BR2_PACKAGE_ZLYME_UI=y' >"$work/native-cfg/.config"
printf '%s\n' zlyme_my355_native_defconfig >"$work/native-cfg/.zlyme-defconfig"
seed_inputs "$work/mismatch"
if env -u BR2_CONFIG ZLYME_IMAGE_DATE=2026-12-19 \
	ZLYME_DEFCONFIG=zlyme_my355_minimal_defconfig \
	BR2_CONFIG="$work/native-cfg/.config" \
	bash "$PACK" "$work/mismatch" >"$work/mismatch.out" 2>"$work/mismatch.err"
then
	fail "a native tree packed under the wrong defconfig name"
fi
if find "$work/mismatch" -maxdepth 1 -name '*.tar' | grep -q .; then
	fail "mismatch pack left a tar"
fi

# A native BR2_CONFIG with no defconfig name still stays off the 44.6 gate.
mkdir -p "$work/bare-native"
printf '%s\n' 'BR2_PACKAGE_ZLYME_UI=y' >"$work/bare-native/.config"
bare_tar=$(pack_one "$work/bare" BR2_CONFIG="$work/bare-native/.config")
extract_hook "$bare_tar" "$work/bare-x"
if grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/bare-x/post-update.sh" >/dev/null; then
	fail "native BR2_CONFIG without a defconfig name armed the 44.6 write"
fi
cmp "$DEVPOST" "$work/bare-x/post-update.sh" >/dev/null \
	|| fail "native BR2_CONFIG did not pack the development hook"

# A product tree with a native environment name fails closed.
mkdir -p "$work/product-cfg"
printf '%s\n' 'BR2_PACKAGE_ZLYME_UI=y' 'BR2_PACKAGE_NEXTUI=y' >"$work/product-cfg/.config"
printf '%s\n' zlyme_my355_defconfig >"$work/product-cfg/.zlyme-defconfig"
seed_inputs "$work/inverse"
if env ZLYME_IMAGE_DATE=2026-12-19 \
	ZLYME_DEFCONFIG=zlyme_my355_native_defconfig \
	BR2_CONFIG="$work/product-cfg/.config" \
	bash "$PACK" "$work/inverse" >"$work/inverse.out" 2>"$work/inverse.err"
then
	fail "a product tree packed under the native defconfig name"
fi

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
[ -f "$root/.config/nextui/my355/settings" ] || fail "development hook removed NextUI settings"

# The product hook still schedules when the archived gate is baked.
prodroot=$work/prod-storage
mkdir -p "$prodroot/.update/bootloader"
printf 'loader\n' >"$prodroot/.update/bootloader/idbloader.img"
printf 'fit\n' >"$prodroot/.update/bootloader/u-boot.itb"
ZLYME_STORAGE_ROOT=$prodroot /bin/sh "$work/product-x/post-update.sh"
grep -qx zlyme44.6 "$prodroot/.update/uboot-migrate" \
	|| fail "product 44.6 hook did not schedule"

# Image identity follows the native defconfig and stays off the product path.
# shellcheck disable=SC1091
. "$ROOT/board/my355/image-version.sh"
unset ZLYME_DEFCONFIG BR2_CONFIG
got=$(zlyme_image_version "$ROOT")
[ "$got" = "$product_ver" ] || fail "unset defconfig stamped $got"
got=$(ZLYME_DEFCONFIG=zlyme_my355_native_defconfig zlyme_image_version "$ROOT")
[ "$got" = "$dev_ver" ] || fail "native defconfig stamped $got"
got=$(ZLYME_DEFCONFIG=zlyme_my355_defconfig zlyme_image_version "$ROOT")
[ "$got" = "$product_ver" ] || fail "product defconfig stamped $got"
got=$(ZLYME_DEFCONFIG=zlyme_my355_coexist_defconfig zlyme_image_version "$ROOT")
[ "$got" = "$dev_ver" ] || fail "coexist defconfig stamped $got"

# Coexistence development pack stamps dev version and packs post-update-dev.sh.
mkdir -p "$work/coexist-cfg"
printf '%s\n' \
	'BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y' \
	'BR2_PACKAGE_ZLYME_UI=y' \
	'BR2_PACKAGE_NEXTUI=y' >"$work/coexist-cfg/.config"
printf '%s\n' zlyme_my355_coexist_defconfig >"$work/coexist-cfg/.zlyme-defconfig"
coexist_tar=$(pack_one "$work/coexist" BR2_CONFIG="$work/coexist-cfg/.config" ZLYME_DEFCONFIG=zlyme_my355_coexist_defconfig)
extract_hook "$coexist_tar" "$work/coexist-x"
if grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$work/coexist-x/post-update.sh" >/dev/null; then
	fail "coexist development tar armed U-Boot 44.6 write"
fi
cmp "$DEVPOST" "$work/coexist-x/post-update.sh" >/dev/null \
	|| fail "coexist development tar did not pack post-update-dev.sh"

# Mismatch between coexist BR2_CONFIG and product ZLYME_DEFCONFIG fails closed.
seed_inputs "$work/coexist-mismatch"
if env ZLYME_IMAGE_DATE=2026-12-19 \
	ZLYME_DEFCONFIG=zlyme_my355_defconfig \
	BR2_CONFIG="$work/coexist-cfg/.config" \
	bash "$PACK" "$work/coexist-mismatch" >"$work/coexist-mismatch.out" 2>"$work/coexist-mismatch.err"
then
	fail "coexist tree packed under product defconfig name"
fi

# Mismatch between TARGET_DIR installed version and image_ver fails closed.
mkdir -p "$work/bad-ver-target/usr/share/zlyme"
printf 'zlyme44.6 (2026-12-19)\n' >"$work/bad-ver-target/usr/share/zlyme/version"
seed_inputs "$work/coexist-badver"
if env ZLYME_IMAGE_DATE=2026-12-19 \
	TARGET_DIR="$work/bad-ver-target" \
	ZLYME_DEFCONFIG=zlyme_my355_coexist_defconfig \
	BR2_CONFIG="$work/coexist-cfg/.config" \
	bash "$PACK" "$work/coexist-badver" >"$work/coexist-badver.out" 2>"$work/coexist-badver.err"
then
	fail "coexist packer accepted mismatched installed version zlyme44.6"
fi

# Malformed coexist BR2_CONFIG (missing NEXTUI) must fail closed, never fall back to product 44.6.
mkdir -p "$work/malformed-coexist"
printf '%s\n' 'BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y' 'BR2_PACKAGE_ZLYME_UI=y' >"$work/malformed-coexist/.config"
if env -u ZLYME_DEFCONFIG BR2_CONFIG="$work/malformed-coexist/.config" \
	sh -c '. "$0"; zlyme_image_version "$1"' "$ROOT/board/my355/image-version.sh" "$ROOT" >/dev/null 2>&1; then
	fail "malformed coexist BR2_CONFIG fell back to product instead of failing closed"
fi

# A leftover request is not created by the development hook. An already
# queued request is a card inspection, not something this packer can see.
[ -x "$DEVPOST" ] || fail "development hook is not executable"
grep -qx 'exit 0' "$DEVPOST" || fail "development hook is not a no-op"
if grep -F 'remove ' "$DEVPOST" >/dev/null; then
	fail "development hook still contains persistent-state removal"
fi
grep -F 'ZLYME_VERSION' "$PACK" >/dev/null || fail "packer no longer reads the product version"
grep -F 'zlyme_native_dev_candidate' "$PACK" >/dev/null \
	|| fail "packer does not gate the development candidate"
grep -F '/usr/share/zlyme/version' "$ROOT/package/system/zlyme-ui/src/shell_view.cpp" >/dev/null \
	|| fail "native About does not read the stamped image version"
if grep -F '"/ZLYME_VERSION"' "$ROOT/package/system/zlyme-ui/src/shell_view.cpp" >/dev/null; then
	fail "native About still reads the uninstalled /ZLYME_VERSION path"
fi

echo "dev-ota ok"
