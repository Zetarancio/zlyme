#!/bin/sh
# What the image starts and configures for sound: PipeWire, one ALSA card id,
# no PulseAudio daemon.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# PipeWire starts after the first frame, and no PulseAudio server starts
(
fresh
RCS=$ROOT/board/my355/fsoverlay/etc/init.d/rcS
LATE=$ROOT/board/my355/fsoverlay/etc/init.d/rc.late

if grep -q 'S21pulse' "$RCS"; then
	fail "rcS still whitelists S21pulse"
fi
if [ -e "$ROOT/board/my355/fsoverlay/etc/init.d/S21pulse" ]; then
	fail "S21pulse is still installed"
fi
for left in etc/pulse/zlyme.pa etc/pulse/daemon.conf; do
	[ ! -e "$ROOT/board/my355/fsoverlay/$left" ] || fail "the PulseAudio daemon left $left"
done
if [ -e "$ROOT/board/my355/fsoverlay/etc/init.d/S45bluealsa" ]; then
	fail "S45bluealsa is still installed"
fi
if [ -e "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-btsink" ]; then
	fail "zlyme-btsink is still installed"
fi
if [ -e "$ROOT/board/my355/fsoverlay/etc/init.d/S50pulseaudio" ]; then
	fail "S50pulseaudio is still installed"
fi
grep -q 'S33pipewire' "$LATE" || fail "rc.late does not start pipewire"
# The first frame is earlier than both services. A card that exists
# before WirePlumber, one that appears after PipeWire is ready, and one
# that appears after that frame all use the same device rule.
awk '
	/wait_boot_list \|\|/ && !frame { frame = NR }
	/S40bluetoothd/ && !bt { bt = NR }
	/S33pipewire/ && !pw { pw = NR }
	END {
		if (!(frame && bt && pw)) exit 1
		if (frame > bt || frame > pw) exit 1
	}
' "$LATE" || fail "bluetooth or pipewire starts before the first frame"
if grep -q 'S33pipewire\|S40bluetoothd' "$RCS"; then
	fail "rcS starts audio or bluetooth before the frontend"
fi
conf=$ROOT/board/my355/fsoverlay/usr/share/wireplumber/wireplumber.conf.d/51-zlyme.conf
grep -q 'device.name = "~bluez_card.\*"' "$conf" || fail "auto-connect is not a card rule"
if grep -q 'a2dp-connect' "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-pipewire-launch"; then
	fail "ready path still connects once"
fi
if grep -q 'S21pulse\|S45bluealsa\|S46btsink\|zlyme-btsink\|flip-jackd' "$ROOT/board/my355/post-build.sh"; then
	fail "post-build still deletes retired files"
fi
# The input block and the pipewire block are separate background groups.
awk '
	/inputplumber-start/ { input = 1 }
	/S33pipewire/ { pipe = NR }
	/inputplumber-start/ { inp = NR }
	END {
		if (!(pipe && inp)) exit 1
	}
' "$LATE" || fail "rc.late lost a service"
if ! timeout 3 sh -c '. "$1"; ZLYME_FRONTEND=/no/such/zlyme-ui; wait_boot_list' _ \
	"$ROOT/board/my355/fsoverlay/etc/zlyme.conf"; then
	fail "minimal boot waited for a frontend"
fi
)

# Selected audio packages
(
fresh
audio=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-audio
for conf in "$ROOT/configs/zlyme_my355_defconfig" "$ROOT/configs/zlyme_my355_minimal_defconfig"; do
	grep -q '^BR2_PACKAGE_PIPEWIRE=y$' "$conf" || fail "pipewire is not selected in $conf"
	grep -q '^BR2_PACKAGE_WIREPLUMBER=y$' "$conf" || fail "wireplumber is not selected in $conf"
	grep -q '^BR2_PACKAGE_PULSEAUDIO=y$' "$conf" || fail "libpulse is not selected in $conf"
	grep -q '^BR2_PACKAGE_SBC=y$' "$conf" || fail "sbc is not selected in $conf"
	if grep -q '^BR2_PACKAGE_PULSEAUDIO_DAEMON=y$' "$conf"; then
		fail "pulse daemon is still selected in $conf"
	fi
	if grep -q '^BR2_PACKAGE_BLUEZ_ALSA=y$' "$conf"; then
		fail "bluealsa is still selected in $conf"
	fi
done
grep -q 'pipewire-cubic' "$audio" || fail "volume curve marker missing"
if grep -q 'load-module module-alsa-sink' "$audio"; then
	fail "zlyme-audio still loads Pulse sinks"
fi
)

# The codec is found by its ALSA card id
(
fresh
cards=$ROOT/board/my355/fsoverlay/etc/asound.conf
audio=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-audio
s20=$ROOT/board/my355/fsoverlay/etc/init.d/S20alsa
jack=$ROOT/package/system/zlyme-jackd/src/zlyme-jackd.c

for f in "$cards" "$audio" "$s20"; do
	if grep -q 'hw:rk817_ext' "$f"; then
		fail "$f uses the kernel short name as an ALSA id"
	fi
	if grep -q 'hw:1,0' "$f"; then
		fail "$f hardcodes ALSA card 1"
	fi
done
grep -q 'card rk817ext' "$cards" || fail "codec pcm does not use the card id"
grep -q 'type pipewire' "$cards" || fail "default pcm is not pipewire"
grep -q 'alsa.id = "rk817ext"' "$ROOT/board/my355/fsoverlay/usr/share/wireplumber/wireplumber.conf.d/51-zlyme.conf" || fail "wireplumber lost the card id"
grep -q 'CARD=rk817ext' "$s20" || fail "mixer restore lost the card id"
grep -q 'Playback Mux' "$jack" || fail "jack watcher lost Playback Mux"
grep -q 'CARD_ID "hw:rk817ext"' "$jack" || fail "jack watcher lost the card id"
grep -q 'JACK_NAME "rk817_ext Headphones"' "$jack" || fail "jack input name is not the kernel name"
grep -q 'Playback Mux' "$jack" || fail "jack watcher lost the physical mux"

# A cards file where the codec is not index 0. The id is inside the
# brackets. The short name is the other token.
cat > "$work/cards" << 'EOF'
 0 [HDMI           ]: simple-card - HDMI
                      HDMI
 1 [rk817ext       ]: simple-card - rk817_ext
                      rk817_ext
EOF
ids=$(sed -n 's/^ *[0-9][0-9]* \[\([^]]*\)\].*/\1/p' "$work/cards" | tr -d ' ')
[ "$ids" = "HDMI
rk817ext" ] || fail "parsed ids: $ids"
if printf '%s\n' "$ids" | grep -qx rk817_ext; then
	fail "kernel short name was parsed as the id"
fi
)

# No daemon configuration of PulseAudio
(
fresh
if [ -e "$ROOT/board/my355/fsoverlay/etc/pulse/daemon.conf" ]; then
	fail "daemon.conf is back"
fi
if [ -e "$ROOT/board/my355/fsoverlay/etc/pulse/zlyme.pa" ]; then
	fail "zlyme.pa is back"
fi
)

# PipeWire is started and matched as documented
(
fresh
grep -q "pipewire-pulse" "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-pipewire-launch" ||
	fail "pipewire-pulse is not started as its own program"
grep -q '@DEFAULT_AUDIO_SINK@' "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-audio" ||
	fail "the route does not read the PipeWire default"
grep -q '^DEVICE_HAS_ARMHF=Y$' "$ROOT/package/system/portmaster/control.txt" ||
	fail "ARMHF capability bit is off"
)

# Clients reach PipeWire, and no older graph is left
(
fresh
grep -q 'type pipewire' "$ROOT/board/my355/fsoverlay/etc/asound.conf" || fail "default pcm"
if grep -q 'flipdmix_codec' "$ROOT/board/my355/fsoverlay/etc/asound.conf"; then
	fail "dmix graph remains"
fi
grep -q 'autospawn = no' "$ROOT/board/my355/fsoverlay/etc/pulse/client.conf" || fail "autospawn"
grep -q 'unix:/run/zlyme/pipewire/pulse/native' "$ROOT/board/my355/fsoverlay/etc/pulse/client.conf" || fail "pulse socket"
grep -q 'main-embedded' "$ROOT/board/my355/fsoverlay/usr/share/wireplumber/wireplumber.conf.d/51-zlyme.conf" || fail "wireplumber profile"
grep -q 'alsa.id = "rk817ext"' "$ROOT/board/my355/fsoverlay/usr/share/wireplumber/wireplumber.conf.d/51-zlyme.conf" || fail "card id match"
)

echo "$suite ok"
