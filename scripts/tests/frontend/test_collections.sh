#!/bin/sh
# Favorites and collections. A changed line, card or file is never edited.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

f=$work/features
mkdir -p "$f/SD1/Roms/Game Boy (GB)" "$f/SD2/Roms/Game Boy (GB)" "$work/themes"
cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/tide" "$work/themes/tide"
cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor" "$work/themes/harbor"
printf '%s\n' "$f/SD1" "$f/SD2" > "$f/libs"
printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
printf '1\n' > "$f/gen"
touch "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" "$f/SD1/Roms/Game Boy (GB)/Élan.gb" \
	"$f/SD2/Roms/Game Boy (GB)/Élan.gb"

# Favorites use the existing collection file and keep the ROM.
cat > "$f/favorite" <<EOF
wait screen=library ready=1
key confirm
wait screen=games
key search
wait screen=details
key aux
wait screen=details
key back
key back
wait screen=library
quit
EOF
run_script features-favorite "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/favorite" key
grep -F 'Roms/Game Boy (GB)/0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
	fail "favorite was not written to the library collection"
[ -f "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" ] || fail "favorite write removed the ROM"
rm -f "$f/SD1/Collections/Favorites.txt"
cat > "$f/fav-swap" <<EOF
wait screen=library ready=1
key confirm
wait screen=games
key search
wait screen=details
shell printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL"
key aux
wait picker=confirm
quit
EOF
run_script features-fav-swap "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/fav-swap" key
[ ! -f "$f/SD1/Collections/Favorites.txt" ] ||
	fail "a replaced volume still wrote a favorite"
printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"

# Confirm rechecks the stored line, including an absolute path, and fails closed on edit.
printf '%s\n' "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" > "$f/SD1/Collections/Favorites.txt"
cat > "$f/unfav" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm choice=Cancel
key right
key confirm
wait picker=none
quit
EOF
run_script features-unfav "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav" key
grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" &&
	fail "absolute favorite line was not removed"
[ -f "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" ] || fail "favorite removal deleted the ROM"
printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' 'Roms/Game Boy (GB)/Élan.gb' > "$f/SD1/Collections/Favorites.txt"
cat > "$f/unfav-edit" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm choice=Cancel
shell printf '%s\n' 'Roms/Game Boy (GB)/Élan.gb' > "\$CARD/Collections/Favorites.txt"
key right
key confirm
wait picker=confirm
quit
EOF
run_script features-unfav-edit "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-edit" key
grep -qx 'Roms/Game Boy (GB)/Élan.gb' "$f/SD1/Collections/Favorites.txt" ||
	fail "an edited favorite line was removed"
printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' > "$f/SD1/Collections/Favorites.txt"
cat > "$f/unfav-vol" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm choice=Cancel
shell printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL"
key right
key confirm
wait picker=confirm
quit
EOF
run_script features-unfav-vol "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-vol" key
grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
	fail "a replaced volume still removed the favorite"
printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' 'Roms/Game Boy (GB)/Élan.gb' > "$f/SD1/Collections/Favorites.txt"
hold=$f/collection-hold
rm -f "$hold"
cat > "$f/unfav-race" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm choice=Cancel
shell ( while [ ! -f "\$ZLYME_UI_COLLECTION_HOLD" ]; do sleep 0.05; done; printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' 'Roms/Game Boy (GB)/Élan.gb' 'missing-keep.bin' > "\$CARD/Collections/Favorites.txt"; rm -f "\$ZLYME_UI_COLLECTION_HOLD" ) &
key right
key confirm
wait picker=confirm
quit
EOF
HOLD=$hold ZLYME_UI_COLLECTION_HOLD=$hold \
	run_script features-unfav-race "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-race" key
grep -qx 'missing-keep.bin' "$f/SD1/Collections/Favorites.txt" ||
	fail "an unrelated collection edit was overwritten"
grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
	fail "a concurrent collection edit removed the selected line"
printf '%s\n' 'Roms/Game Boy (GB)/0 Start.gb' > "$f/SD1/Collections/Favorites.txt"
hold=$f/collection-vol-hold
rm -f "$hold"
cat > "$f/unfav-vol-race" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm choice=Cancel
shell ( while [ ! -f "\$ZLYME_UI_COLLECTION_HOLD" ]; do sleep 0.05; done; printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL"; rm -f "\$ZLYME_UI_COLLECTION_HOLD" ) &
key right
key confirm
wait picker=confirm
quit
EOF
HOLD=$hold ZLYME_UI_COLLECTION_HOLD=$hold \
	run_script features-unfav-vol-race "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-vol-race" key
grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
	fail "a volume change during publication still removed the favorite"
printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
chmod 555 "$f/SD1/Collections"
cat > "$f/unfav-fail" <<EOF
wait screen=library ready=1
key confirm
wait screen=collections
key confirm
wait screen=collection
key search
wait screen=details
key aux
wait picker=confirm choice=Cancel
key right
key confirm
wait picker=confirm
quit
EOF
run_script features-unfav-fail "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/unfav-fail" key
chmod 755 "$f/SD1/Collections"
grep -Fq '0 Start.gb' "$f/SD1/Collections/Favorites.txt" ||
	fail "a failed favorite publication removed the line"

echo "$suite ok"
