#!/bin/sh
# The emulator that a system starts without a choice is the one its launcher
# names.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
DEF="$ROOT/package/system/zlyme-systems/emu-defaults.txt"
want() {
	tag=$1
	id=$2
	got=$(awk -v t="$tag" '$1==t { print $2; exit }' "$DEF")
	test "$got" = "$id"
}
want GBA gpsp
want PS pcsx_rearmed
want MD picodrive
want MS genesis_plus_gx
want GG genesis_plus_gx
want PICO native
want P8 fake08
for pak in "$ROOT"/package/system/zlyme-emu-paks/paks/Emus/*.pak/launch.sh; do
	tag=$(basename "$(dirname "$pak")" .pak)
	exe=$(sed -n 's/^EMU_EXE=//p' "$pak" | head -n 1)
	[ -n "$exe" ] || continue
	got=$(awk -v t="$tag" '$1==t { print $2; exit }' "$DEF")
	if [ "$got" != "$exe" ]; then
		echo "$tag default $got != launcher $exe" >&2
		exit 1
	fi
done

echo "$suite ok"
