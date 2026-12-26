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
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>
int main(void) {
	const char *mark = getenv("EMU_MARK");
	if (mark != 0 && mark[0] != 0) {
		int fd = open(mark, O_CREAT | O_WRONLY | O_TRUNC, 0644);
		if (fd >= 0) {
			write(fd, "ran\n", 4);
			close(fd);
		}
	}
	sleep(1);
	return 0;
}
EOF
cat > "$work/emu-abort.c" << 'EOF'
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>
int main(void) {
	const char *mark = getenv("EMU_MARK");
	if (mark != 0 && mark[0] != 0) {
		int fd = open(mark, O_CREAT | O_WRONLY | O_TRUNC, 0644);
		if (fd >= 0) {
			write(fd, "ran\n", 4);
			close(fd);
		}
	}
	sleep(1);
	abort();
}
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
	rm -f "$work/leader" "$work/mark"
	spawn_rc=0
	EMU_MARK="$work/mark" ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" \
		ZLYME_EXEC_CONFIRMED="$work/confirmed" \
		"$work/zlyme-pak-spawn" "$work/leader" "$@" >"$work/$name.out" 2>"$work/$name.err" || spawn_rc=$?
}

rm -f "$work/confirmed"
pending aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa uuid-a "Roms/GB/Alpha.gb"
run_spawn rejected sh -c 'exit 3'
[ "$spawn_rc" -eq 3 ] || fail "a shell exit was rewritten ($spawn_rc)"
[ ! -e "$work/confirmed" ] || fail "a shell that never exec'd the emulator was confirmed"
[ ! -e "$work/mark" ] || fail "the shell exit looked like the emulator"
[ -f "$work/pending" ] || fail "a rejected launch removed the pending receipt"

pending bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb uuid-a "Roms/GB/Alpha.gb"
run_spawn missing "$work/bin/zlyme-exec-ack" "$work/missing-emulator"
[ "$spawn_rc" -eq 127 ] || fail "a missing emulator did not fail exec ($spawn_rc)"
[ ! -e "$work/confirmed" ] || fail "a missing emulator was confirmed"
[ ! -e "$work/mark" ] || fail "a missing emulator still ran"

pending cccccccccccccccccccccccccccccccc uuid-a "Roms/GB/Alpha.gb"
run_spawn wrapper sh -c 'printf W >&"$ZLYME_EXEC_ACK_FD"; exit 0'
[ "$spawn_rc" -eq 0 ] || fail "a wrapper exit became an exec failure ($spawn_rc)"
[ ! -e "$work/confirmed" ] || fail "a wrapper exit was confirmed"

rm -f "$work/confirmed"
pending dddddddddddddddddddddddddddddddd uuid-a "Roms/GB/Alpha.gb"
run_spawn started "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
[ "$spawn_rc" -eq 0 ] || fail "a started emulator did not exit 0 ($spawn_rc)"
[ -f "$work/mark" ] || fail "the emulator image did not run"
[ -f "$work/confirmed" ] || fail "a started emulator was not confirmed"
grep -F 'attempt=dddddddddddddddddddddddddddddddd' "$work/confirmed" >/dev/null || fail "the confirmed receipt is not the attempt"
[ ! -e "$work/pending" ] || fail "the pending file survived confirmation"

cat > "$work/show-ackfd.sh" << EOF
#!/bin/sh
printf '%s\n' "\$ZLYME_EXEC_ACK_FD" > "$work/ackfd"
exec 9>>"$work/bios.lock"
exec "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
EOF
chmod 0755 "$work/show-ackfd.sh"
rm -f "$work/confirmed" "$work/ackfd" "$work/bios.lock"
pending 33333333333333333333333333333333 uuid-a "Roms/GB/Alpha.gb"
run_spawn lowfd "$work/show-ackfd.sh"
[ "$spawn_rc" -eq 0 ] || fail "a BIOS-lock redirect blocked the emulator ($spawn_rc)"
[ -f "$work/confirmed" ] || fail "opening fd 9 for the BIOS lock lost the acknowledgement"
ackfd=$(cat "$work/ackfd")
[ "$ackfd" -ge 10 ] || fail "the acknowledgement pipe stayed on a launch-script descriptor ($ackfd)"
[ ! -s "$work/bios.lock" ] || fail "the acknowledgement path was written into the BIOS lock"

printf 'keep-regular\n' > "$work/regular"
rm -f "$work/confirmed" "$work/mark"
pending 44444444444444444444444444444444 uuid-a "Roms/GB/Alpha.gb"
ZLYME_EXEC_ACK_FD=9
export ZLYME_EXEC_ACK_FD
exec 9>>"$work/regular"
EMU_MARK="$work/mark" "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok" || true
exec 9>&-
unset ZLYME_EXEC_ACK_FD
[ -f "$work/mark" ] || fail "a regular acknowledgement descriptor blocked the emulator"
grep -F keep-regular "$work/regular" >/dev/null || fail "the regular file lost its original bytes"
if grep -F "$work/bin/emu-ok" "$work/regular" >/dev/null; then
	fail "the acknowledgement helper wrote its path into a regular file"
fi

# Occupied descriptors above 9 must stay intact. The acknowledgement pipe
# takes another free descriptor.
exec 10>>"$work/fd10"
exec 11>>"$work/fd11"
rm -f "$work/confirmed" "$work/ackfd"
pending 55555555555555555555555555555555 uuid-a "Roms/GB/Alpha.gb"
run_spawn occupied "$work/show-ackfd.sh"
exec 10>&-
exec 11>&-
[ "$spawn_rc" -eq 0 ] || fail "occupied descriptors blocked the emulator ($spawn_rc)"
[ -f "$work/confirmed" ] || fail "occupied descriptors lost the acknowledgement"
ackfd=$(cat "$work/ackfd")
[ "$ackfd" -ge 12 ] || fail "the acknowledgement pipe reused an occupied descriptor ($ackfd)"

# If no descriptor above 9 is available, accounting is disabled and the
# emulator still starts.
rm -f "$work/confirmed" "$work/mark"
pending 66666666666666666666666666666666 uuid-a "Roms/GB/Alpha.gb"
limit_rc=0
(
	ulimit -n 10
	EMU_MARK="$work/mark" ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" \
		ZLYME_EXEC_CONFIRMED="$work/confirmed" \
		"$work/zlyme-pak-spawn" "$work/leader" "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
) || limit_rc=$?
[ "$limit_rc" -eq 0 ] || fail "descriptor exhaustion blocked the emulator ($limit_rc)"
[ -f "$work/mark" ] || fail "the emulator did not run after acknowledgement allocation failed"
[ ! -e "$work/confirmed" ] || fail "a launch without an acknowledgement descriptor was confirmed"

rm -f "$work/confirmed"
pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee uuid-a "Roms/GB/Alpha.gb"
run_spawn crashed "$work/bin/zlyme-exec-ack" "$work/bin/emu-abort"
[ "$spawn_rc" -ne 0 ] || fail "an aborting emulator looked successful"
[ -f "$work/mark" ] || fail "the aborting emulator did not run"
[ -f "$work/confirmed" ] || fail "an emulator that aborted after exec was not confirmed"
grep -F 'attempt=eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee' "$work/confirmed" >/dev/null || fail "the abort receipt is the wrong attempt"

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

rm -f "$work/confirmed" "$work/pending"
printf 'other\n' > "$work/elsewhere"
ln -sf "$work/elsewhere" "$work/confirmed"
pending 22222222222222222222222222222222 uuid-a "Roms/GB/Alpha.gb"
run_spawn confirmed-link "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
[ -f "$work/confirmed" ] && [ ! -L "$work/confirmed" ] || fail "confirmation followed or kept a replaced confirmed path"
grep -F 'attempt=22222222222222222222222222222222' "$work/confirmed" >/dev/null || fail "the confirmed receipt is not the pending inode"

rm -f "$work/confirmed"
pending 0123456789abcdef0123456789abcdef uuid-a "Roms/GB/Alpha.gb"
run_spawn killed "$work/bin/die-before"
[ ! -e "$work/confirmed" ] || fail "death before exec was confirmed"
[ -f "$work/pending" ] || fail "death before exec removed the pending receipt"

rm -f "$work/confirmed" "$work/pending"
pending 11111111111111111111111111111111 uuid-a "Roms/GB/Alpha.gb"
rm -f "$work/mark"
pipe_rc=0
EMU_MARK="$work/mark" ZLYME_TEST_ACK_PIPE_FAIL=1 ZLYME_EXEC_ACK=1 \
	ZLYME_EXEC_PENDING="$work/pending" ZLYME_EXEC_CONFIRMED="$work/confirmed" \
	"$work/zlyme-pak-spawn-testing" "$work/leader" "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok" \
	>"$work/pipe.out" 2>"$work/pipe.err" || pipe_rc=$?
[ "$pipe_rc" -eq 0 ] || fail "a failed acknowledgement pipe blocked the emulator ($pipe_rc)"
[ -f "$work/mark" ] || fail "the emulator did not run when acknowledgement setup failed"
[ ! -e "$work/confirmed" ] || fail "a failed acknowledgement pipe confirmed a launch"

echo "exec-ack ok"
