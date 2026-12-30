#!/bin/sh
# Writes of the preference file: failures, order, and choices made while one runs.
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

printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"

saved=$(cat "$work/prefdir/prefs.tsv")
chmod 0555 "$work/prefdir"
cat > "$work/pref-fail.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved
key right
key down
key down
key down
key down
key confirm
wait pstate=notsaved
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-fail "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-fail.txt" key || {
	chmod 0755 "$work/prefdir"
	fail "preference failure script did not finish"
}
chmod 0755 "$work/prefdir"
[ "$saved" = "$(cat "$work/prefdir/prefs.tsv")" ] || fail "a failed save replaced the live preference"
printf '%s\n' 9 > "$work/pref-gen"
cat > "$work/pref-stale.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved
shell printf '%s\t%s\n' "\$CARD" uuid-replaced > "\$VOL" && printf '%s\n' 10 > "\$GEN"
wait serial>=2 held=1
key right
key down
key down
key down
key down
key confirm
wait held=1
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-stale "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-stale.txt" key
printf '%s\n' 4 > "$work/pref-gen"
printf '%s\t%s\n' "$work/pref-card" uuid-pref > "$work/pref-vol"
[ "$saved" = "$(cat "$work/prefdir/prefs.tsv")" ] || fail "a stale publication wrote a preference"
[ ! -e "$work/zlyme-prefs.txt" ] || fail "a native preference wrote the legacy file"
mkfifo "$work/pref-gate"
cat > "$work/pref-order.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
key left
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell printf x > "$work/pref-gate"
wait pstate=saved pemu=gambatte
key back
key down
key search
wait screen=details row=1
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-gate" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-order "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-order.txt" key
grep -F 'Roms/Game Boy (GB)/Alpha.gb' "$work/prefdir/prefs.tsv" >/dev/null || fail "the ordered save dropped Alpha"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the older mGBA save replaced the later Gambatte choice"
grep -F 'Roms/Game Boy (GB)/Beta.gb' "$work/prefdir/prefs.tsv" >/dev/null || fail "the second game's save was overwritten"
cat > "$work/pref-order-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-order-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-order-restart.txt" key
mkfifo "$work/pref-exit-gate"
cat > "$work/pref-exit.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
key right
key down
key down
key down
key down
key confirm
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-exit-gate" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-exit "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-exit.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "shutdown discarded the accepted save"
rm -f "$work/pref-held"
mkfifo "$work/pref-both-gate"
cat > "$work/pref-both.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ ! -f "$work/pref-held" ]; do i=\$((i+1)); [ "\$i" -lt 400 ] || exit 1; done
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key back
key up
key search
wait screen=details row=0 pstate=saving pemu=mgba
key right
key down
key down
key down
key down
key confirm
wait screen=details row=0 pstate=saving pemu=gambatte
shell printf x > "$work/pref-both-gate"
wait pstate=saved pemu=gambatte
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-both-gate" \
	ZLYME_UI_PREFS_HELD="$work/pref-held" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-both "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-both.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "game A did not keep its latest choice"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "mgba" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "game B did not keep its own choice"
cat > "$work/pref-both-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-both-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-both-restart.txt" key
rm -f "$work/pref-held"
mkfifo "$work/pref-stale-gate"
cat > "$work/pref-held-stale.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ ! -f "$work/pref-held" ]; do i=\$((i+1)); [ "\$i" -lt 400 ] || exit 1; done
shell printf '%s\n' 77 > "$work/pref-gen"
shell printf x > "$work/pref-stale-gate"
wait pstate=notsaved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-stale-gate" \
	ZLYME_UI_PREFS_HELD="$work/pref-held" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-held-stale "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-held-stale.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a stale held request saved against the new publication"
printf '%s\n' 4 > "$work/pref-gen"
rm -f "$work/pref-held"
mkfifo "$work/pref-fail-gate"
cat > "$work/pref-one-fail.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ ! -f "$work/pref-held" ]; do i=\$((i+1)); [ "\$i" -lt 400 ] || exit 1; done
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=mgba
key left
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell rm -f "$work/pref-card/Roms/Game Boy (GB)/Alpha.gb"
shell printf x > "$work/pref-fail-gate"
key back
key up
key search
wait screen=details row=0 pstate=notsaved pemu=mgba
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_GATE="$work/pref-fail-gate" \
	ZLYME_UI_PREFS_HELD="$work/pref-held" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-one-fail "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-one-fail.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the failed game was rewritten"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the successful game was erased by the failed game"
printf 'x\n' > "$work/pref-card/Roms/Game Boy (GB)/Alpha.gb"

printf 'zlyme-prefs 1\n%s\t%s\t%s\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte \
	uuid-pref 'Roms/Game Boy (GB)/Beta.gb' gambatte > "$work/prefdir/prefs.tsv"
mkdir -p "$work/pref-sync"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-before.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key back
key down
key search
wait screen=details row=1 pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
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
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
key back
key up
key search
wait screen=details row=0 pstate=saved pemu=mgba
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-before "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-before.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "mgba" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "the request captured before the second game was lost"
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Beta.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice queued before dequeue did not coalesce"

printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-after-capture.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-after-capture "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-after-capture.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice accepted after capture did not replace the executing save"
cat > "$work/pref-after-restart.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1
key search
wait screen=details pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-after-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-after-restart.txt" key
printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-prepared.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-prepared "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-prepared.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice accepted during publication preparation was lost"
printf 'zlyme-prefs 1\n%s\t%s\t%s\nend\n' \
	uuid-pref 'Roms/Game Boy (GB)/Alpha.gb' gambatte > "$work/prefdir/prefs.tsv"
rm -f "$work/pref-sync/at" "$work/pref-sync"/go-*
cat > "$work/pref-published.txt" << EOF
wait screen=library ready=1
key down
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details pstate=saved pemu=gambatte
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
key right
key down
key down
key down
key down
key confirm
key up
key up
key up
key up
wait pstate=saving pemu=gambatte
shell : > "$work/pref-sync/go-published"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != captured ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-captured"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != prepared ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-prepared"
shell i=0; while [ "\$(cat $work/pref-sync/at 2>/dev/null)" != published ]; do i=\$((i+1)); [ "\$i" -lt 800 ] || exit 1; done
shell : > "$work/pref-sync/go-published"
wait pstate=saved pemu=gambatte
quit
EOF
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_PREFS_SYNC="$work/pref-sync" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-published "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-published.txt" key
awk -F '\t' '$2 == "Roms/Game Boy (GB)/Alpha.gb" && $3 == "gambatte" { found = 1 } END { exit !found }' \
	"$work/prefdir/prefs.tsv" || fail "a choice accepted after publication was certified by the older save"
ZLYME_UI_PREFS="$work/prefdir/prefs.tsv" ZLYME_UI_SYSTEMS="$work/pref-systems" \
	run_script pref-published-restart "$work/pref-card" "$work/pref-libs" "$work/pref-gen" "$work/pref-vol" "$work/pref-after-restart.txt" key

echo "$suite ok"
