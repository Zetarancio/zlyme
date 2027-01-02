#!/bin/sh
# m3u playlists and their discs.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# An m3u stays one row. Details lists only validated discs. Launch keeps
# the playlist path unless a disc is selected. A cue does not list its tracks as discs.
mkdir -p "$work/m3u-card/Roms/Sony PlayStation (PS)" "$work/paks/PS.pak"
printf 'disc1\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\nMissing.img\n../escape.img\n/tmp/abs.img\n' \
	> "$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u"
printf 'FILE "Track.bin" BINARY\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Game.cue"
printf 'track\n' > "$work/m3u-card/Roms/Sony PlayStation (PS)/Track.bin"
printf '%s\n' '#!/bin/sh' 'exit 0' > "$work/paks/PS.pak/launch.sh"
chmod 0755 "$work/paks/PS.pak/launch.sh"
: > "$work/cores/pcsx_rearmed_libretro.so"
printf '%s\n' "$work/m3u-card" > "$work/m3u-libs"
printf '%s\n' 1 > "$work/m3u-gen"
printf '%s\t%s\n' "$work/m3u-card" uuid-m3u > "$work/m3u-vol"
cat > "$work/m3u.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=-
key back
wait screen=games
key down
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
shot $visual_dir/m3u-details.png
boxes $visual_dir/m3u-details.boxes
wait pstate=default pemu=pcsx_rearmed
key down
key down
key down
key down
key down
key confirm
EOF
run_script m3u "$work/m3u-card" "$work/m3u-libs" "$work/m3u-gen" "$work/m3u-vol" "$work/m3u.txt" key
assert_launch "m3u playlist" "$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u"
grep -F 'rom='"$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u" "$work/next.meta" >/dev/null \
	|| fail "the m3u launch metadata named another disc ($(cat "$work/next.meta"))"
[ -s "$visual_dir/m3u-details.png" ] || fail "the m3u details screenshot was not written"
echo "zlyme-ui m3u details: $visual_dir/m3u-details.png"
cat > "$work/m3u-disc.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key down
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
key down
key down
key down
key down
key down
key down
key right
key up
key confirm
EOF
run_script m3u-disc "$work/m3u-card" "$work/m3u-libs" "$work/m3u-gen" "$work/m3u-vol" "$work/m3u-disc.txt" key
assert_launch "m3u selected disc" "$work/m3u-card/Roms/Sony PlayStation (PS)/Disc1.img"
grep -F 'relative=Roms/Sony PlayStation (PS)/Disc1.img' "$work/next.meta" >/dev/null \
	|| fail "the selected disc launch did not keep the disc identity ($(cat "$work/next.meta"))"
rm -f "$work/next" "$work/next.meta"
cat > "$work/m3u-back.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key down
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
key down
key down
key down
key down
key down
key down
key right
key back
wait screen=games
key confirm
EOF
run_script m3u-back "$work/m3u-card" "$work/m3u-libs" "$work/m3u-gen" "$work/m3u-vol" "$work/m3u-back.txt" key
assert_launch "m3u after leaving Options" "$work/m3u-card/Roms/Sony PlayStation (PS)/List.m3u"
grep -F 'Disc1.img' "$work/next" >/dev/null && fail "a leftover disc selection launched a member after Back"

# A long playlist keeps Launch and Back inside the 640×480 panel.
mkdir -p "$work/long-card/Roms/Sony PlayStation (PS)"
i=1
: > "$work/long-card/Roms/Sony PlayStation (PS)/Long.m3u"
while [ "$i" -le 8 ]; do
	printf 'disc\n' > "$work/long-card/Roms/Sony PlayStation (PS)/D$i.img"
	printf 'D%s.img\n' "$i" >> "$work/long-card/Roms/Sony PlayStation (PS)/Long.m3u"
	i=$((i + 1))
done
printf '%s\n' "$work/long-card" > "$work/long-libs"
printf '%s\n' 1 > "$work/long-gen"
printf '%s\t%s\n' "$work/long-card" uuid-long > "$work/long-vol"
cat > "$work/long.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=D1.img|D2.img|D3.img|D4.img|D5.img|D6.img|D7.img|D8.img
boxes $visual_dir/m3u-long.boxes
shot $visual_dir/m3u-long.png
key back
wait screen=games
quit
EOF
run_script m3u-long "$work/long-card" "$work/long-libs" "$work/long-gen" "$work/long-vol" "$work/long.txt" key
assert_no_launch "long m3u details"
python3 - "$visual_dir/m3u-long.boxes" << 'PY' || fail "Launch or Back left the 640×480 display"
import sys
boxes = {}
for line in open(sys.argv[1]):
    parts = line.split()
    if len(parts) == 5:
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
found = False
for name, box in boxes.items():
    if name.startswith("value-row") or name.startswith("row"):
        found = True
        x, y, w, h = box
        if y < 0 or y + h > 480 or x < 0 or x + w > 640:
            raise SystemExit(name + " left the display")
if not found:
    raise SystemExit("options rows missing")
PY
[ -s "$visual_dir/m3u-long.png" ] || fail "the long m3u details screenshot was not written"
echo "zlyme-ui m3u long details: $visual_dir/m3u-long.png"

# A later publication of the same root and UUID must not keep the old disc list.
mkdir -p "$work/fresh-card/Roms/Sony PlayStation (PS)"
printf 'disc1\n' > "$work/fresh-card/Roms/Sony PlayStation (PS)/Disc1.img"
printf 'disc2\n' > "$work/fresh-card/Roms/Sony PlayStation (PS)/Disc2.img"
printf 'Disc1.img\nDisc2.img\n' > "$work/fresh-card/Roms/Sony PlayStation (PS)/List.m3u"
printf '%s\n' "$work/fresh-card" > "$work/fresh-libs"
printf '%s\n' 1 > "$work/fresh-gen"
printf '%s\t%s\n' "$work/fresh-card" uuid-fresh > "$work/fresh-vol"
cat > "$work/fresh.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=Disc1.img|Disc2.img
shot $visual_dir/m3u-fresh-before.png
shell printf 'Disc2.img\nDisc1.img\n' > "\$CARD/Roms/Sony PlayStation (PS)/List.m3u" && printf '%s\n' 2 > "\$GEN"
wait screen=details held=0 discs=Disc2.img|Disc1.img
shot $visual_dir/m3u-fresh-after.png
key back
wait screen=games
quit
EOF
run_script m3u-fresh "$work/fresh-card" "$work/fresh-libs" "$work/fresh-gen" "$work/fresh-vol" "$work/fresh.txt" key
assert_no_launch "fresh m3u details"
[ -s "$visual_dir/m3u-fresh-after.png" ] || fail "the refreshed m3u details screenshot was not written"
echo "zlyme-ui m3u fresh details: $visual_dir/m3u-fresh-after.png"

# A finished worker for the previous playlist must not replace the new selection.
mkdir -p "$work/swap-card/Roms/Sony PlayStation (PS)"
printf 'a1\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/A1.img"
printf 'a2\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/A2.img"
printf 'b1\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/B1.img"
printf 'A1.img\nA2.img\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/Alpha.m3u"
printf 'B1.img\n' > "$work/swap-card/Roms/Sony PlayStation (PS)/Beta.m3u"
printf '%s\n' "$work/swap-card" > "$work/swap-libs"
printf '%s\n' 1 > "$work/swap-gen"
printf '%s\t%s\n' "$work/swap-card" uuid-swap > "$work/swap-vol"
cat > "$work/swap.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0
key back
wait screen=games
key down
key search
wait screen=details held=0 discs=B1.img
shot $visual_dir/m3u-swap.png
key back
wait screen=games
quit
EOF
run_script m3u-swap "$work/swap-card" "$work/swap-libs" "$work/swap-gen" "$work/swap-vol" "$work/swap.txt" key
assert_no_launch "swapped m3u details"
[ -s "$visual_dir/m3u-swap.png" ] || fail "the swapped m3u details screenshot was not written"
echo "zlyme-ui m3u swap details: $visual_dir/m3u-swap.png"

# A remounted card with a new UUID must not restore the previous disc list from the path.
mkdir -p "$work/remount-card/Roms/Sony PlayStation (PS)"
printf 'old\n' > "$work/remount-card/Roms/Sony PlayStation (PS)/Old.img"
printf 'new\n' > "$work/remount-card/Roms/Sony PlayStation (PS)/New.img"
printf 'Old.img\n' > "$work/remount-card/Roms/Sony PlayStation (PS)/List.m3u"
printf '%s\n' "$work/remount-card" > "$work/remount-libs"
printf '%s\n' 1 > "$work/remount-gen"
printf '%s\t%s\n' "$work/remount-card" uuid-old > "$work/remount-vol"
cat > "$work/remount.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=Old.img
shell printf 'New.img\n' > "\$CARD/Roms/Sony PlayStation (PS)/List.m3u" && printf '%s\t%s\n' "\$CARD" uuid-new > "\$VOL" && printf '%s\n' 2 > "\$GEN"
wait screen=details held=1 discs=-
shot $visual_dir/m3u-remount.png
key back
wait screen=games held=1
quit
EOF
run_script m3u-remount "$work/remount-card" "$work/remount-libs" "$work/remount-gen" "$work/remount-vol" "$work/remount.txt" key
assert_no_launch "remounted m3u details"
[ -s "$visual_dir/m3u-remount.png" ] || fail "the remounted m3u details screenshot was not written"
echo "zlyme-ui m3u remount details: $visual_dir/m3u-remount.png"

# A stalled Alpha read must not keep Beta from showing its own members.
mkdir -p "$work/hold-card/Roms/Sony PlayStation (PS)"
printf 'a1\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/A1.img"
printf 'b1\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/B1.img"
printf 'A1.img\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/Alpha.m3u"
printf 'B1.img\n' > "$work/hold-card/Roms/Sony PlayStation (PS)/Beta.m3u"
printf '%s\n' "$work/hold-card" > "$work/hold-libs"
printf '%s\n' 1 > "$work/hold-gen"
printf '%s\t%s\n' "$work/hold-card" uuid-hold > "$work/hold-vol"
printf '%s\n' "$work/hold-card/Roms/Sony PlayStation (PS)/Alpha.m3u" > "$work/hold-alpha"
cat > "$work/hold.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0 discs=pending
key back
wait screen=games
key down
key search
wait screen=details held=0 discs=B1.img
shot $visual_dir/m3u-overlap.png
shell rm -f "\$HOLD"
wait screen=details held=0 discs=B1.img
shot $visual_dir/m3u-overlap-after.png
key back
wait screen=games
quit
EOF
HOLD="$work/hold-alpha" ZLYME_UI_PLAYLIST_HOLD="$work/hold-alpha" \
	run_script m3u-overlap "$work/hold-card" "$work/hold-libs" "$work/hold-gen" "$work/hold-vol" "$work/hold.txt" key
assert_no_launch "overlap m3u details"
[ -s "$visual_dir/m3u-overlap.png" ] || fail "the overlap m3u details screenshot was not written"
[ -s "$visual_dir/m3u-overlap-after.png" ] || fail "the released overlap screenshot was not written"
echo "zlyme-ui m3u overlap details: $visual_dir/m3u-overlap.png"

echo "$suite ok"
