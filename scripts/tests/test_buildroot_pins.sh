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
printf '%s\n' 'SDL3_VERSION = 3.2.0' 'pad 1' 'pad 2' 'pad 3' \
	'SDL3_HASH = aaaa' 'pad 4' 'pad 5' 'pad 6' 'pad 7' 'tail' \
	> "$br/package/sdl3/sdl3.mk"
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
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'pad 1' 'pad 2' 'pad 3' \
	'SDL3_HASH = bbbb' 'pad 4' 'pad 5' 'pad 6' 'pad 7' 'tail' \
	> "$br/package/sdl3/sdl3.mk"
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

# An edit outside the patched hunk is not a matching pin, and it is not reversed.
# git apply --reverse --check still accepts this tree. The script must not.
awk 'BEGIN { done = 0 } $0 == "tail" && !done { print "tail edited"; done = 1; next } { print }' \
	"$br/package/sdl3/sdl3.mk" > "$br/package/sdl3/sdl3.mk.new"
mv "$br/package/sdl3/sdl3.mk.new" "$br/package/sdl3/sdl3.mk"
git -C "$br" apply --reverse --check "$pin" \
	|| fail "fixture no longer shows that reverse --check misses an outside edit"
set +e
run --patch "$pin" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "an edit outside the hunk was accepted"
grep -qx 'tail edited' "$br/package/sdl3/sdl3.mk" || fail "the rejected run removed the outside edit"
grep -q 'SDL3_HASH = bbbb' "$br/package/sdl3/sdl3.mk" || fail "the rejected run changed the hash"
set +e
run --unpin >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "rollback accepted an edit outside the hunk"
grep -qx 'tail edited' "$br/package/sdl3/sdl3.mk" || fail "the refused rollback removed the outside edit"
grep -q 'SDL3_HASH = bbbb' "$br/package/sdl3/sdl3.mk" || fail "the refused rollback reversed the hash"
[ -f "$br/.zlyme-pin-stamp" ] || fail "the refused rollback removed the stamp"
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'pad 1' 'pad 2' 'pad 3' \
	'SDL3_HASH = bbbb' 'pad 4' 'pad 5' 'pad 6' 'pad 7' 'tail' \
	> "$br/package/sdl3/sdl3.mk"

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
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'pad 1' 'pad 2' 'pad 3' \
	'SDL3_HASH = bbbb' 'pad 4' 'pad 5' 'pad 6' 'pad 7' 'tail' \
	> "$br/package/sdl3/sdl3.mk"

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
printf '%s\n' 'SDL3_VERSION = 3.4.22' 'pad 1' 'pad 2' 'pad 3' \
	'SDL3_HASH = bbbb' 'pad 4' 'pad 5' 'pad 6' 'pad 7' 'tail' \
	> "$br/package/sdl3/sdl3.mk"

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

# A deletion patch is not recorded while a different file is still there.
del=$work/del
mkdir -p "$del/package"
printf '%s\n' old > "$del/package/gone.mk"
git -C "$del" init -q
git -C "$del" add package
git -c user.email=test@example.com -c user.name=test -C "$del" commit -q -m base
git -C "$del" tag fixture-base
rm "$del/package/gone.mk"
git -C "$del" diff > "$work/del.patch"
git -C "$del" checkout -q -- package
printf '%s\n' DIFFERENT > "$del/package/gone.mk"
set +e
"$tool" --buildroot "$del" --base "$(git -C "$del" rev-parse HEAD)" \
	--tag fixture-base --patch "$work/del.patch" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "a deletion was stamped while a different file remained"
grep -qx DIFFERENT "$del/package/gone.mk" || fail "the rejected deletion rewrote the file"
[ ! -e "$del/.zlyme-pin-stamp" ] || fail "the rejected deletion wrote a stamp"

# A path with a space is not half-patched.
spc=$work/space
mkdir -p "$spc/package/my dir"
i=1
while [ "$i" -le 12 ]; do printf 'line %s\n' "$i"; i=$((i + 1)); done > "$spc/package/my dir/file.mk"
git -C "$spc" init -q
git -C "$spc" add package
git -c user.email=test@example.com -c user.name=test -C "$spc" commit -q -m base
git -C "$spc" tag fixture-base
awk 'NR==6 { print "line 6 changed"; next } { print }' \
	"$spc/package/my dir/file.mk" > "$spc/package/my dir/file.mk.new"
mv "$spc/package/my dir/file.mk.new" "$spc/package/my dir/file.mk"
git -C "$spc" diff > "$work/space.patch"
git -C "$spc" checkout -q -- package
awk 'NR==12 { print "line 12 edited"; next } { print }' \
	"$spc/package/my dir/file.mk" > "$spc/package/my dir/file.mk.new"
mv "$spc/package/my dir/file.mk.new" "$spc/package/my dir/file.mk"
set +e
"$tool" --buildroot "$spc" --base "$(git -C "$spc" rev-parse HEAD)" \
	--tag fixture-base --patch "$work/space.patch" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "a spaced path with an outside edit was accepted"
grep -qx 'line 6' "$spc/package/my dir/file.mk" || fail "the spaced path was patched before rejection"
grep -qx 'line 12 edited' "$spc/package/my dir/file.mk" || fail "the spaced path lost its outside edit"
[ ! -e "$spc/.zlyme-pin-stamp" ] || fail "the spaced path wrote a stamp"

echo "buildroot pins ok"
