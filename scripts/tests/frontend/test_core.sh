#!/bin/sh
# Host core of the native shell. It does not start SDL or a service.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
src=$ROOT/package/system/zlyme-ui/src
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
sh "$ROOT/scripts/tests/power/test_idle_suspend.sh"
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/idle-blank" \
	"$src/idle_blank.cpp" "$src/idle_blank_test.cpp"
"$work/idle-blank"
c++ -std=c++17 -Wall -Wextra -Werror -DZLYME_UI_HOST_TEST -I"$src" -o "$work/recents" \
	"$src/recents.cpp" "$src/text_store.cpp" "$src/prefs.cpp" "$src/recents_test.cpp"
"$work/recents"
# The library preparation hands the frontend's emulator choice to the core.
card="$work/card"
mkdir -p "$card/Roms/Game Boy (GB)" "$card/Bios" "$work/card-run"
printf 'x\n' > "$card/Roms/Game Boy (GB)/One.gb"
printf '%s\n' "$card" > "$work/card-libs"
for choice in mgba ''; do
	got=$(ZLYME_LIBRARIES_FILE=$work/card-libs ZLYME_RUN_DIR=$work/card-run \
		ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
		ZLYME_LAUNCH_EMU=$choice sh -c '. "$1"; zlyme_library_for "$2" && printf "%s" "$ZLYME_EMU_CORE"' \
		sh "$ROOT/package/system/zlyme-session/zlyme-library.sh" "$card/Roms/Game Boy (GB)/One.gb")
	[ "$got" = "$choice" ] || {
		echo "the core got '$got' instead of '$choice'" >&2
		exit 1
	}
done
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
sh "$ROOT/scripts/tests/session/test_launch_authorization.sh"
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
