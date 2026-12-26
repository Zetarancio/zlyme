#!/bin/sh
# Native startup must not write NextUI configuration.
# Scratch trees only.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-persist: $*" >&2; exit 1; }
conf=$ROOT/board/my355/fsoverlay/etc/zlyme.conf
seed=$ROOT/package/system/zlyme-session/zlyme-stock-seed
defaults=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-card-defaults
session=$ROOT/package/system/zlyme-session/zlyme-session
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/share/emu-defaults/flycast" "$work/share/emu-defaults" \
	"$work/share/retroarch/config/GB"
printf '%s\n' 'flycast-default' > "$work/share/emu-defaults/flycast/emu.cfg"
printf '%s\n' 'ppsspp-default' > "$work/share/emu-defaults/ppsspp.ini"
printf '%s\n' 'controls-default' > "$work/share/emu-defaults/controls.ini"
printf '%s\n' 'ra-default' > "$work/share/retroarch/retroarch.cfg"
printf '%s\n' 'opt' > "$work/share/retroarch/config/GB/GB.opt"
printf '%s\n' 'name=zlyme-ui' > "$work/marker"

run_seed() {
	ZLYME_STOCK_ROOT=$1 \
	ZLYME_STOCK_SHARE=$work/share \
	ZLYME_CONF=$conf \
	ZLYME_FRONTEND_MARKER=${2:-} \
	ZLYME_FRONTEND=${3:-} \
		sh "$seed" seed
}

# Native clean card.
run_seed "$work/native" "$work/marker" ""
[ -f "$work/native/.config/flycast/emu.cfg" ] || fail "neutral Flycast was not seeded"
grep -q flycast-default "$work/native/.config/flycast/emu.cfg" || fail "neutral Flycast content is wrong"
[ -f "$work/native/.config/ppsspp/PSP/SYSTEM/ppsspp.ini" ] || fail "neutral PPSSPP was not seeded"
[ -f "$work/native/.config/ppsspp/PSP/SYSTEM/controls.ini" ] || fail "neutral PPSSPP controls were not seeded"
[ -f "$work/native/.config/retroarch/retroarch.cfg" ] || fail "RetroArch stock was not seeded"
if find "$work/native/.config/nextui" -type f 2>/dev/null | grep -q .; then
	fail "native seed wrote NextUI configuration"
fi

# Existing NextUI bytes stay put on a native boot.
mkdir -p "$work/native/.config/nextui/my355/.config/flycast" \
	"$work/native/.config/nextui/shared"
printf '%s\n' 'user-flycast' > "$work/native/.config/nextui/my355/.config/flycast/emu.cfg"
printf '%s\n' 'screentimeout=9' > "$work/native/.config/nextui/shared/minuisettings.txt"
before=$(sha256sum "$work/native/.config/nextui/my355/.config/flycast/emu.cfg" \
	"$work/native/.config/nextui/shared/minuisettings.txt")
run_seed "$work/native" "$work/marker" ""
after=$(sha256sum "$work/native/.config/nextui/my355/.config/flycast/emu.cfg" \
	"$work/native/.config/nextui/shared/minuisettings.txt")
[ "$before" = "$after" ] || fail "native seed changed existing NextUI files"
# Card defaults are not invoked for the native frontend.
# shellcheck disable=SC1090
if ZLYME_FRONTEND_MARKER=$work/marker sh -c '. "$1"; zlyme_legacy_frontend' _ "$conf"; then
	fail "the native marker was treated as the legacy frontend"
fi

# Repeat native boot.
run_seed "$work/native" "$work/marker" ""
[ "$before" = "$(sha256sum "$work/native/.config/nextui/my355/.config/flycast/emu.cfg" \
	"$work/native/.config/nextui/shared/minuisettings.txt")" ] || fail "a repeat native seed rewrote NextUI files"
cmp -s "$work/share/emu-defaults/flycast/emu.cfg" "$work/native/.config/flycast/emu.cfg" \
	|| fail "a repeat native seed changed the neutral Flycast file"

# Product startup still writes the compatibility copy and the shared flags.
run_seed "$work/product" "" ""
[ -f "$work/product/.config/flycast/emu.cfg" ] || fail "product seed missed neutral Flycast"
[ -f "$work/product/.config/nextui/my355/.config/flycast/emu.cfg" ] || fail "product seed missed the NextUI Flycast copy"
grep -q flycast-default "$work/product/.config/nextui/my355/.config/flycast/emu.cfg" \
	|| fail "the NextUI Flycast copy is not the stock file"
# shellcheck disable=SC1090
ZLYME_FRONTEND_MARKER=$work/absent sh -c '. "$1"; zlyme_legacy_frontend' _ "$conf" \
	|| fail "the product selection was not legacy"
SHARED_USERDATA_PATH=$work/product/.config/nextui/shared \
BIOS_PATH=$work/product/Bios SAVES_PATH=$work/product/Saves CHEATS_PATH=$work/product/Cheats \
	sh "$defaults"
grep -q '^screentimeout=120$' "$work/product/.config/nextui/shared/minuisettings.txt" \
	|| fail "product card defaults did not write the timeout"
[ -f "$work/product/.config/nextui/shared/.zlyme-batteryperc-on" ] || fail "product battery flag was not written"

# A user Update.pak survives the native guard and is removed for NextUI.
mkdir -p "$work/card/Tools/my355/Update.pak"
printf '%s\n' user > "$work/card/Tools/my355/Update.pak/launch.sh"
# shellcheck disable=SC1090
ZLYME_FRONTEND_MARKER=$work/marker sh -c '
	. "$1"
	card_root=$2
	if zlyme_legacy_frontend; then
		rm -rf "$card_root/Tools/my355/Update.pak"
	fi
' _ "$conf" "$work/card"
[ -f "$work/card/Tools/my355/Update.pak/launch.sh" ] || fail "native startup removed Update.pak"
# shellcheck disable=SC1090
ZLYME_FRONTEND_MARKER=$work/absent sh -c '
	. "$1"
	card_root=$2
	if zlyme_legacy_frontend; then
		rm -rf "$card_root/Tools/my355/Update.pak"
	fi
' _ "$conf" "$work/card"
[ ! -e "$work/card/Tools/my355/Update.pak" ] || fail "NextUI startup left Update.pak"
grep -q 'if ! zlyme_legacy_frontend' "$session" || fail "the session does not guard card defaults"
grep -q 'if zlyme_legacy_frontend; then' "$session" || fail "the session does not guard Update.pak"

echo "native persist ok"
