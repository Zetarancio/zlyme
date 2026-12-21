#!/bin/sh
# Interactive x86-64 preview of the native ZlymeUI shell.
# This is a host fixture. It is not Miyoo Flip acceptance.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui preview: $*" >&2; exit 1; }

reset=0
rebuild=0
print_renderer=0
check_libs=0
renderer=${ZLYME_UI_RENDER_DRIVER:-software}
while [ $# -gt 0 ]; do
	case "$1" in
	--reset) reset=1 ;;
	--rebuild) rebuild=1 ;;
	--print-renderer) print_renderer=1 ;;
	--check-libs) check_libs=1 ;;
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

map_renderer() {
	case "$1" in
	software) printf '%s\n' software ;;
	accelerated)
		# User-facing name. SDL3 wants a real driver identifier.
		printf '%s\n' opengl
		;;
	opengl|opengles2|vulkan|gpu) printf '%s\n' "$1" ;;
	*) return 1 ;;
	esac
}

sdl_driver=$(map_renderer "$renderer") || fail "renderer must be software or accelerated"

allowed_cache=$ROOT/.cache/zlyme-ui-host
cache=${ZLYME_UI_HOST_CACHE:-$allowed_cache}

safe_cache() {
	path=$1
	case "$path" in
	"" | *..* | / | /storage | /storage/* | /boot | /boot/* | /run | /run/* | /tmp | /tmp/*)
		return 1
		;;
	esac
	[ ! -L "$path" ] || return 1
	parent=$(dirname "$path")
	[ -d "$parent" ] || mkdir -p "$parent"
	[ ! -L "$parent" ] || return 1
	resolved_parent=$(CDPATH= cd -- "$parent" && pwd -P) || return 1
	resolved_root=$(CDPATH= cd -- "$ROOT" && pwd -P) || return 1
	case "$resolved_parent/$(basename "$path")" in
	"$resolved_root"/.cache/zlyme-ui-host) ;;
	*) return 1 ;;
	esac
}

safe_cache "$cache" || fail "preview cache root is unsafe"
mkdir -p "$cache"
[ ! -L "$cache" ] || fail "preview cache root is a symlink"
cache=$(CDPATH= cd -- "$cache" && pwd -P) || fail "preview cache root is unreadable"
safe_cache "$cache" || fail "preview cache root resolved outside the allowed directory"

if [ "$print_renderer" = 1 ]; then
	printf '%s\n' "$sdl_driver"
	exit 0
fi

# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"

if [ "$check_libs" != 1 ] && [ -z "${DISPLAY:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ]; then
	fail "no graphical session is available"
fi

envdir=$cache/env
bin=$cache/zlyme-ui

if [ "$reset" = 1 ]; then
	[ ! -L "$envdir" ] || fail "preview fixture root is a symlink"
	if [ -e "$envdir" ]; then
		resolved_env=$(CDPATH= cd -- "$envdir" && pwd -P) || fail "preview fixture root is unreadable"
		[ "$resolved_env" = "$cache/env" ] || fail "preview fixture root escaped the cache"
		rm -rf "$envdir"
	fi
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
		"$envdir/run" "$envdir/tmp" "$envdir/overlay-preview"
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
state=${ZLYME_PREVIEW_STATE}/builtin
[ -f "$state" ] || printf "%s\n" virtual > "$state"
case "${1:-}" in
status) printf "manage=1 builtin=%s devices=preview\n" "$(cat "$state")" ;;
release) printf "%s\n" released > "$state" ;;
reclaim) printf "%s\n" virtual > "$state" ;;
*) exit 1 ;;
esac
'
	write_tool zlyme-gamepad-cal '
dz=${ZLYME_PREVIEW_STATE}/deadzone
[ -f "$dz" ] || printf "%s\n" "10 10" > "$dz"
case "${1:-}" in
show)
	set -- $(cat "$dz")
	printf "%s\n" "driver preview" "persistent-left preview" "x_min=0" "x_max=0" \
		"persistent-right preview" "persistent-deadzone preview" \
		"left=$1" "right=$2" \
		"active-deadzone-left" "$1" "active-deadzone-right" "$2"
	;;
set-deadzone) printf "%s %s\n" "$2" "$3" > "$dz" ;;
deadzone) cat "$dz" ;;
sticks) printf "%s\n" "YL=128 XL=128 YR=128 XR=128" ;;
*) exit 1 ;;
esac
'
	write_tool zlyme-gamepad-ff '
gain=${ZLYME_PREVIEW_STATE}/rumble
[ -f "$gain" ] || printf "%s\n" 40 > "$gain"
case "${1:-}" in
show) printf "gain=%s\n" "$(cat "$gain")" ;;
save) printf "%s\n" "$2" > "$gain" ;;
restore|gain|test) exit 0 ;;
*) exit 1 ;;
esac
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
flagdir=${ZLYME_PREVIEW_STATE}/ctl
mkdir -p "$flagdir"
case "${1:-}" in
get)
	[ -f "$flagdir/$2" ] || printf "%s\n" off > "$flagdir/$2"
	cat "$flagdir/$2"
	;;
set) printf "%s\n" "$3" > "$flagdir/$2" ;;
apply-led|apply-zram|apply-logs) exit 0 ;;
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
queued=${ZLYME_PREVIEW_STATE}/update-queued
[ -f "$queued" ] || printf "%s\n" no > "$queued"
case "${1:-}" in
status) printf "queued=%s\n" "$(cat "$queued")" ;;
cancel) printf "%s\n" no > "$queued" ;;
*)
	echo "preview: simulated update action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-proxy '
case "${1:-}" in
get)
	printf "%s\n" "enabled=0" "protocol=http" "host=" "port=" "valid=1"
	;;
*)
	echo "preview: simulated proxy action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-ssh-auth '
case "${1:-}" in
status) printf "%s\n" "empty" ;;
*)
	echo "preview: simulated ssh action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-samba-auth '
case "${1:-}" in
status) printf "%s\n" "default" ;;
*)
	echo "preview: simulated samba action refused, not a device action" >&2
	exit 1
	;;
esac
'
	write_tool zlyme-syncthing-gui '
case "${1:-}" in
about) printf "%s\n" "preview" "(set)" ;;
ready) exit 0 ;;
*)
	echo "preview: simulated syncthing action refused, not a device action" >&2
	exit 1
	;;
esac
'
}

if [ ! -d "$envdir/tools" ] || [ "$rebuild" = 1 ]; then
	populate
fi
mkdir -p "$envdir/run" "$envdir/tmp" "$envdir/overlay-preview" "$envdir/state"
if [ "$rebuild" = 1 ] || [ ! -x "$envdir/tools/zlyme-overlays" ]; then
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$envdir/tools/zlyme-overlays"
	cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$envdir/tools/zlyme-overlay"
	chmod 0755 "$envdir/tools/zlyme-overlays" "$envdir/tools/zlyme-overlay"
fi

if [ "$rebuild" = 1 ] || [ ! -x "$bin" ]; then
	sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$bin"
fi
zlyme_ui_host_check_binary "$bin" || fail "preview binary cannot start"

if [ "$check_libs" = 1 ]; then
	printf 'pkg-config %s\n' "$ZLYME_UI_HOST_IMAGE_PC"
	printf 'libdir %s\n' "$ZLYME_UI_HOST_IMAGE_LIBDIR"
	printf 'soname libSDL3_image.so.0\n'
	exit 0
fi

echo "ZlymeUI host preview. Simulated OS commands. Not Miyoo Flip acceptance."
echo "Fixtures: $envdir"
echo "Renderer: $renderer -> $sdl_driver"
echo "Reset with --reset. Theme sources: package/system/zlyme-ui/theme"

export PATH="$envdir/tools:$PATH"
export HOME="$envdir/state"
export TMPDIR="$envdir/tmp"
export XDG_CONFIG_HOME="$envdir/state/.config"
export XDG_CACHE_HOME="$envdir/state/.cache"
export ZLYME_PREVIEW_STATE="$envdir/state"
export ZLYME_UI_TOOL_ROOT="$envdir/tools"
export ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems"
export ZLYME_UI_THEME="${ZLYME_UI_HOST_THEME:-$ROOT/package/system/zlyme-ui/theme}"
export ZLYME_UI_RENDER_DRIVER="$sdl_driver"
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
export ZLYME_OVERLAY_PREVIEW_DIR="$envdir/overlay-preview"
export ZLYME_LAUNCH_FILE="$envdir/run/next"
export ZLYME_UI_SEARCH="$envdir/run/ui-search"
export ZLYME_UI_RETURN="$envdir/run/ui-return"
export ZLYME_UI_ERROR="$envdir/run/ui-error"
export ZLYME_EXEC_CONFIRMED="$envdir/run/exec-confirmed"
export ZLYME_FRONTEND_READY="$envdir/run/frontend-ready"
export ZLYME_UI_LAUNCH_TOKEN=previewpreviewpreviewpreviewprev
printf '%s\n' "$ZLYME_UI_LAUNCH_TOKEN" > "$envdir/run/token"
export ZLYME_UI_LAUNCH_TOKEN_FILE="$envdir/run/token"
export ZLYME_EMU_PAK_ROOT="$envdir/paks"
unset ZLYME_UI_SCRIPT ZLYME_UI_INPUT ZLYME_UI_SESSION || true

case "$ZLYME_LIBRARIES_FILE:$ZLYME_UI_APPEARANCE:$HOME:$TMPDIR:$ZLYME_UI_SEARCH:$ZLYME_LAUNCH_FILE" in
/storage*|/boot*|*/storage/*|*/boot/*) fail "preview refused a device path" ;;
esac

exec "$bin" --shell
