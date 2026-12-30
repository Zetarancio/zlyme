#!/bin/sh
# What a session start puts on the card.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# Start, readiness and stock copy
(
fresh
conf=$ROOT/board/my355/fsoverlay/etc/zlyme.conf
session=$ROOT/package/system/zlyme-session/zlyme-session
stock=$ROOT/package/system/zlyme-session/stock-paks.sh

# Only a program named zlyme-ui is a session frontend.
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$@"' > "$work/zlyme-ui"
chmod +x "$work/zlyme-ui"
cp "$work/zlyme-ui" "$work/other"
if ZLYME_FRONTEND=$work/other sh "$session" >/dev/null 2>&1; then
	fail "another program was accepted as the frontend"
fi
mkdir -p "$work/probe"
if ! ZLYME_SESSION_PROBE=1 ZLYME_SESSION_ROOT="$work/probe" \
	ZLYME_FRONTEND=$work/zlyme-ui sh "$session" >"$work/probe.out" 2>"$work/probe.err"
then
	fail "the shell probe did not run ($(cat "$work/probe.err"))"
fi
grep -qx -- '--shell' "$work/probe/out" || fail "the session did not pass --shell"
rc=0
ZLYME_FRONTEND=$work/absent/zlyme-ui sh "$session" >/dev/null 2>"$work/mark.err" || rc=$?
[ "$rc" -eq 0 ] || fail "a missing shell left a non-zero status for the session lock ($rc)"
grep -q "$work/absent/zlyme-ui" "$work/mark.err" || fail "the missing shell was not named"

# Only a matching record is readiness.
printf '%s\n' '#!/bin/sh' 'exit 0' > "$work/ui"
chmod +x "$work/ui"
printf '%s\n' "frontend=$work/ui" 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ! ZLYME_FRONTEND=$work/ui ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	sh -c '. "$1"; wait_boot_list' _ "$conf"
then
	fail "a matching native record was rejected"
fi
printf '%s\n' 'frontend=/usr/bin/other' 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ZLYME_FRONTEND=$work/ui ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_FRONTEND_READY_TRIES=1 \
	sh -c '. "$1"; wait_boot_list' _ "$conf"
then
	fail "a record of another program was accepted for the shell"
fi

# Clean card: Emus seed only. User Tools and an extra Emus pak stay.
mkdir -p "$work/seed/paks/Emus/GB.pak" "$work/card/Emus/my355/EXTRA.pak" \
	"$work/card/Tools/my355/Mine.pak"
printf '%s\n' '#!/bin/sh' 'echo stock' > "$work/seed/paks/Emus/GB.pak/launch.sh"
printf '%s\n' '#!/bin/sh' 'echo user-emu' > "$work/card/Emus/my355/EXTRA.pak/launch.sh"
printf '%s\n' '#!/bin/sh' 'echo user-tool' > "$work/card/Tools/my355/Mine.pak/launch.sh"
# shellcheck disable=SC1090
seed=$work/seed card_root=$work/card factory=0 interrupted=0 img_ver= card_ver= \
	lock=$work/card/.config/zlyme/paks-copying \
	sh -c '
		. "$1"
		copy_stock_paks "$seed/paks/Emus" "$card_root/Emus/my355"
		copy_stock_paks "$seed/paks/Tools" "$card_root/Tools/my355"
		stock_paks_ready
	' _ "$stock"
[ -f "$work/card/Emus/my355/GB.pak/launch.sh" ] || fail "the Emus seed was not copied"
[ -f "$work/card/Emus/my355/EXTRA.pak/launch.sh" ] || fail "a user Emus pak was removed"
grep -q user-tool "$work/card/Tools/my355/Mine.pak/launch.sh" || fail "a user Tools pak was replaced"
[ "$(ls "$work/card/Tools/my355")" = Mine.pak ] || fail "Tools were created from a missing seed"

# Interrupted copy rewrites the stock Emus pak and leaves the user pak.
printf '%s\n' '#!/bin/sh' 'echo replaced' > "$work/seed/paks/Emus/GB.pak/launch.sh"
mkdir -p "$work/card/.config/zlyme"
: > "$work/card/.config/zlyme/paks-copying"
seed=$work/seed card_root=$work/card factory=0 interrupted=1 img_ver= card_ver= \
	lock=$work/card/.config/zlyme/paks-copying \
	sh -c '
		. "$1"
		copy_stock_paks "$seed/paks/Emus" "$card_root/Emus/my355"
		rm -f "$lock"
		interrupted=0
		stock_paks_ready
	' _ "$stock"
grep -q replaced "$work/card/Emus/my355/GB.pak/launch.sh" || fail "an interrupted copy left the old stock pak"
grep -q user-emu "$work/card/Emus/my355/EXTRA.pak/launch.sh" || fail "an interrupted copy replaced a user pak"

# A combined stamp is not required for an Emus-only seed, and a mismatch
# still rewrites only stock names when a stamp is present.
printf '%s\n' old > "$work/card/.config/zlyme/paks-version"
printf '%s\n' '#!/bin/sh' 'echo stamped' > "$work/seed/paks/Emus/GB.pak/launch.sh"
seed=$work/seed card_root=$work/card factory=0 interrupted=0 img_ver=new \
	card_ver=old lock=$work/card/.config/zlyme/paks-copying \
	sh -c '
		. "$1"
		if stock_paks_ready; then
			echo ready
			exit 1
		fi
		copy_stock_paks "$seed/paks/Emus" "$card_root/Emus/my355"
	' _ "$stock"
grep -q stamped "$work/card/Emus/my355/GB.pak/launch.sh" || fail "a stamp mismatch did not refresh stock Emus"
grep -q user-tool "$work/card/Tools/my355/Mine.pak/launch.sh" || fail "a stamp mismatch touched user Tools"

# A Tools seed has to reach the card too.
mkdir -p "$work/seed/paks/Tools/Files.pak"
printf '%s\n' '#!/bin/sh' 'echo files' > "$work/seed/paks/Tools/Files.pak/launch.sh"
if seed=$work/seed card_root=$work/card factory=0 interrupted=0 img_ver= card_ver= \
	lock=$work/no-lock \
	sh -c '. "$1"; stock_paks_ready' _ "$stock"
then
	fail "a missing Tools copy was ready while the image ships Tools"
fi

c++ -std=c++17 -Wall -Wextra -Werror -I"$ROOT/package/system/zlyme-ui/src" \
	-o "$work/ready-test" \
	"$ROOT/package/system/zlyme-ui/src/frontend_ready.cpp" \
	"$ROOT/package/system/zlyme-ui/src/frontend_ready_test.cpp"
"$work/ready-test"

# The shell publishes only after a successful present.
awk '
	/if \(!frame_ok\)/ { bad = 1 }
	bad && /break;/ { bad = 0; after = 1; next }
	after && /zlyme_publish_software_ready/ { found = 1 }
	END { exit found ? 0 : 1 }
' "$ROOT/package/system/zlyme-ui/src/shell_view.cpp" || fail "readiness is not published after a successful present"
)

# Stock emulator files are seeded once
(
fresh
mkdir -p "$work/share/emu-defaults/flycast" "$work/share/retroarch/config/GB"
for file in emu-defaults/flycast/emu.cfg emu-defaults/ppsspp.ini emu-defaults/controls.ini \
	retroarch/retroarch.cfg retroarch/config/GB/GB.opt; do
	printf 'stock %s\n' "$file" > "$work/share/$file"
done
seed() {
	ZLYME_STOCK_ROOT=$work/card ZLYME_STOCK_SHARE=$work/share \
		sh "$ROOT/package/system/zlyme-session/zlyme-stock-seed" seed
}

old=$work/card/.config/nextui/shared
mkdir -p "$old"
printf 'screentimeout=9\n' > "$old/minuisettings.txt"
seed
for file in flycast/emu.cfg ppsspp/PSP/SYSTEM/ppsspp.ini ppsspp/PSP/SYSTEM/controls.ini \
	retroarch/retroarch.cfg retroarch/config/GB/GB.opt; do
	[ -s "$work/card/.config/$file" ] || fail "$file was not seeded"
done
printf 'mine\n' > "$work/card/.config/flycast/emu.cfg"
seed
[ "$(cat "$work/card/.config/flycast/emu.cfg")" = mine ] || fail "a second start replaced a user file"
[ "$(cat "$old/minuisettings.txt")" = screentimeout=9 ] || fail "the seed changed an older setting"
[ "$(find "$work/card/.config/nextui" -type f | wc -l)" = 1 ] || fail "the seed wrote to the older tree"
)

echo "$suite ok"
