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

mkdir -p "$work/cfg2"
printf 'ZLYME_CFG=%s\n' "$work/cfg2" > "$work/z2.conf"
printf 'ZLYME_VOLUME=40\nZLYME_VOLUME_SRC=pipewire-cubic\n' > "$work/cfg2/audio.conf"
python3 - << PY
import struct
open("$work/legacy.bin", "wb").write(struct.pack("<9i", 2, 5, 4, 9, 0, 0, 0, 0, 0))
PY
before=$(sha256sum "$work/legacy.bin")
ZLYME_CONF=$work/z2.conf ZLYME_MSETTINGS=$work/legacy.bin \
	sh "$AUDIO" getSystemVolume >/dev/null
grep -q '^ZLYME_VOLUME_SPEAKER=45$' "$work/cfg2/audio.conf" || fail "legacy speaker step was not imported"
grep -q '^ZLYME_VOLUME_HEADPHONE=20$' "$work/cfg2/audio.conf" || fail "legacy headphone step was not imported"
[ "$(sha256sum "$work/legacy.bin")" = "$before" ] || fail "import rewrote the legacy settings file"
python3 - << PY
import struct
open("$work/legacy.bin", "wb").write(struct.pack("<9i", 2, 5, 1, 1, 0, 0, 0, 0, 0))
PY
ZLYME_CONF=$work/z2.conf ZLYME_MSETTINGS=$work/legacy.bin \
	sh "$AUDIO" getSystemVolume >/dev/null
grep -q '^ZLYME_VOLUME_SPEAKER=45$' "$work/cfg2/audio.conf" || fail "a later legacy file replaced the speaker"
mkdir -p "$work/cfg3"
printf 'ZLYME_CFG=%s\n' "$work/cfg3" > "$work/z3.conf"
printf 'ZLYME_VOLUME=40\nZLYME_VOLUME_SRC=pipewire-cubic\n' > "$work/cfg3/audio.conf"
python3 - << PY
import struct
open("$work/short.bin", "wb").write(struct.pack("<8i", 2, 5, 4, 9, 0, 0, 0, 0))
open("$work/long.bin", "wb").write(struct.pack("<10i", 2, 5, 3, 3, 0, 0, 0, 0, 0, 0))
PY
ZLYME_CONF=$work/z3.conf ZLYME_MSETTINGS=$work/short.bin \
	sh "$AUDIO" getSystemVolume >/dev/null
grep -q '^ZLYME_VOLUME_SPEAKER=40$' "$work/cfg3/audio.conf" || fail "a short settings file was imported"
ZLYME_CONF=$work/z3.conf ZLYME_MSETTINGS=$work/long.bin \
	sh "$AUDIO" getSystemVolume >/dev/null
grep -q '^ZLYME_VOLUME_SPEAKER=40$' "$work/cfg3/audio.conf" || fail "a longer settings file was imported"
# An explicit user write of 40 is stored, including when 42 was the previous value.
printf '%s\n' speaker > "$work/run/jack"
printf '%s\n' codec > "$work/rt/active"
printf 'ZLYME_VOLUME_SPEAKER=42\n' >> "$work/cfg/audio.conf"
sh "$AUDIO" setSystemVolume 40
grep -q '^ZLYME_VOLUME_SPEAKER=40$' "$work/cfg/audio.conf" || fail "an explicit 40 was ignored"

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

# No jack file: do not guess speaker and do not change the stored level.
rm -f "$work/run/jack"
before=$(cat "$work/cfg/audio.conf")
if sh "$AUDIO" setSystemVolume 15; then
	fail "a missing jack accepted a codec volume change"
fi
[ "$(cat "$work/cfg/audio.conf")" = "$before" ] || fail "a missing jack changed the stored level"
printf '%s\n' speaker > "$work/run/jack"
sh "$AUDIO" reapply
[ "$(cat "$work/cfg/audio.conf")" = "$before" ] || fail "reapply changed the stored level"
rm -f "$work/rt/active"
before=$(cat "$work/cfg/audio.conf")
if sh "$AUDIO" setSystemVolume 15; then
	fail "a missing route accepted a volume change"
fi
[ "$(cat "$work/cfg/audio.conf")" = "$before" ] || fail "a missing route changed the stored level"
printf '%s\n' codec > "$work/rt/active"

# A relative step uses the stored percent, and both keys are one write.
sh "$AUDIO" setSystemVolume 40 >/dev/null
before=$(cat "$work/cfg/audio.conf")
out=$(sh "$AUDIO" setSystemVolume +5)
[ "$out" = 45 ] || fail "relative +5 was $out"
grep -q '^ZLYME_VOLUME_SPEAKER=45$' "$work/cfg/audio.conf" || fail "relative step missed the speaker"
grep -q '^ZLYME_VOLUME=45$' "$work/cfg/audio.conf" || fail "relative step missed the effective level"
# Sleep silence is a runtime flag. A later save does not clear it.
mkdir -p "$work/run"
ZLYME_AUDIO_HOLD=$work/run/hold sh "$AUDIO" hold 0
[ "$(cat "$work/run/hold")" = 0 ] || fail "hold did not record silence"
grep -q '^ZLYME_VOLUME=45$' "$work/cfg/audio.conf" || fail "hold rewrote the saved level"
ZLYME_AUDIO_HOLD=$work/run/hold sh "$AUDIO" setSystemVolume 30 >/dev/null
[ "$(cat "$work/run/hold")" = 0 ] || fail "a volume write cleared sleep silence"
out=$(ZLYME_AUDIO_HOLD=$work/run/hold sh "$AUDIO" reapply)
[ "$out" = 30 ] || fail "wake restored $out"
[ ! -e "$work/run/hold" ] || fail "wake left the silence flag"
grep -q '^ZLYME_VOLUME=30$' "$work/cfg/audio.conf" || fail "wake changed the saved level"
[ "$before" != "$(cat "$work/cfg/audio.conf")" ] || fail "relative step did not change the file"

# Two overlapping relative steps must both be applied. sed sleeps while
# extracting the speaker level. A read outside the state lock then loses
# an update. Production has no delay hook.
sh "$AUDIO" setSystemVolume 40 >/dev/null
mkdir -p "$work/slowbin"
cat > "$work/slowbin/sed" << 'EOF'
#!/bin/sh
if [ "$1" = -n ] && printf '%s\n' "$2" | grep -q 'ZLYME_VOLUME_SPEAKER='; then
	sleep 0.25
fi
exec /usr/bin/sed "$@"
EOF
chmod +x "$work/slowbin/sed"
PATH="$work/slowbin:$PATH" sh "$AUDIO" setSystemVolume +5 >/dev/null &
PATH="$work/slowbin:$PATH" sh "$AUDIO" setSystemVolume +5 >/dev/null &
wait
grep -q '^ZLYME_VOLUME=50$' "$work/cfg/audio.conf" || fail "concurrent +5 lost an update ($(grep '^ZLYME_VOLUME=' "$work/cfg/audio.conf"))"
grep -q '^ZLYME_VOLUME_SPEAKER=50$' "$work/cfg/audio.conf" || fail "concurrent +5 left the speaker behind"
if sh "$AUDIO" setSystemVolume '+5+5'; then
	fail "a malformed relative volume was accepted"
fi
before=$(cat "$work/cfg/audio.conf")
mkdir -p "$work/badbin"
cat > "$work/badbin/sed" << 'EOF'
#!/bin/sh
exit 2
EOF
chmod +x "$work/badbin/sed"
if PATH="$work/badbin:$PATH" sh "$AUDIO" setSystemVolume +5 >/dev/null; then
	fail "a volume read error was accepted"
fi
[ "$(cat "$work/cfg/audio.conf")" = "$before" ] || fail "a volume read error changed the file"
mkdir -p "$work/badgrep"
cat > "$work/badgrep/grep" << 'EOF'
#!/bin/sh
exit 2
EOF
chmod +x "$work/badgrep/grep"
if PATH="$work/badgrep:/usr/bin:/bin" sh "$AUDIO" setSystemVolume +5 >/dev/null; then
	fail "a volume rewrite error was accepted"
fi
[ "$(cat "$work/cfg/audio.conf")" = "$before" ] || fail "a volume rewrite error changed the file"

# Sleep publishes the hold gain. The saved percent stays. The real
# WirePlumber hook reads that metadata.
mkdir -p "$work/bin" "$work/rt"
python3 -c 'import os,socket,sys; p=sys.argv[1]; os.makedirs(os.path.dirname(p), exist_ok=True); s=socket.socket(socket.AF_UNIX); s.bind(p)' "$work/rt/pipewire-0"
cat > "$work/bin/pw-metadata" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/meta"
EOF
printf 'codec\t9\n' > "$work/nodes"
cat > "$work/bin/wpctl" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/gain"
exit 0
EOF
chmod +x "$work/bin/pw-metadata" "$work/bin/wpctl"
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" hold 0
grep -q 'zlyme.volume 0' "$work/meta" || fail "sleep published a non-zero gain ($(cat "$work/meta"))"
grep -q 'set-volume 9 0' "$work/gain" || fail "sleep applied a non-zero gain ($(cat "$work/gain"))"
grep -q '^ZLYME_VOLUME=50$' "$work/cfg/audio.conf" || fail "sleep replaced the saved level"
command -v lua >/dev/null 2>&1 || command -v lua5.4 >/dev/null 2>&1 || command -v luajit >/dev/null 2>&1 \
	|| fail "lua is required to run the volume hook"
lua_bin=$(command -v lua || command -v lua5.4 || command -v luajit)
"$lua_bin" - "$ROOT/board/my355/fsoverlay/usr/share/wireplumber/scripts/zlyme-volume.lua" << 'PY'
local script = arg[1]
local got
SimpleEventHook = function(h)
  return { register = function() end, hook = h }
end
local registered
local orig = SimpleEventHook
SimpleEventHook = function(h)
  registered = h
  return orig(h)
end
Log = { open_topic = function() return { info = function() end } end }
Constraint = function() return {} end
EventInterest = function() return {} end
Pod = {
  Object = function(t) return t end,
  Array = function(t) return t end,
}
dofile(script)
assert(registered, "hook did not register")
local node = {
  properties = { ["node.name"] = "alsa_output.rk817ext", ["audio.channels"] = "2" },
  set_param = function(_, _, param) got = param end,
}
local metadata = { find = function() return "0" end }
local source = { call = function()
  return { lookup = function() return metadata end }
end }
registered.execute({
  get_subject = function() return node end,
  get_source = function() return source end,
})
assert(got and got.volume == 0.0, "hook applied a non-zero gain for metadata 0")
metadata = { find = function() return "100" end }
got = nil
registered.execute({
  get_subject = function() return node end,
  get_source = function() return source end,
})
assert(got and got.volume == 1.0, "hook ignored a published gain")
-- Unlike wpctl, Props carry linear gain, including intermediate levels.
for _, test in ipairs({{20, 0.008}, {40, 0.064}, {50, 0.125}, {95, 0.857375}}) do
  metadata = { find = function() return tostring(test[1]) end }
  got = nil
  registered.execute({
    get_subject = function() return node end,
    get_source = function() return source end,
  })
  assert(got and math.abs(got.volume - test[2]) < 0.000001, "wrong linear gain")
  assert(math.abs(got.channelVolumes[2] - test[2]) < 0.000001, "wrong left gain")
  assert(math.abs(got.channelVolumes[3] - test[2]) < 0.000001, "wrong right gain")
end
PY

# A jack or route change during silence publishes the hold gain.
# The saved levels stay.
: > "$work/meta"
: > "$work/gain"
printf '%s\n' headphones > "$work/run/jack"
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" apply-jack
grep -q '^ZLYME_VOLUME_SPEAKER=50$' "$work/cfg/audio.conf" || fail "jack during sleep rewrote the speaker"
grep -q '^ZLYME_VOLUME_HEADPHONE=' "$work/cfg/audio.conf" || fail "jack during sleep lost the headphones"
tail -n 1 "$work/meta" | grep -q 'zlyme.volume 0' || fail "jack during sleep published the saved gain ($(cat "$work/meta"))"
saved=$(cat "$work/cfg/audio.conf")
printf '%s\n' hdmi > "$work/rt/active"
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" apply-route hdmi
tail -n 1 "$work/meta" | grep -q 'zlyme.volume 0' || fail "route during sleep published the saved gain ($(cat "$work/meta"))"
[ "$(cat "$work/cfg/audio.conf")" = "$saved" ] || fail "route during sleep changed a stored level"
printf '%s\n' codec > "$work/rt/active"
printf '%s\n' speaker > "$work/run/jack"

# Migration during silence applies the hold gain, not the saved percent.
speaker=$(grep '^ZLYME_VOLUME_SPEAKER=' "$work/cfg/audio.conf")
: > "$work/gain"
: > "$work/meta"
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" migrate-volume
tail -n 1 "$work/meta" | grep -q 'zlyme.volume 0' || fail "migrate during sleep published the saved gain ($(cat "$work/meta"))"
tail -n 1 "$work/gain" | grep -q ' 0$' || fail "migrate during sleep applied the saved gain ($(cat "$work/gain"))"
grep -qx "$speaker" "$work/cfg/audio.conf" || fail "migrate during sleep changed the speaker level"

# A worker already applying the saved gain must not be the last writer
# after silence is established. The worker and hold share one hold file.
# The stub records a gain only after its delay, so a line is a completed apply.
cat > "$work/bin/wpctl" << EOF
#!/bin/sh
printf '%s\n' start >> "$work/wp-phase"
if [ ! -f "$work/wp-once" ]; then
	touch "$work/wp-once"
	sleep 0.4
fi
printf '%s\n' "\$*" >> "$work/gain"
exit 0
EOF
chmod +x "$work/bin/wpctl"
i=0
while [ "$i" -lt 50 ]; do
	if flock -n "$work/rt/volume.life" true; then
		break
	fi
	sleep 0.02
	i=$((i + 1))
done
flock -n "$work/rt/volume.life" true || fail "an earlier worker still holds the volume lock"
: > "$work/gain"
rm -f "$work/run/hold" "$work/wp-once" "$work/wp-phase"
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" setSystemVolume 40 >/dev/null
i=0
while [ ! -s "$work/wp-phase" ] && [ "$i" -lt 50 ]; do
	sleep 0.02
	i=$((i + 1))
done
[ -s "$work/wp-phase" ] || fail "the volume worker did not start"
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" hold 0
awk '
	/ 0$/ { seen0 = 1; next }
	seen0 { exit 1 }
	{ nonzero = 1 }
	END { if (!nonzero) exit 2 }
' "$work/gain" || fail "a non-zero gain landed after silence ($(cat "$work/gain"))"
grep -q '^ZLYME_VOLUME=40$' "$work/cfg/audio.conf" || fail "the in-flight worker changed the saved level"
tail -n 1 "$work/meta" | grep -q 'zlyme.volume 0' || fail "the in-flight worker left a non-zero metadata"

# Wake restores the current saved percent, including zero.
PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" setSystemVolume 0 >/dev/null
out=$(PATH="$work/bin:$PATH" ZLYME_PW_RUNTIME=$work/rt ZLYME_AUDIO_HOLD=$work/run/hold \
	ZLYME_PW_NODES=$work/nodes ZLYME_WPCTL=$work/bin/wpctl \
	sh "$AUDIO" reapply)
[ "$out" = 0 ] || fail "wake at zero restored $out"
[ ! -e "$work/run/hold" ] || fail "wake at zero left the silence flag"
grep -q '^ZLYME_VOLUME=0$' "$work/cfg/audio.conf" || fail "wake at zero changed the saved level"
tail -n 1 "$work/meta" | grep -q 'zlyme.volume 0' || fail "wake at zero published a different gain"

mkdir -p "$work/blocked"
mkdir "$work/blocked/audio.conf"
printf 'ZLYME_CFG=%s\n' "$work/blocked" > "$work/blocked.conf"
if ZLYME_CONF=$work/blocked.conf sh "$AUDIO" setSystemVolume 30 >/dev/null 2>&1; then
	fail "an unreadable state was accepted"
fi
[ -d "$work/blocked/audio.conf" ] || fail "an unreadable state was replaced"

# The final reapply can leave an asynchronous gain worker running.
# Wait for the worker handoff and lifetime locks before the EXIT trap
# removes its private runtime. Take the handoff lock first, as spawn_apply
# does, and never wait for the lifetime lock while holding it.
i=0
while ! (
	exec 7>>"$work/rt/volume.state"
	flock -n 7 || exit 1
	exec 8>>"$work/rt/volume.life"
	flock -n 8
); do
	[ "$i" -lt 100 ] || fail "volume worker did not quiesce before fixture cleanup"
	sleep 0.05
	i=$((i + 1))
done

echo "audio levels ok"
