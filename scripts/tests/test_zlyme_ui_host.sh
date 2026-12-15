#!/bin/sh
# Host execution of the same zlyme-ui shell the target package builds.
# Requires host SDL 3, FreeType, a C++17 compiler, and cmake. It is not
# in the source CI image. A missing display or font skips the screenshot
# rather than claiming a device result.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui host: $*" >&2; exit 1; }
pkg-config --exists sdl3 || fail "host SDL 3 is required"
pkg-config --exists freetype2 || fail "host FreeType is required"
command -v cmake >/dev/null 2>&1 || fail "cmake is required"
command -v timeout >/dev/null 2>&1 || fail "timeout is required"
rmlui=$ROOT/output/build/rmlui-ba95ffe8bfb6370efb2cdcca927eaad4710c5413
[ -f "$rmlui/Include/RmlUi/Core/Core.h" ] || fail "pinned RmlUi source is not in output/build"
host=/tmp/zlyme-rmlui-host
if [ ! -f "$host/librmlui.a" ]; then
	cmake -S "$rmlui" -B "$host" -DRMLUI_SAMPLES=OFF -DRMLUI_LUA_BINDINGS=OFF \
		-DRMLUI_SVG_PLUGIN=OFF -DRMLUI_LOTTIE_PLUGIN=OFF -DBUILD_SHARED_LIBS=OFF
	cmake --build "$host" -j"$(nproc)"
fi
src=$ROOT/package/system/zlyme-ui/src
stub=$(mktemp -d)
mkdir -p "$stub/SDL3_image"
cat > "$stub/SDL3_image/SDL_image.h" << 'EOF'
#pragma once
#include <SDL3/SDL.h>
inline SDL_Surface* IMG_LoadTyped_IO(SDL_IOStream*, bool, const char*) { return nullptr; }
EOF
work=$(mktemp -d)
trap 'rm -rf "$work" "$stub"' EXIT
# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror -DRMLUI_SDL_VERSION_MAJOR=3 \
	-I"$src" -I"$rmlui/Include" -I"$rmlui/Backends" -I"$stub" \
	$(pkg-config --cflags sdl3 freetype2) \
	-o "$work/zlyme-ui" \
	"$src/shell_model.cpp" "$src/shell_view.cpp" "$src/os_status.cpp" "$src/tool_parse.cpp" \
	"$src/probe_result.cpp" "$src/probe_notify.cpp" "$src/library.cpp" \
	"$src/launch_record.cpp" \
	"$src/screenshot_path.cpp" "$src/tracer.cpp" \
	"$rmlui/Backends/RmlUi_Platform_SDL.cpp" \
	"$rmlui/Backends/RmlUi_Renderer_SDL.cpp" \
	"$rmlui/Backends/RmlUi_Backend_SDL_SDLrenderer.cpp" \
	"$host/librmlui.a" \
	$(pkg-config --libs sdl3 freetype2) -pthread
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
chmod +x "$work/zlyme-audio" "$work/zlyme-brightness"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/frame.png" >"$work/out" 2>"$work/err"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=pad \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/pad.png" >"$work/pad.out" 2>"$work/pad.err"
grep -q 'screen status volume=40 brightness=5' "$work/pad.err" || fail "pad input did not open status"
grep -q 'screen home' "$work/err" || fail "home was not shown"
grep -q 'screen status volume=40 brightness=5' "$work/err" || fail "status was not shown ($(cat "$work/err"))"
[ -s "$work/frame.png" ] || fail "screenshot was not written"
mkdir -p "$work/card/Roms/A}}{{ (GB)" "$work/other/Roms/A}}{{ (GB)"
printf 'fixture\n' > "$work/card/Roms/A}}{{ (GB)/a}}{{b.gb"
printf 'other\n' > "$work/other/Roms/A}}{{ (GB)/a}}{{b.gb"
printf 'no\n' > "$work/card/Roms/A}}{{ (GB)/note.txt"
printf 'no\n' > "$work/card/Roms/A}}{{ (GB)/.hidden.gb"
printf '%s\n' "$work/card" "$work/other" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=library \
	ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_BIOS_GENERATION="$work/generation" \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/games.png" >"$work/lib.out" 2>"$work/lib.err"
grep -q 'screen library rows=1 row=0 window=0 painted=1' "$work/lib.err" || fail "library list was not painted ($(cat "$work/lib.err"))"
grep -q 'screen games rows=2 row=0 window=0 painted=2' "$work/lib.err" || fail "game list was not painted ($(cat "$work/lib.err"))"
mkdir -p "$work/wide/Roms/Game Boy (GB)"
i=0
while [ "$i" -lt 2000 ]; do
	printf 'x\n' > "$work/wide/Roms/Game Boy (GB)/g$(printf '%04d' "$i").gb"
	i=$((i + 1))
done
printf '%s\n' "$work/wide" > "$work/wide-libraries"
printf '%s\n' 2 > "$work/wide-gen"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
	ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=scroll \
	ZLYME_LIBRARIES_FILE="$work/wide-libraries" \
	ZLYME_BIOS_GENERATION="$work/wide-gen" \
	timeout 20 "$work/zlyme-ui" --shell --demo >"$work/wide.out" 2>"$work/wide.err"
grep -q 'screen games rows=2000 row=30 window=23 painted=8' "$work/wide.err" || fail "large list was not bounded ($(tail -n 5 "$work/wide.err"))"
grep -q 'shell exit status 0' "$work/lib.err" || fail "library demo did not exit"
[ -s "$work/games.png" ] || fail "games screenshot was not written"
cp -f "$work/games.png" /tmp/zlyme-ui-games.png
cp -f "$work/frame.png" /tmp/zlyme-ui-status.png
echo "zlyme-ui host ok"
