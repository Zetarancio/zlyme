#!/bin/sh
# Build the host zlyme-ui binary from the same C++17 sources as the target
# package. The product recipe does not define ZLYME_UI_HOST_TEST.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui host build: $*" >&2; exit 1; }

host_test=0
out=
while [ $# -gt 0 ]; do
	case "$1" in
	--host-test) host_test=1 ;;
	--) shift; break ;;
	-*) fail "unknown option $1" ;;
	*)
		[ -z "$out" ] || fail "unexpected argument $1"
		out=$1
		;;
	esac
	shift
done
[ -n "$out" ] || fail "usage: $0 [--host-test] OUTPUT"

# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
pkg-config --exists sdl3 || fail "host SDL 3 is required"
zlyme_ui_host_resolve_image || fail "host SDL3_image is required"
image_pc=$ZLYME_UI_HOST_IMAGE_PC
image_libdir=$ZLYME_UI_HOST_IMAGE_LIBDIR
pkg-config --exists freetype2 || fail "host FreeType is required"
pkg-config --exists glib-2.0 || fail "host GLib is required"
command -v cmake >/dev/null 2>&1 || fail "cmake is required"
command -v c++ >/dev/null 2>&1 || fail "a C++17 compiler is required"

rmlui_pin=ba95ffe8bfb6370efb2cdcca927eaad4710c5413
rmlui=$ROOT/output/build/rmlui-$rmlui_pin
[ -f "$rmlui/Include/RmlUi/Core/Core.h" ] || fail "pinned RmlUi source is not in output/build"

cache=${ZLYME_UI_HOST_CACHE:-$ROOT/.cache/zlyme-ui-host}
[ ! -L "$cache" ] || fail "host cache root is a symlink"
case "$cache" in
"$ROOT/.cache/zlyme-ui-host") ;;
*) fail "host cache root must be $ROOT/.cache/zlyme-ui-host" ;;
esac
mkdir -p "$cache"
rmlui_build=$cache/rmlui-$rmlui_pin
if [ ! -f "$rmlui_build/librmlui.a" ]; then
	cmake -S "$rmlui" -B "$rmlui_build" -DRMLUI_SAMPLES=OFF -DRMLUI_LUA_BINDINGS=OFF \
		-DRMLUI_SVG_PLUGIN=OFF -DRMLUI_LOTTIE_PLUGIN=OFF -DBUILD_SHARED_LIBS=OFF
	cmake --build "$rmlui_build" -j"$(nproc)"
fi

src=$ROOT/package/system/zlyme-ui/src
host_define=
[ "$host_test" = 1 ] && host_define=-DZLYME_UI_HOST_TEST
mkdir -p "$(dirname "$out")"
cal_obj=$(mktemp "${TMPDIR:-/tmp}/zlyme-cal-logic.XXXXXX")
trap 'rm -f "$cal_obj"' EXIT
cc -std=gnu11 -Wall -Wextra -Werror -c -o "$cal_obj" "$src/joystick-cal/cal_logic.c"
# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror $host_define -DZLYME_UI_HAS_SDL_IMAGE -DRMLUI_SDL_VERSION_MAJOR=3 \
	-I"$src" -I"$rmlui/Include" -I"$rmlui/Backends" \
	$(pkg-config --cflags sdl3 "$image_pc" freetype2 glib-2.0) \
	-o "$out" \
	"$src/shell_model.cpp" "$src/shell_view.cpp" "$src/os_status.cpp" "$src/tool_parse.cpp" \
	"$src/probe_result.cpp" "$src/probe_notify.cpp" "$src/library.cpp" \
	"$src/launch_record.cpp" "$src/prefs.cpp" "$src/text_store.cpp" "$src/recents.cpp" \
	"$src/screenshot_path.cpp" "$src/frontend_ready.cpp" "$src/session_error.cpp" "$src/tracer.cpp" \
	"$src/shell_art.cpp" "$src/shell_games.cpp" "$src/shell_settings.cpp" "$src/settings_panel.cpp" \
	"$src/present.cpp" -x none "$cal_obj" \
	"$src/shell_tools.cpp" "$src/usb_panel.cpp" "$src/tool_menu.cpp" "$src/theme_ids.cpp" \
	"$src/theme_loader.cpp" "$src/shell_appearance.cpp" "$src/shell_appearance_apply.cpp" \
	"$src/appearance_panel.cpp" "$src/collection_store.cpp" \
	"$src/overlays_panel.cpp" "$src/controller_panel.cpp" "$src/shell_prefs.cpp" "$src/idle_blank.cpp" \
	"$rmlui/Backends/RmlUi_Platform_SDL.cpp" \
	"$rmlui/Backends/RmlUi_Renderer_SDL.cpp" \
	"$rmlui/Backends/RmlUi_Backend_SDL_SDLrenderer.cpp" \
	"$rmlui_build/librmlui.a" \
	$(pkg-config --libs sdl3 "$image_pc" freetype2 glib-2.0) -pthread \
	-Wl,-rpath,"$image_libdir"
zlyme_ui_host_check_binary "$out" || fail "host binary cannot load its shared libraries"
