#!/bin/sh
# ArtBook is firmware. This checks the inventory function and that
# only the product selects the package. It does not build an image.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
CHECK=$ROOT/board/my355/assert-input-rootfs.sh

grep -q '^BR2_PACKAGE_ZLYME_ARTBOOK=y$' "$ROOT/configs/zlyme_my355_defconfig" \
	|| fail "product defconfig has no ArtBook"
if grep -q '^BR2_PACKAGE_ZLYME_ARTBOOK=y$' "$ROOT/configs/zlyme_my355_minimal_defconfig"; then
	fail "minimal image selects ArtBook"
fi

base=$work/good/usr/share/zlyme/artbook
python3 "$ROOT/scripts/tests/lib/artbook.py" "$ROOT" "$base"

"$CHECK" --check-artbook "$work/good"

expect_reject() {
	tree=$1
	needle=$2
	if out=$("$CHECK" --check-artbook "$tree" 2>&1); then
		fail "accepted a bad tree ($needle)"
	fi
	printf '%s\n' "$out" | grep -q "$needle" || fail "bad tree did not report $needle: $out"
}

bad=$work/bad
cp -a "$work/good" "$bad"
rm -f "$bad/usr/share/zlyme/artbook/system/(GB).png"
expect_reject "$bad" "inventory mismatch"

cp -a "$work/good" "$work/missing-ambient"
rm -f "$work/missing-ambient/usr/share/zlyme/artbook/ambient/(GB).png"
expect_reject "$work/missing-ambient" "inventory mismatch"

# A missing Tool picture or a stale extra is a packed-root failure.
cp -a "$work/good" "$work/missing-tool"
rm -f "$work/missing-tool/usr/share/zlyme/artbook/tools/Files.png"
expect_reject "$work/missing-tool" "inventory mismatch"

for old in tools/Overlays.png special/recent.png special/tools.png; do
	rm -rf "$work/retired"
	cp -a "$work/good" "$work/retired"
	mkdir -p "$work/retired/usr/share/zlyme/artbook/${old%/*}"
	cp "$base/system/(GB).png" "$work/retired/usr/share/zlyme/artbook/$old"
	expect_reject "$work/retired" "inventory mismatch"
done

cp -a "$work/good" "$work/extra"
mkdir -p "$work/extra/usr/share/zlyme/artbook/list"
printf 'nope' > "$work/extra/usr/share/zlyme/artbook/list/(GB)-list.png"
expect_reject "$work/extra" "list wallpaper"

cp -a "$work/good" "$work/svg"
printf '<svg/>' > "$work/svg/usr/share/zlyme/artbook/system/logo.svg"
expect_reject "$work/svg" "source asset"

cp -a "$work/good" "$work/size"
printf 'not a png' > "$work/size/usr/share/zlyme/artbook/system/(GB).png"
expect_reject "$work/size" "not a 640x480 RGBA PNG"

# A header-sized prefix used to pass. Pillow has to decode the image.
cp -a "$work/good" "$work/trunc"
dd if="$work/good/usr/share/zlyme/artbook/system/(GB).png" \
	of="$work/trunc/usr/share/zlyme/artbook/system/(GB).png" \
	bs=32 count=1 status=none
expect_reject "$work/trunc" "not a 640x480 RGBA PNG"

echo "artbook rootfs ok"
