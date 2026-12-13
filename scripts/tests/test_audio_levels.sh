#!/bin/sh
# Speaker and headphone levels stay independent. A client start must not replace them.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
AUDIO=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-audio
fail() { echo "audio-levels: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/cfg" "$work/run" "$work/bin" "$work/rt"
export ZLYME_CFG=$work/cfg
printf 'ZLYME_CFG=%s\n' "$work/cfg" > "$work/z.conf"
export ZLYME_CONF=$work/z.conf
export ZLYME_PW_RUNTIME=$work/rt
export ZLYME_JACK_STATE=$work/run/jack
export ZLYME_VOLUME_ECHO=$work/run/volume-echo
export ZLYME_MSETTINGS=$work/msettings.bin
export PATH="$work/bin:$PATH"
printf '%s\n' speaker > "$work/run/jack"
printf 'ZLYME_VOLUME=40\nZLYME_VOLUME_SRC=pipewire-cubic\nZLYME_SINK_PREF=codec\n' > "$work/cfg/audio.conf"
printf '%s\n' codec > "$work/rt/active"

sh "$AUDIO" setSystemVolume 25
grep -q '^ZLYME_VOLUME_SPEAKER=25$' "$work/cfg/audio.conf" || fail "speaker level was not saved"
grep -q '^ZLYME_VOLUME_HEADPHONE=40$' "$work/cfg/audio.conf" || fail "headphone level changed with the speaker"
grep -q '^ZLYME_VOLUME=25$' "$work/cfg/audio.conf" || fail "effective volume was not the speaker"

printf '%s\n' headphones > "$work/run/jack"
sh "$AUDIO" apply-jack
grep -q '^ZLYME_VOLUME_SPEAKER=25$' "$work/cfg/audio.conf" || fail "jack change rewrote the speaker"
grep -q '^ZLYME_VOLUME_HEADPHONE=40$' "$work/cfg/audio.conf" || fail "jack change rewrote the headphones"
grep -q '^ZLYME_VOLUME=40$' "$work/cfg/audio.conf" || fail "headphones were not applied"
[ "$(sh "$AUDIO" getSystemVolume)" = 40 ] || fail "get did not follow the jack"

printf '%s\n' hdmi > "$work/rt/active"
sh "$AUDIO" setSystemVolume 70
printf '%s\n' headphones > "$work/run/jack"
sh "$AUDIO" apply-jack
grep -q '^ZLYME_VOLUME=70$' "$work/cfg/audio.conf" || fail "a jack change on HDMI replaced the route"
printf '%s\n' speaker > "$work/run/jack"
grep -q '^ZLYME_VOLUME=70$' "$work/cfg/audio.conf" || fail "HDMI did not use the route level"
grep -q '^ZLYME_VOLUME_SPEAKER=25$' "$work/cfg/audio.conf" || fail "HDMI rewrote the speaker"
grep -q '^ZLYME_VOLUME_HEADPHONE=40$' "$work/cfg/audio.conf" || fail "HDMI rewrote the headphones"
sh "$AUDIO" apply-route codec
grep -q '^ZLYME_VOLUME_SPEAKER=25$' "$work/cfg/audio.conf" || fail "leaving HDMI rewrote the speaker"
grep -q '^ZLYME_VOLUME=25$' "$work/cfg/audio.conf" || fail "leaving HDMI did not restore the speaker"
printf '%s\n' codec > "$work/rt/active"
printf '%s\n' headphones > "$work/run/jack"
sh "$AUDIO" apply-jack
sh "$AUDIO" setSystemVolume 40
grep -q '^ZLYME_VOLUME_HEADPHONE=40$' "$work/cfg/audio.conf" || fail "jack echo replaced the headphones"
grep -q '^ZLYME_VOLUME_SPEAKER=25$' "$work/cfg/audio.conf" || fail "jack echo replaced the speaker"

printf '%s\n' codec > "$work/rt/active"
printf '%s\n' speaker > "$work/run/jack"
sh "$AUDIO" setSystemVolume 42
# 42 is not on the NextUI step grid. The init push is 40.
python3 - << PY
import struct
buf = struct.pack("<9i", 2, 5, 0, 0, 0, 0, 0, 0, 0)
open("$work/msettings.bin", "wb").write(buf)
PY
sh "$AUDIO" prime-msettings
python3 - << PY
import struct
data = open("$work/msettings.bin", "rb").read()
ver, bright, hp, sp = struct.unpack_from("<4i", data)
assert ver == 2 and bright == 5, (ver, bright)
assert sp == 8 and hp == 8, (sp, hp)
PY
grep -q '^ZLYME_VOLUME_SPEAKER=42$' "$work/cfg/audio.conf" || fail "prime rewrote the speaker"
sh "$AUDIO" setSystemVolume 40
grep -q '^ZLYME_VOLUME_SPEAKER=42$' "$work/cfg/audio.conf" || fail "client start replaced the speaker level"
[ "$(sh "$AUDIO" getSystemVolume)" = 42 ] || fail "client start changed the heard level"

# A failed rename must not look like a saved level.
mkdir -p "$work/ro"
printf 'ZLYME_VOLUME=10\n' > "$work/ro/audio.conf"
printf 'ZLYME_CFG=%s\n' "$work/ro" > "$work/ro.conf"
chmod a-w "$work/ro"
ro_rc=0
ZLYME_CONF=$work/ro.conf sh "$AUDIO" setSystemVolume 80 || ro_rc=$?
chmod u+w "$work/ro"
[ "$ro_rc" -ne 0 ] || fail "a failed save was success"
grep -q '^ZLYME_VOLUME=10$' "$work/ro/audio.conf" || fail "a failed save changed the file"

echo "audio levels ok"
