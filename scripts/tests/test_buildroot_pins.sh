#!/bin/sh
# The Buildroot pin is the whole patch, on an isolated git checkout.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
tool=$ROOT/scripts/apply-buildroot-pins.sh
fail() { echo "buildroot-pins: $*" >&2; exit 1; }
[ -x "$tool" ] || chmod 0755 "$tool"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
br=$work/buildroot
mkdir -p "$br/package/sdl3" "$br/package/bluez5_utils" \
	"$br/package/bluez5_utils-headers" "$br/package/other"
printf '%s\n' 'SDL3_VERSION = 3.2.0' 'SDL3_HASH = aaaa' > "$br/package/sdl3/sdl3.mk"
printf '%s\n' 'BLUEZ5_UTILS_VERSION = 5.80' > "$br/package/bluez5_utils/bluez5_utils.mk"
printf '%s\n' 'header 5.80' > "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk"
printf '%s\n' 'unrelated' > "$br/package/other/README"
git -C "$br" init -q
git -C "$br" add package
git -c user.email=test@example.com -c user.name=test \
	-C "$br" commit -q -m base
base=$(git -C "$br" rev-parse HEAD)
git -C "$br" tag fixture-base

# The selected patch changes every managed file. Version lines stay
# recognizable so a version-only check would miss the other edits.
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'SDL3_HASH = bbbb' > "$br/package/sdl3/sdl3.mk"
printf '%s\n' 'BLUEZ5_UTILS_VERSION = 5.88' > "$br/package/bluez5_utils/bluez5_utils.mk"
printf '%s\n' 'header 5.88' > "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk"
pin=$work/pin.patch
git -C "$br" diff > "$pin"
git -C "$br" checkout -q -- package
grep -q 'SDL3_HASH = bbbb' "$pin" || fail "fixture patch missed the hash"
grep -q 'SDL3_HASH = aaaa' "$br/package/sdl3/sdl3.mk" || fail "fixture did not return to the base"

run() {
	"$tool" --buildroot "$br" --base "$base" --tag fixture-base "$@"
}

# 1. Clean base becomes the patched state.
run --patch "$pin"
grep -q 'SDL3_HASH = bbbb' "$br/package/sdl3/sdl3.mk" || fail "clean apply missed the hash"
grep -q 'header 5.88' "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk" \
	|| fail "clean apply missed the headers"
grep -qx unrelated "$br/package/other/README" || fail "clean apply changed an unrelated file"

# 2. A second run leaves the tree and the stamp alone.
stamp=$(cat "$br/.zlyme-pin-stamp")
run --patch "$pin"
[ "$(cat "$br/.zlyme-pin-stamp")" = "$stamp" ] || fail "a repeat rewrote the stamp"
grep -q 'SDL3_HASH = bbbb' "$br/package/sdl3/sdl3.mk" || fail "a repeat dropped the hash"

# 7, first half. An unrelated edit survives a later apply.
printf '%s\n' 'local note' >> "$br/package/other/README"

# 4. A changed archive hash with the selected version string is rejected.
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'SDL3_HASH = cccc' > "$br/package/sdl3/sdl3.mk"
set +e
run --patch "$pin" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "a changed hash with the right version was accepted"
grep -q 'SDL3_HASH = cccc' "$br/package/sdl3/sdl3.mk" || fail "the rejected run rewrote the hash"
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'SDL3_HASH = bbbb' > "$br/package/sdl3/sdl3.mk"

# 5. Changed headers with the selected version string are rejected.
printf '%s\n' 'BLUEZ5_UTILS_VERSION = 5.88' > "$br/package/bluez5_utils/bluez5_utils.mk"
printf '%s\n' 'header edited' > "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk"
set +e
run --patch "$pin" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "edited headers with the right version were accepted"
grep -qx 'header edited' "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk" \
	|| fail "the rejected run rewrote the headers"
printf '%s\n' 'header 5.88' > "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk"

# 3. A partial apply is rejected and left in place.
printf '%s\n' 'SDL3_VERSION = 3.2.0' 'SDL3_HASH = aaaa' > "$br/package/sdl3/sdl3.mk"
set +e
run --patch "$pin" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "a partial pin was accepted"
grep -q 'SDL3_HASH = aaaa' "$br/package/sdl3/sdl3.mk" || fail "the partial file was reset"
grep -q 'header 5.88' "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk" \
	|| fail "the partial run changed the headers"
# Restore the full pin without using the script's reset.
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'SDL3_HASH = bbbb' > "$br/package/sdl3/sdl3.mk"

# 6. The unpinned selection reverses the recorded patch.
run --unpin
grep -q 'SDL3_HASH = aaaa' "$br/package/sdl3/sdl3.mk" || fail "rollback left the new hash"
grep -q 'header 5.80' "$br/package/bluez5_utils-headers/bluez5_utils-headers.mk" \
	|| fail "rollback left the new headers"
[ ! -e "$br/.zlyme-pin-stamp" ] || fail "rollback left the stamp"
grep -q 'local note' "$br/package/other/README" || fail "rollback dropped an unrelated edit"

# Apply again, then prove the unrelated edit is still there.
run --patch "$pin"
grep -q 'SDL3_HASH = bbbb' "$br/package/sdl3/sdl3.mk" || fail "reapply missed the hash"
grep -q 'local note' "$br/package/other/README" || fail "reapply dropped an unrelated edit"
[ "$(git -C "$br" rev-parse HEAD)" = "$base" ] || fail "the checkout moved"

echo "buildroot pins ok"
