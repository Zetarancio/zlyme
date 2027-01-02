#!/bin/sh
# The sleep request of an idle shell: a leftover one, a wake, and a scrape queue.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui-build.sh
. "$TESTS/lib/ui-build.sh"

# A wake removes the request
(
fresh
ui_binary "$work/zlyme-ui"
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
)

# A scrape queue holds it back
(
fresh
ui_binary "$work/zlyme-ui"
mkdir -p "$work/card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/card/Roms/Game Boy (GB)/game.gb"
printf '%s\n' "$work/card" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"
printf '%s\tuuid-a\n' "$work/card" > "$work/volumes"
printf '#!/bin/sh\nprintf "%%s\\n" 5\n' > "$work/zlyme-audio"
cp "$work/zlyme-audio" "$work/zlyme-brightness"
chmod +x "$work/zlyme-audio" "$work/zlyme-brightness"

cat > "$work/idle-scrape.txt" << EOF
wait screen=library ready=1
shell (sleep 5; [ ! -e "$work/idle-request" ] || : > "$work/slept-early") >/dev/null 2>&1 &
wait idle-suspend=1
quit
EOF
: > "$work/daemon.lock"
flock "$work/daemon.lock" sleep 7 &
PATH="$work:$PATH" ZLYME_UI_TOOL_ROOT="$work" ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" ZLYME_UI_RENDER_DRIVER=software ZLYME_UI_INPUT=key \
	ZLYME_UI_SCRIPT="$work/idle-scrape.txt" ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_BIOS_GENERATION="$work/generation" ZLYME_LIBRARY_VOLUMES="$work/volumes" \
	ZLYME_UI_SCRAPE_LOCK="$work/daemon.lock" ZLYME_UI_IDLE_SECONDS=1 ZLYME_UI_IDLE_SUSPEND="$work/idle-request" \
	timeout 45 "$work/zlyme-ui" --shell > "$work/out" 2> "$work/err" || fail "ui exit $? ($(tail -n 5 "$work/err"))"
[ ! -e "$work/slept-early" ] || fail "idle sleep was requested while a scrape queue ran"
)

echo "$suite ok"
