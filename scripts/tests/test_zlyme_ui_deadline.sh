#!/bin/sh
# Host check for the adopted idle deadline and the tracer's source boundary.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
src=$ROOT/package/system/zlyme-ui/src
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

g++ -std=c++17 -Wall -Wextra -Werror -I"$src" \
	-o "$work/deadline-test" "$src/deadline-test.cpp"
"$work/deadline-test"
g++ -std=c++17 -Wall -Wextra -Werror -I"$src" \
	-o "$work/frame-loop-test" "$src/frame_loop_test.cpp"
"$work/frame-loop-test"
g++ -std=c++17 -Wall -Wextra -Werror -I"$src" $(pkg-config --cflags sdl3) \
	-o "$work/screenshot-path-test" "$src/screenshot_path_test.cpp" "$src/screenshot_path.cpp" \
	$(pkg-config --libs sdl3)
"$work/screenshot-path-test"

forbidden='prototype/|palette-data|settings-data|artbook|FetchContent|/home/'
if grep -E "$forbidden" "$src/tracer.cpp" "$src/deadline.h" "$src/deadline-test.cpp" \
	"$ROOT/package/system/zlyme-ui/zlyme-ui.mk" >/dev/null; then
	echo "zlyme-ui source references an excluded path" >&2
	exit 1
fi

if grep -q '^BR2_PACKAGE_ZLYME_UI=y' "$ROOT/configs/zlyme_my355_minimal_defconfig"; then
	echo "minimal image selects zlyme-ui" >&2
	exit 1
fi
if ! grep -q '^BR2_PACKAGE_ZLYME_UI=y' "$ROOT/configs/zlyme_my355_defconfig"; then
	echo "product defconfig does not select zlyme-ui" >&2
	exit 1
fi
if ! grep -q '^BR2_PACKAGE_NEXTUI=y' "$ROOT/configs/zlyme_my355_defconfig"; then
	echo "product defconfig dropped NextUI" >&2
	exit 1
fi
if grep -q 'ZlymeUI-tracer' "$ROOT/package/system/zlyme-ui/zlyme-ui.mk"; then
	echo "the image recipe installs the development pak" >&2
	exit 1
fi
if [ -e "$ROOT/package/system/nextui/paks/Tools/ZlymeUI-tracer.pak" ]; then
	echo "the development pak is in the stock Tools tree" >&2
	exit 1
fi

echo "zlyme-ui deadline ok"
