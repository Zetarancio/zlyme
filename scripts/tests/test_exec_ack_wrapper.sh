#!/bin/sh
# Real launch wrapper, BIOS lock, acknowledgement helper and emulator exec.
# The shell is BusyBox ash 1.38 from the same source as the target.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "exec-ack-wrapper: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}
BB=${ZLYME_TEST_BUSYBOX:-/tmp/zlyme-bb-host/busybox}
[ -x "$BB" ] || fail "BusyBox ash 1.38 is required at $BB"
"$BB" | head -n 1 | grep -q 'BusyBox v1.38' || fail "the test BusyBox is not 1.38"

"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-pak-spawn" \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin-ack" \
	"$ROOT/package/system/zlyme-session/zlyme-exec-ack.c"
mkdir -p "$work/bin" "$work/card/Roms/Game Boy Advance (GBA)" "$work/card/Bios/GBA" \
	"$work/run" "$work/home" "$work/cores" "$work/cfg"
cp "$work/bin-ack" "$work/bin/zlyme-exec-ack"
printf 'rom\n' > "$work/card/Roms/Game Boy Advance (GBA)/game.gba"
printf 'bios\n' > "$work/card/Bios/GBA/gba_bios.bin"
printf '%s\n' "$work/card" > "$work/libs"
printf 'core\n' > "$work/cores/gpsp_libretro.so"

cat > "$work/emu.c" << 'EOF'
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>
int main(void) {
	const char *mark = getenv("EMU_MARK");
	const char *ack = getenv("ZLYME_EXEC_ACK_FD");
	const char *lock = getenv("BIOS_LOCK_SEEN");
	if (ack != 0 && ack[0] != 0) {
		int n = atoi(ack);
		if (n >= 0)
			write(n, "emu-should-not-see-ack\n", 23);
	}
	if (lock != 0 && lock[0] != 0) {
		int fd = open(lock, O_CREAT | O_WRONLY | O_TRUNC, 0644);
		if (fd >= 0) {
			write(fd, "ran\n", 4);
			close(fd);
		}
	}
	if (mark != 0 && mark[0] != 0) {
		int fd = open(mark, O_CREAT | O_WRONLY | O_TRUNC, 0644);
		if (fd >= 0) {
			write(fd, "ran\n", 4);
			close(fd);
		}
	}
	if (getenv("EMU_RAPID") != 0)
		return 0;
	sleep(1);
	return 0;
}
EOF
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/retroarch" "$work/emu.c"

cat > "$work/bin/zlyme-ra-policy" << 'EOF'
#!/bin/sh
printf '%s\n' 'video_fullscreen = "true"'
EOF
cat > "$work/bin/ra-run" << EOF
#!$BB ash
exec "$BB" ash "$ROOT/package/system/zlyme-session/ra-run.sh" "\$@"
EOF
cat > "$work/launch.sh" << EOF
#!$BB ash
ROM="\$1"
ZLYME_LAUNCH_PREP_SH="$ROOT/package/system/zlyme-session/launch-prep.sh"
. "\$ZLYME_LAUNCH_PREP_SH" || exit 1
mkdir -p "\$BIOS_PATH/GBA" "\$SAVES_PATH/GBA"
HOME="\$USERDATA_PATH"
cd "\$HOME"
exec ra-run -L "\$CORES_PATH/gpsp_libretro.so" "\$ROM"
EOF
chmod 0755 "$work/bin/zlyme-ra-policy" "$work/bin/ra-run" "$work/launch.sh" \
	"$work/bin/zlyme-exec-ack" "$work/bin/retroarch"

export PATH="$work/bin:$PATH"
export ZLYME_LIBRARY_SH="$ROOT/package/system/zlyme-session/zlyme-library.sh"
export ZLYME_LIBRARIES_FILE="$work/libs"
export ZLYME_RUN_DIR="$work/run"
export ZLYME_BIOS_PY="$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py"
export ZLYME_RA_POLICY="$work/bin/zlyme-ra-policy"
export ZLYME_RA_MINUI="$work/minui-ra.cfg"
export USERDATA_PATH="$work/home"
export XDG_CONFIG_HOME="$work/cfg"
export CORES_PATH="$work/cores"
export ZLYME_INPUT_SYS="$work/no-input"
export ZLYME_UDEV_DATA="$work/no-udev"
export ZLYME_SESSION_FRONTEND=zlyme-ui
mkdir -p "$work/no-input" "$work/no-udev" "$work/cfg/retroarch"

pending() {
	printf 'zlyme-exec 1\nattempt=%s\nvolume=%s\nrelative=%s\ntag=%s\nemulator=%s\nend\n' \
		"$1" "$2" "$3" GBA gpsp > "$work/pending"
}

run_wrapper() {
	name=$1
	shift
	rm -f "$work/leader" "$work/mark" "$work/confirmed"
	spawn_rc=0
	# Live native sessions hold the generation lock on descriptor 6.
	# That used to place the acknowledgement pipe on descriptor 9.
	(
		exec 6>>"$work/generation.lock"
		EMU_MARK="$work/mark" BIOS_LOCK_SEEN="$work/emu-ran" \
			ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" \
			ZLYME_EXEC_CONFIRMED="$work/confirmed" \
			"$work/zlyme-pak-spawn" "$work/leader" "$BB" ash -c \
			'. "$0" || exit 126
exec_pak "$1" "$2"' \
			"$ROOT/package/system/zlyme-session/pak-launch.sh" \
			"$work/launch.sh" "$work/card/Roms/Game Boy Advance (GBA)/game.gba"
	) >"$work/$name.out" 2>"$work/$name.err" || spawn_rc=$?
}

pending aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa uuid-gba "Roms/Game Boy Advance (GBA)/game.gba"
run_wrapper started
[ "$spawn_rc" -eq 0 ] || fail "the real wrapper did not exit 0 ($spawn_rc) $(cat "$work/started.err")"
[ -f "$work/mark" ] || fail "the emulator image did not run ($(cat "$work/started.err"))"
[ -f "$work/confirmed" ] || fail "the real wrapper did not confirm the emulator ($(cat "$work/started.err"))"
[ ! -e "$work/pending" ] || fail "the pending receipt survived confirmation"
if [ -f "$work/run/bios.lock" ] && grep -F retroarch "$work/run/bios.lock" >/dev/null; then
	fail "the acknowledgement path was written into the BIOS lock"
fi
if [ -f "$work/run/bios.lock" ] && grep -F 'emu-should-not-see-ack' "$work/run/bios.lock" >/dev/null; then
	fail "the emulator inherited the acknowledgement pipe"
fi

# Recents consume the genuine confirmation. Do not synthesize a receipt.
cat > "$work/consume.cpp" << 'EOF'
#include "recents.h"
#include <iostream>
int main(int argc, char** argv) {
    if (argc != 3)
        return 2;
    zlyme::consume_launch_receipt(argv[1], argv[2]);
    const zlyme::RecentsFile file = zlyme::load_recents(argv[1]);
    if (file.status != zlyme::RecentsStatus::Ready || file.rows.empty())
        return 1;
    std::cout << file.rows.front().relative << '\n' << file.rows.front().attempt << '\n';
    return 0;
}
EOF
c++ -std=c++17 -Wall -Wextra -Werror -I"$ROOT/package/system/zlyme-ui/src" \
	-o "$work/consume" "$work/consume.cpp" \
	"$ROOT/package/system/zlyme-ui/src/recents.cpp" \
	"$ROOT/package/system/zlyme-ui/src/text_store.cpp" \
	"$ROOT/package/system/zlyme-ui/src/prefs.cpp"
"$work/consume" "$work/recents.tsv" "$work/confirmed" > "$work/recents.out" \
	|| fail "the genuine confirmation was not consumed"
grep -F 'Roms/Game Boy Advance (GBA)/game.gba' "$work/recents.out" >/dev/null \
	|| fail "Recents did not keep the confirmed relative path"
grep -F aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa "$work/recents.out" >/dev/null \
	|| fail "Recents did not keep the confirmed attempt"
[ -f "$work/recents.tsv" ] || fail "Recents were not persisted"
[ ! -e "$work/confirmed" ] || fail "the confirmed receipt was not consumed"

# Repeat launch of the same game keeps one newest row.
pending bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb uuid-gba "Roms/Game Boy Advance (GBA)/game.gba"
run_wrapper repeat
[ -f "$work/confirmed" ] || fail "the repeat launch was not confirmed"
"$work/consume" "$work/recents.tsv" "$work/confirmed" > "$work/recents2.out" \
	|| fail "the repeat confirmation was not consumed"
grep -F bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb "$work/recents2.out" >/dev/null \
	|| fail "the repeat launch did not become the newest Recents row"

# Failed exec still launches the helper path and does not confirm.
rm -f "$work/bin/retroarch" "$work/mark" "$work/confirmed"
pending cccccccccccccccccccccccccccccccc uuid-gba "Roms/Game Boy Advance (GBA)/game.gba"
run_wrapper missing
[ "$spawn_rc" -eq 127 ] || fail "a missing emulator did not fail exec ($spawn_rc)"
[ ! -e "$work/confirmed" ] || fail "a missing emulator was confirmed"
[ -f "$work/pending" ] || fail "a failed exec removed the pending receipt"

# Restore the emulator. A rapid exit is not confirmation unless the
# still-running image was observed.
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/retroarch" "$work/emu.c"
pending dddddddddddddddddddddddddddddddd uuid-gba "Roms/Game Boy Advance (GBA)/game.gba"
EMU_RAPID=1
export EMU_RAPID
run_wrapper rapid
unset EMU_RAPID
[ -f "$work/mark" ] || fail "the rapid emulator did not run"
if [ -e "$work/confirmed" ]; then
	grep -F dddddddddddddddddddddddddddddddd "$work/confirmed" >/dev/null \
		|| fail "a rapid confirmation used the wrong attempt"
fi

# Wrapper failure before exec must not confirm.
cat > "$work/launch-fail.sh" << EOF
#!$BB ash
exit 3
EOF
chmod 0755 "$work/launch-fail.sh"
rm -f "$work/confirmed" "$work/mark"
pending eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee uuid-gba "Roms/Game Boy Advance (GBA)/game.gba"
(
	exec 6>>"$work/generation.lock"
	ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" \
		ZLYME_EXEC_CONFIRMED="$work/confirmed" \
		"$work/zlyme-pak-spawn" "$work/leader" "$BB" ash -c \
		'. "$0" || exit 126
exec_pak "$1" "$2"' \
		"$ROOT/package/system/zlyme-session/pak-launch.sh" \
		"$work/launch-fail.sh" ""
) >/dev/null 2>"$work/fail.err" || true
[ ! -e "$work/confirmed" ] || fail "a wrapper exit was confirmed"

echo "exec-ack-wrapper ok"
