#!/bin/sh
# Native development boot selection and clean-card stock copy.
# Scratch directories only. This does not touch /storage.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-boot: $*" >&2; exit 1; }
conf=$ROOT/board/my355/fsoverlay/etc/zlyme.conf
session=$ROOT/package/system/zlyme-session/zlyme-session
stock=$ROOT/package/system/zlyme-session/stock-paks.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Product selection: no marker, explicit override wins, missing NextUI
# does not become the native shell.
printf '%s\n' 'name=zlyme-ui' > "$work/marker"
if ZLYME_FRONTEND_MARKER=$work/absent \
	sh -c '. "$1"; zlyme_selected_frontend' _ "$conf" | grep -qx /usr/bin/nextui.elf
then
	:
else
	fail "the product default was not nextui.elf"
fi
got=$(ZLYME_FRONTEND_MARKER=$work/marker sh -c '. "$1"; zlyme_selected_frontend' _ "$conf")
[ "$got" = /usr/bin/zlyme-ui ] || fail "the marker did not select zlyme-ui ($got)"
got=$(ZLYME_FRONTEND=/usr/bin/nextui.elf ZLYME_FRONTEND_MARKER=$work/marker \
	sh -c '. "$1"; zlyme_selected_frontend' _ "$conf")
[ "$got" = /usr/bin/nextui.elf ] || fail "an explicit frontend lost to the marker"
printf '%s\n' 'name=zlyme-ui' 'extra' > "$work/bad-marker"
got=$(ZLYME_FRONTEND_MARKER=$work/bad-marker sh -c '. "$1"; zlyme_selected_frontend' _ "$conf")
[ "$got" = /usr/bin/nextui.elf ] || fail "a malformed marker selected the shell"
ln -s marker "$work/marker-link"
got=$(ZLYME_FRONTEND_MARKER=$work/marker-link sh -c '. "$1"; zlyme_selected_frontend' _ "$conf")
[ "$got" = /usr/bin/nextui.elf ] || fail "a symlink marker selected the shell"

# Session authorization and a missing selected binary.
printf '%s\n' '#!/bin/sh' 'printf "%s\n" "$@"' > "$work/zlyme-ui"
chmod +x "$work/zlyme-ui"
if ZLYME_FRONTEND=$work/zlyme-ui sh "$session" >"$work/rej.out" 2>"$work/rej.err"; then
	fail "a zlyme-ui path without authorization was accepted"
fi
mkdir -p "$work/probe"
if ! ZLYME_UI_SESSION=1 ZLYME_SESSION_PROBE=1 ZLYME_SESSION_ROOT="$work/probe" \
	ZLYME_FRONTEND=$work/zlyme-ui sh "$session" >"$work/probe.out" 2>"$work/probe.err"
then
	fail "an authorized shell probe did not run ($(cat "$work/probe.err"))"
fi
grep -qx -- '--shell' "$work/probe/out" || fail "the session did not pass --shell"
if [ -x /usr/bin/zlyme-ui ]; then
	fail "refusing to run the marker path while /usr/bin/zlyme-ui is executable"
fi
rc=0
ZLYME_CONF=$conf ZLYME_FRONTEND_MARKER=$work/marker \
	sh "$session" >"$work/mark.out" 2>"$work/mark.err" || rc=$?
[ "$rc" -eq 0 ] || fail "a missing shell left a non-zero status for the session lock ($rc)"
grep -q '/usr/bin/zlyme-ui' "$work/mark.err" || fail "the missing shell was not named"

# NextUI timing is not native readiness. A real record is.
printf '%s\n' '#!/bin/sh' 'exit 0' > "$work/ui"
chmod +x "$work/ui"
printf '%s\n' '1.0 nextui-first-flip' > "$work/timing"
if ZLYME_FRONTEND=$work/ui ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing ZLYME_FRONTEND_READY_TRIES=1 \
	sh -c '. "$1"; wait_boot_list' _ "$conf"
then
	fail "the NextUI timing marker was accepted for zlyme-ui"
fi
[ ! -e "$work/ready" ] || fail "the NextUI marker published native readiness"
printf '%s\n' "frontend=$work/ui" 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ! ZLYME_FRONTEND=$work/ui ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing ZLYME_FRONTEND_READY_TRIES=1 \
	sh -c '. "$1"; wait_boot_list' _ "$conf"
then
	fail "a matching native record was rejected"
fi
printf '%s\n' 'frontend=/usr/bin/nextui.elf' 'signal=software-ready' 'not-physical-scanout' > "$work/ready"
if ZLYME_FRONTEND=$work/ui ZLYME_FRONTEND_READY=$work/ready \
	ZLYME_BOOT_TIMING=$work/timing ZLYME_FRONTEND_READY_TRIES=1 \
	sh -c '. "$1"; wait_boot_list' _ "$conf"
then
	fail "a NextUI readiness record was accepted for the shell"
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
[ ! -d "$work/card/Tools/my355/Settings.pak" ] || fail "Tools were created from a missing seed"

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

# Legacy image with a Tools seed still requires that tree.
mkdir -p "$work/seed/paks/Tools/Settings.pak"
printf '%s\n' '#!/bin/sh' 'echo settings' > "$work/seed/paks/Tools/Settings.pak/launch.sh"
if seed=$work/seed card_root=$work/card factory=0 interrupted=0 img_ver= card_ver= \
	lock=$work/no-lock \
	sh -c '. "$1"; stock_paks_ready' _ "$stock"
then
	fail "a missing Tools copy was ready while the image ships Tools"
fi

# Native startup does not create the NextUI configuration directory.
seed=$work/seed card_root=$work/card \
	sh -c '. "$1"; prepare_frontend_dirs /usr/bin/zlyme-ui "$2/logs" "$2/hooks" "$2/shared"' \
	_ "$stock" "$work/native-config"
[ ! -d "$work/native-config" ] || fail "native startup created the NextUI configuration tree"
seed=$work/seed card_root=$work/card \
	sh -c '. "$1"; prepare_frontend_dirs /usr/bin/nextui.elf "$2/logs" "$2/hooks" "$2/shared"' \
	_ "$stock" "$work/legacy-config"
[ -d "$work/legacy-config/shared/.minui" ] || fail "NextUI startup skipped its configuration directories"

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

echo "native boot ok"
