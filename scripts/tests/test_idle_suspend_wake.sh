#!/bin/sh
# Wake and leftover idle-suspend requests must unlink. This host fixture
# never writes mem or talks to the Flip.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "idle-suspend-wake: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

PATH=/usr/bin:/bin:/usr/sbin:/sbin
unset PKG_CONFIG_LIBDIR PKG_CONFIG_SYSROOT_DIR PKG_CONFIG_PATH
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"

mkdir -p "$work/card/Roms/Game Boy (GB)"
printf 'fixture\n' > "$work/card/Roms/Game Boy (GB)/game.gb"
printf '%s\n' "$work/card" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"
printf '%s\t%s\n' "$work/card" uuid-idle > "$work/volumes"
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	printf '%s\n' 5
	exit 0
fi
if [ "$1" = unblank ] || [ "$1" = blank ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-brightness"
printf '%s\n' 'zlyme-shell 1' 'screen_timeout=1' 'suspend_timeout=1' 'end' > "$work/shell.conf"
req=$work/idle-suspend

run_shell() {
	script=$1
	PATH="$work:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_RENDER_DRIVER=software \
		ZLYME_UI_SHELL_PREFS="$work/shell.conf" \
		ZLYME_UI_IDLE_SUSPEND="$req" \
		ZLYME_LIBRARIES_FILE="$work/libraries" \
		ZLYME_BIOS_GENERATION="$work/generation" \
		ZLYME_LIBRARY_VOLUMES="$work/volumes" \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_UI_INPUT=key \
		timeout --foreground 25 "$work/zlyme-ui" --shell >"$work/out" 2>"$work/err"
}

printf 'suspend\n' > "$req"
cat > "$work/start.txt" << 'EOF'
wait screen=library ready=1 idle-suspend=0
quit
EOF
run_shell "$work/start.txt" || fail "shell start left a leftover idle-suspend request ($(cat "$work/err"))"

cat > "$work/wake.txt" << 'EOF'
wait screen=library ready=1
wait idle-suspend=1
key down
wait idle-suspend=0
quit
EOF
run_shell "$work/wake.txt" || fail "wake input left the idle-suspend request ($(cat "$work/err"))"

echo "idle suspend wake ok"
