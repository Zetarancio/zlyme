#!/bin/sh
# Recently played.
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

printf 'zlyme-recents 1\n%s\t%s\t%s\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' aa \
	uuid-other 'Roms/Game Boy (GB)/Alpha.gb' bb > "$work/prefdir/recents.tsv"
rm -f "$work/prefdir/prefs.tsv"
cat > "$work/pref-recents.txt" << EOF
wait screen=library ready=1 recents=1
key confirm
wait screen=recents row=0
key search
wait screen=details pemu=gambatte
key back
wait screen=recents row=0
key down
wait screen=recents row=1
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_RECENTS="$work/prefdir/recents.tsv" \
	ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-recents "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-recents.txt" key
rm -f "$work/next" "$work/next.meta"
cat > "$work/pref-recents-launch.txt" << EOF
wait screen=library ready=1 recents=1
key confirm
wait screen=recents row=0
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_RECENTS="$work/prefdir/recents.tsv" \
	ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-recents-launch "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-recents-launch.txt" key
assert_launch "direct Recents launch" "Alpha.gb"

mkdir -p "$work/shift-card/Roms/Game Boy (GB)"
printf 'x\n' > "$work/shift-card/Roms/Game Boy (GB)/Alpha.gb"
printf '%s\n' "$work/shift-card" > "$work/shift-libs"
printf '%s\n' 4 > "$work/shift-gen"
printf '%s\t%s\n' "$work/shift-card" uuid-shift > "$work/shift-vol"
printf 'zlyme-recents 1\n%s\t%s\t%s\nend\n' \
	uuid-shift 'Roms/Game Boy (GB)/Alpha.gb' aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa > "$work/shift-recents.tsv"
rm -f "$work/shift-held"
mkfifo "$work/shift-gate"
cat > "$work/shift-recents.txt" << EOF
wait screen=library ready=1 recents=0 row=0 focus=content
shell i=0; while [ ! -f "$work/shift-held" ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key left
wait focus=rail row=0
shell printf x > "$work/shift-gate"
wait recents=1 focus=rail row=1
key right
wait focus=content row=1
key confirm
wait screen=games row=0
quit
EOF
ZLYME_UI_RECENTS="$work/shift-recents.tsv" ZLYME_UI_RECENTS_GATE="$work/shift-gate" \
	ZLYME_UI_RECENTS_HELD="$work/shift-held" \
	run_script shift-recents "$work/shift-card" "$work/shift-libs" "$work/shift-gen" "$work/shift-vol" \
	"$work/shift-recents.txt" key

echo "$suite ok"
