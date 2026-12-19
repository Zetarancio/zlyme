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

# The native translation unit must not name the legacy mapping or its store.
"$cc" -Wall -Wextra -Werror -I"$src" -I"$ROOT/package/system/zlyme-input" \
	-c -o "$work/native.o" "$src/zlyme-keylidmon.c"
if nm "$work/native.o" | grep -q 'InitSettings\|PresentVolume\|SetJack\|GetJack'; then
	fail "native object references libmsettings"
fi
if strings "$work/native.o" | grep -q '/storage/.config/nextui'; then
	fail "native object names the NextUI configuration directory"
fi

# The legacy unit keeps the shared-memory host.
hdr=${NEXTUI_ROOT:-$ROOT/../NextUI}/workspace/my355/libmsettings
[ -f "$hdr/msettings.h" ] || fail "pinned msettings.h is not available at $hdr"
"$cc" -Wall -Wextra -Werror -DZLYME_KEYLIDMON_LEGACY -I"$src" \
	-I"$ROOT/package/system/zlyme-input" -isystem "$hdr" \
	-c -o "$work/legacy.o" "$src/zlyme-keylidmon.c"
nm "$work/legacy.o" | grep -q 'InitSettings' || fail "legacy object dropped InitSettings"
echo "keylid owner ok"
