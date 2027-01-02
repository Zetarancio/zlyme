#!/bin/sh
# A confirmed row is the game that was shown. A replaced card, a repeated
# collection line and a new catalog never launch the game that moved there.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# A. Keyboard: a replaced card must not launch the game now sitting on the old row.
# Recovery and the later launch stay in that same process.
mkdir -p "$work/a-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/a-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/a-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/a-card" > "$work/a-libs"
printf '%s\n' 1 > "$work/a-gen"
printf '%s\t%s\n' "$work/a-card" uuid-a > "$work/a-vol"
cat > "$work/a-key.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key menu
wait screen=quick
shell rm -f "$CARD/Roms/Game Boy (GB)/alpha.gb" && printf '%s\t%s\n' "$CARD" uuid-b > "$VOL" && printf '%s\n' 2 > "$GEN"
wait serial>=2 ready=1
batch
key menu
key confirm
end
wait screen=details held=1
check-absent /dev/null
key back
wait screen=games held=1
key down
wait screen=games held=0 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
EOF
# check-absent uses the launch path substituted below.
sed "s#/dev/null#$work/next#" "$work/a-key.txt" > "$work/a-key-run.txt"
run_script a-key "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/a-key-run.txt" key
assert_launch "keyboard recovery" "beta.gb"
grep -F 'uuid-b' "$work/next.meta" >/dev/null || fail "deliberate launch kept the old volume ($(cat "$work/next.meta"))"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "deliberate launch recorded the removed game in the record"
grep -F 'alpha.gb' "$work/next.meta" >/dev/null && fail "deliberate launch recorded the removed game"

# A. The same close-and-confirm batch from the controller.
mkdir -p "$work/p-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/p-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/p-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/p-card" > "$work/p-libs"
printf '%s\n' 1 > "$work/p-gen"
printf '%s\t%s\n' "$work/p-card" uuid-p > "$work/p-vol"
sed "s#/dev/null#$work/next#; s/^key /pad /" "$work/a-key.txt" > "$work/a-pad.txt"
run_script a-pad "$work/p-card" "$work/p-libs" "$work/p-gen" "$work/p-vol" "$work/a-pad.txt" pad
assert_launch "pad recovery" "beta.gb"
grep -F 'uuid-b' "$work/next.meta" >/dev/null || fail "pad launch kept the old volume ($(cat "$work/next.meta"))"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "pad launch recorded the removed game in the record"
grep -F 'alpha.gb' "$work/next.meta" >/dev/null && fail "pad launch recorded the removed game"

# B. Repeated collection lines stay distinct, then a replacement volume does not confirm the old index.
mkdir -p "$work/c-card/Roms/Game Boy (GB)" "$work/c-card/Collections"
printf 'a\n' > "$work/c-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/c-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' 'Roms/Game Boy (GB)/alpha.gb' 'Roms/Game Boy (GB)/beta.gb' 'Roms/Game Boy (GB)/alpha.gb' > "$work/c-card/Collections/Mine.txt"
printf '%s\n' "$work/c-card" > "$work/c-libs"
printf '%s\n' 1 > "$work/c-gen"
printf '%s\t%s\n' "$work/c-card" uuid-c > "$work/c-vol"
cat > "$work/c-repeat.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1 row=0
key down
key down
wait screen=collection row=2
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
EOF
run_script c-repeat "$work/c-card" "$work/c-libs" "$work/c-gen" "$work/c-vol" "$work/c-repeat.txt" key
assert_launch "repeated collection entry" "alpha.gb"
grep -F 'beta.gb' "$work/next" >/dev/null && fail "the repeated entry launched beta in the record"
grep -F 'beta.gb' "$work/next.meta" >/dev/null && fail "the repeated entry launched beta"
cat > "$work/c-replace.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=collections ready=1
key confirm
wait screen=collection ready=1
key search
wait screen=details held=0
shell printf '%s\n' 'Roms/Game Boy (GB)/beta.gb' > "\$CARD/Collections/Mine.txt" && printf '%s\t%s\n' "\$CARD" uuid-new > "\$VOL" && printf '%s\n' 2 > "\$GEN"
wait serial>=2 ready=1
key back
wait screen=collection
key confirm
check-absent $work/next
key down
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
EOF
run_script c-replace "$work/c-card" "$work/c-libs" "$work/c-gen" "$work/c-vol" "$work/c-replace.txt" key
assert_launch "collection confirm" "beta.gb"
grep -F 'uuid-new' "$work/next.meta" >/dev/null || fail "collection confirm kept the old volume"

# A catalog change while the rail has focus must not restore the old row number.
mkdir -p "$work/stale-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-card" > "$work/stale-libs"
printf '%s\n' 1 > "$work/stale-gen"
printf '%s\t%s\n' "$work/stale-card" uuid-stale > "$work/stale-vol"
cat > "$work/stale.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key down
wait row=1
key left
wait focus=rail screen=games
shell printf 'n\n' > "$CARD/Roms/Game Boy (GB)/aaa.gb" && printf '%s\n' 2 > "$GEN"
wait serial>=2 row=2
batch
key back
key confirm
end
EOF
run_script stale "$work/stale-card" "$work/stale-libs" "$work/stale-gen" "$work/stale-vol" "$work/stale.txt" key
assert_launch "stale row" "beta.gb"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "back from the rail launched the old row"
grep -F 'aaa.gb' "$work/next" >/dev/null && fail "back from the rail launched the inserted game"
sed 's/^key /pad /' "$work/stale.txt" > "$work/stale-pad.txt"
mkdir -p "$work/stale-pad-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-pad-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-pad-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-pad-card" > "$work/stale-pad-libs"
printf '%s\n' 1 > "$work/stale-pad-gen"
printf '%s\t%s\n' "$work/stale-pad-card" uuid-stale-pad > "$work/stale-pad-vol"
run_script stale-pad "$work/stale-pad-card" "$work/stale-pad-libs" "$work/stale-pad-gen" "$work/stale-pad-vol" "$work/stale-pad.txt" pad
assert_launch "stale row pad" "beta.gb"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "a pad back from the rail launched the old row"
mkdir -p "$work/stale-settings-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-settings-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-settings-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-settings-card" > "$work/stale-settings-libs"
printf '%s\n' 1 > "$work/stale-settings-gen"
printf '%s\t%s\n' "$work/stale-settings-card" uuid-stale-settings > "$work/stale-settings-vol"
cat > "$work/stale-settings.txt" << 'EOF'
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key down
wait row=1
key left
wait focus=rail screen=games
key down
key down
wait screen=settings focus=rail
shell printf 'n\n' > "$CARD/Roms/Game Boy (GB)/aaa.gb" && printf '%s\n' 2 > "$GEN"
wait serial>=2
key up
key up
wait screen=games focus=rail
batch
key right
key confirm
end
EOF
run_script stale-settings "$work/stale-settings-card" "$work/stale-settings-libs" "$work/stale-settings-gen" "$work/stale-settings-vol" "$work/stale-settings.txt" key
assert_launch "stale settings" "beta.gb"
grep -F 'alpha.gb' "$work/next" >/dev/null && fail "returning from settings launched the old row"
sed 's/^key /pad /' "$work/stale-settings.txt" > "$work/stale-settings-pad.txt"
mkdir -p "$work/stale-settings-pad-card/Roms/Game Boy (GB)"
printf 'a\n' > "$work/stale-settings-pad-card/Roms/Game Boy (GB)/alpha.gb"
printf 'b\n' > "$work/stale-settings-pad-card/Roms/Game Boy (GB)/beta.gb"
printf '%s\n' "$work/stale-settings-pad-card" > "$work/stale-settings-pad-libs"
printf '%s\n' 1 > "$work/stale-settings-pad-gen"
printf '%s\t%s\n' "$work/stale-settings-pad-card" uuid-stale-settings-pad > "$work/stale-settings-pad-vol"
run_script stale-settings-pad "$work/stale-settings-pad-card" "$work/stale-settings-pad-libs" "$work/stale-settings-pad-gen" "$work/stale-settings-pad-vol" "$work/stale-settings-pad.txt" pad
assert_launch "stale settings pad" "beta.gb"

echo "$suite ok"
