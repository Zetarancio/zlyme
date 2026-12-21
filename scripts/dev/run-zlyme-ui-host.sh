#!/bin/sh
# Interactive x86-64 preview of the native ZlymeUI shell.
# This is a host fixture. It is not Miyoo Flip acceptance.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui preview: $*" >&2; exit 1; }

reset=0
rebuild=0
renderer=${ZLYME_UI_RENDER_DRIVER:-software}
while [ $# -gt 0 ]; do
	case "$1" in
	--reset) reset=1 ;;
	--rebuild) rebuild=1 ;;
	--renderer)
		shift
		[ $# -gt 0 ] || fail "--renderer needs software or accelerated"
		renderer=$1
		;;
	--help|-h)
		cat <<'EOF'
usage: ./scripts/dev/run-zlyme-ui-host.sh [--reset] [--rebuild] [--renderer software|accelerated]

Build and open the native ZlymeUI shell in a desktop window.
The preview uses isolated fixtures and simulated OS commands.
It does not write to /storage, /boot, cards, or device services.
EOF
		exit 0
		;;
	*) fail "unknown argument $1" ;;
	esac
	shift
done

case "$renderer" in
software|accelerated) ;;
*) fail "renderer must be software or accelerated" ;;
esac

if [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
	fail "no graphical session is available"
fi

cache=${ZLYME_UI_HOST_CACHE:-$ROOT/.cache/zlyme-ui-host}
envdir=$cache/env
bin=$cache/zlyme-ui
mkdir -p "$cache"

if [ "$reset" = 1 ]; then
	rm -rf "$envdir"
fi

write_tool() {
	name=$1
	shift
	cat > "$envdir/tools/$name" <<EOF
#!/bin/sh
# Host preview adapter. Simulated command, not a device action.
$*
EOF
	chmod 0755 "$envdir/tools/$name"
}

populate() {
	mkdir -p "$envdir/tools" "$envdir/card1/Roms/Game Boy (GB)" \
		"$envdir/card2/Roms/Game Boy (GB)" "$envdir/card2/Roms/Gambatte (GAMBATTE)" \
		"$envdir/state" "$envdir/themes" "$envdir/paks" "$envdir/overlays-raw/GB/480p/Author" \
		"$envdir/run"
	printf 'preview-rom\n' > "$envdir/card1/Roms/Game Boy (GB)/Preview.gb"
	printf 'second-card\n' > "$envdir/card2/Roms/Game Boy (GB)/Other.gb"
	printf 'alias-card\n' > "$envdir/card2/Roms/Gambatte (GAMBATTE)/Alias.gb"
	printf '%s\n' "$envdir/card1" "$envdir/card2" > "$envdir/libraries"
	printf '%s\n' 1 > "$envdir/generation"
	printf '%s\t%s\n%s\t%s\n' "$envdir/card1" preview-uuid-1 "$envdir/card2" preview-uuid-2 \
		> "$envdir/volumes"
	printf '%s\n' 'preview-host' > "$envdir/version"
	printf '%s\n' 'ZLYME_DEVICE_ID=preview' 'ZLYME_DEVICE_NAME=Host preview' > "$envdir/device.conf"
	python3 - "$envdir/overlays-raw/GB/480p/Author/Vanilla.png" <<'PY'
import struct, zlib, sys
def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
ihdr = struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(b'\x00\xff\x00\x00')) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
PY
	printf '%s\n' '{"sha":"preview","tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"}],"truncated":false}' \
		> "$envdir/overlays-tree.json"
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$envdir/tools/zlyme-overlays"
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$envdir/tools/zlyme-overlay"
	chmod 0755 "$envdir/tools/zlyme-overlays" "$envdir/tools/zlyme-overlay"

	write_tool zlyme-audio '
volfile=${ZLYME_PREVIEW_STATE}/volume
[ -f "$volfile" ] || printf "%s\n" 40 > "$volfile"
case "${1:-}" in
getSystemVolume|get) cat "$volfile" ;;
setSystemVolume|set)
	echo "preview: simulated volume write, not a device action" >&2
	exit 1
	;;
status) printf "%s\n" "sink: speaker" ;;
*) exit 1 ;;
esac
'
	write_tool zlyme-brightness '
brightfile=${ZLYME_PREVIEW_STATE}/brightness
[ -f "$brightfile" ] || printf "%s\n" 5 > "$brightfile"
case "${1:-}" in
get) cat "$brightfile" ;;
set)
	echo "preview: simulated brightness write, not a device action" >&2
	exit 1
	;;
*) exit 1 ;;
esac
'
	write_tool zlyme-input '
printf "%s\n" "manage=1 builtin=virtual devices=preview"
'
	write_tool zlyme-gamepad-cal '
printf "%s\n" "driver preview" "persistent-left preview" "x_min=0" "x_max=0" "unavailable"
'
	write_tool zlyme-wifi '
case "${1:-}" in
link) printf "%s\n" "wifi=disconnected" ;;
scan|profiles|country) printf "%s\n" "preview: simulated wifi read" ;;
*)
	echo "preview: simulated wifi action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-bluetooth '
case "${1:-}" in
status) printf "%s\n" "bluetooth=off" ;;
scan-off) exit 0 ;;
*)
	echo "preview: simulated bluetooth action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-ctl '
case "${1:-}" in
get) printf "%s\n" off ;;
status|logs) printf "%s\n" "requested=off" "effective=off" ;;
*)
	echo "preview: simulated ctl action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-timezone '
printf "%s\n" "UTC"
'
	write_tool zlyme-update '
case "${1:-}" in
status) printf "%s\n" "queued=no" ;;
*)
	echo "preview: simulated update action refused, not a device action" >&2
	exit 1
	;;
esac
'
}

if [ ! -d "$envdir/tools" ]; then
	populate
fi

if [ "$rebuild" = 1 ] || [ ! -x "$bin" ]; then
	sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$bin"
fi

echo "ZlymeUI host preview. Simulated OS commands. Not Miyoo Flip acceptance."
echo "Fixtures: $envdir"
echo "Reset with --reset. Theme sources: package/system/zlyme-ui/theme"

export PATH="$envdir/tools:$PATH"
export HOME="$envdir/state"
export XDG_CONFIG_HOME="$envdir/state/.config"
export XDG_CACHE_HOME="$envdir/state/.cache"
export ZLYME_PREVIEW_STATE="$envdir/state"
export ZLYME_UI_TOOL_ROOT="$envdir/tools"
export ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems"
export ZLYME_UI_THEME="${ZLYME_UI_HOST_THEME:-$ROOT/package/system/zlyme-ui/theme}"
export ZLYME_UI_RENDER_DRIVER="$renderer"
export ZLYME_LIBRARIES_FILE="$envdir/libraries"
export ZLYME_BIOS_GENERATION="$envdir/generation"
export ZLYME_LIBRARY_VOLUMES="$envdir/volumes"
export ZLYME_UI_PREFS="$envdir/state/prefs.tsv"
export ZLYME_UI_RECENTS="$envdir/state/recents.tsv"
export ZLYME_UI_APPEARANCE="$envdir/state/appearance.tsv"
export ZLYME_UI_INSTALLED_THEMES="$envdir/themes"
export ZLYME_ARTBOOK_DIR="$envdir/artbook"
export ZLYME_OSD_FILE="$envdir/run/osd"
export ZLYME_DEVICE_CONF="$envdir/device.conf"
export ZLYME_VERSION_FILE="$envdir/version"
export ZLYME_OVERLAYS_TREE="$envdir/overlays-tree.json"
export ZLYME_OVERLAYS_RAW="$envdir/overlays-raw"
export ZLYME_OVERLAYS_CACHE="$envdir/overlays-cache"
export ZLYME_OVERLAY_BIN="$envdir/tools/zlyme-overlay"
export ZLYME_OVERLAY_DB="$envdir/state/overlays.tsv"
export ZLYME_LAUNCH_FILE="$envdir/run/next"
export ZLYME_UI_LAUNCH_TOKEN=previewpreviewpreviewpreviewprev
printf '%s\n' "$ZLYME_UI_LAUNCH_TOKEN" > "$envdir/run/token"
export ZLYME_UI_LAUNCH_TOKEN_FILE="$envdir/run/token"
export ZLYME_EMU_PAK_ROOT="$envdir/paks"
unset ZLYME_UI_SCRIPT ZLYME_UI_INPUT || true

# Refuse accidental device paths if a helper ignores the fixture roots.
case "$ZLYME_LIBRARIES_FILE:$ZLYME_UI_APPEARANCE:$HOME" in
/storage*|/boot*|*/storage/*|*/boot/*) fail "preview refused a device path" ;;
esac

exec "$bin" --shell
