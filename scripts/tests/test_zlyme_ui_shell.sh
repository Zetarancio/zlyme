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
c++ -std=c++17 -Wall -Wextra -Werror -DZLYME_UI_HOST_TEST -I"$src" -o "$work/prefs" \
	"$src/prefs.cpp" "$src/text_store.cpp" "$src/prefs_test.cpp"
"$work/prefs"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/shell-prefs" \
	"$src/shell_prefs.cpp" "$src/text_store.cpp" "$src/shell_prefs_test.cpp"
"$work/shell-prefs"
sh "$ROOT/scripts/tests/test_idle_suspend.sh"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/idle-blank" \
	"$src/idle_blank.cpp" "$src/idle_blank_test.cpp"
"$work/idle-blank"
c++ -std=c++17 -Wall -Wextra -Werror -DZLYME_UI_HOST_TEST -I"$src" -o "$work/recents" \
	"$src/recents.cpp" "$src/text_store.cpp" "$src/prefs.cpp" "$src/recents_test.cpp"
"$work/recents"
# The production library preparation applies ZLYME_LAUNCH_EMU over zlyme-prefs.txt.
mkdir -p "$work/legacy-card/Roms/Game Boy (GB)" "$work/legacy-card/Bios" "$work/legacy-run"
printf 'x\n' > "$work/legacy-card/Roms/Game Boy (GB)/One.gb"
printf '%s\n' "$work/legacy-card" > "$work/legacy-libs"
printf 'rom\tGB\tOne.gb\t\tgambatte\n' > "$work/legacy-prefs.txt"
(
	ZLYME_PREFS_FILE=$work/legacy-prefs.txt
	ZLYME_LIBRARIES_FILE=$work/legacy-libs
	ZLYME_RUN_DIR=$work/legacy-run
	ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py
	ZLYME_LAUNCH_EMU=mgba
	# shellcheck disable=SC1091
	. "$ROOT/package/system/zlyme-session/zlyme-library.sh"
	zlyme_library_for "$work/legacy-card/Roms/Game Boy (GB)/One.gb" || exit 1
	[ "$ZLYME_EMU_CORE" = mgba ] || exit 1
) || {
	echo "explicit emulator did not override the legacy preference" >&2
	exit 1
}
(
	ZLYME_PREFS_FILE=$work/legacy-prefs.txt
	ZLYME_LIBRARIES_FILE=$work/legacy-libs
	ZLYME_RUN_DIR=$work/legacy-run
	ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py
	unset ZLYME_LAUNCH_EMU
	# shellcheck disable=SC1091
	. "$ROOT/package/system/zlyme-session/zlyme-library.sh"
	zlyme_library_for "$work/legacy-card/Roms/Game Boy (GB)/One.gb" || exit 1
	[ "$ZLYME_EMU_CORE" = gambatte ] || exit 1
) || {
	echo "the legacy preference was not used when no explicit emulator was set" >&2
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
if ! ZLYME_UI_SESSION=1 ZLYME_FRONTEND="$work/front/zlyme-ui" \
	sh "$ROOT/package/system/zlyme-session/zlyme-session" >/dev/null 2>"$work/missing-ui.err"
then
	echo "a missing authorized frontend poisoned the session status" >&2
	exit 1
fi
grep -q 'selected frontend is missing' "$work/missing-ui.err" || {
	echo "a missing authorized frontend was not named" >&2
	exit 1
}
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
theme=$ROOT/package/system/zlyme-ui/theme
prov=$theme/icons/ICON-PROVENANCE
grep -F 'c703485ba549bed90bbaae32d87b74f794f97f9f' "$prov" >/dev/null || {
	echo "icon provenance has no Tabler commit" >&2
	exit 1
}
grep -F 'v3.59.0' "$prov" >/dev/null || {
	echo "icon provenance has no Tabler release" >&2
	exit 1
}
[ -s "$theme/icons/tabler/LICENSE" ] || {
	echo "Tabler license is missing" >&2
	exit 1
}
for mask in rail-games.png rail-tools.png rail-settings.png rail-quick.png \
	q-volume.png q-bright.png q-wifi.png q-bt.png q-ssh.png q-samba.png q-sync.png \
	q-sleep.png q-power.png q-reboot.png status-wifi.png status-wifi-idle.png \
	status-wifi-off.png status-bt.png status-bt-idle.png status-bt-off.png \
	status-battery.png status-charging.png; do
	[ -s "$theme/$mask" ] || {
		echo "missing icon $mask" >&2
		exit 1
	}
	grep -F "$mask" "$prov" >/dev/null || {
		echo "provenance does not name $mask" >&2
		exit 1
	}
done
echo "icons ok"
