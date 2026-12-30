#!/bin/sh
# PORTS, FLASH and WINE keep a wrapper. Recents confirm only a supervised
# child executable in that session. Accounting failure does not block launch.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "wrapper-exec-ack: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-pak-spawn" \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c"
mkdir -p "$work/bin" "$work/ports"
cat > "$work/game.c" << 'EOF'
#include <unistd.h>
int main(void) {
	sleep(1);
	return 0;
}
EOF
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/ports/game" "$work/game.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/ruffle-native.aarch64" "$work/game.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/wine64-preloader" "$work/game.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/box64" "$work/game.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/unrelated" "$work/game.c"

pending() {
	printf 'zlyme-exec 1\nattempt=%s\nvolume=%s\nrelative=%s\ntag=%s\nemulator=%s\nend\n' \
		"$1" uuid-a "Roms/PORTS/game" PORTS ports > "$work/pending"
}

run_spawn() {
	name=$1
	shift
	rm -f "$work/leader"
	spawn_rc=0
	ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" \
		ZLYME_EXEC_CONFIRMED="$work/confirmed" \
		"$work/zlyme-pak-spawn" "$work/leader" "$@" >"$work/$name.out" 2>"$work/$name.err" || spawn_rc=$?
}

rm -f "$work/confirmed"
pending aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
ZLYME_EXEC_EXPECT=ports ZLYME_EXEC_ROM="$work/ports/game" \
	run_spawn ports-ok sh -c '"$0" & wait' "$work/ports/game"
[ "$spawn_rc" -eq 0 ] || fail "a ports child did not exit 0 ($spawn_rc)"
[ -f "$work/confirmed" ] || fail "a supervised ports executable was not confirmed"

rm -f "$work/confirmed"
pending bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
ZLYME_EXEC_EXPECT=ports ZLYME_EXEC_ROM="$work/ports/game" \
	run_spawn ports-script sh -c 'exit 0'
[ ! -e "$work/confirmed" ] || fail "a wrapper-only ports launch was confirmed"

rm -f "$work/confirmed"
pending cccccccccccccccccccccccccccccccc
ZLYME_EXEC_EXPECT=flash run_spawn flash-ok sh -c '"$0" & wait' "$work/bin/ruffle-native.aarch64"
[ -f "$work/confirmed" ] || fail "a ruffle child was not confirmed"

rm -f "$work/confirmed"
pending dddddddddddddddddddddddddddddddd
ZLYME_EXEC_EXPECT=flash run_spawn flash-wrapper sh -c 'sleep 0.2'
[ ! -e "$work/confirmed" ] || fail "FLASH wrapper startup was confirmed"

rm -f "$work/confirmed"
pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee
ZLYME_EXEC_EXPECT=wine run_spawn wine-ok sh -c '"$0" & wait' "$work/bin/wine64-preloader"
[ -f "$work/confirmed" ] || fail "a wine child was not confirmed"

rm -f "$work/confirmed"
pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeee1
ZLYME_EXEC_EXPECT=wine run_spawn wine-box64 sh -c '"$0" "$1" & wait' \
	"$work/bin/box64" /usr/lib/wine-amd64/bin/wine
[ -f "$work/confirmed" ] || fail "a product box64 wine loader was not confirmed"

rm -f "$work/confirmed"
pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeee2
ZLYME_EXEC_EXPECT=wine run_spawn wine-server sh -c '"$0" "$1" & wait' \
	"$work/bin/box64" /usr/lib/wine-amd64/bin/wineserver
[ ! -e "$work/confirmed" ] || fail "wineserver was confirmed as game execution"

rm -f "$work/confirmed"
pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeee3
ZLYME_EXEC_EXPECT=wine run_spawn wine-box64-other sh -c '"$0" "$1" & wait' \
	"$work/bin/box64" /bin/true
[ ! -e "$work/confirmed" ] || fail "an unrelated box64 descendant was confirmed"

rm -f "$work/confirmed"
pending ffffffffffffffffffffffffffffffff
ZLYME_EXEC_EXPECT=wine run_spawn wine-weston sh -c '"$0" & wait' "$work/bin/unrelated"
[ ! -e "$work/confirmed" ] || fail "an unrelated descendant was confirmed"

rm -f "$work/confirmed"
pending 11111111111111111111111111111111
ZLYME_EXEC_EXPECT=ports ZLYME_EXEC_ROM="$work/ports/missing" \
	run_spawn ports-missing sh -c 'exit 0'
[ "$spawn_rc" -eq 0 ] || fail "accounting failure blocked a wrapper launch ($spawn_rc)"
[ ! -e "$work/confirmed" ] || fail "a missing ports executable was confirmed"

rm -f "$work/confirmed"
pending 22222222222222222222222222222222
ZLYME_EXEC_EXPECT=ports ZLYME_EXEC_ROM="$work/ports/game" \
	run_spawn ports-noexec sh -c 'exit 127'
[ ! -e "$work/confirmed" ] || fail "a failed ports exec was confirmed"

rm -f "$work/confirmed"
pending 33333333333333333333333333333333
ZLYME_EXEC_EXPECT=wine run_spawn wine-dup sh -c '"$0" & wait' "$work/bin/wine64-preloader"
[ -f "$work/confirmed" ] || fail "the first wine child was not confirmed"
cp "$work/confirmed" "$work/first"
rm -f "$work/pending"
ZLYME_EXEC_EXPECT=wine run_spawn wine-reload sh -c '"$0" & wait' "$work/bin/wine64-preloader"
cmp -s "$work/first" "$work/confirmed" || fail "a later wine launch replaced the confirmed receipt"

rm -f "$work/confirmed"
pending 44444444444444444444444444444444
ZLYME_EXEC_EXPECT=flash run_spawn flash-abort sh -c '"$0" & wait' "$work/bin/ruffle-native.aarch64"
[ -f "$work/confirmed" ] || fail "a supervised child that later exits was not confirmed"

echo "wrapper-exec-ack ok"
