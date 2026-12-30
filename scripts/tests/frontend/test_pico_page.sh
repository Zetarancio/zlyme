#!/bin/sh
# Pico-8 in the game list: the runtime check, its retry, and results that arrive
# after the selection changed.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# C. Pico probe: failure, retry, removal without a new generation, and an abandoned result.
mkdir -p "$work/pico-card/Roms/Pico-8 (PICO)" "$work/pico-card/Bios/PICO"
printf 'cart\n' > "$work/pico-card/Roms/Pico-8 (PICO)/cart.p8"
printf 'bin\n' > "$work/pico-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico-card" > "$work/pico-libs"
printf '%s\n' 1 > "$work/pico-gen"
printf '%s\t%s\n' "$work/pico-card" uuid-pico > "$work/pico-vol"
printf '%s\n' 'return 1' > "$work/pico-runtime.sh"
cat > "$work/pico-fail.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
check-absent $work/next
shell cp "\$RUNTIME" "\$ZLYME_PICO_RUNTIME" && printf '%s\n' bin > "\$CARD/Bios/PICO/pico8_64" && printf '%s\n' dat > "\$CARD/Bios/PICO/pico8.dat"
key confirm
wait probe=ready
key confirm
EOF
run_script pico-retry "$work/pico-card" "$work/pico-libs" "$work/pico-gen" "$work/pico-vol" "$work/pico-fail.txt" key
assert_launch "retried Pico launch" "cart.p8"
grep -F 'emulator=-' "$work/next.meta" >/dev/null || {
	fail "a retried Pico launch did not use the fresh pair ($(cat "$work/next.meta" 2>/dev/null))"
}
cp "$runtime" "$work/pico-runtime.sh"
rm -f "$work/pico-card/Bios/PICO/pico8.dat" "$work/pico-card/Bios/PICO/pico8_64"
printf 'bin\n' > "$work/pico-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico-card/Bios/PICO/pico8.dat"
cat > "$work/pico-drop.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
key back
wait screen=games
shell rm -f "\$CARD/Bios/PICO/pico8_64" "\$CARD/Bios/PICO/pico8.dat"
key search
wait screen=details
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
check-absent $work/next
quit
EOF
run_script pico-drop "$work/pico-card" "$work/pico-libs" "$work/pico-gen" "$work/pico-vol" "$work/pico-drop.txt" key
if [ -e "$work/next" ] || [ -e "$work/next.meta" ]; then
	fail "an abandoned Pico result launched after the pair was removed ($(cat "$work/next" 2>/dev/null); $(cat "$work/next.meta" 2>/dev/null))"
fi

# Another game must not consume the result started for the first cart.
mkdir -p "$work/pico2-card/Roms/Pico-8 (PICO)" "$work/pico2-card/Bios/PICO"
printf 'a\n' > "$work/pico2-card/Roms/Pico-8 (PICO)/alpha.p8"
printf 'b\n' > "$work/pico2-card/Roms/Pico-8 (PICO)/beta.p8"
printf 'bin\n' > "$work/pico2-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico2-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico2-card" > "$work/pico2-libs"
printf '%s\n' 1 > "$work/pico2-gen"
printf '%s\t%s\n' "$work/pico2-card" uuid-pico2 > "$work/pico2-vol"
cp "$runtime" "$work/pico-runtime.sh"
cat > "$work/pico-other.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key back
wait screen=games
key down
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
EOF
run_script pico-other "$work/pico2-card" "$work/pico2-libs" "$work/pico2-gen" "$work/pico2-vol" "$work/pico-other.txt" key
assert_launch "other cart" "beta.p8"
grep -F 'alpha.p8' "$work/next" >/dev/null && fail "the other cart consumed alpha's result in the record"
grep -F 'alpha.p8' "$work/next.meta" >/dev/null && fail "the other cart consumed alpha's result"
grep -F 'emulator=-' "$work/next.meta" >/dev/null || fail "the other cart did not use native"

# A finished native result must not launch a different backend.
mkdir -p "$work/pico3-card/Roms/Pico-8 (PICO)" "$work/pico3-card/Bios/PICO"
printf 'cart\n' > "$work/pico3-card/Roms/Pico-8 (PICO)/cart.p8"
printf 'bin\n' > "$work/pico3-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico3-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico3-card" > "$work/pico3-libs"
printf '%s\n' 1 > "$work/pico3-gen"
printf '%s\t%s\n' "$work/pico3-card" uuid-pico3 > "$work/pico3-vol"
cat > "$work/pico-backend.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
check-absent $work/next
wait probe=ready
shell printf '%s\n' core > "$work/user-cores/fake08_libretro.so"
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
key down
key confirm
check-absent $work/next
wait probe=ready
key confirm
EOF
run_script pico-backend "$work/pico3-card" "$work/pico3-libs" "$work/pico3-gen" "$work/pico3-vol" "$work/pico-backend.txt" key
assert_launch "selected backend" "cart.p8"
grep -F 'emulator=fake08' "$work/next.meta" >/dev/null || fail "the selected backend did not launch ($(cat "$work/next.meta" 2>/dev/null))"
grep -F 'emulator=-' "$work/next.meta" >/dev/null && fail "the native result launched the other backend"

# A confirm while an abandoned probe is still blocked must start another check, not a launch.
mkdir -p "$work/pico4-card/Roms/Pico-8 (PICO)" "$work/pico4-card/Bios/PICO"
printf 'cart\n' > "$work/pico4-card/Roms/Pico-8 (PICO)/cart.p8"
printf 'bin\n' > "$work/pico4-card/Bios/PICO/pico8_64"
printf 'dat\n' > "$work/pico4-card/Bios/PICO/pico8.dat"
printf '%s\n' "$work/pico4-card" > "$work/pico4-libs"
printf '%s\n' 1 > "$work/pico4-gen"
printf '%s\t%s\n' "$work/pico4-card" uuid-pico4 > "$work/pico4-vol"
rm -f "$work/pico-gate" "$work/pico-release"
mkfifo "$work/pico-gate"
cat > "$work/pico-runtime.sh" << EOF
zlyme_pico_any() {
	if [ -f "$work/pico-release" ]; then
		return 0
	fi
	read -r _ < "$work/pico-gate" || return 2
	return 0
}
zlyme_pico_find() { return 0; }
EOF
cat > "$work/pico-overlap.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key down
key down
key down
key down
key down
key confirm
wait probe=running
key back
wait screen=games probe=running
key search
wait screen=details held=0 probe=running
key down
key down
key down
key down
key down
key confirm
wait overlap>=1 probe=running
check-absent $work/next
shell : > "$work/pico-release" && printf '%s\n' go > "$work/pico-gate"
wait probe=ready
key confirm
EOF
run_script pico-overlap "$work/pico4-card" "$work/pico4-libs" "$work/pico4-gen" "$work/pico4-vol" "$work/pico-overlap.txt" key
grep -F ' run=1 ' "$work/pico-overlap.err" | grep -F ' ov=1 ' >/dev/null || fail "the replacement confirm was not taken while the probe was running"
assert_launch "abandoned probe retry" "cart.p8"
grep -F 'emulator=-' "$work/next.meta" >/dev/null || fail "a confirm during an abandoned probe did not launch ($(cat "$work/next.meta" 2>/dev/null))"

echo "$suite ok"
