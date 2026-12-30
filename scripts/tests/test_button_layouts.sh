#!/bin/sh
# Stock face-button defaults. A saved file stays. Reset restores the
# packaged file and does not touch a save or a RetroArch remap.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "button-layouts: $*" >&2; exit 1; }

MAP=$ROOT/package/system/inputplumber/zlyme_miyoo_flip.yaml
RA=$ROOT/board/my355/fsoverlay/usr/share/zlyme/retroarch/retroarch.cfg
AUTO=$ROOT/package/emulators/retroarch/zlyme/autoconfig/sdl2/Microsoft\ X-Box\ 360\ pad.cfg
PP=$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/ppsspp.ini
CTRL=$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/controls.ini
DOL=$ROOT/package/emulators/libretro-dolphin/start_dolphin.sh
AE=$ROOT/package/emulators/libretro-armsx2/start_armsx2.sh
SEED=$ROOT/package/system/zlyme-session/zlyme-stock-seed
CLEAN=$ROOT/package/system/zlyme-session/zlyme-game-cleanup.sh

awk '
	$0 ~ /name: A$/ { a = 1 }
	a && /button: South/ { print "a-south"; exit }
' "$MAP" | grep -q a-south || fail "printed A is no longer virtual South"
awk '
	$0 ~ /name: B$/ { b = 1 }
	b && /button: East/ { print "b-east"; exit }
' "$MAP" | grep -q b-east || fail "printed B is no longer virtual East"
if grep -v '^[[:space:]]*#' "$RA" | grep -q 'input_menu_swap_ok_cancel_buttons'; then
	fail "stock configuration still sets the unregistered input_ menu key"
fi
grep -q 'menu_swap_ok_cancel_buttons = "false"' "$RA" \
	|| fail "stock menu_swap_ok_cancel_buttons is not false"
if grep -q 'menu_swap_ok_cancel_buttons' \
	"$ROOT/package/system/zlyme-session/ra-run.sh"; then
	fail "ra-run forces the menu swap from the session file"
fi
python3 "$ROOT/scripts/tests/test_retroarch_menu_key.py" || fail "upstream menu key check failed"
grep -q 'input_a_btn = "0"' "$AUTO" || fail "RetroPad A left button 0"
grep -q 'input_b_btn = "1"' "$AUTO" || fail "RetroPad B left button 1"
grep -q 'input_x_btn = "2"' "$AUTO" || fail "RetroPad X left button 2"
grep -q 'input_y_btn = "3"' "$AUTO" || fail "RetroPad Y left button 3"
if grep -q input_menu_swap_ok_cancel_buttons "$AUTO"; then
	fail "the gameplay autoconfig carries the menu swap"
fi

python3 "$ROOT/scripts/tests/test_ppsspp_controls.py" || fail "upstream controls.ini check failed"
grep -q 'ButtonPreference = 1' "$PP" || fail "PPSSPP confirm preference is not Cross"
if grep -q '^\[ControlMapping\]' "$PP"; then
	fail "ppsspp.ini still carries the controller map"
fi
grep -q 'Circle = 10-189' "$CTRL" || fail "PPSSPP Circle is not the east button"
grep -q 'Cross = 10-190' "$CTRL" || fail "PPSSPP Cross is not the south button"
grep -q 'Square = 10-188' "$CTRL" || fail "PPSSPP Square is not the west button"
grep -q 'Triangle = 10-191' "$CTRL" || fail "PPSSPP Triangle is not the north button"
if grep -q 'Cross = 10-189' "$CTRL"; then
	fail "PPSSPP Cross is still the east button"
fi
grep -q 'GameCube buttons are RetroPad A/B/X/Y' "$DOL" \
	|| fail "GameCube faces are not RetroPad faces"
grep -q 'Z is RetroPad R' "$DOL" || fail "GameCube Z is not RetroPad R"
grep -q 'Full L/R are' "$DOL" || fail "GameCube L and R are not the triggers"
if grep -q 'Device = SDL/0/Xbox 360 Controller' "$DOL"; then
	fail "the launcher still seeds an SDL controller"
fi
if grep -q 'Buttons/A' "$DOL"; then
	fail "the launcher still writes a Dolphin pad expression"
fi
if grep -q 'SDL-0/' "$AE"; then
	fail "PS2 launcher still binds SDL buttons"
fi
# The launcher comment is not the mapping. Read the pinned source.
armsx2_main=
for candidate in \
	"$ROOT"/output/build/libretro-armsx2-*/pcsx2-libretro/Main.cpp \
	"$ROOT"/dl/libretro-armsx2/libretro-armsx2-bcfb7fdd66f31248555e01a447b8b63795b059b2.tar.gz
do
	# The glob stays literal when the build tree is absent.
	[ -e "$candidate" ] || continue
	armsx2_main=$candidate
	break
done
[ -n "$armsx2_main" ] || fail "pinned ARMSX2 source is not available"
mapdir=$(mktemp -d)
if [ "${armsx2_main%.tar.gz}" != "$armsx2_main" ]; then
	tar -xOf "$armsx2_main" \
		ARMSX2-bcfb7fdd66f31248555e01a447b8b63795b059b2/pcsx2-libretro/Main.cpp \
		> "$mapdir/Main.cpp"
	armsx2_main=$mapdir/Main.cpp
fi
for pair in \
	'JOYPAD_B, PadDualshock2::Inputs::PAD_CROSS' \
	'JOYPAD_A, PadDualshock2::Inputs::PAD_CIRCLE' \
	'JOYPAD_Y, PadDualshock2::Inputs::PAD_SQUARE' \
	'JOYPAD_X, PadDualshock2::Inputs::PAD_TRIANGLE' \
	'JOYPAD_L, PadDualshock2::Inputs::PAD_L1' \
	'JOYPAD_L2, PadDualshock2::Inputs::PAD_L2' \
	'JOYPAD_R, PadDualshock2::Inputs::PAD_R1' \
	'JOYPAD_R2, PadDualshock2::Inputs::PAD_R2' \
	'JOYPAD_L3, PadDualshock2::Inputs::PAD_L3' \
	'JOYPAD_R3, PadDualshock2::Inputs::PAD_R3' \
	'JOYPAD_SELECT, PadDualshock2::Inputs::PAD_SELECT' \
	'JOYPAD_START, PadDualshock2::Inputs::PAD_START' \
	'JOYPAD_UP, PadDualshock2::Inputs::PAD_UP' \
	'JOYPAD_DOWN, PadDualshock2::Inputs::PAD_DOWN' \
	'JOYPAD_LEFT, PadDualshock2::Inputs::PAD_LEFT' \
	'JOYPAD_RIGHT, PadDualshock2::Inputs::PAD_RIGHT'
do
	grep -q "$pair" "$armsx2_main" || fail "PS2 map missing $pair"
done
if grep -q 'JOYPAD_B, PadDualshock2::Inputs::PAD_CIRCLE' "$armsx2_main"; then
	fail "PS2 Cross is still RetroPad A"
fi
rm -rf "$mapdir"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export ZLYME_STOCK_ROOT="$work/storage"
export ZLYME_STOCK_SHARE="$ROOT/board/my355/fsoverlay/usr/share/zlyme"
mkdir -p "$work/storage/.config/ppsspp/PSP/SYSTEM" \
	"$work/storage/.config/retroarch/config/remaps" \
	"$work/storage/Saves"
printf '%s\n' 'CPUSpeed = 222' \
	> "$work/storage/.config/ppsspp/PSP/SYSTEM/ppsspp.ini"
printf '%s\n' 'Cross = 10-1' \
	> "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini"
printf '%s\n' 'audio_latency = "9"' 'keep-me' \
	> "$work/storage/.config/retroarch/retroarch.cfg"
printf '%s\n' 'user remap' \
	> "$work/storage/.config/retroarch/config/remaps/custom.cfg"
printf '%s\n' 'save' > "$work/storage/Saves/game.sav"
sh "$SEED" seed
grep -q 'CPUSpeed = 222' "$work/storage/.config/ppsspp/PSP/SYSTEM/ppsspp.ini" \
	|| fail "seed rewrote a custom PPSSPP ini"
grep -qx 'Cross = 10-1' "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini" \
	|| fail "seed rewrote a custom controls.ini"
grep -q 'keep-me' "$work/storage/.config/retroarch/retroarch.cfg" \
	|| fail "seed rewrote a custom RetroArch configuration"
rm -f "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini"
sh "$SEED" seed
grep -q 'Cross = 10-190' "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini" \
	|| fail "a missing controls.ini was not restored"
grep -q 'CPUSpeed = 222' "$work/storage/.config/ppsspp/PSP/SYSTEM/ppsspp.ini" \
	|| fail "restoring controls.ini rewrote ppsspp.ini"
rm -f "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini"
mkdir -p "$work/badshare/emu-defaults"
cp "$CTRL" "$PP" "$work/badshare/emu-defaults/"
chmod a-r "$work/badshare/emu-defaults/controls.ini"
set +e
ZLYME_STOCK_SHARE="$work/badshare" sh "$SEED" seed >/dev/null 2>&1
bad=$?
set -e
[ "$bad" != 0 ] || fail "an unreadable controls seed was reported as success"
[ ! -e "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini" ] \
	|| fail "a failed controls seed left a file"
grep -q 'CPUSpeed = 222' "$work/storage/.config/ppsspp/PSP/SYSTEM/ppsspp.ini" \
	|| fail "a failed controls seed rewrote ppsspp.ini"
chmod u+r "$work/badshare/emu-defaults/controls.ini" || true

sh "$SEED" reset-ra
grep -q 'menu_swap_ok_cancel_buttons = "false"' \
	"$work/storage/.config/retroarch/retroarch.cfg" \
	|| fail "Reset RetroArch configuration did not restore the menu"
if grep -v '^[[:space:]]*#' "$work/storage/.config/retroarch/retroarch.cfg" |
	grep -q 'input_menu_swap_ok_cancel_buttons'; then
	fail "reset restored the unregistered menu key"
fi
if grep -q 'keep-me' "$work/storage/.config/retroarch/retroarch.cfg"; then
	fail "Reset RetroArch configuration kept the custom line"
fi
grep -q 'user remap' "$work/storage/.config/retroarch/config/remaps/custom.cfg" \
	|| fail "Reset RetroArch configuration deleted a remap"

printf '%s\n' 'Cross = 10-1' \
	> "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini"
mkdir -p "$work/storage/.config/dolphin-emu"
printf '%s\n' 'custom pad' > "$work/storage/.config/dolphin-emu/GCPadNew.ini"
export ZLYME_CLEANUP_ROOT="$work/storage"
export ZLYME_STOCK_SEED="$SEED"
export ZLYME_LIBRARIES_FILE="$work/none"
sh "$CLEAN" standalones >/dev/null
grep -q 'Cross = 10-190' "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini" \
	|| fail "standalone reset did not restore controls.ini"
if grep -qx 'Cross = 10-1' "$work/storage/.config/ppsspp/PSP/SYSTEM/controls.ini"; then
	fail "standalone reset kept the custom controller map"
fi
grep -q 'ButtonPreference = 1' "$work/storage/.config/ppsspp/PSP/SYSTEM/ppsspp.ini" \
	|| fail "standalone reset did not restore the Cross preference"
grep -q 'save' "$work/storage/Saves/game.sav" || fail "standalone reset removed a save"
if [ -e "$work/storage/.config/dolphin-emu/GCPadNew.ini" ]; then
	fail "standalone reset left the Dolphin pad file"
fi

export SDCARD_PATH="$work/card"
export BIOS_PATH="$work/card/Bios"
export USERDATA_PATH="$work/home"
export XDG_CONFIG_HOME="$work/cfg"
export SAVES_PATH="$work/saves"
export EMU_TAG=GC
export ZLYME_DOLPHIN_BINDS_SH="$work/binds-stub.sh"
export ZLYME_RA_ARGV="$work/ra-argv"
export ZLYME_RA_TAG="$work/ra-tag"
export ZLYME_RA_BIOS="$work/ra-bios"
export ZLYME_RA_SAVES="$work/ra-saves"
mkdir -p "$work/bin" "$SAVES_PATH"
: > "$work/rom.iso"
cat > "$work/binds-stub.sh" << 'EOF'
dolphin_prepare() { return 0; }
EOF
cat > "$work/bin/ra-run" << 'EOF'
#!/bin/sh
printf '%s\n' "$@" > "$ZLYME_RA_ARGV"
printf '%s\n' "${EMU_TAG-}" > "$ZLYME_RA_TAG"
printf '%s\n' "${BIOS_PATH-}" > "$ZLYME_RA_BIOS"
printf '%s\n' "${SAVES_PATH-}" > "$ZLYME_RA_SAVES"
exit 0
EOF
chmod 0755 "$work/bin/ra-run"
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
st=$?
set -e
[ "$st" = 0 ] || fail "dolphin launcher did not reach the program ($st)"
grep -q dolphin_libretro.so "$work/ra-argv" || fail "the core was not passed to ra-run"
grep -qx GC "$work/ra-tag" || fail "the GameCube tag did not reach ra-run"
grep -qx "$work/card/Bios" "$work/ra-bios" || fail "the BIOS union did not reach ra-run"
grep -qx "$work/saves" "$work/ra-saves" || fail "the save path did not reach ra-run"
[ ! -e "$work/cfg/dolphin-emu/GCPadNew.ini" ] || fail "the launcher wrote a pad file"
printf '%s\n' 'Device = SDL/0/Xbox 360 Controller' \
	'Buttons/A = `Button E`' > "$work/cfg/dolphin-emu/GCPadNew.ini"
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
set -e
grep -q 'Device = SDL/0/Xbox 360 Controller' "$work/cfg/dolphin-emu/GCPadNew.ini" \
	|| fail "the launcher rewrote the standalone pad"
cmp -s "$work/cfg/dolphin-emu/GCPadNew.ini" "$work/cfg/dolphin-emu/GCPadNew.ini.standalone" \
	|| fail "the standalone pad was not copied aside"
printf '%s\n' 'kept' >> "$work/cfg/dolphin-emu/GCPadNew.ini.standalone"
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
set -e
grep -qx kept "$work/cfg/dolphin-emu/GCPadNew.ini.standalone" \
	|| fail "a second launch replaced the saved standalone pad"
printf '%s\n' 'custom pad' > "$work/cfg/dolphin-emu/GCPadNew.ini"
rm -f "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone"
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
set -e
grep -qx 'custom pad' "$work/cfg/dolphin-emu/GCPadNew.ini" \
	|| fail "a pad without an SDL device was rewritten"
[ ! -e "$work/cfg/dolphin-emu/GCPadNew.ini.standalone" ] \
	|| [ -s "$work/cfg/dolphin-emu/GCPadNew.ini.standalone" ] \
	|| fail "removing the SDL pad created an empty sidecar"
# The sidecar from the SDL file must still be the earlier copy.
grep -q 'Device = SDL/0/Xbox 360 Controller' \
	"$work/cfg/dolphin-emu/GCPadNew.ini.standalone" \
	|| fail "a later non-SDL pad replaced the standalone copy"
# Whitespace around the Device assignment is still the legacy pad.
rm -f "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone"
printf '%s\n' '  Device  =  SDL/0/Xbox 360 Controller' \
	> "$work/cfg/dolphin-emu/WiimoteNew.ini"
saved=$(cat "$work/cfg/dolphin-emu/WiimoteNew.ini")
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
st=$?
set -e
[ "$st" = 0 ] || fail "a spaced SDL device line did not launch ($st)"
[ "$saved" = "$(cat "$work/cfg/dolphin-emu/WiimoteNew.ini")" ] \
	|| fail "the spaced SDL pad was rewritten before launch"
cmp -s "$work/cfg/dolphin-emu/WiimoteNew.ini" \
	"$work/cfg/dolphin-emu/WiimoteNew.ini.standalone" \
	|| fail "the spaced SDL pad was not copied aside"
# A backup that cannot be completed stops the launch and leaves the original.
rm -f "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone"
mkdir "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone"
: > "$work/ra-argv"
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "a directory backup was accepted"
[ ! -s "$work/ra-argv" ] || fail "the core started after a backup failure"
[ "$saved" = "$(cat "$work/cfg/dolphin-emu/WiimoteNew.ini")" ] \
	|| fail "a failed backup changed the original pad"
rmdir "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone"
: > "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone"
set +e
PATH="$work/bin:$PATH" sh "$DOL" "$work/rom.iso" >/dev/null 2>&1
st=$?
set -e
[ "$st" != 0 ] || fail "an empty backup was accepted"
[ ! -s "$work/ra-argv" ] || fail "the core started after an empty backup"
[ ! -s "$work/cfg/dolphin-emu/WiimoteNew.ini.standalone" ] \
	|| fail "an empty backup was replaced"
[ "$saved" = "$(cat "$work/cfg/dolphin-emu/WiimoteNew.ini")" ] \
	|| fail "an empty backup changed the original pad"
if mount | grep -q "$work"; then
	fail "the dolphin launcher mounted a test path"
fi

echo "button layouts ok"
