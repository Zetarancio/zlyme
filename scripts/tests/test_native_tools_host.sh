#!/bin/sh
# Idle sleep waits for a scrape queue, which runs without the shell.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-tools-host: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"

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

echo "native-tools-host ok"
