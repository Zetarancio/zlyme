#!/bin/sh
# Host core of the native shell. It does not start SDL or a service.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
src=$ROOT/package/system/zlyme-ui/src
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -c -o "$work/model.o" "$src/shell_model.cpp"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/shell" "$src/shell_test.cpp" "$work/model.o"
"$work/shell"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/library" "$src/library.cpp" "$src/library_test.cpp"
ZLYME_SYSTEMS_DIR=$ROOT/package/system/zlyme-systems "$work/library"
