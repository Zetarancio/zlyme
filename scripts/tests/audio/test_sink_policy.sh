#!/bin/sh
# zlyme-audio: which sink plays, and the level that an older mixer left.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# Manual and automatic sink, and the gain they get
(
fresh
mkdir -p "$work/bin" "$work/cfg"
export PATH="$work/bin:$PATH"
export WP_LOG=$work/log
export ZLYME_CFG=$work/cfg
printf 'ZLYME_CFG=%s\n' "$work/cfg" > "$work/zlyme.conf"
export ZLYME_CONF=$work/zlyme.conf
: > "$WP_LOG"
AUDIO=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-audio
mkdir -p "$work/rt"
export ZLYME_PW_RUNTIME=$work/rt
# No route yet, then the codec.
printf '%s\n' "$(sh "$AUDIO" export)" | grep -qx 'ZLYME_SINK=; export ZLYME_SINK' || fail "export named a sink before a route"
printf 'codec\n' > "$work/rt/active"
printf '%s\n' "$(sh "$AUDIO" export)" | grep -qx 'ZLYME_SINK=codec; export ZLYME_SINK' || fail "export does not name the active sink"
rm "$work/rt/active"
cat > "$work/bin/wpctl" << 'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$WP_LOG"
exit 0
EOF
chmod 755 "$work/bin/wpctl"
printf '%s\n' 'codec	1' 'hdmi	2' 'bt	3' > "$work/nodes"
export ZLYME_WPCTL=$work/bin/wpctl
export ZLYME_PW_NODES=$work/nodes
export ZLYME_HDMI_AUDIO=1
# The choice is saved here. zlyme-policy.lua routes, which
# test_pipewire_service.sh runs with every combination of sinks.
sh "$AUDIO" set hdmi >/dev/null
grep -qx 'ZLYME_SINK_PREF=hdmi' "$work/cfg/audio.conf" || fail "a manual sink was not saved"
if sh "$AUDIO" set flac >/dev/null 2>&1; then
	fail "an unknown sink was accepted"
fi
grep -qx 'ZLYME_SINK_PREF=hdmi' "$work/cfg/audio.conf" || fail "an unknown sink replaced the saved one"
printf 'codec\n' > "$work/rt/active"
printf 'speaker\n' > "$work/jack"
export ZLYME_JACK_STATE=$work/jack ZLYME_AUDIO_HOLD=$work/hold
sh "$AUDIO" setSystemVolume 30 >/dev/null
cp "$work/cfg/audio.conf" "$work/cfg/audio.conf.before"
sh "$AUDIO" setSystemVolume 30 >/dev/null
cmp "$work/cfg/audio.conf.before" "$work/cfg/audio.conf" || fail "unchanged volume rewrote audio.conf"
sh "$AUDIO" set auto >/dev/null
grep -qx 'ZLYME_SINK_PREF=auto' "$work/cfg/audio.conf" || fail "automatic routing was not saved"
)

# The older mixer level is taken over once
(
fresh
mkdir -p "$work/bin" "$work/cfg" "$work/rt"
cat > "$work/bin/amixer" << 'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$AMIXER_LOG"
if [ "${AMIXER_PERCENT:-}" = "" ]; then
	exit 1
fi
echo "Mono: [${AMIXER_PERCENT}%]"
EOF
cat > "$work/bin/wpctl" << 'EOF'
#!/bin/sh
exit 0
EOF
chmod 755 "$work/bin/amixer" "$work/bin/wpctl"
AUDIO=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-audio
export PATH="$work/bin:$PATH"
export AMIXER_LOG=$work/amixer.log
export ZLYME_PW_RUNTIME=$work/rt ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl ZLYME_AUDIO_HOLD=$work/hold
: > "$work/nodes"
export ZLYME_CFG=$work/cfg
printf 'ZLYME_CFG=%s\n' "$work/cfg" > "$work/zlyme.conf"
export ZLYME_CONF=$work/zlyme.conf
: > "$AMIXER_LOG"

# Volume migration is once, keeps a mute, and does not rewrite after.
printf '%s\n' "state.rk817ext { name 'FlipVolume' }" > "$work/cfg/asound.state"
printf '%s\n' 'ZLYME_PREMUTE=15' > "$work/cfg/audio.conf"
export AMIXER_PERCENT=0
sh "$AUDIO" migrate-volume
grep -q '^ZLYME_VOLUME=0$' "$work/cfg/audio.conf" || fail "mute was not migrated"
grep -q '^ZLYME_VOLUME_SRC=pipewire-cubic$' "$work/cfg/audio.conf" || fail "migration flag"
grep -q '^ZLYME_PREMUTE=15$' "$work/cfg/audio.conf" || fail "pre-mute was dropped"
cp "$work/cfg/audio.conf" "$work/cfg/audio.conf.once"
export AMIXER_PERCENT=90
sh "$AUDIO" migrate-volume
cmp "$work/cfg/audio.conf.once" "$work/cfg/audio.conf" || fail "migration ran twice"
# No saved FlipVolume: 40, not the plugin default of 100.
rm -f "$work/cfg/audio.conf" "$work/cfg/asound.state"
unset AMIXER_PERCENT
sh "$AUDIO" migrate-volume
grep -q '^ZLYME_VOLUME=40$' "$work/cfg/audio.conf" || fail "missing mixer did not use 40"
# A saved mixer level is copied, including a value above 100 clamped.
printf '%s\n' "name 'FlipVolume'" > "$work/cfg/asound.state"
rm -f "$work/cfg/audio.conf"
export AMIXER_PERCENT=140
sh "$AUDIO" migrate-volume
grep -q '^ZLYME_VOLUME=100$' "$work/cfg/audio.conf" || fail "volume was not clamped"
)

echo "$suite ok"
