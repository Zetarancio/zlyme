#!/bin/sh
# Standalone launchers must name the emulator image the same way ra-run does.
# Without that acknowledgement, a confirmed Recents receipt is never published.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "standalone-exec-ack: $*" >&2; exit 1; }
helper=$ROOT/package/system/zlyme-session/exec-emulator.sh
[ -r "$helper" ] || fail "exec helper is missing"
grep -q 'zlyme-exec-ack' "$helper" || fail "exec helper does not name the emulator"

check_launcher() {
	file=$1
	needle=$2
	grep -q 'exec-emulator.sh' "$file" || fail "$file does not load the exec helper"
	grep -q "$needle" "$file" || fail "$file no longer starts $needle"
}

check_launcher "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh" 'PPSSPPSDL'
check_launcher "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DC.pak/launch.sh" 'flycast'
check_launcher "$ROOT/package/system/zlyme-emu-paks/paks/Emus/OPENBOR.pak/launch.sh" 'OpenBOR'
check_launcher "$ROOT/package/system/zlyme-emu-paks/paks/Emus/SCUMMVM.pak/launch.sh" 'scummvm'
check_launcher "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DAPHNE.pak/launch.sh" 'hypseus'
check_launcher "$ROOT/package/system/zlyme-emu-paks/paks/Emus/DOOM.pak/launch.sh" 'gzdoom'
grep -q 'exec zlyme-weston-run wine' \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/WINE.pak/launch.sh" \
	|| fail "WINE no longer starts the Weston supervisor"
if grep -q 'exec-emulator.sh' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/WINE.pak/launch.sh"; then
	fail "WINE names the Weston supervisor script"
fi
check_launcher "$ROOT/package/emulators/dsperate/start_dsperate.sh" 'dsperate'
check_launcher "$ROOT/package/emulators/pico8/start_pico8.sh" 'zlyme_exec_emulator "$@"'
check_launcher "$ROOT/package/emulators/aethersx2/start_aethersx2.sh" 'zlyme_exec_emulator "$BIN"'
grep -q 'exec pico8' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/P8.pak/launch.sh" \
	|| fail "P8 native no longer execs the pico8 wrapper"
grep -q 'exec pico8' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PICO.pak/launch.sh" \
	|| fail "PICO native no longer execs the pico8 wrapper"
if grep -q 'zlyme-pico-bbs' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PICO.pak/launch.sh"; then
	fail "PICO native still keeps the shell for BBS indexing"
fi
grep -q 'launch_is_pico' "$ROOT/package/system/zlyme-session/pak-launch.sh" \
	|| fail "pak-launch no longer indexes PICO titles after the pak returns"
if grep -q 'zlyme_exec_emulator pico8' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/P8.pak/launch.sh"; then
	fail "P8 native names the pico8 wrapper script"
fi
grep -q 'exec-emulator.sh' "$ROOT/package/system/zlyme-session/ra-run.sh" \
	|| fail "ra-run does not load the shared exec helper"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-pak-spawn" \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-exec-ack" \
	"$ROOT/package/system/zlyme-session/zlyme-exec-ack.c"
mkdir -p "$work/bin" "$work/run"
cp "$work/zlyme-exec-ack" "$work/bin/zlyme-exec-ack"
cat > "$work/emu.c" << 'EOF'
#include <unistd.h>
int main(void) {
	sleep(1);
	return 0;
}
EOF
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/PPSSPPSDL" "$work/emu.c"
cat > "$work/launch.sh" << EOF
#!/bin/sh
ZLYME_EXEC_EMULATOR_SH=$helper
. "\$ZLYME_EXEC_EMULATOR_SH"
zlyme_exec_emulator "$work/bin/PPSSPPSDL"
EOF
chmod 0755 "$work/launch.sh"
PATH="$work/bin:$PATH" \
	ZLYME_EXEC_ACK=1 \
	ZLYME_EXEC_PENDING="$work/run/exec-pending" \
	ZLYME_EXEC_CONFIRMED="$work/run/exec-confirmed" \
	sh -c 'printf "%s\n" "zlyme-exec 1" "attempt=0123456789abcdef0123456789abcdef" "volume=vol" "relative=Roms/PSP/game.iso" "tag=PSP" "emulator=-" "end" > "$1"' \
	_ "$work/run/exec-pending"
# The spawn helper is the waiter. A standalone exec that never names the
# image leaves exec-confirmed absent.
PATH="$work/bin:$PATH" \
	ZLYME_EXEC_ACK=1 \
	ZLYME_EXEC_PENDING="$work/run/exec-pending" \
	ZLYME_EXEC_CONFIRMED="$work/run/exec-confirmed" \
	"$work/zlyme-pak-spawn" "$work/leader" "$work/launch.sh" || fail "standalone spawn failed"
[ -f "$work/run/exec-confirmed" ] || fail "standalone exec did not confirm the receipt"

# P8 native execs the pico8 wrapper. The wrapper must name pico8_64.
# Naming the wrapper script closes the acknowledgement first.
cat > "$work/pico8_64.c" << 'EOF'
#include <unistd.h>
int main(void) {
	sleep(1);
	return 0;
}
EOF
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/bin/pico8_64" "$work/pico8_64.c"
cat > "$work/bin/pico8" << EOF
#!/bin/sh
set -- "$work/bin/pico8_64"
ZLYME_EXEC_EMULATOR_SH=$helper
. "\$ZLYME_EXEC_EMULATOR_SH"
zlyme_exec_emulator "\$@"
exec "\$@"
EOF
chmod 0755 "$work/bin/pico8"
cat > "$work/p8-launch.sh" << 'EOF'
#!/bin/sh
exec pico8 "$1"
EOF
chmod 0755 "$work/p8-launch.sh"
rm -f "$work/run/exec-pending" "$work/run/exec-confirmed"
sh -c 'printf "%s\n" "zlyme-exec 1" "attempt=0123456789abcdef0123456789abcdef" "volume=vol" "relative=Roms/P8/game.p8" "tag=P8" "emulator=-" "end" > "$1"' \
	_ "$work/run/exec-pending"
PATH="$work/bin:$PATH" \
	ZLYME_EXEC_ACK=1 \
	ZLYME_EXEC_PENDING="$work/run/exec-pending" \
	ZLYME_EXEC_CONFIRMED="$work/run/exec-confirmed" \
	"$work/zlyme-pak-spawn" "$work/leader" "$work/p8-launch.sh" game.p8 || fail "P8 native spawn failed"
[ -f "$work/run/exec-confirmed" ] || fail "P8 native wrapper did not confirm pico8_64"

# Native PICO-8 uses the same wrapper exec. Recents can name pico8_64.
cat > "$work/pico-launch.sh" << 'EOF'
#!/bin/sh
exec pico8 "$1"
EOF
chmod 0755 "$work/pico-launch.sh"
rm -f "$work/run/exec-pending" "$work/run/exec-confirmed"
sh -c 'printf "%s\n" "zlyme-exec 1" "attempt=0123456789abcdef0123456789abcdef" "volume=vol" "relative=Roms/PICO/game.p8" "tag=PICO" "emulator=-" "end" > "$1"' \
	_ "$work/run/exec-pending"
PATH="$work/bin:$PATH" \
	ZLYME_EXEC_ACK=1 \
	ZLYME_EXEC_PENDING="$work/run/exec-pending" \
	ZLYME_EXEC_CONFIRMED="$work/run/exec-confirmed" \
	"$work/zlyme-pak-spawn" "$work/leader" "$work/pico-launch.sh" game.p8 || fail "PICO native spawn failed"
[ -f "$work/run/exec-confirmed" ] || fail "PICO native wrapper did not confirm pico8_64"

# Naming the wrapper script must not confirm. The later binary name never
# reaches the waiter after that first acknowledgement closes.
cat > "$work/p8-named-wrapper.sh" << EOF
#!/bin/sh
ZLYME_EXEC_EMULATOR_SH=$helper
. "\$ZLYME_EXEC_EMULATOR_SH"
zlyme_exec_emulator pico8 "\$1"
exec pico8 "\$1"
EOF
chmod 0755 "$work/p8-named-wrapper.sh"
rm -f "$work/run/exec-pending" "$work/run/exec-confirmed"
sh -c 'printf "%s\n" "zlyme-exec 1" "attempt=0123456789abcdef0123456789abcdef" "volume=vol" "relative=Roms/P8/game.p8" "tag=P8" "emulator=-" "end" > "$1"' \
	_ "$work/run/exec-pending"
PATH="$work/bin:$PATH" \
	ZLYME_EXEC_ACK=1 \
	ZLYME_EXEC_PENDING="$work/run/exec-pending" \
	ZLYME_EXEC_CONFIRMED="$work/run/exec-confirmed" \
	"$work/zlyme-pak-spawn" "$work/leader" "$work/p8-named-wrapper.sh" game.p8 || fail "named P8 wrapper spawn failed"
if [ -f "$work/run/exec-confirmed" ]; then
	fail "naming the pico8 wrapper confirmed Recents"
fi
echo "standalone-exec-ack ok"
