#!/bin/sh
# Discriminating host check that Controller helpers do not block the shell.
# A delayed rumble helper must not stop navigation or rendering.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "controller-ui-async: $*" >&2; exit 1; }
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"
command -v timeout >/dev/null 2>&1 || fail "timeout is required"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"

mkdir -p "$work/card/Roms/Game Boy (GB)" "$work/tools"
printf 'rom\n' >"$work/card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/card" >"$work/libs"
printf '%s\n' 1 >"$work/gen"
printf '%s\t%s\n' "$work/card" uuid-ctrl >"$work/vol"

cat >"$work/tools/zlyme-gamepad-cal" <<EOF
#!/bin/sh
hold=$work/hold
started=$work/started
donef=$work/done
case "\${1:-}" in
show)
	printf '%s\n' 'driver preview' 'persistent-left preview' 'x_min=0' 'x_max=0' \
		'persistent-right preview' 'persistent-deadzone preview' 'left=7' 'right=9' \
		'active-deadzone-left' '7' 'active-deadzone-right' '9'
	;;
deadzone)
	: > "\$started"
	while [ ! -f "\$hold" ]; do
		sleep 0.05
	done
	printf '%s\n' '7 9'
	: > "\$donef"
	;;
set-deadzone|sticks)
	exit 1
	;;
*)
	exit 1
	;;
esac
EOF
cat >"$work/tools/zlyme-input" <<'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=preview'
EOF
cat >"$work/tools/zlyme-gamepad-ff" <<EOF
#!/bin/sh
hold=$work/hold
started=$work/started
donef=$work/done
case "\${1:-}" in
show)
	printf 'gain=%s\n' "\$(cat "$work/gain" 2>/dev/null || echo 40)"
	;;
pulse)
	# The frontend start pulse. It is not the action under test.
	printf '%s\n' 'gain=40'
	;;
save|test)
	: > "\$started"
	while [ ! -f "\$hold" ]; do
		sleep 0.05
	done
	printf '%s\n' "\${2:-40}" > "$work/gain"
	: > "\$donef"
	[ "\$1" != save ] || exit 3
	;;
*)
	exit 1
	;;
esac
EOF
cat >"$work/tools/zlyme-audio" <<'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat >"$work/tools/zlyme-brightness" <<'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
chmod 0755 "$work/tools/"*

cat >"$work/script.txt" <<EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Joysticks
key confirm
wait screen=controllers
goto Rumble strength
wait screen=controllers row=6
key confirm
wait job=pending
key down
wait screen=controllers row=7
wait errmsg=Rumble 50% saved. Takes effect on next boot.
quit
EOF

# The helper stays blocked until this test releases it. Navigation to the
# next row must happen while that helper is still waiting.
PATH="$work/tools:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work/tools" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER=software \
	ZLYME_UI_INPUT=key \
	ZLYME_UI_SCRIPT="$work/script.txt" \
	ZLYME_UI_PROBE="$work/probe" \
	ZLYME_LIBRARIES_FILE="$work/libs" \
	ZLYME_BIOS_GENERATION="$work/gen" \
	ZLYME_LIBRARY_VOLUMES="$work/vol" \
	ZLYME_UI_PREFS="$work/prefs.tsv" \
	ZLYME_UI_RECENTS="$work/recents.tsv" \
	ZLYME_EXEC_CONFIRMED="$work/no-exec" \
	ZLYME_UI_APPEARANCE="$work/appearance.tsv" \
	ZLYME_LAUNCH_FILE="$work/next" \
	timeout --foreground 25 "$work/zlyme-ui" --shell >"$work/out" 2>"$work/err" &
pid=$!

waited=0
while [ "$waited" -lt 80 ]; do
	if [ -f "$work/started" ] && [ -f "$work/probe" ] && grep -q 'row=7' "$work/probe"; then
		break
	fi
	waited=$((waited + 1))
	sleep 0.05
done
[ -f "$work/started" ] || fail "delayed rumble helper did not start"
[ -f "$work/probe" ] && grep -q 'row=7' "$work/probe" ||
	fail "navigation did not continue while the helper was blocked"
[ ! -f "$work/done" ] || fail "helper finished before navigation continued"
[ ! -f "$work/hold" ] || fail "hold file appeared before the test released it"

: >"$work/hold"
# The dummy helper never writes a new deadzone, so completion is a failed
# verification. The point of this check is that the wait itself did not
# freeze the shell.
waited=0
while [ "$waited" -lt 80 ]; do
	if ! kill -0 "$pid" 2>/dev/null; then
		break
	fi
	waited=$((waited + 1))
	sleep 0.05
done
if kill -0 "$pid" 2>/dev/null; then
	kill "$pid" 2>/dev/null || true
	fail "shell did not finish after the helper was released"
fi
wait "$pid"
rc=$?
[ "$rc" -eq 0 ] || fail "shell exited $rc after the helper was released ($(tail -n 20 "$work/err"))"

echo "controller-ui-async ok"
