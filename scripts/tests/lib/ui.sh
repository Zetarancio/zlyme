# shellcheck shell=sh
# shellcheck disable=SC2154 # work, TESTS and ROOT come from test.sh
# The host build of zlyme-ui with stand-in commands, for the suites in frontend/.
# A suite sources lib/test.sh first. It gets:
#   $work/zlyme-ui      the shell, with the script interpreter
#   $visual_dir         where its captures go; ZLYME_UI_TEST_OUT keeps them
#   game_card, run_script, assert_launch, assert_no_launch
# The stand-in commands are files in $work, which is first in PATH. A suite
# replaces the ones it is about.

# shellcheck source=scripts/tests/lib/ui-build.sh
. "$TESTS/lib/ui-build.sh"

# game_card NAME UUID [ROM...]: a card with Game Boy ROMs, and the library files
# $work/NAME-libs, NAME-gen and NAME-vol that publish it.
game_card() {
	_gc=$1
	_gc_uuid=$2
	shift 2
	mkdir -p "$work/$_gc-card/Roms/Game Boy (GB)"
	for _gc_rom; do
		printf 'rom\n' > "$work/$_gc-card/Roms/Game Boy (GB)/$_gc_rom"
	done
	printf '%s\n' "$work/$_gc-card" > "$work/$_gc-libs"
	printf '%s\n' 1 > "$work/$_gc-gen"
	printf '%s\t%s\n' "$work/$_gc-card" "$_gc_uuid" > "$work/$_gc-vol"
}

# run_script NAME CARD LIBRARIES GENERATION VOLUMES SCRIPT INPUT [ARGUMENT...]
# The shell runs the script and must end with 0. Its log is $work/NAME.err.
run_script() {
	name=$1
	card=$2
	libs=$3
	gen=$4
	vol=$5
	script=$6
	input=$7
	shift 7
	if [ "${1:-}" = --usb-transfer ]; then
		set -- setsid --wait "$work/zlyme-ui" --shell "$@"
	else
		set -- "$work/zlyme-ui" --shell "$@"
	fi
	rm -f "$work/next" "$work/next.meta"
	PATH="$work:$PATH" \
		ZLYME_OSD_FILE="$work/osd" \
		ZLYME_STICK_OUT="${ZLYME_STICK_OUT:-$work/stick-out}" \
		ZLYME_UI_TOOL_ROOT="$work" \
		ZLYME_SYSTEMS_DIR="${ZLYME_UI_SYSTEMS:-$ROOT/package/system/zlyme-systems}" \
		ZLYME_UI_PREFS="${ZLYME_UI_PREFS:-$work/prefs-unused.tsv}" \
		ZLYME_UI_RECENTS="${ZLYME_UI_RECENTS:-$work/recents-unused.tsv}" \
		ZLYME_EXEC_CONFIRMED="${ZLYME_EXEC_CONFIRMED:-$work/no-exec-receipt}" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_APPEARANCE="$work/appearance.tsv" \
		ZLYME_UI_INSTALLED_THEMES="$work/themes" \
		ZLYME_ARTBOOK_DIR="${ZLYME_ARTBOOK_DIR:-$work/artbook}" \
		ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
		ZLYME_UI_INPUT="$input" \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_UI_PLAYLIST_HOLD="${ZLYME_UI_PLAYLIST_HOLD:-}" \
		ZLYME_LIBRARIES_FILE="$libs" \
		ZLYME_BIOS_GENERATION="$gen" \
		ZLYME_LIBRARY_VOLUMES="$vol" \
		ZLYME_PICO_LIBRARIES="$libs" \
		ZLYME_EMU_PAK_ROOT="$work/paks" \
		ZLYME_RA_SYSTEM_CORES="$work/cores" \
		ZLYME_RA_USER_CORES="$work/user-cores" \
		ZLYME_PICO_RUNTIME="$work/pico-runtime.sh" \
		ZLYME_UI_LAUNCH_TOKEN="$token" \
		ZLYME_UI_POWER_DIR="${ZLYME_UI_POWER_DIR:-}" \
		ZLYME_UI_LAUNCH_TOKEN_FILE="$work/token" \
		ZLYME_UI_CLOCK="${ZLYME_UI_CLOCK:-}" \
		ZLYME_UI_STATUS_INTERVAL_MS="${ZLYME_UI_STATUS_INTERVAL_MS:-}" \
		ZLYME_UI_BACKUP_TIMEOUT_MS="${ZLYME_UI_BACKUP_TIMEOUT_MS:-}" \
		ZLYME_LAUNCH_FILE="$work/next" \
		ZLYME_BOOTCFG_FILE="$work/bootcfg.snap" \
		CARD="$card" GEN="$gen" VOL="$vol" LIBS="$libs" RUNTIME="$runtime" \
		timeout --foreground 40 "$@" >"$work/$name.out" 2>"$work/$name.err" && rc=0 || rc=$?
	if [ "$rc" -ne 0 ]; then
		fail "$name exit $rc ($(tail -n 30 "$work/$name.err"))"
	fi
}

assert_no_launch() {
	label=$1
	if [ -e "$work/next" ] || [ -e "$work/next.meta" ]; then
		fail "$label left a launch file ($(cat "$work/next" 2>/dev/null); $(cat "$work/next.meta" 2>/dev/null))"
	fi
}
assert_launch() {
	label=$1
	rom=$2
	[ -s "$work/next" ] || fail "$label wrote no launch record"
	[ -s "$work/next.meta" ] || fail "$label wrote no launch metadata"
	grep -F 'ZLYME1' "$work/next" >/dev/null || fail "$label record is not ZLYME1 ($(cat "$work/next"))"
	grep -F "$rom" "$work/next" >/dev/null || fail "$label record names another game ($(cat "$work/next"))"
	grep -F "$rom" "$work/next.meta" >/dev/null || fail "$label metadata names another game ($(cat "$work/next.meta"))"
}

visual_dir=${ZLYME_UI_TEST_OUT:-$work/frames}
mkdir -p "$visual_dir"
ui_binary "$work/zlyme-ui"

cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left /tmp/joypad.config'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_max=223'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_max=239'
printf '%s\n' 'x_zero=103'
printf '%s\n' 'y_zero=139'
printf '%s\n' 'active-left'
printf '%s\n' 'x_min=2'
printf '%s\n' 'x_saved_zero=103'
printf '%s\n' 'x_runtime_zero=103'
printf '%s\n' 'x_max=223'
printf '%s\n' 'x_source=saved'
printf '%s\n' 'y_min=25'
printf '%s\n' 'y_saved_zero=139'
printf '%s\n' 'y_runtime_zero=139'
printf '%s\n' 'y_max=239'
printf '%s\n' 'y_source=saved'
printf '%s\n' 'persistent-right /tmp/joypad_right.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-right'
printf '%s\n' 'x_min=17'
printf '%s\n' 'x_saved_zero=112'
printf '%s\n' 'x_runtime_zero=112'
printf '%s\n' 'x_max=203'
printf '%s\n' 'x_source=runtime'
printf '%s\n' 'y_min=49'
printf '%s\n' 'y_saved_zero=138'
printf '%s\n' 'y_runtime_zero=138'
printf '%s\n' 'y_max=226'
printf '%s\n' 'y_source=runtime'
printf '%s\n' 'persistent-deadzone /tmp/deadzone.config'
printf '%s\n' '(none)'
printf '%s\n' 'active-deadzone-left'
printf '%s\n' '8'
printf '%s\n' 'active-deadzone-right'
printf '%s\n' '8'
EOF
chmod +x "$work/zlyme-brightness" "$work/zlyme-input" "$work/zlyme-gamepad-cal"
printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"
token=0123456789abcdef0123456789abcdef
printf '%s\n' "$token" > "$work/token"
mkdir -p "$work/paks/GB.pak" "$work/paks/PICO.pak" "$work/cores" "$work/user-cores"
printf '%s\n' '#!/bin/sh' 'exec ra-run -L "$CORES_PATH/${EMU_EXE}_libretro.so" "$1"' > "$work/paks/GB.pak/launch.sh"
cp "$work/paks/GB.pak/launch.sh" "$work/paks/PICO.pak/launch.sh"
chmod 0755 "$work/paks/GB.pak/launch.sh" "$work/paks/PICO.pak/launch.sh"
: > "$work/cores/gambatte_libretro.so"
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
if [ "$1" = getSystemVolume ]; then
	sleep 0.4
	printf '%s\n' 40
	exit 0
fi
if [ "$1" = setSystemVolume ]; then
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
if [ "$1" = get ] && [ "$2" = ssh ]; then
	exit 1
fi
if [ "$1" = get ] && [ "$2" = syncthing ]; then
	printf '%s\n' on
	exit 0
fi
if [ "$1" = get ]; then
	printf '%s\n' off
	exit 0
fi
if [ "$1" = set ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-ctl"
runtime=$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh
