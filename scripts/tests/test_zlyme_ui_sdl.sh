#!/bin/sh
# SDL3 host checks for the Pico probe. Not part of lightweight Validation.
# A missing SDL3 development package is a failure, not a skip.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
src=$ROOT/package/system/zlyme-ui/src
if ! pkg-config --exists sdl3; then
	echo "zlyme-ui SDL suite: SDL3 development files are required (pkg-config sdl3)" >&2
	exit 1
fi
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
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
