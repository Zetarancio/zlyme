#!/bin/sh
# Frontend ownership for keylidmon. No input devices and no suspend.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "keylid-owner: $*" >&2; exit 1; }
src=$ROOT/package/system/zlyme-keylidmon
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}
"$cc" -Wall -Wextra -Werror -I"$src" -o "$work/owner" "$src/keylid_owner_test.c"
"$work/owner" || fail "ownership transitions failed"

echo "keylid owner ok"
