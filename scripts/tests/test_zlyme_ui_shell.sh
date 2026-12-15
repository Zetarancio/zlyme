#!/bin/sh
# Host core of the native shell. It does not start SDL or a service.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
src=$ROOT/package/system/zlyme-ui/src
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -c -o "$work/model.o" "$src/shell_model.cpp"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/shell" \
	"$src/shell_test.cpp" "$src/tool_parse.cpp" "$work/model.o"
"$work/shell"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/launch" "$src/launch_record.cpp" "$src/launch_record_test.cpp"
"$work/launch"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/prefs" "$src/prefs.cpp" "$src/prefs_test.cpp"
"$work/prefs"
# An explicit ZLYME_LAUNCH_EMU wins over the legacy path-keyed file.
printf 'rom\tGB\tRoms/GB/One.gb\t\tgambatte\n' > "$work/legacy-prefs.txt"
(
	# shellcheck disable=SC1091
	. "$ROOT/package/system/zlyme-session/zlyme-library.sh"
	ZLYME_PREFS_FILE=$work/legacy-prefs.txt
	ZLYME_PREFS=$(zlyme_prefs_file)
	legacy=$(zlyme_pref_field rom GB 'Roms/GB/One.gb' emu)
	[ "$legacy" = gambatte ] || exit 1
	_explicit_emu=mgba
	ZLYME_EMU_CORE=$legacy
	if [ -n "$_explicit_emu" ]; then
		ZLYME_EMU_CORE=$_explicit_emu
	fi
	[ "$ZLYME_EMU_CORE" = mgba ] || exit 1
) || {
	echo "explicit emulator did not override the legacy preference" >&2
	exit 1
}
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/library" "$src/library.cpp" "$src/library_test.cpp"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/pico-probe" \
	"$src/probe_result.cpp" "$src/probe_result_test.cpp" "$src/tool_parse.cpp"
mkdir -p "$work/present/Bios/PICO" "$work/absent/Bios" "$work/bin"
printf 'bin' > "$work/present/Bios/PICO/pico8_64"
printf 'dat' > "$work/present/Bios/PICO/pico8.dat"
printf '%s\n' "$work/present" > "$work/present-libs"
printf '%s\n' "$work/absent" > "$work/absent-libs"
printf '%s\n' 'return 1' > "$work/broken-runtime.sh"
printf '%s\n' '#!/bin/sh' 'exit 1' > "$work/bin/mktemp"
chmod 0755 "$work/bin/mktemp"
ZLYME_PROBE_ROOT="$ROOT" ZLYME_PROBE_WORK="$work" "$work/pico-probe"
ZLYME_SYSTEMS_DIR=$ROOT/package/system/zlyme-systems "$work/library"
mkdir -p "$work/front"
: > "$work/front/zlyme-ui"
if ZLYME_FRONTEND="$work/front/zlyme-ui" sh "$ROOT/package/system/zlyme-session/zlyme-session" >/dev/null 2>&1; then
	echo "zlyme-ui was accepted without the development selection" >&2
	exit 1
fi
if ! ZLYME_UI_SESSION=1 ZLYME_FRONTEND="$work/front/zlyme-ui" sh "$ROOT/package/system/zlyme-session/zlyme-session" >/dev/null 2>&1; then
	echo "the development frontend was rejected" >&2
	exit 1
fi
cat > "$work/front/zlyme-ui" << 'EOF'
#!/bin/sh
printf '%s\n' "$0" "$@" > "${ZLYME_ARGV_LOG:?}"
exit 0
EOF
chmod +x "$work/front/zlyme-ui"
mkdir -p "$work/probe"
if ! ZLYME_UI_SESSION=1 ZLYME_SESSION_PROBE=1 ZLYME_SESSION_ROOT="$work/probe" \
	ZLYME_ARGV_LOG="$work/probe/argv" ZLYME_FRONTEND="$work/front/zlyme-ui" \
	sh "$ROOT/package/system/zlyme-session/zlyme-session"; then
	echo "the native session did not invoke the shell" >&2
	exit 1
fi
grep -q -- '--shell' "$work/probe/argv" || {
	echo "the native session did not pass --shell ($(cat "$work/probe/argv"))" >&2
	exit 1
}
sh "$ROOT/scripts/tests/test_native_launch.sh"
