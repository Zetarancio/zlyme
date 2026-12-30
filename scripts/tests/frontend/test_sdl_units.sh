#!/bin/sh
# Parts of the shell that use SDL without the renderer: the Pico probe, and the
# path a capture is written to.
# CI: no. The runner has no SDL 3.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
src=$ROOT/package/system/zlyme-ui/src
pkg-config --exists sdl3 || missing "the sdl3 headers"
# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" $(pkg-config --cflags sdl3) \
	-o "$work/screenshot-path-test" "$src/screenshot_path_test.cpp" "$src/screenshot_path.cpp" \
	$(pkg-config --libs sdl3)
"$work/screenshot-path-test"

# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" $(pkg-config --cflags sdl3) \
	-o "$work/pico-sdl" \
	"$src/probe_sdl_test.cpp" "$src/probe_notify.cpp" "$src/probe_result.cpp" \
	"$src/tool_parse.cpp" "$src/os_status.cpp" \
	$(pkg-config --libs sdl3) -pthread
"$work/pico-sdl"
# Child-process bounds: deadline, cancel, completion and output collection.
# shellcheck disable=SC2046
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" $(pkg-config --cflags sdl3) \
	-o "$work/process-bounds" "$src/process_test.cpp" "$src/tool_parse.cpp" "$src/os_status.cpp" \
	$(pkg-config --libs sdl3) -pthread
"$work/process-bounds"
