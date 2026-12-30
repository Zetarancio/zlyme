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
printf 'token=%s\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\ngovernor=play\n' \
	"$token" "$exe" "$rom" "$work/card" > "$work/meta"
native_launch_ok "$token" "$work/meta" "$exe" "$rom" || fail "a supported governor was rejected"
[ "${ZLYME_GOVERNOR:-}" = play ] || fail "the selected governor was not exported"
write_meta uuid-a 3 -
native_launch_ok "$token" "$work/meta" "$exe" "$rom" || fail "a launch without a governor was rejected"
[ -z "${ZLYME_GOVERNOR:-}" ] || fail "a previous governor survived a launch that did not select one (${ZLYME_GOVERNOR:-})"
printf 'token=%s\nexe=%s\nrom=%s\nvolume=uuid-a\ngeneration=3\nlibrary=%s\nrelative=Roms/GB/game.gb\nemulator=-\ngovernor=turbo\n' \
	"$token" "$exe" "$rom" "$work/card" > "$work/meta"
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "an unsupported governor was accepted"
fi
rm -f "$work/cores/sameboy_libretro.so"
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "a missing emulator core was accepted"
fi
printf 'not a record\n' > "$work/meta"
if native_launch_ok "$token" "$work/meta" "$exe" "$rom"; then
	fail "invalid metadata was accepted"
fi
mkdir -p "$work/Tools/RetroArch.pak" "$work/Tools/Settings.pak"
printf '#!/bin/sh\nexit 0\n' > "$work/Tools/RetroArch.pak/launch.sh"
printf '#!/bin/sh\nexit 0\n' > "$work/Tools/Settings.pak/launch.sh"
printf 'token=%s\nkind=tool\nexe=%s\n' "$token" "$work/Tools/RetroArch.pak/launch.sh" > "$work/meta"
ZLYME_TOOLS_ROOT="$work/Tools" native_launch_ok "$token" "$work/meta" "$work/Tools/RetroArch.pak/launch.sh" "" \
	|| fail "an allowed tool launch was rejected"
mkdir -p "$work/Tools/Music Player.pak"
printf '#!/bin/sh\nexit 0\n' > "$work/Tools/Music Player.pak/launch.sh"
printf 'token=%s\nkind=tool\nexe=%s\n' "$token" "$work/Tools/Music Player.pak/launch.sh" > "$work/meta"
ZLYME_TOOLS_ROOT="$work/Tools" native_launch_ok "$token" "$work/meta" "$work/Tools/Music Player.pak/launch.sh" "" \
	|| fail "Music Player was rejected as a tool launch"
# A PAK a person installed is a tool. A page of the shell, a nested folder
# and a linked PAK are not.
mkdir -p "$work/Tools/My Tool.pak/inner.pak" "$work/Tools/Overlays.pak"
ln -s "My Tool.pak" "$work/Tools/Linked.pak"
for pak in 'My Tool.pak' 'My Tool.pak/inner.pak' Overlays.pak; do
	printf '#!/bin/sh\nexit 0\n' > "$work/Tools/$pak/launch.sh"
done
printf 'token=%s\nkind=tool\nexe=%s\n' "$token" "$work/Tools/My Tool.pak/launch.sh" > "$work/meta"
ZLYME_TOOLS_ROOT="$work/Tools" native_launch_ok "$token" "$work/meta" "$work/Tools/My Tool.pak/launch.sh" "" \
	|| fail "an installed tool PAK was rejected"
for pak in 'My Tool.pak/inner.pak' Linked.pak Overlays.pak; do
	printf 'token=%s\nkind=tool\nexe=%s\n' "$token" "$work/Tools/$pak/launch.sh" > "$work/meta"
	if ZLYME_TOOLS_ROOT="$work/Tools" native_launch_ok "$token" "$work/meta" "$work/Tools/$pak/launch.sh" ""; then
		fail "$pak was accepted as a tool launch"
	fi
done
printf 'token=%s\nkind=tool\nexe=%s\n' "$token" "$work/Tools/Settings.pak/launch.sh" > "$work/meta"
if ZLYME_TOOLS_ROOT="$work/Tools" native_launch_ok "$token" "$work/meta" "$work/Tools/Settings.pak/launch.sh" ""; then
	fail "Settings was accepted as a tool launch"
fi
eval "$(sed -n '/^zlyme_before_pak()/,/^}/p' "$session")"
frontend=$front
exe=$work/Tools/RetroArch.pak/launch.sh
native_rom=
nt_kind=tool
ensure_compat_home() { return 0; }
ZLYME_TOOLS_ROOT="$work/Tools" zlyme_before_pak "$exe" "" \
	|| fail "an authorized tool was refused before the pak"
if ZLYME_TOOLS_ROOT="$work/Tools" zlyme_before_pak "$exe" "$rom"; then
	fail "a tool launch with a ROM was accepted"
fi
nt_kind=
native_rom=
if zlyme_before_pak "$work/GB.pak/launch.sh" ""; then
	fail "a game launch with no ROM was accepted"
fi
printf 'PICO native\nP8 fake08\nNDS dsperate\nMD picodrive\n' >> "$work/systems/emu-defaults.txt"
printf 'MD picodrive genesis_plus_gx\n' >> "$work/systems/emu-alts.txt"
mkdir -p "$work/paks/NDS.pak" "$work/paks/PICO.pak" "$work/paks/MD.pak" "$work/user-cores"
printf '%s\n' '# ra-run is not this launcher' 'exec start_dsperate "$1"' > "$work/paks/NDS.pak/launch.sh"
printf '%s\n' 'if [ "$ZLYME_EMU_CORE" = native ]; then exec pico8 "$1"; fi' > "$work/paks/PICO.pak/launch.sh"
printf '%s\n' 'exec ra-run -L "$CORES_PATH/${EMU_EXE}_libretro.so" "$1"' >> "$work/paks/PICO.pak/launch.sh"
printf '%s\n' 'exec ra-run -L "$CORES_PATH/${EMU_EXE}_libretro.so" "$1"' > "$work/paks/MD.pak/launch.sh"
export ZLYME_EMU_PAK_ROOT=$work/paks
export ZLYME_PICO_RUNTIME=$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh
printf '%s\n' "$work/pico-lib" > "$work/pico-libs"
export ZLYME_PICO_LIBRARIES=$work/pico-libs
if native_backend_ok PICO native; then
	fail "native PICO-8 was accepted without its runtime"
fi
mkdir -p "$work/pico-lib/Bios/PICO"
: > "$work/pico-lib/Bios/PICO/pico8_64"
: > "$work/pico-lib/Bios/PICO/pico8.dat"
native_backend_ok PICO native || fail "native PICO-8 was rejected when the runtime pair exists"
native_backend_ok NDS dsperate || fail "the standalone NDS launcher was rejected"
if native_backend_ok MD picodrive; then
	fail "a libretro core was accepted without its file"
fi
: > "$work/user-cores/picodrive_libretro.so"
export ZLYME_RA_USER_CORES=$work/user-cores
native_backend_ok MD picodrive || fail "a user core was not preferred"
mkdir -p "$work/bin"
cat > "$work/bin/retroarch" << EOF
#!/bin/sh
printf '%s\n' "\$*" > "$work/ra-argv"
exit 0
EOF
chmod +x "$work/bin/retroarch"
export PATH="$work/bin:$PATH"
export XDG_CONFIG_HOME=$work/cfg
export ZLYME_EMU_CORE=picodrive
export ZLYME_RA_SYSTEM_CORES=$work/cores
export ZLYME_RA_MINUI=$work/minui.cfg
cat > "$work/bin/zlyme-ra-policy" << 'EOF'
#!/bin/sh
printf '%s\n' 'video_fullscreen = "true"'
EOF
chmod +x "$work/bin/zlyme-ra-policy"
export ZLYME_RA_POLICY=$work/bin/zlyme-ra-policy
# The production script resolves -L before exec. A missing system core
# falls through to the request; the user core is selected first.
if ! ZLYME_INPUT_SYS=$work/empty-sys ZLYME_UDEV_DATA=$work/empty-udev \
	sh "$ROOT/package/system/zlyme-session/ra-run.sh" -L "$work/cores/missing_libretro.so" "$rom" \
	> "$work/ra-out" 2>"$work/ra-err"; then
	echo "ra-run failed: $(cat "$work/ra-err")" >&2
	fail "ra-run did not reach the stub retroarch"
fi
grep -F "$work/user-cores/picodrive_libretro.so" "$work/ra-argv" >/dev/null \
	|| fail "ra-run did not pass the user core ($(cat "$work/ra-argv"))"
unset ZLYME_RA_USER_CORES
mkdir -p "$work/cfg/retroarch/cores"
: > "$work/cfg/retroarch/cores/picodrive_libretro.so"
rm -f "$work/cores/picodrive_libretro.so"
native_backend_ok MD picodrive || fail "the default writable core directory was ignored"
if ! ZLYME_INPUT_SYS=$work/empty-sys ZLYME_UDEV_DATA=$work/empty-udev \
	sh "$ROOT/package/system/zlyme-session/ra-run.sh" -L "$work/cores/missing_libretro.so" "$rom" \
	> "$work/ra-out" 2>"$work/ra-err"; then
	echo "ra-run failed: $(cat "$work/ra-err")" >&2
	fail "ra-run did not use the default writable directory"
fi
grep -F "$work/cfg/retroarch/cores/picodrive_libretro.so" "$work/ra-argv" >/dev/null \
	|| fail "ra-run did not pass the default writable core ($(cat "$work/ra-argv"))"
native_clear_request "$work/launch"
if [ -e "$work/launch" ] || [ -e "$work/launch.meta" ]; then
	fail "clearing a request left a file"
fi
echo "native launch ok"
