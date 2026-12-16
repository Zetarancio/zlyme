#!/bin/sh
# Synthetic execution acknowledgement. The emulator stand-ins are ELF
# binaries. A shell script is not treated as that image.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "exec-ack: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-pak-spawn" \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -DZLYME_TESTING -o "$work/zlyme-pak-spawn-testing" \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-exec-ack" \
	"$ROOT/package/system/zlyme-session/zlyme-exec-ack.c"
mkdir -p "$work/bin"
cp "$work/zlyme-exec-ack" "$work/bin/zlyme-exec-ack"
cat > "$work/emu.c" << 'EOF'
#include <unistd.h>
int main(void) { sleep(1); return 0; }
EOF
cat > "$work/emu-abort.c" << 'EOF'
#include <stdlib.h>
#include <unistd.h>
int main(void) { sleep(1); abort(); }
EOF
cat > "$work/die.c" << 'EOF'
#include <signal.h>
#include <stdlib.h>
#include <unistd.h>
int main(void) {
	const char *fd = getenv("ZLYME_EXEC_ACK_FD");
	if (fd != 0) {
		int n = atoi(fd);
		write(n, "/tmp/not-running\n", 17);
	}
	raise(SIGKILL);
	return 1;
}
EOF
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/emu-ok" "$work/emu.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/emu-abort" "$work/emu-abort.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/die-before" "$work/die.c"
export PATH="$work/bin:$PATH"

pending() {
	printf 'zlyme-exec 1\nattempt=%s\nvolume=%s\nrelative=%s\ntag=%s\nemulator=%s\nend\n' \
		"$1" "$2" "$3" GB gambatte > "$work/pending"
}

run_spawn() {
	name=$1
	shift
	rm -f "$work/leader"
	ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" ZLYME_EXEC_CONFIRMED="$work/confirmed" \
		"$work/zlyme-pak-spawn" "$work/leader" "$@" >"$work/$name.out" 2>"$work/$name.err" || true
}

rm -f "$work/confirmed"
pending aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa uuid-a "Roms/GB/Alpha.gb"
run_spawn rejected sh -c 'exit 3'
[ ! -e "$work/confirmed" ] || fail "a shell that never exec'd the emulator was confirmed"
[ -f "$work/pending" ] || fail "a rejected launch removed the pending receipt"

pending bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb uuid-a "Roms/GB/Alpha.gb"
run_spawn missing "$work/bin/zlyme-exec-ack" "$work/missing-emulator"
[ ! -e "$work/confirmed" ] || fail "a missing emulator was confirmed"

pending cccccccccccccccccccccccccccccccc uuid-a "Roms/GB/Alpha.gb"
run_spawn wrapper sh -c 'printf W >&"$ZLYME_EXEC_ACK_FD"; exit 0'
[ ! -e "$work/confirmed" ] || fail "a wrapper exit was confirmed"

pending dddddddddddddddddddddddddddddddd uuid-a "Roms/GB/Alpha.gb"
run_spawn started "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
[ -f "$work/confirmed" ] || fail "a started emulator was not confirmed"
grep -F 'attempt=dddddddddddddddddddddddddddddddd' "$work/confirmed" >/dev/null || fail "the confirmed receipt is not the attempt"
[ ! -e "$work/pending" ] || fail "the pending file survived confirmation"

pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee uuid-a "Roms/GB/Alpha.gb"
run_spawn crashed "$work/bin/zlyme-exec-ack" "$work/bin/emu-abort"
[ -f "$work/confirmed" ] || fail "an emulator that aborted after exec was not confirmed"

cp "$work/confirmed" "$work/stale"
rm -f "$work/pending"
run_spawn stale "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
cmp -s "$work/stale" "$work/confirmed" || fail "a launch without a pending receipt replaced the confirmed file"

pending ffffffffffffffffffffffffffffffff uuid-a "Roms/GB/Alpha.gb"
run_spawn first "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
cp "$work/confirmed" "$work/first"
rm -f "$work/pending"
run_spawn reload "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
cmp -s "$work/first" "$work/confirmed" || fail "a sink relaunch wrote another receipt"

ln -sf "$work/elsewhere" "$work/pending"
run_spawn link "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
[ -L "$work/pending" ] || fail "a symlink pending file was replaced"

rm -f "$work/confirmed"
pending 0123456789abcdef0123456789abcdef uuid-a "Roms/GB/Alpha.gb"
run_spawn killed "$work/bin/die-before"
[ ! -e "$work/confirmed" ] || fail "death before exec was confirmed"
[ -f "$work/pending" ] || fail "death before exec removed the pending receipt"

rm -f "$work/confirmed" "$work/pending"
pending 11111111111111111111111111111111 uuid-a "Roms/GB/Alpha.gb"
ZLYME_TEST_ACK_PIPE_FAIL=1 ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" \
	ZLYME_EXEC_CONFIRMED="$work/confirmed" \
	"$work/zlyme-pak-spawn-testing" "$work/leader" "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok" \
	>"$work/pipe.out" 2>"$work/pipe.err" || true
[ ! -e "$work/confirmed" ] || fail "a failed acknowledgement pipe confirmed a launch"

echo "exec-ack ok"
