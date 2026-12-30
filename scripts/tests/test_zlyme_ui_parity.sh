#!/bin/sh
# Host interaction fixtures for Update, Appearance reset and scoped defaults.
# Uses mock helpers and scratch files. Not Flip acceptance.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zlyme-ui parity: $*" >&2; exit 1; }
# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"
zlyme_ui_host_apply_runtime_path || fail "host SDL3_image runtime path is unavailable"
work=$(mktemp -d)
trap 'chmod -R u+rwx "$work" 2>/dev/null || true; rm -rf "$work"' EXIT
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$work/zlyme-ui"

mkdir -p "$work/card/Roms" "$work/themes" "$work/artbook" "$work/paks" "$work/cores" "$work/user-cores" \
	"$work/ctl" "$work/appear"
printf '%s\n' "$work/card" > "$work/libs"
printf '%s\n' 1 > "$work/gen"
printf '%s\t%s\n' "$work/card" uuid-parity > "$work/vol"
: > "$work/cores/gambatte_libretro.so"
cp "$ROOT/board/my355/fsoverlay/usr/share/zlyme/pico-runtime.sh" "$work/pico-runtime.sh"

cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
printf '%s\n' 5
EOF
cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
case "$1" in
	link) printf 'wifi=disconnected\n' ;;
	status) printf 'wifi=disconnected\n' ;;
	country) printf 'IT\n' ;;
	profiles) printf 'network id / ssid / bssid / flags\n' ;;
	log-level) printf 'warning\n' ;;
	*) exit 0 ;;
esac
EOF
cat > "$work/zlyme-bluetooth" << 'EOF'
#!/bin/sh
case "$1" in
	status) printf 'bluetooth=disconnected\n' ;;
	paired) printf 'address\tconnected\tname\n' ;;
	*) exit 0 ;;
esac
EOF
cat > "$work/zlyme-ctl" << EOF
#!/bin/sh
state="$work/ctl"
mkdir -p "\$state"
if [ "\$1" = get ]; then
	if [ -f "\$state/\$2" ]; then
		cat "\$state/\$2"
	elif [ "\$2" = update_channel ]; then
		printf '%s\n' releases
	elif [ "\$2" = refresh ]; then
		printf '%s\n' 60
	elif [ "\$2" = led ]; then
		printf '%s\n' battery
	else
		printf '%s\n' off
	fi
	exit 0
fi
if [ "\$1" = set ]; then
	printf '%s\n' "\$3" > "\$state/\$2"
	exit 0
fi
if [ "\$1" = apply-refresh ] || [ "\$1" = apply-hdmi-mode ] || [ "\$1" = apply-led ]; then
	exit 0
fi
if [ "\$1" = hdmi-modes ]; then
	printf '%s\n' 1280x720
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-brightness" "$work/zlyme-input" \
	"$work/zlyme-wifi" "$work/zlyme-bluetooth" "$work/zlyme-ctl"

write_preview() {
	cat > "$work/zlyme-release-preview" << EOF
#!/bin/sh
sel="$work/selection"
mode=\$(cat "$work/preview-mode" 2>/dev/null || printf ok)
if [ "\$1" = --native-selection ]; then
	if [ -f "\$sel" ]; then
		printf 'OK=1\n'
		grep -E '^(CHANNEL|NAME|KIND|TAR_SIZE|MATCH|NOTES_STATUS|NOTE)=' "\$sel"
		exit 0
	fi
	printf 'OK=0\nERROR=no confirmed release selection\n'
	exit 0
fi
if [ "\$1" = --native-check ]; then
	case "\$mode" in
		fail)
			printf 'OK=0\nERROR=release check failed (HTTP 500)\n'
			exit 0
			;;
		wrong)
			printf 'OK=1\nCHANNEL=releases\nNAME=zlyme45\nKIND=zip\nMATCH=different\nTAR_SIZE=12\nNOTES_STATUS=empty\n'
			exit 0
			;;
		notes)
			printf 'OK=1\nCHANNEL=releases\nNAME=zlyme45\nKIND=full\nMATCH=different\nTAR_SIZE=1048576\nNOTES_STATUS=present\n'
			i=1
			while [ "\$i" -le 12 ]; do
				printf 'NOTE=Release note line %s\n' "\$i"
				i=\$((i + 1))
			done
			;;
		*)
			printf 'OK=1\nCHANNEL=releases\nNAME=zlyme45\nKIND=full\nMATCH=different\nTAR_SIZE=1048576\nNOTES_STATUS=present\nNOTE=First note\nNOTE=Second note\n'
			;;
	esac
	{
		printf 'CHANNEL=releases\nNAME=zlyme45\nKIND=full\nMATCH=different\nTAR_SIZE=1048576\nNOTES_STATUS=present\n'
		i=1
		while [ "\$i" -le 12 ]; do
			printf 'NOTE=Release note line %s\n' "\$i"
			i=\$((i + 1))
		done
	} > "\$sel"
	exit 0
fi
if [ "\$1" = --native-download ]; then
	if [ "\$(cat "$work/preview-mode" 2>/dev/null || printf ok)" = slow ]; then
		printf 'PERCENT=10\nBYTES=10\nTOTAL=100\nRATE=5\n' > "$work/progress"
		sleep 2
	fi
	if [ "\$(cat "$work/queue-mode" 2>/dev/null || printf yes)" = no ]; then
		printf 'OK=1\nQUEUED=yes\nNAME=zlyme45\nKIND=full\n'
		exit 0
	fi
	printf 'queued=yes\n' > "$work/queued"
	printf 'OK=1\nQUEUED=yes\nNAME=zlyme45\nKIND=full\n'
	exit 0
fi
exit 1
EOF
	chmod 0755 "$work/zlyme-release-preview"
}

cat > "$work/zlyme-update" << EOF
#!/bin/sh
if [ "\$1" = status ]; then
	if [ -f "$work/queued" ]; then
		printf 'queued=yes\npending=\npending/zlyme=no\n'
	else
		printf 'queued=no\npending=\npending/zlyme=no\n'
	fi
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-update"
write_preview
printf 'ok\n' > "$work/preview-mode"
printf 'yes\n' > "$work/queue-mode"

run_ui() {
	name=$1
	script=$2
	shift 2
	PATH="$work:$PATH" \
		ZLYME_UI_TOOL_ROOT="$work" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_PREFS="$work/prefs-unused.tsv" \
		ZLYME_UI_RECENTS="$work/recents-unused.tsv" \
		ZLYME_EXEC_CONFIRMED="$work/no-exec-receipt" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_APPEARANCE="$work/appear/appearance.tsv" \
		ZLYME_UI_INSTALLED_THEMES="$work/themes" \
		ZLYME_ARTBOOK_DIR="$work/artbook" \
		ZLYME_UI_RENDER_DRIVER=software \
		ZLYME_UI_INPUT=key \
		ZLYME_UI_SCRIPT="$script" \
		ZLYME_LIBRARIES_FILE="$work/libs" \
		ZLYME_BIOS_GENERATION="$work/gen" \
		ZLYME_LIBRARY_VOLUMES="$work/vol" \
		ZLYME_PICO_LIBRARIES="$work/libs" \
		ZLYME_EMU_PAK_ROOT="$work/paks" \
		ZLYME_RA_SYSTEM_CORES="$work/cores" \
		ZLYME_RA_USER_CORES="$work/user-cores" \
		ZLYME_PICO_RUNTIME="$work/pico-runtime.sh" \
		ZLYME_UI_SHELL_PREFS="$work/shell.conf" \
		ZLYME_RA_POLICY_FILE="$work/ra-policy" \
		ZLYME_UPDATE_SELECTION="$work/selection" \
		ZLYME_UPDATE_PROGRESS="$work/progress" \
		ZLYME_LAUNCH_FILE="$work/next" \
		CARD="$work/card" \
		timeout --foreground 40 "$work/zlyme-ui" --shell "$@" >"$work/$name.out" 2>"$work/$name.err" ||
		fail "$name exit $? ($(tail -n 20 "$work/$name.err"))"
}

open_settings='wait screen=library ready=1
key left
key down
key down
wait screen=settings focus=rail
key right
wait screen=settings focus=content'

# Update check failure, wrong metadata, notes, download, cancel, queue readback.
cat > "$work/update-fail.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update
goto Check for update
key confirm
wait screen=settings-page settings=Update settings-result=failed
quit
EOF
printf 'fail\n' > "$work/preview-mode"
run_ui update-fail "$work/update-fail.txt"
[ ! -f "$work/queued" ] || fail "a failed check queued an update"

printf 'wrong\n' > "$work/preview-mode"
run_ui update-wrong "$work/update-fail.txt"
[ ! -f "$work/queued" ] || fail "wrong metadata queued an update"

printf 'notes\n' > "$work/preview-mode"
cat > "$work/update-notes.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update
goto Check for update
key confirm
wait screen=settings-page settings=Update settings-result=verified
goto Notes
key confirm
wait settings-has=Release note line 1
key right
wait settings-has=Release note line 12
key back
wait settings=Update at=Notes
quit
EOF
run_ui update-notes "$work/update-notes.txt"

printf 'ok\n' > "$work/preview-mode"
cat > "$work/update-download.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update
goto Check for update
key confirm
wait screen=settings-page settings=Update settings-result=verified
goto Download and queue
key confirm
wait screen=settings-page settings=Update settings-result=read choice=Cancel
key right
key confirm
wait screen=settings-page settings=Update settings-result=verified
quit
EOF
run_ui update-download "$work/update-download.txt"
[ -f "$work/queued" ] || fail "confirmed download did not queue"

rm -f "$work/queued"
printf 'no\n' > "$work/queue-mode"
cat > "$work/update-queue-fail.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update
goto Check for update
key confirm
wait screen=settings-page settings=Update settings-result=verified
goto Download and queue
key confirm
wait screen=settings-page settings=Update settings-result=read choice=Cancel
key right
key confirm
wait screen=settings-page settings=Update settings-result=failed
quit
EOF
run_ui update-queue-fail "$work/update-queue-fail.txt"
[ ! -f "$work/queued" ] || fail "failed queue readback still published a queue"
printf 'yes\n' > "$work/queue-mode"

printf 'slow\n' > "$work/preview-mode"
cat > "$work/update-cancel.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update
goto Check for update
key confirm
wait screen=settings-page settings=Update settings-result=verified
goto Download and queue
key confirm
wait screen=settings-page settings=Update settings-result=read choice=Cancel
key right
key confirm
key back
wait screen=settings
quit
EOF
run_ui update-cancel "$work/update-cancel.txt"
printf 'ok\n' > "$work/preview-mode"

# Stale channel: check on releases, then change the saved channel before download.
printf 'releases\n' > "$work/ctl/update_channel"
cat > "$work/update-stale.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update
goto Check for update
key confirm
wait screen=settings-page settings=Update settings-result=verified
goto Download and queue
key confirm
wait screen=settings-page settings=Update settings-result=read choice=Cancel
shell sh -c 'printf "prereleases\n" > "\$1"' sh "$work/ctl/update_channel"
key right
key confirm
wait screen=settings-page settings=Update settings-result=failed
quit
EOF
run_ui update-stale "$work/update-stale.txt"
[ ! -f "$work/queued" ] || fail "a stale channel still queued an update"
printf 'releases\n' > "$work/ctl/update_channel"

# Development image refuses online download.
marker=$work/dev-version
printf 'zlyme21-dev (2026-12-30)\n' > "$marker"
cat > "$work/update-dev.txt" << EOF
$open_settings
goto Update
key confirm
wait screen=settings-page settings=Update settings-has=updates from the SD card only
quit
EOF
ZLYME_VERSION_FILE="$marker" run_ui update-dev "$work/update-dev.txt"
[ ! -f "$work/queued" ] || fail "development image queued an online update"

# Appearance reset from a modified theme, cancel, custom palette, bounds.
write_appearance() {
	palette=$1
	{
		printf 'zlyme-appearance 1\n'
		printf 'theme\tdefault\n'
		printf 'font\tatkinson\n'
		printf 'weight\tbold\n'
		printf 'palette\t%s\n' "$palette"
		printf 'recents\toff\n'
		printf 'folder-backgrounds\ton\n'
		printf 'prompts\ttext\n'
		if [ "$palette" = custom ]; then
			printf 'color-selected\t#112233\n'
			printf 'color-secondary\t#223344\n'
			printf 'color-glyph\t#334455\n'
			printf 'color-text\t#445566\n'
			printf 'color-selected-text\t#556677\n'
			printf 'color-hint\t#667788\n'
			printf 'color-background\t#778899\n'
		fi
		printf 'end\n'
	} > "$work/appear/appearance.tsv"
}

write_appearance night
cat > "$work/appearance-reset.txt" << EOF
$open_settings
goto Appearance
key confirm
wait screen=appearance
goto Reset to defaults
key confirm
wait screen=appearance choice=Cancel
key right
key confirm
wait screen=appearance
key back
wait screen=settings
quit
EOF
run_ui appearance-reset "$work/appearance-reset.txt"
grep -q 'palette	theme' "$work/appear/appearance.tsv" || fail "Appearance reset did not save defaults"
grep -q 'recents	on' "$work/appear/appearance.tsv" || fail "Appearance reset left Recents off"

write_appearance night
cat > "$work/appearance-cancel.txt" << EOF
$open_settings
goto Appearance
key confirm
wait screen=appearance
goto Reset to defaults
key confirm
wait screen=appearance
key back
wait screen=appearance
key back
wait screen=settings
quit
EOF
run_ui appearance-cancel "$work/appearance-cancel.txt"
grep -q 'palette	night' "$work/appear/appearance.tsv" || fail "cancelled Appearance reset wrote defaults"

write_appearance custom
cat > "$work/appearance-custom.txt" << EOF
$open_settings
goto Appearance
key confirm
wait screen=appearance
goto Reset to defaults
key confirm
wait screen=appearance choice=Cancel
key right
key confirm
wait screen=appearance
key down
key down
key down
key down
key down
key down
key down
key down
key down
key down
key up
key up
key up
key up
key up
key up
key up
key up
key up
key up
wait screen=appearance
key back
wait screen=settings
quit
EOF
run_ui appearance-custom "$work/appearance-custom.txt"
grep -q 'palette	theme' "$work/appear/appearance.tsv" || fail "custom palette reset did not save defaults"

write_appearance night
chmod 0555 "$work/appear"
cat > "$work/appearance-save-fail.txt" << EOF
$open_settings
goto Appearance
key confirm
wait screen=appearance
goto Reset to defaults
key confirm
wait screen=appearance choice=Cancel
key right
key confirm
wait screen=appearance
key back
wait screen=appearance
key back
wait screen=settings
quit
EOF
run_ui appearance-save-fail "$work/appearance-save-fail.txt"
grep -q 'palette	night' "$work/appear/appearance.tsv" || fail "failed Appearance save replaced the previous file"
chmod 0755 "$work/appear"

printf 'not-appearance\n' > "$work/appear/appearance.tsv"
cat > "$work/appearance-invalid.txt" << EOF
$open_settings
goto Appearance
key confirm
wait screen=appearance
goto Reset to defaults
key confirm
wait screen=appearance picker=none
key confirm
wait screen=appearance
key back
wait screen=settings
quit
EOF
run_ui appearance-invalid "$work/appearance-invalid.txt"
grep -qx 'not-appearance' "$work/appear/appearance.tsv" || fail "invalid Appearance state was overwritten"

write_appearance night
chmod 0000 "$work/appear/appearance.tsv"
run_ui appearance-unreadable "$work/appearance-invalid.txt"
chmod 0644 "$work/appear/appearance.tsv"
grep -q 'palette	night' "$work/appear/appearance.tsv" || fail "unreadable Appearance state was overwritten"

# Scoped resets.
cat > "$work/shell.conf" << 'EOF'
zlyme-shell 1
clock=0
clock_24h=0
haptics=0
show_empty=1
screen_timeout=60
suspend_timeout=120
notify_save=1
notify_load=1
notify_shot=1
end
EOF
printf '%s\n' 'notifyManualSave=0' 'notifyLoad=0' 'notifyScreenshot=0' 'notifyDuration=4' \
	'raEnable=1' 'raUsername=player' 'raPassword=secret' 'raToken=token' \
	'raShowNotifications=0' 'raChallengeIndicators=0' 'raProgressNotificationDuration=0' \
	> "$work/ra-policy"
printf '50\n' > "$work/ctl/refresh"
printf 'off\n' > "$work/ctl/led"

cat > "$work/games-reset.txt" << EOF
$open_settings
goto Games
key confirm
wait screen=settings-page settings=Games
goto Reset Games defaults
key confirm
wait screen=settings-page settings=Games settings-result=read choice=Cancel
key right
key confirm
wait screen=settings-page settings=Games settings-result=verified
quit
EOF
run_ui games-reset "$work/games-reset.txt"
grep -q 'show_empty=0' "$work/shell.conf" || fail "Games reset left empty systems shown"
grep -q 'notifyManualSave=1' "$work/ra-policy" || fail "Games reset did not restore save notices"
grep -q 'raPassword=secret' "$work/ra-policy" || fail "Games reset cleared the account password"

# The duration belongs to the Games page. The account page must leave it alone.
sed -i 's/^notifyDuration=.*/notifyDuration=4/' "$work/ra-policy"
cat > "$work/ra-reset.txt" << EOF
$open_settings
goto Games
key confirm
wait screen=settings-page settings=Games
goto RetroAchievements
key confirm
wait screen=settings-page settings=RetroAchievements
goto Reset to defaults
key confirm
wait screen=settings-page settings=RetroAchievements settings-result=read choice=Cancel
key right
key confirm
wait screen=settings-page settings=RetroAchievements settings-result=verified
quit
EOF
run_ui ra-reset "$work/ra-reset.txt"
grep -q 'raEnable=0' "$work/ra-policy" || fail "RetroAchievements reset left achievements enabled"
grep -q 'raPassword=secret' "$work/ra-policy" || fail "RetroAchievements reset cleared the password"
grep -q 'raToken=token' "$work/ra-policy" || fail "RetroAchievements reset cleared the token"

grep -q 'notifyDuration=4' "$work/ra-policy" || fail "RetroAchievements reset changed the game notification duration"

# 25 s is not in the list now. Opening the page shows it and does not rewrite it.
sed -i 's/^screen_timeout=.*/screen_timeout=25/' "$work/shell.conf"
cp "$work/shell.conf" "$work/shell.before"
cat > "$work/display-old-timeout.txt" << EOF
$open_settings
goto System
key confirm
wait screen=settings-page settings=System
goto Display
key confirm
wait screen=settings-page settings=Display
goto Screen timeout
dump $work/display-old.dump
key back
wait screen=settings-page settings=System
quit
EOF
run_ui display-old-timeout "$work/display-old-timeout.txt"
cmp -s "$work/shell.before" "$work/shell.conf" || fail "opening Display rewrote an older screen timeout"
grep -q '^Screen timeout.*25' "$work/display-old.dump" || fail "the older screen timeout is not selectable"

cat > "$work/display-reset.txt" << EOF
$open_settings
goto System
key confirm
wait screen=settings-page settings=System
goto Display
key confirm
wait screen=settings-page settings=Display
goto Reset to defaults
key confirm
wait screen=settings-page settings=Display settings-result=read choice=Cancel
key right
key confirm
wait screen=settings-page settings=Display settings-result=verified
quit
EOF
run_ui display-reset "$work/display-reset.txt"
grep -qx 'screen_timeout=120' "$work/shell.conf" || fail "Display reset did not restore the 120 second screen timeout"
grep -qx 60 "$work/ctl/refresh" || fail "Display reset did not restore panel refresh"

grep -q 'clock=0' "$work/shell.conf" || fail "Display reset changed the clock"

# System reset covers its own rows, not the Display page below it.
sed -i 's/^screen_timeout=.*/screen_timeout=60/' "$work/shell.conf"
printf '50\n' > "$work/ctl/refresh"
cat > "$work/system-reset.txt" << EOF
$open_settings
goto System
key confirm
wait screen=settings-page settings=System
goto Reset to defaults
key confirm
wait screen=settings-page settings=System settings-result=read choice=Cancel
key right
key confirm
wait screen=settings-page settings=System settings-result=verified
quit
EOF
run_ui system-reset "$work/system-reset.txt"
grep -q 'clock=1' "$work/shell.conf" || fail "System reset did not restore the clock"
grep -q 'haptics=1' "$work/shell.conf" || fail "System reset did not restore haptics"
grep -qx 'suspend_timeout=600' "$work/shell.conf" || fail "System reset did not restore the 600 second suspend timeout"
grep -q 'keep_awake_usb=1' "$work/shell.conf" || fail "System reset did not restore USB keep-awake"
grep -q 'screen_timeout=60' "$work/shell.conf" || fail "System reset changed the screen timeout"
grep -qx 50 "$work/ctl/refresh" || fail "System reset changed the panel refresh"
grep -qx battery "$work/ctl/led" || fail "System reset did not restore the LED default"

printf 'broken\n' > "$work/shell.conf"
cat > "$work/games-invalid.txt" << EOF
$open_settings
goto Games
key confirm
wait screen=settings-page settings=Games
quit
EOF
run_ui games-invalid "$work/games-invalid.txt"
grep -qx 'broken' "$work/shell.conf" || fail "unreadable Games settings were overwritten"

echo "zlyme-ui parity ok"
