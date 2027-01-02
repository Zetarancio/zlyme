#!/bin/sh
# The emulator and performance choice of a game, its scope, and what a launch uses.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

mkdir -p "$work/pref-card/Roms/Game Boy (GB)" "$work/pref-card/Collections" "$work/prefdir" "$work/pref-systems"
cp -a "$ROOT/package/system/zlyme-systems/." "$work/pref-systems/"
printf '%s\n' 'GB mgba' >> "$work/pref-systems/emu-alts.txt"
: > "$work/user-cores/mgba_libretro.so"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Beta.gb"
printf '%s\n' 'Roms/Game Boy (GB)/Alpha.gb' > "$work/pref-card/Collections/Mine.txt"
printf '%s\n' "$work/pref-card" > "$work/pref-libs"
printf '%s\n' 4 > "$work/pref-gen"
printf '%s\t%s\n' "$work/pref-card" uuid-pref > "$work/pref-vol"

cat > "$work/pref-open.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-open "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-open.txt" key
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "opening Details wrote a preference"
[ ! -e "$work/zlyme-prefs.txt" ] || fail "the legacy preference file was created"
cat > "$work/pref-save.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
key down
key down
key down
key down
key confirm
wait pstate=saved pemu=mgba
key back
key down
key search
wait screen=details row=1 pstate=default pemu=gambatte
key back
key up
key search
wait screen=details row=0 pstate=saved pemu=mgba
key back
key back
key up
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key search
wait screen=details pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-save "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-save.txt" key
grep -F 'uuid-pref' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved preference has no volume"
grep -F 'Roms/Game Boy (GB)/Alpha.gb' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved preference has no relative path"
grep -F 'mgba' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved emulator was not written"
grep -F 'Beta.gb' "$work/prefdir/prefs.tsv" >/dev/null && fail "the other game was written into the preference"
cat > "$work/pref-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-restart.txt" key
mkdir -p "$work/pref-remount/Roms/Game Boy (GB)"
printf 'x\n' > "$work/pref-remount/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/pref-remount/Roms/Game Boy (GB)/Beta.gb"
printf '%s\n' "$work/pref-remount" > "$work/pref-remount-libs"
printf '%s\t%s\n' "$work/pref-remount" uuid-pref > "$work/pref-remount-vol"
cat > "$work/pref-remount.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-remount "$work/pref-remount" "$work/pref-remount-libs" "$work/pref-gen" "$work/pref-remount-vol" "$work/pref-remount.txt" key
printf '%s\t%s\n' "$work/pref-card" uuid-other > "$work/pref-other-vol"
printf '%s\n' 5 > "$work/pref-gen"
cat > "$work/pref-replace.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-replace "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-other-vol" "$work/pref-replace.txt" key
grep -F 'uuid-pref' "$work/prefdir/prefs.tsv" >/dev/null || fail "replacing the card rewrote the old preference"
printf '%s\n' 4 > "$work/pref-gen"
printf '%s\t%s\n' "$work/pref-card" uuid-pref > "$work/pref-vol"
cat > "$work/pref-launch.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
key down
key down
key down
key down
key down
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-launch.txt" key
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null || fail "the explicit preference was not in the launch metadata"
grep -F 'emulator=-' "$work/next.meta" >/dev/null && fail "an explicit preference launched as the legacy default"
cat > "$work/pref-default-launch.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details row=1 pstate=default pemu=gambatte
key down
key down
key down
key down
key down
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-default-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-default-launch.txt" key
grep -F 'emulator=-' "$work/next.meta" >/dev/null || fail "a game without a preference did not keep emulator=-"
grep -F 'Beta.gb' "$work/prefdir/prefs.tsv" >/dev/null && fail "launching the default wrote a preference"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-direct.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-direct "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-direct.txt" key
assert_launch "direct Games launch" "Alpha.gb"
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null || fail "direct launch ignored the saved emulator"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-search-launch.txt" << EOF
wait screen=library ready=1
key aux
wait picker=keyboard
key confirm
key aux
wait screen=search
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-search-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-search-launch.txt" key
assert_launch "direct Search launch" "Alpha.gb"
mkdir -p "$work/pref-card/Collections"
printf '%s\n' 'Roms/Game Boy (GB)/Alpha.gb' > "$work/pref-card/Collections/Favorites.txt"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-fav-launch.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-fav-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-fav-launch.txt" key
assert_launch "direct Favorites launch" "Alpha.gb"
rm -f "$work/pref-card/Collections/Favorites.txt" "$work/next" "$work/next.meta"
cat > "$work/pref-collection-launch.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-collection-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-collection-launch.txt" key
assert_launch "direct Collection launch" "Alpha.gb"
cat > "$work/pref-gov.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details
key down
key right
key down
key down
key down
key confirm
wait pstate=saved
key back
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-gov "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-gov.txt" key
grep -F 'governor=auto' "$work/prefdir/prefs.tsv" >/dev/null || fail "the saved governor was not written ($(cat "$work/prefdir/prefs.tsv"))"
grep -F 'governor=auto' "$work/next.meta" >/dev/null || fail "direct launch omitted the saved governor ($(cat "$work/next.meta"))"
cat > "$work/pref-system.txt" << EOF
wait screen=library ready=1
key down
key search
wait screen=details
key right
key down
key down
key down
key confirm
wait pstate=saved
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-system "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-system.txt" key
grep -F 'Roms/Game Boy (GB)' "$work/prefdir/prefs.tsv" >/dev/null || fail "the system preference was not written"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
printf 'zlyme-prefs 1\n%s\t%s\t%s\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' mgba \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
cat > "$work/pref-inherit.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=mgba
key down
key down
key down
key confirm
wait screen=details pstate=inherited pemu=gambatte
key back
wait screen=games
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-inherit "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-inherit.txt" key
assert_launch "inherit launch" "Alpha.gb"
grep -F 'governor=play' "$work/next.meta" >/dev/null || fail "Inherit dropped the system governor ($(cat "$work/next.meta"))"
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null && fail "Inherit kept the ROM emulator override ($(cat "$work/next.meta"))"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' mgba 'governor=play' > "$work/prefdir/prefs.tsv"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-inherit-launch.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-inherit-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-inherit-launch.txt" key
assert_launch "inherited emulator launch" "Alpha.gb"
grep -F 'emulator=mgba' "$work/next.meta" >/dev/null || fail "inherited emulator was not launched ($(cat "$work/next.meta"))"
grep -F 'governor=play' "$work/next.meta" >/dev/null || fail "inherited governor was not launched ($(cat "$work/next.meta"))"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-save-inherit-gov.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details
key right
key down
key down
key down
key down
key confirm
wait pstate=saved
key back
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-save-inherit-gov "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-save-inherit-gov.txt" key
assert_launch "emulator-only save launch" "Beta.gb"
grep -F 'governor=play' "$work/next.meta" >/dev/null || fail "saving an emulator dropped the inherited governor ($(cat "$work/next.meta"))"
printf 'zlyme-prefs 1\n%s\t%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)' gambatte 'governor=play' > "$work/prefdir/prefs.tsv"
cat > "$work/pref-save-clean.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details
key down
key down
key down
key down
key confirm
wait screen=details
key back
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-save-clean "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-save-clean.txt" key
grep -F 'Alpha.gb' "$work/prefdir/prefs.tsv" >/dev/null && fail "Save without a draft wrote a ROM override ($(cat "$work/prefdir/prefs.tsv"))"
mkdir -p "$work/pref-card/Roms/Game Boy (GB)/Folder"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Folder/Nested.gb"
cat > "$work/pref-folder.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key down
key search
wait screen=details
key down
key down
key down
key down
key down
key down
key down
key confirm
wait screen=details options=folder folder=Roms/Game Boy (GB)/Folder
key right
key down
key down
key down
key confirm
wait pstate=saved
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-folder "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-folder.txt" key
grep -F 'Roms/Game Boy (GB)/Folder' "$work/prefdir/prefs.tsv" >/dev/null ||
	fail "the folder preference was not written ($(cat "$work/prefdir/prefs.tsv"))"
rm -f "$work/pref-card/Roms/Game Boy (GB)/Folder/Nested.gb"
mkdir -p "$work/pref-sd2/Roms/Game Boy (GB)"
printf 'x\n' > "$work/pref-sd2/Roms/Game Boy (GB)/Other.gb"
printf '%s\n%s\n' "$work/pref-card" "$work/pref-sd2" > "$work/pref-both-libs"
printf '%s\t%s\n%s\t%s\n' "$work/pref-card" uuid-pref "$work/pref-sd2" uuid-sd2 > "$work/pref-both-vol"
cat > "$work/pref-library-pick.txt" << EOF
wait screen=library ready=1
key down
key search
wait screen=details options=library libraries=pref-card|pref-sd2
key confirm
wait screen=details options=system library=pref-card
shell touch "$work/pref-library-pick.done"
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-library-pick "$work/pref-card" "$work/pref-both-libs" "$work/pref-gen" "$work/pref-both-vol" "$work/pref-library-pick.txt" key
[ -f "$work/pref-library-pick.done" ] || fail "library Confirm left Options before the chosen library opened"
mkdir -p "$work/pref-card/Collections"
cat > "$work/pref-collection.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details
key down
key down
key down
key down
key down
key down
key confirm
wait picker=keyboard
key confirm
key aux
wait picker=none
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-collection "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-collection.txt" key
grep -F 'Alpha.gb' "$work/pref-card/Collections/a.txt" >/dev/null ||
	fail "the named collection did not receive the game ($(ls "$work/pref-card/Collections"))"
python3 - "$work/prefdir/prefs.tsv" << 'PY'
import pathlib, sys
path = pathlib.Path(sys.argv[1])
original = path.read_bytes()
path.write_bytes(b"zlyme-prefs 1\nuuid-pref\tRoms/Game Boy (GB)/Alpha.gb\tgone\nend\n")
path.with_name("gone-before").write_bytes(path.read_bytes())
PY
cat > "$work/pref-unavailable.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=unavailable pemu=gone
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
key up
key up
key up
key up
key up
key right
key down
key down
key down
key down
key confirm
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-unavailable "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-unavailable.txt" key
grep -F 'gambatte' "$work/prefdir/prefs.tsv" >/dev/null || fail "the replacement backend was not saved"

mkdir -p "$work/id-dash/Roms/Game Boy (GB)" "$work/id-empty/Roms/Game Boy (GB)" \
	"$work/id-a/Roms/Game Boy (GB)" "$work/id-b/Roms/Game Boy (GB)"
printf 'x\n' > "$work/id-dash/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/id-empty/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/id-a/Roms/Game Boy (GB)/Alpha.gb"
printf 'x\n' > "$work/id-b/Roms/Game Boy (GB)/Alpha.gb"
printf '%s\n' "$work/id-dash" > "$work/id-dash-libs"
printf '%s\t%s\n' "$work/id-dash" - > "$work/id-dash-vol"
printf '%s\n' 4 > "$work/id-gen"
rm -f "$work/prefdir/prefs.tsv"
cat > "$work/pref-dash.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
key back
key search
wait screen=details pstate=default pemu=gambatte
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-dash "$work/id-dash" "$work/id-dash-libs" "$work/id-gen" "$work/id-dash-vol" "$work/pref-dash.txt" key
[ ! -e "$work/next" ] || fail "a missing volume id launched"
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "a missing volume id was written"
cat > "$work/pref-dash-restart.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-dash-restart "$work/id-dash" "$work/id-dash-libs" "$work/id-gen" "$work/id-dash-vol" "$work/pref-dash-restart.txt" key
printf '%s\n' "$work/id-empty" > "$work/id-empty-libs"
printf '%s\t%s\n' /unused-library uuid-other > "$work/id-empty-vol"
cat > "$work/pref-empty.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-empty "$work/id-empty" "$work/id-empty-libs" "$work/id-gen" "$work/id-empty-vol" "$work/pref-empty.txt" key
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "an absent volume id was written"
printf '%s\n%s\n' "$work/id-a" "$work/id-b" > "$work/id-both-libs"
printf '%s\t%s\n%s\t%s\n' "$work/id-a" shared-uuid "$work/id-b" shared-uuid > "$work/id-both-vol"
cat > "$work/pref-ambiguous.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=default pemu=gambatte
key right
wait pstate=notsaved pemu=mgba
key back
key down
key search
wait screen=details row=1 pstate=default pemu=gambatte
key back
key up
key search
wait screen=details row=0 pstate=default pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-ambiguous "$work/id-a" "$work/id-both-libs" "$work/id-gen" "$work/id-both-vol" "$work/pref-ambiguous.txt" key
[ ! -e "$work/prefdir/prefs.tsv" ] || fail "an ambiguous volume id was written"

echo "$suite ok"
