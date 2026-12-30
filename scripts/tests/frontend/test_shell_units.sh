#!/bin/sh
# Small parts of the shell that need no window.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# Idle deadline and source boundary
(
fresh
src=$ROOT/package/system/zlyme-ui/src

g++ -std=c++17 -Wall -Wextra -Werror -I"$src" \
	-o "$work/deadline-test" "$src/deadline-test.cpp"
"$work/deadline-test"
g++ -std=c++17 -Wall -Wextra -Werror -I"$src" \
	-o "$work/frame-loop-test" "$src/frame_loop_test.cpp"
"$work/frame-loop-test"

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
)

# A blended background is replaced
(
fresh
cc -std=c11 -Wall -Wextra -Werror -o "$work/bg-replace" \
	"$ROOT/scripts/tests/frontend/bg_replace.c"
"$work/bg-replace"
)

echo "$suite ok"
