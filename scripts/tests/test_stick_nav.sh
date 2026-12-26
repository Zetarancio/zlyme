#!/bin/sh
# Left-stick navigation thresholds, repeat, and stale-state reset.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
src=$ROOT/package/system/zlyme-ui/src
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/stick" "$src/stick_nav_test.cpp"
"$work/stick"
