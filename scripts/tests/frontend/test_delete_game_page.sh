#!/bin/sh
# Delete game in the shell.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# Delete game asks, names the card, and leaves the options page when it is done.
mkdir -p "$work/del-card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/del-card/Roms/Game Boy (GB)/a.gb"
printf 'rom\n' > "$work/del-card/Roms/Game Boy (GB)/b.gb"
printf '%s\n' "$work/del-card" > "$work/del-libs"
printf '1\n' > "$work/del-gen"
printf '%s\tuuid-del\n' "$work/del-card" > "$work/del-vol"
cat > "$work/zlyme-game-cleanup" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/del.calls"
[ ! -e "$work/del-other" ] || { echo "zlyme-game-cleanup: another card is in the slot" >&2; exit 1; }
rm "\$2"
EOF
chmod 0755 "$work/zlyme-game-cleanup"
: > "$work/del-other"
cat > "$work/delete.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games row=0
key search
wait screen=details
EOF
n=0
while [ "$n" -lt 7 ]; do
	printf 'key down\n' >> "$work/delete.txt"
	n=$((n + 1))
done
cat >> "$work/delete.txt" << EOF
shot $visual_dir/details-delete.png
key confirm
wait picker=confirm
shot $visual_dir/details-delete-ask.png
key back
wait picker=none screen=details
key confirm
wait picker=confirm choice=Cancel
key confirm
wait picker=none screen=details
key confirm
wait picker=confirm choice=Cancel
key right
wait choice=Delete
key menu
wait picker=none
key confirm
wait picker=confirm choice=Cancel
shell printf '2\n' > "$work/del-gen"
wait picker=none ready=1
key confirm
wait picker=confirm choice=Cancel
shell printf 'another game\n' > "$work/del-card/Roms/Game Boy (GB)/a.gb"
key right
key confirm
wait ask=The game changed. Nothing was deleted. choice=Close
check-absent $work/del.calls
key confirm
wait picker=none
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
wait errmsg=Another card is in the slot. Nothing was deleted.
key confirm
wait screen=details err=0
shell rm "$work/del-other"
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
wait errmsg=Game deleted
key confirm
wait screen=games ready=1 err=0
quit
EOF
run_script delete-game "$work/del-card" "$work/del-libs" "$work/del-gen" "$work/del-vol" "$work/delete.txt" key
[ ! -e "$work/del-card/Roms/Game Boy (GB)/a.gb" ] || fail "Delete game left the ROM"
[ -e "$work/del-card/Roms/Game Boy (GB)/b.gb" ] || fail "Delete game took another ROM"
[ "$(sort -u "$work/del.calls")" = "rom $work/del-card/Roms/Game Boy (GB)/a.gb --volume uuid-del" ] ||
	fail "Delete game did not name the ROM and its card"

echo "$suite ok"
