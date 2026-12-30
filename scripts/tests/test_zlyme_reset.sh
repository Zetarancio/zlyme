#!/bin/sh
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-reset"
TZBIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-timezone"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export ZLYME_RESET_ROOT="$work"
export ZLYME_RESET_APPLY_LOG="$work/apply.log"
export ZLYME_CARD_DEFAULTS="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-card-defaults"
export ZLYME_TZ_BIN="$TZBIN"
: > "$work/apply.log"
mkdir -p "$work/bin"
cat > "$work/bin/zlyme-ctl" <<'EOF'
#!/bin/sh
if [ "$1" = want ]; then
	case "$2" in
		samba|syncthing) exit 1 ;;
	esac
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/bin/zlyme-ctl"
export PATH="$work/bin:$PATH"
zi=$work/zoneinfo
mkdir -p "$zi"
printf 'TZifUTC' > "$zi/UTC"
export ZLYME_ZONEINFO="$zi"
unset ZLYME_CFG

cfg=$work/storage/.config
shared=$cfg/nextui/shared
zlyme=$cfg/zlyme
mkdir -p "$zlyme/miyoo-flip-gamepad" "$cfg/ssh" \
	"$shared/vtree" "$cfg/vtree" "$shared/configs/gzdoom" \
	"$shared/Pico-8-native" \
	"$work/storage/Roms/Ports" "$work/storage/Saves" "$work/storage/Bios" \
	"$work/storage/Tools/my355/Extra.pak" \
	"$work/storage/Tools/my355/Files.pak" \
	"$work/storage/Emus/my355/GBA.pak" \
	"$cfg/ppsspp" "$cfg/PortMaster" \
	"$work/storage/.wine"

printf '%s\n' 'color1=0x1' > "$shared/minuisettings.txt"
printf '%s\n' 'TZifROME' > "$shared/localtime"
printf '%s\n' 'Europe/Rome' > "$shared/localtime.zone"
printf '%s\n' 'ShowHidden=false' 'FontFile=custom.ttf' > "$shared/vtree/config.ini"
: > "$shared/vtree/.zlyme-vtree-v1"
printf '%s\n' 'ShowHidden=false' 'FontFile=custom.ttf' > "$cfg/vtree/config.ini"
: > "$cfg/vtree/.zlyme-vtree-v1"
mkdir -p "$cfg/zlyme-ui"
for n in shell.conf appearance.tsv recents.tsv prefs.tsv; do
	printf '%s\n' "$n" > "$cfg/zlyme-ui/$n"
done
printf '%s\n' 'raEnable=1' 'raUsername=player' 'raPassword=pass word' 'raHardcoreMode=1' 'raToken=tok' 'notifyDuration=3' > "$zlyme/ra-policy"
printf '%s\n' 'network={' > "$cfg/wpa_supplicant.conf"
printf '%s\n' 'paired' > "$cfg/bluetooth.tar"
printf '%s\n' 'off' > "$zlyme/hdmi"
printf '%s\n' 'on' > "$zlyme/boost"
printf '%s\n' 'on' > "$zlyme/merge"
printf '%s\n' 'l2' > "$zlyme/undervolt"
printf '%s\n' 'gain=70' > "$zlyme/miyoo-flip-gamepad/rumble.config"
printf '%s\n' 'off' > "$zlyme/ssh"
printf '%s' 'secret' > "$zlyme/ssh.password"
printf '%s\n' 'enabled=1' 'protocol=http' 'host=proxy.example' 'port=8080' > "$zlyme/proxy.conf"
printf '%s\n' 'hostkey' > "$cfg/ssh/key"
printf '%s\n' 'gzdoom-user' > "$shared/configs/gzdoom/gzdoom.ini"
printf '%s\n' 'cart' > "$shared/Pico-8-native/cdata.p8"
printf '%s\n' 'rom' > "$work/storage/Roms/game.gba"
printf '%s\n' 'save' > "$work/storage/Saves/game.sav"
printf '%s\n' 'bios' > "$work/storage/Bios/bios.bin"
printf '%s\n' 'port' > "$work/storage/Roms/Ports/port.sh"
printf '%s\n' 'wine' > "$work/storage/.wine/system.reg"
printf '%s\n' 'extra' > "$work/storage/Tools/my355/Extra.pak/launch.sh"
printf '%s\n' 'stock' > "$work/storage/Tools/my355/Files.pak/launch.sh"
printf '%s\n' 'gba' > "$work/storage/Emus/my355/GBA.pak/launch.sh"
printf '%s\n' 'psp' > "$cfg/ppsspp/ppsspp.ini"
printf '%s\n' 'pm' > "$cfg/PortMaster/control.txt"

"$BIN" settings

test ! -e "$zlyme/hdmi"
test ! -e "$zlyme/proxy.conf"
test ! -e "$zlyme/boost"
test ! -e "$zlyme/merge"
if grep -q 'apply-merge' "$work/apply.log"; then
	echo "reset still applies merge" >&2
	exit 1
fi
test ! -e "$zlyme/ssh"
test ! -e "$zlyme/ssh.password"
test ! -e "$zlyme/undervolt"
test ! -e "$shared/vtree/config.ini"
test ! -e "$shared/vtree/.zlyme-vtree-v1"
test ! -e "$cfg/vtree/config.ini"
test ! -e "$cfg/vtree/.zlyme-vtree-v1"
for n in "$cfg/zlyme-ui/shell.conf" "$cfg/zlyme-ui/appearance.tsv"; do
	test ! -e "$n"
done
for n in recents.tsv prefs.tsv; do
	test -f "$cfg/zlyme-ui/$n"
done
# The account and the RetroAchievements options share one private file.
printf '%s\n' 'raUsername=player' 'raPassword=pass word' 'raToken=tok' | cmp - "$zlyme/ra-policy"
test "$(stat -c %a "$zlyme/ra-policy")" = 600
grep -q '^screentimeout=120$' "$shared/minuisettings.txt"
grep -q '^suspendTimeout=600$' "$shared/minuisettings.txt"
grep -q '^batteryperc=1$' "$shared/minuisettings.txt"
grep -q '^showclock=1$' "$shared/minuisettings.txt"
grep -q '/etc/init.d/S30wifi start' "$work/apply.log"
grep -q '/etc/init.d/S70samba stop' "$work/apply.log"
grep -q 'zlyme-ctl apply-zram' "$work/apply.log"
grep -q 'zlyme-ctl apply-led' "$work/apply.log"
grep -q 'zlyme-ctl apply-overlays' "$work/apply.log"
cmp "$shared/localtime" "$zi/UTC"
test ! -e "$shared/localtime.zone"
test ! -e "$zlyme/factory-reset"

grep -q 'network={' "$cfg/wpa_supplicant.conf"
grep -q paired "$cfg/bluetooth.tar"
grep -q 'gain=70' "$zlyme/miyoo-flip-gamepad/rumble.config"
grep -q hostkey "$cfg/ssh/key"
grep -q gzdoom-user "$shared/configs/gzdoom/gzdoom.ini"
grep -q cart "$shared/Pico-8-native/cdata.p8"
grep -q rom "$work/storage/Roms/game.gba"
grep -q save "$work/storage/Saves/game.sav"
grep -q bios "$work/storage/Bios/bios.bin"
grep -q port "$work/storage/Roms/Ports/port.sh"
grep -q wine "$work/storage/.wine/system.reg"
grep -q extra "$work/storage/Tools/my355/Extra.pak/launch.sh"
grep -q stock "$work/storage/Tools/my355/Files.pak/launch.sh"
grep -q gba "$work/storage/Emus/my355/GBA.pak/launch.sh"
grep -q psp "$cfg/ppsspp/ppsspp.ini"
grep -q pm "$cfg/PortMaster/control.txt"

printf '%s' 'secret' > "$zlyme/ssh.password"
"$BIN" factory
test ! -e "$zlyme/ssh.password"
test -f "$zlyme/factory-reset"
grep -q '^screentimeout=120$' "$shared/minuisettings.txt"
grep -q extra "$work/storage/Tools/my355/Extra.pak/launch.sh"
grep -q stock "$work/storage/Tools/my355/Files.pak/launch.sh"
grep -q 'network={' "$cfg/wpa_supplicant.conf"
grep -q paired "$cfg/bluetooth.tar"
grep -q rom "$work/storage/Roms/game.gba"

# A failed boot-log update is still a failure. Governor and overlay
# restores still run. Factory Reset does not arm its marker.
: > "$work/apply.log"
export ZLYME_RESET_APPLY_FAIL=apply-logs
rm -f "$zlyme/factory-reset"
printf '%s\n' on > "$zlyme/logs"
set +e
"$BIN" settings
st=$?
set -e
[ "$st" -ne 0 ]
test ! -e "$zlyme/logs"
grep -q 'zlyme-ctl apply-logs' "$work/apply.log"
grep -q 'zlyme-ctl apply-gov' "$work/apply.log"
grep -q 'zlyme-ctl apply-overlays' "$work/apply.log"
awk '
	/apply-logs/ { logs = NR }
	/apply-gov/ { gov = NR }
	/apply-overlays/ { ovl = NR }
	END { if (!(logs && gov > logs && ovl > gov)) exit 1 }
' "$work/apply.log"
test ! -e "$zlyme/factory-reset"

: > "$work/apply.log"
set +e
"$BIN" factory
st=$?
set -e
[ "$st" -ne 0 ]
test ! -e "$zlyme/factory-reset"
grep -q 'zlyme-ctl apply-gov' "$work/apply.log"
grep -q 'zlyme-ctl apply-overlays' "$work/apply.log"

# Governor failure still reaches the overlay line, and still fails.
: > "$work/apply.log"
export ZLYME_RESET_APPLY_FAIL=apply-gov
set +e
"$BIN" settings
st=$?
set -e
[ "$st" -ne 0 ]
awk '
	/apply-gov/ { gov = NR }
	/apply-overlays/ { ovl = NR }
	END { if (!(gov && ovl > gov)) exit 1 }
' "$work/apply.log"
test ! -e "$zlyme/factory-reset"

# Overlay failure does not arm Factory Reset.
: > "$work/apply.log"
export ZLYME_RESET_APPLY_FAIL=apply-overlays
set +e
"$BIN" factory
st=$?
set -e
[ "$st" -ne 0 ]
grep -q 'zlyme-ctl apply-overlays' "$work/apply.log"
test ! -e "$zlyme/factory-reset"
unset ZLYME_RESET_APPLY_FAIL

# A failed flag deletion fails the reset and does not newly arm Factory Reset.
# An existing marker is left in place.
mkdir -p "$work/rmbin"
cat > "$work/rmbin/rm" << 'EOF'
#!/bin/sh
for a in "$@"; do
	case "$a" in
		*/logs|*/minuisettings.txt) exit 1 ;;
	esac
done
exec /bin/rm "$@"
EOF
chmod 0755 "$work/rmbin/rm"
printf '%s\n' on > "$zlyme/logs"
: > "$zlyme/factory-reset"
set +e
PATH="$work/rmbin:$PATH" "$BIN" factory
st=$?
set -e
[ "$st" -ne 0 ]
test -f "$zlyme/logs"
test -f "$zlyme/factory-reset"

# A failed UI file removal has the same contract. No marker yet.
rm -f "$zlyme/factory-reset" "$zlyme/logs"
printf '%s\n' color > "$shared/minuisettings.txt"
set +e
PATH="$work/rmbin:$PATH" "$BIN" factory
st=$?
set -e
[ "$st" -ne 0 ]
test -f "$shared/minuisettings.txt"
test ! -e "$zlyme/factory-reset"

echo "reset ok"
