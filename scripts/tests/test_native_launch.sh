#!/bin/sh
# Native launch authorization. The session lock starts the real script.
# The identity checks run the installed helper. No card is mounted.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-launch: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc -Wall -Wextra -Werror -o "$work/zlyme-session" \
	"$ROOT/package/system/zlyme-session/session-lock.c"
session=$ROOT/package/system/zlyme-session/zlyme-session
check=$ROOT/package/system/zlyme-session/native-launch.sh
mounts=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh

front=$work/zlyme-ui
cat > "$front" << EOF
#!/bin/sh
printf '%s\n' "\$0" "\$@" > "$work/argv"
exit 0
EOF
chmod +x "$front"
printf '125\n' > "$work/latch"
mkdir -p "$work/probe"
if ZLYME_SESSION_SCRIPT=$session \
	ZLYME_SESSION_LOCK=$work/lock \
	ZLYME_PAK_CLEANUP_FAILED=$work/latch \
	ZLYME_SESSION_OWNER=$work/owner \
	ZLYME_UI_SESSION=1 \
	ZLYME_FRONTEND=$front \
	ZLYME_SESSION_PROBE=1 \
	ZLYME_SESSION_ROOT=$work/probe \
	ZLYME_ARGV_LOG=$work/argv \
	"$work/zlyme-session"; then
	:
fi
if [ -s "$work/argv" ]; then
	fail "the cleanup latch started the frontend"
fi
rm -f "$work/latch" "$work/owner" "$work/argv"
ZLYME_SESSION_SCRIPT=$session \
	ZLYME_SESSION_LOCK=$work/lock \
	ZLYME_PAK_CLEANUP_FAILED=$work/latch \
	ZLYME_SESSION_OWNER=$work/owner \
	ZLYME_UI_SESSION=1 \
	ZLYME_FRONTEND=$front \
	ZLYME_SESSION_PROBE=1 \
	ZLYME_SESSION_ROOT=$work/probe \
	ZLYME_ARGV_LOG=$work/argv \
	"$work/zlyme-session" || fail "the session lock did not run the shell"
grep -q -- '--shell' "$work/argv" || fail "the locked session did not pass --shell"

# shellcheck disable=SC1090
. "$check"
mkdir -p "$work/run" "$work/card/Roms/GB" "$work/cores" "$work/systems" "$work/bin"
printf 'game\n' > "$work/card/Roms/GB/game.gb"
printf '/dev/card %s ext4 rw 0 0\n' "$work/card" > "$work/mounts"
printf '%s\n' "$work/card" > "$work/run/libraries"
printf '%s\tuuid-a\n' "$work/card" > "$work/run/library-volumes"
printf '3\n' > "$work/run/bios-generation"
printf 'GB gambatte\n' > "$work/systems/emu-defaults.txt"
printf 'GB gambatte sameboy\n' > "$work/systems/emu-alts.txt"
: > "$work/cores/gambatte_libretro.so"
cat > "$work/bin/blkid" << 'EOF'
#!/bin/sh
case "$1" in
	*/card-node) printf '%s\n' '/dev/card: UUID="uuid-a"' ;;
	*) printf '%s\n' '/dev/other: UUID="other"' ;;
esac
EOF
chmod +x "$work/bin/blkid"
export PATH="$work/bin:$PATH"
export ZLYME_STORAGE_MOUNTS=$work/mounts
export ZLYME_MOUNTS_LIB=$mounts
export ZLYME_BIOS_GENERATION=$work/run/bios-generation
export ZLYME_LIBRARIES_FILE=$work/run/libraries
export ZLYME_LIBRARY_VOLUMES=$work/run/library-volumes
export ZLYME_SYSTEMS_DIR=$work/systems
export ZLYME_CORES_PATH=$work/cores
export TMPDIR=$work

# The mount table names the directory. blkid sees the source node.
mkdir -p "$work/dev"
: > "$work/dev/card-node"
printf '%s %s ext4 rw 0 0\n' "$work/dev/card-node" "$work/card" > "$work/mounts"

token=0123456789abcdef0123456789abcdef
exe=$work/GB.pak/launch.sh
mkdir -p "$work/GB.pak"
printf '#!/bin/sh\nexit 0\n' > "$exe"
rom=$work/card/Roms/GB/game.gb
write_meta() {
	printf 'token=%s\nexe=%s\nrom=%s\nvolume=%s\ngeneration=%s\nlibrary=%s\nrelative=%s\nemulator=%s\n' \
		"$token" "$exe" "$rom" "$1" "$2" "$work/card" "Roms/GB/game.gb" "$3" > "$work/meta"
}

write_meta uuid-a 3 -
native_launch_ok "$token" "$work/meta" "$exe" "$rom" || fail "a unique mounted volume was rejected"
write_meta uuid-a 9 -
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "a stale generation was accepted"
fi
printf '%s\tuuid-a\n%s\tuuid-a\n' "$work/card" "$work/other" > "$work/run/library-volumes"
mkdir -p "$work/other"
write_meta uuid-a 3 -
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "a duplicated UUID was accepted"
fi
printf '%s\tuuid-a\n' "$work/card" > "$work/run/library-volumes"
write_meta other 3 -
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "a replaced card UUID was accepted"
fi
printf 'token=%s\ntoken=%s\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\n' \
	"$token" "$token" "$exe" "$rom" "$work/card" > "$work/meta"
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "a duplicate metadata field was accepted"
fi
write_meta uuid-a 3 sameboy
: > "$work/cores/sameboy_libretro.so"
native_launch_ok "$token" "$work/meta" "$exe" "$rom" || fail "an installed alternative was rejected"
[ "${ZLYME_LAUNCH_EMU:-}" = sameboy ] || fail "the selected emulator was not exported"
rm -f "$work/cores/sameboy_libretro.so"
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "a missing emulator core was accepted"
fi
printf 'not a record\n' > "$work/meta"
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "invalid metadata was accepted"
fi
native_clear_request "$work/launch"
if [ -e "$work/launch" ] || [ -e "$work/launch.meta" ]; then
	fail "clearing a request left a file"
fi
echo "native launch ok"
