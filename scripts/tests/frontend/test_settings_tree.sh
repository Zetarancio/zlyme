#!/bin/sh
# Ordered Settings tree, option domains and focus restoration on the host.
# Every OS command is a mock in a scratch directory. Not Flip acceptance.
# ZLYME_UI_TREE_OUT keeps the page captures and dumps for a visual review.
# ZLYME_UI_TREE_APPEARANCE renders the same tour with another appearance file.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui-build.sh
. "$TESTS/lib/ui-build.sh"
ui_binary "$work/zlyme-ui"
out=${ZLYME_UI_TREE_OUT:-$work/out}
bin=$work/bin
mkdir -p "$out" "$bin" "$work/ctl" "$work/card/Roms/Game Boy (GB)" "$work/usb/Roms" "$work/themes" "$work/appear"
: > "$work/card/Roms/Game Boy (GB)/Super Mario Land.gb"
printf '%s\n' "$work/card" "$work/usb" > "$work/libs"
printf '1\n' > "$work/gen"
printf '%s\tuuid-tree-card\n%s\tuuid-tree-usb\n' "$work/card" "$work/usb" > "$work/vol"
: > "$work/calls"
[ -z "${ZLYME_UI_TREE_APPEARANCE:-}" ] || cp "$ZLYME_UI_TREE_APPEARANCE" "$work/appear/appearance.tsv"

tool() { cat > "$bin/$1"; chmod 0755 "$bin/$1"; }
tool zlyme-wifi << EOF
#!/bin/sh
printf 'wifi %s\n' "\$*" >> "$work/calls"
case "\$1" in
	link) printf 'wifi=connected\n' ;;
	status) [ ! -f "$work/no-status" ] || exit 1
		if [ -f "$work/roamed" ]; then printf 'id=7\nssid=Cafe\n'; else printf 'id=0\nssid=Home\n'; fi ;;
	country) if [ -n "\${2:-}" ]; then printf '%s\n' "\$2" > "$work/country"; else cat "$work/country"; fi ;;
	log-level) printf 'warning\n' ;;
	profiles)
		printf 'network id / ssid / bssid / flags\n0\tHome\tany\t[CURRENT]\n'
		[ -f "$work/forgot" ] || printf '3\tCafe\tany\t\n'
		printf '7\tCafe\tany\t\n8\tA very long saved network 32 ch.\tany\t\n' ;;
	forget-id) [ "\$2 \$3" = '3 Cafe' ] && : > "$work/forgot" ;;
	scan-details)
		printf 'bssid / frequency / signal level / flags / ssid\n'
		printf '02:00:00:00:00:01\t2412\t-40\t[WPA2-PSK-CCMP][ESS]\tCafe\n'
		printf '02:00:00:00:00:02\t2412\t-50\t[WPA2-PSK-CCMP][ESS]\tNeighbour\n'
		printf '02:00:00:00:00:03\t2412\t-60\t[ESS]\tLibrary guest\n' ;;
esac
EOF
printf '00\n' > "$work/country"
tool zlyme-bluetooth << EOF
#!/bin/sh
printf 'bluetooth %s\n' "\$*" >> "$work/calls"
case "\$1" in
	status) printf 'bluetooth=connected\n' ;;
	paired) printf 'address\tconnected\tname\nAA:BB:CC:DD:EE:01\ttrue\tHeadphones\nAA:BB:CC:DD:EE:02\tfalse\tSpeaker\n' ;;
	scan) printf 'address\tpaired\ttrusted\tconnected\tname\nAA:BB:CC:DD:EE:03\tfalse\tfalse\tfalse\tNew pad\n'
		[ ! -f "$work/twin" ] || printf 'AA:BB:CC:DD:EE:04\tfalse\tfalse\tfalse\tHeadphones\n' ;;
	pair) exit 1 ;;
esac
EOF
tool zlyme-audio << 'EOF'
#!/bin/sh
case "$1" in
	status)
        route=${ZLYME_TEST_AUDIO_ROUTE:-bt}
        case "$route" in
            bt|codec|hdmi) printf 'sink: %s\nstate: available\n' "$route" ;;
            missing) printf 'sink: \nstate: unavailable -- no sink\n' ;;
            failed) printf 'sink: bt\nstate: available\n'; exit 1 ;;
        esac ;;
	get) if [ "$#" -gt 1 ]; then printf '40\n'; else printf 'auto\n'; fi ;;
	*) printf '40\n' ;;
esac
EOF
tool zlyme-brightness << 'EOF'
#!/bin/sh
printf '5\n'
EOF
tool zlyme-ctl << EOF
#!/bin/sh
s="$work/ctl"
case "\$1" in
	get)
		if [ -f "\$s/\$2" ]; then cat "\$s/\$2"; exit 0; fi
		case "\$2" in
			update_channel) printf 'releases\n' ;; refresh) printf '60\n' ;; led) printf 'battery\n' ;;
			gpu) printf 'libmali\n' ;; display_mode) [ ! -e "$work/no-mode" ] || exit 1; printf '1280x720\n' ;; *) printf 'off\n' ;;
		esac ;;
	set) printf 'ctl %s\n' "\$2" >> "$work/calls"; printf '%s\n' "\$3" > "\$s/\$2" ;;
	apply-*) printf 'ctl %s\n' "\$1" >> "$work/calls" ;;
	want) exit 1 ;;
	hdmi-modes) printf '1280x720\n1920x1080\n' ;;
esac
EOF
tool zlyme-proxy << 'EOF'
#!/bin/sh
printf 'enabled=0\nprotocol=http\nhost=\nport=\n'
EOF
tool zlyme-ssh-auth << EOF
#!/bin/sh
[ "\$1" = status ] || printf 'ssh %s\n' "\$1" >> "$work/calls"
printf 'set\n'
EOF
tool zlyme-samba-auth << 'EOF'
#!/bin/sh
printf 'default\n'
EOF
tool zlyme-syncthing-gui << 'EOF'
#!/bin/sh
printf 'zlyme\nSet in Syncthing\n'
EOF
tool zlyme-config-backup << EOF
#!/bin/sh
printf 'backup %s\n' "\$*" >> "$work/calls"
[ ! -f "$work/damage" ] || printf 'damaged\n' > "$work/shell.conf"
case "\$1" in
	stage-restore) [ ! -e "$work/bad-backup" ] || exit 1; printf 'restore=staged\n' ;;
	*) printf 'backup=%s\n' "\$(cat "$work/backup-kind" 2>/dev/null || echo present)" ;;
esac
EOF
tool zlyme-storage << EOF
#!/bin/sh
printf 'storage %s\n' "\$1" >> "$work/calls"
[ ! -e "$work/busy" ]
EOF
printf '/dev/sda1\tGAMES\t7-100\n/dev/mmcblk1p1\tCARD\t8-100\n' > "$work/media"
tool zlyme-storage-format << EOF
#!/bin/sh
if [ "\$1" = list ]; then cat "$work/media"; exit 0; fi
printf 'format %s\n' "\$*" >> "$work/calls"
grep -q "^\$2	.*	\$5\$" "$work/media" || { echo "zlyme-storage-format: another card is in the slot" >&2; exit 1; }
EOF
tool zlyme-preloader << EOF
#!/bin/sh
printf 'preloader %s\n' "\$1" >> "$work/calls"
if [ "\$1" != status-machine ]; then
	[ ! -s "$work/preloader-says" ] || { sleep "\$(cat "$work/preloader-slow" 2>/dev/null || echo 0)"; cat "$work/preloader-says" >&2; exit 3; }
	exit 0
fi
printf 'preloader=ok\nmode=normal\nrecovery=ready\nsource_backup=available\nstock_restore=available\nbattery=82\ncharger=charging\n' | sed "s/^mode=.*/mode=\$(cat "$work/preloader-mode" 2>/dev/null || echo normal)/"
EOF
tool zlyme-update << 'EOF'
#!/bin/sh
printf 'queued=no\npending=\npending/zlyme=no\n'
EOF
tool zlyme-portmaster-root << EOF
#!/bin/sh
[ ! -e "$work/no-pm-\$1" ] || { rm "$work/no-pm-\$1"; exit 1; }
case "\$1" in
	list) printf '%s\n' "$work/card" "$work/usb" ;;
	get) cat "$work/pm" 2>/dev/null || printf '%s\n' "$work/card" ;;
	set) printf 'portmaster set %s\n' "\$2" >> "$work/calls"; printf '%s\n' "\$2" > "$work/pm" ;;
esac
EOF
tool zlyme-library-populate << EOF
#!/bin/sh
printf 'populate %s\n' "\$1" >> "$work/calls"
n=0
while [ -f "$work/slow" ] && [ "\$n" -lt 100 ]; do sleep 0.1; n=\$((n + 1)); done
EOF
tool zlyme-input << 'EOF'
#!/bin/sh
printf 'manage=1 builtin=virtual devices=composite0\n'
EOF
tool zlyme-gamepad-cal << EOF
#!/bin/sh
case "\$1" in
	sticks) cat "$work/raw" 2>/dev/null || printf 'YL=128 XL=128 YR=128 XR=128\n' ;;
	set-calibration)
		printf 'cal %s\n' "\$*" >> "$work/calls"
		[ ! -e "$work/cal-refused" ] || exit 1
		printf 'persistent-left /cal\nx_min=%s\nx_zero=%s\nx_max=%s\ny_min=%s\ny_zero=%s\ny_max=%s\nactive-left\n' \
			"\$3" "\$4" "\$5" "\$6" "\$7" "\$8" > "$work/cal" ;;
	deadzone) printf '5 9\n' ;;
	show) [ ! -e "$work/cal" ] || { cat "$work/cal"; exit 0; } ; printf 'left\nx_min=2\nx_max=223\ny_min=25\ny_max=239\n' ;;
	*) printf 'left\nx_min=2\nx_max=223\ny_min=25\ny_max=239\n' ;;
esac
EOF
tool zlyme-gamepad-ff << EOF
#!/bin/sh
printf 'ff %s\n' "\$*" >> "$work/calls"
printf 'gain=70\n'
EOF
tool zlyme-timezone << 'EOF'
#!/bin/sh
exit 0
EOF
tool zlyme-release-preview << EOF
#!/bin/sh
body() {
	printf 'OK=1\nCHANNEL=releases\nNAME=Zlyme 45\nKIND=full\nMATCH=different\nTAR_SIZE=734658560\nNOTES_STATUS=present\n'
	i=1
	while [ "\$i" -le 30 ]; do printf 'NOTE=Line %s keeps forty columns of text.\n' "\$i"; i=\$((i + 1)); done
}
case "\$1" in
	--native-selection) [ -f "$work/selection" ] && body && exit 0; printf 'OK=0\nERROR=none\n' ;;
	--native-check) : > "$work/selection"; body ;;
esac
EOF
printf 'LX=0 LY=0 RX=0 RY=0\n' > "$work/sticks"
printf '%s\n' 'raEnable=1' 'raUsername=player' 'raPassword=fixture' 'raToken=' > "$work/ra-policy"

run() {
	name=$1
	shift
	env "$@" PATH="$bin:$PATH" ZLYME_UI_TOOL_ROOT="$bin" \
		ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
		ZLYME_UI_APPEARANCE="$work/appear/appearance.tsv" ZLYME_UI_INSTALLED_THEMES="$work/themes" \
		ZLYME_UI_PREFS="$work/prefs.tsv" ZLYME_UI_RECENTS="$work/recents.tsv" \
		ZLYME_EXEC_CONFIRMED="$work/no-receipt" ZLYME_UI_SHELL_PREFS="$work/shell.conf" \
		ZLYME_RA_POLICY_FILE="$work/ra-policy" ZLYME_UPDATE_PROGRESS="$work/progress" \
		ZLYME_STICK_OUT="$work/sticks" ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_TREE_RENDERER:-software}" ZLYME_UI_INPUT=key \
		ZLYME_UI_SCRIPT="$work/$name.txt" ZLYME_LIBRARIES_FILE="$work/libs" \
		ZLYME_BIOS_GENERATION="$work/gen" ZLYME_LIBRARY_VOLUMES="$work/vol" ZLYME_UI_CLOCK=14:37 \
		SHARED_USERDATA_PATH="$work/shared" ZLYME_UI_SESSION_TASK="$work/task" \
		ZLYME_UI_POWER_DIR="$work/power" ZLYME_UI_PRELOADER_RESULT="$work/preloader-result" \
		timeout --foreground 120 "$work/zlyme-ui" --shell > "$work/$name.out" 2> "$work/$name.err" ||
		fail "$name failed ($(tail -n 8 "$work/$name.err"))"
}

# Titles of one dumped page, joined in order. Child rows are indented.
order() { grep -v '^  ' "$out/$1.tsv" | cut -f1 | paste -sd'|' -; }
child() { awk -v p="$2" -F'\t' '/^  /{if(on)print substr($1,3);next}{on=($1==p)}' "$out/$1.tsv" | paste -sd'|' -; }
choices() { awk -v p="$2" -F'\t' '$1==p{print $3}' "$out/$1.tsv"; }
description() { awk -v p="$2" -F'\t' '$1==p{print $4}' "$out/$1.tsv"; }
is() { [ "$2" = "$3" ] || fail "$1: got '$2', expected '$3'"; }

enter='wait screen=library ready=1
key left
key down
key down
wait screen=settings focus=rail
key right
wait screen=settings focus=content'

cat > "$work/tree.txt" << EOF
$enter
wait at=Network
shot $out/00-settings.png
key confirm
wait settings=Network
dump $out/network.tsv
shot $out/01-network.png
key confirm
wait settings=Wi-Fi
goto Scan networks
key confirm
wait settings=Wi-Fi settings-result=verified
dump $out/wifi.tsv
shot $out/02-wifi-scanned.png
goto A very long saved network 32 ch.
shot $out/02-wifi-long-name.png
goto Library guest
shot $out/02-wifi-end.png
goto Library guest
key confirm
wait settings=Library guest at=Connect
key back
wait settings=Wi-Fi at=Library guest
key back
wait settings=Network at=Wi-Fi
goto Bluetooth
key confirm
wait settings=Bluetooth
goto Scan devices
key confirm
wait settings=Bluetooth settings-result=verified
dump $out/bluetooth.tsv
shot $out/03-bluetooth.png
goto Headphones
key confirm
wait settings=Headphones at=Disconnect
shot $out/03-bluetooth-options.png
key back
wait settings=Bluetooth at=Headphones
key back
wait settings=Network at=Bluetooth
goto Proxy
key confirm
wait settings=Proxy
dump $out/proxy.tsv
shot $out/04-proxy.png
key back
goto SSH password
key confirm
wait picker=keyboard
shot $out/05-ssh-keyboard.png
key back
wait picker=none settings=Network
goto Samba password
shot $out/01-network-end.png
key back
wait screen=settings at=Network
goto Games
key confirm
wait settings=Games
dump $out/games.tsv
shot $out/10-games.png
key confirm
wait settings=RetroAchievements
dump $out/ra.tsv
shot $out/11-ra.png
goto Progress notifications
shot $out/11-ra-middle.png
goto Reset to defaults
shot $out/11-ra-end.png
key back
wait settings=Games at=RetroAchievements
goto Orphan per-ROM RetroArch configs
shot $out/10-games-middle.png
goto Reset Games defaults
shot $out/10-games-end.png
key back
wait screen=settings at=Games
goto Appearance
key confirm
wait screen=appearance at=Theme
shot $out/20-appearance.png
key down
wait at=Font
key down
wait at=Font style
key down
wait at=Color palette
goto Show Recents
key down
wait at=Folder backgrounds
key down
wait at=Input prompt style
key down
wait at=Reset to defaults
shot $out/20-appearance-end.png
key back
wait screen=settings at=Appearance
goto System
key confirm
wait settings=System
dump $out/system.tsv
shot $out/30-system.png
key confirm
wait settings=Display
dump $out/display.tsv
shot $out/31-display.png
key back
wait settings=System at=Display
goto Joysticks
key confirm
wait screen=controllers at=Test sticks
shot $out/32-joysticks.png
key down
wait at=Calibrate left
key down
wait at=Calibrate right
key down
wait at=Tune left deadzone
key confirm
wait screen=controller-tool sticks=live
shot $out/33-tune-left.png
key back
wait screen=controllers at=Tune left deadzone
key down
wait at=Tune right deadzone
key confirm
wait screen=controller-tool sticks=live
shot $out/33-tune-right.png
key back
wait screen=controllers at=Tune right deadzone
key down
wait at=Values
key confirm
wait screen=values controllers=on:virtual:composite0:nocal
shot $out/34-values.png
key back
wait screen=controllers at=Values
key down
wait at=Rumble strength
key down
wait at=Test rumble
shot $out/32-joysticks-end.png
key back
wait settings=System at=Joysticks
goto Storage
key confirm
wait screen=storage at=Eject library card
shot $out/35-storage.png
key down
wait at=PortMaster location
key down
wait at=Create game folders
key confirm
wait at=USB: card
shot $out/36-folders.png
key down
wait at=USB: usb
key back
wait screen=storage at=Create game folders
key down
wait at=Format removable storage
shot $out/35-storage-end.png
key back
wait settings=System at=Storage
goto Advanced
key confirm
wait settings=Advanced
dump $out/advanced.tsv
shot $out/37-advanced.png
goto Recovery
key confirm
wait settings=Recovery
dump $out/recovery.tsv
shot $out/38-recovery.png
key confirm
wait settings=Preloader status
shot $out/39-preloader.png
key back
wait settings=Recovery at=Preloader status
key back
wait settings=Advanced at=Recovery
goto Factory Reset
shot $out/37-advanced-end.png
key back
wait settings=System at=Advanced
goto Audio
key confirm
wait settings=Audio
dump $out/audio.tsv
shot $out/40-audio.png
key back
wait settings=System at=Audio
goto Time zone
key confirm
wait settings=Time zone
shot $out/41-timezone.png
key back
wait settings=System at=Time zone
shot $out/30-system-middle.png
goto Reset to defaults
shot $out/30-system-end.png
key menu
wait screen=quick
key back
wait settings=System at=Reset to defaults
key back
wait screen=settings at=System
goto Update
key confirm
wait settings=Update
dump $out/update-unchecked.tsv
shot $out/50-update-unchecked.png
goto Check for update
key confirm
wait settings=Update settings-result=verified at=Check for update
dump $out/update.tsv
shot $out/51-update-checked.png
goto Download and queue
key confirm
wait settings=Update settings-result=read ask=Download and queue? choice=Cancel
key confirm
wait settings=Update ask=none
key down
wait at=Notes
key confirm
wait settings=Notes
shot $out/52-notes.png
key right
shot $out/52-notes-page.png
key right
key right
shot $out/52-notes-end.png
key back
wait settings=Update at=Notes
shot $out/51-update-end.png
key back
wait screen=settings at=Update
goto About
key confirm
wait screen=about about=ready
shot $out/60-about.png
goto BusyBox
shot $out/60-about-end.png
key back
wait screen=settings at=About
quit
EOF
run tree

is Network "$(order network)" 'Wi-Fi|Bluetooth|Proxy|SSH password|Clear SSH password|Samba password'
is Wi-Fi "$(order wifi)" 'Wi-Fi|Country|Wi-Fi diagnostics|Scan networks|Home|Cafe|Cafe|A very long saved network 32 ch.|Neighbour|Library guest'
is 'connected network' "$(child wifi Home)" 'Disconnect|Forget'
is 'secured network' "$(child wifi Neighbour)" 'Enter Wi-Fi passcode'
is 'open network' "$(child wifi 'Library guest')" 'Connect'
is 'duplicate SSID' "$(choices wifi Cafe | paste -sd'|' -)" 'Saved · #3 · nearby|Saved · #7 · nearby'
is Bluetooth "$(order bluetooth)" 'Bluetooth|Scan devices|New pad|Headphones|Speaker'
is 'connected device' "$(child bluetooth Headphones)" 'Disconnect|Forget'
is 'paired device' "$(child bluetooth Speaker)" 'Connect|Forget'
is 'new device' "$(child bluetooth 'New pad')" 'Pair'
is Proxy "$(order proxy)" 'Proxy|Protocol|Host|Port|Test proxy'
is 'proxy protocol' "$(choices proxy Protocol)" '*HTTP|SOCKS5'
is Games "$(order games)" 'RetroAchievements|Clean junk|Orphan saves / states|Orphan boxart|Orphan game preferences|Clear Recents|Reset RetroArch core options|Reset RetroArch configuration|Reset standalone settings|Reset PortMaster|Orphan per-ROM RetroArch configs|Show empty systems|Save state notification|Screenshot notification|Screenshot notification duration|Reset Games defaults'
is RetroAchievements "$(order ra)" 'Enable Achievements|Username|Password|Authenticate|Status|Show notifications|Show challenge indicators|Progress notifications|Reset to defaults'
is System "$(order system)" 'Display|Joysticks|Storage|Advanced|Audio|Status LED|Suspend timeout|Show clock|Show 24h time format|Time zone|Haptic feedback|Keep awake on USB|Backup now|Restore backup|Reset to defaults'
is 'status LED' "$(choices system 'Status LED')" '*Auto|Green|Red|Off'
is 'suspend timeout' "$(choices system 'Suspend timeout')" 'Never|5s|10s|15s|30s|45s|60s|90s|2m|4m|6m|*10m'
is 'account name' "$(choices ra Username)" player
is Display "$(order display)" 'Panel refresh|Screen timeout|Display resolution|Reset to defaults'
is 'screen timeout' "$(choices display 'Screen timeout')" 'Never|5s|10s|15s|30s|45s|60s|90s|*2m|4m|6m|10m'
is 'panel refresh' "$(choices display 'Panel refresh')" '*60 Hz|50 Hz (PAL)|40 Hz'
# Retained help text is from the pinned my355 menu; suspend documents native Never.
is 'Bluetooth description' "$(description network 'Bluetooth')" 'Pair HID controllers and headsets'
is 'Proxy description' "$(description network 'Proxy')" 'HTTP or SOCKS5 for applications. Not a VPN.'
is 'Clear SSH password description' "$(description network 'Clear SSH password')" 'Remove the SSH password. SSH stays on.'
is 'Proxy description' "$(description proxy 'Proxy')" 'Off leaves applications direct.'
is 'Protocol description' "$(description proxy 'Protocol')" 'SOCKS5 resolves names through the proxy.'
is 'Wi-Fi diagnostics description' "$(description wifi 'Wi-Fi diagnostics')" 'Write extra WiFi logs.'
is 'Suspend timeout description' "$(description system 'Suspend timeout')" 'Time before device goes to sleep after screen is off (5-600s). Never disables it. Not while charging.'
is 'Show 24h time format description' "$(description system 'Show 24h time format')" 'Show clock in the 24hrs time format'
is 'Panel refresh description' "$(description display 'Panel refresh')" 'DSI modes from the ROCKNIX panel timings (60 / 50 / 40).'
is 'Screen timeout description' "$(description display 'Screen timeout')" 'Period of inactivity before screen turns off (0-600s)'
is 'Display resolution description' "$(description display 'Display resolution')" 'Cycle an attached HDMI connector.'
is 'Advanced description' "$(description system 'Advanced')" 'GPU, power features, logs, reset, and recovery.'
is 'Storage description' "$(description system 'Storage')" 'Library cards, game folders, PortMaster, and formatting.'
is 'Recovery description' "$(description advanced 'Recovery')" 'Preloader status, MASKROM recovery, and stock restore.'
is 'RetroAchievements description' "$(description games 'RetroAchievements')" 'Achievement tracking settings'
is 'Clean junk description' "$(description games 'Clean junk')" 'Remove desktop metadata and trash folders.'
is 'Orphan saves / states description' "$(description games 'Orphan saves / states')" 'Remove saves whose ROM is missing from that same card.'
is 'Orphan boxart description' "$(description games 'Orphan boxart')" 'Remove artwork whose ROM is missing.'
is 'Orphan game preferences description' "$(description games 'Orphan game preferences')" 'Remove settings for games that no longer exist.'
is 'Clear Recents description' "$(description games 'Clear Recents')" 'Clear the Recently Played list.'
is 'Reset RetroArch core options description' "$(description games 'Reset RetroArch core options')" 'Reset per-core RetroArch options.'
is 'Orphan per-ROM RetroArch configs description' "$(description games 'Orphan per-ROM RetroArch configs')" 'Remove per-ROM RetroArch configs whose ROM is missing.'
is 'Enable Achievements description' "$(description ra 'Enable Achievements')" 'Enable RetroAchievements integration'
is 'Authenticate description' "$(description ra 'Authenticate')" 'Test credentials and retrieve API token'
is 'Show notifications description' "$(description ra 'Show notifications')" 'Show achievement unlock notifications'
is 'Show challenge indicators description' "$(description ra 'Show challenge indicators')" 'Show a trophy indicator while a challenge achievement is active'
is Advanced "$(order advanced)" 'GPU|CPU undervolt|ZRAM swap|USB OTG (top)|HDMI port|Second SD slot|System logs|Recovery|Reset Settings|Factory Reset'
is GPU "$(choices advanced GPU)" 'Panfrost|*libmali'
is 'CPU undervolt' "$(choices advanced 'CPU undervolt')" '*Off|L1|L2|L3'
is Recovery "$(order recovery)" 'Preloader status|Arm MASKROM recovery|Disarm MASKROM recovery|Restore stock preloader'
is 'preloader page' "$(child recovery 'Preloader status')" 'Preloader|Recovery|Source backup|Stock restore|Battery'
is 'update before a check' "$(order update-unchecked)" 'Channel|Installed|Available|Check for update|Download and queue|Notes'
is 'update after a check' "$(order update)" "$(order update-unchecked)"
is 'download before a check' "$(choices update-unchecked 'Download and queue')" Unavailable
is 'release page' "$(child update Available)" 'Release|Installed root|Transport|Size'
is 'notes' "$(child update Notes | tr '|' '\n' | wc -l | tr -d ' ')" 30
! grep -Fq fixture "$out/ra.tsv" || fail "a stored account password was shown"
! grep -Eq '^(wifi (reconnect|connect|disconnect|forget)|bluetooth (pair |connect|disconnect|forget))' "$work/calls" ||
	fail "browsing the tree ran a connection action"
is 'start pulse' "$(grep -c '^ff ' "$work/calls")" 1
grep -qx 'ff pulse' "$work/calls" || fail "the start pulse did not use the pad helper"

# The Audio page reports the effective route, independently of saved Automatic.
is 'Bluetooth active route' "$(choices audio 'Active route')" Bluetooth
is 'saved output' "$(choices audio Output)" '*Automatic|Speaker or headphones|HDMI|Bluetooth'
cat > "$work/audio-route.txt" << EOF
$enter
goto System
key confirm
wait settings=System
goto Audio
key confirm
wait settings=Audio
dump $out/audio-route.tsv
quit
EOF
for route in codec hdmi missing failed; do
    run audio-route ZLYME_TEST_AUDIO_ROUTE="$route"
    case "$route" in
        codec) expected='Speaker or headphones' ;;
        hdmi) expected=HDMI ;;
        *) expected=Unavailable ;;
    esac
    is "$route active route" "$(choices audio-route 'Active route')" "$expected"
    is "$route saved output" "$(choices audio-route Output)" '*Automatic|Speaker or headphones|HDMI|Bluetooth'
done

# Forget asks inside Options, keeps the exact ID and SSID, and Back cancels.
cat > "$work/forget.txt" << EOF
$enter
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi
goto Cafe
key confirm
wait settings=Cafe at=Connect
key down
wait at=Forget
key confirm
wait settings=Cafe ask=Forget Cafe? choice=Cancel
shot $out/02-wifi-forget-ask.png
key back
wait settings=Cafe ask=none settings-message=Cancelled
key confirm
wait ask=Forget Cafe? choice=Cancel
key right
wait choice=Forget
key left
wait choice=Cancel
key confirm
wait settings=Cafe ask=none settings-message=Cancelled
key confirm
wait ask=Forget Cafe?
key right
key confirm
wait settings=Wi-Fi settings-result=verified at=Scan networks
dump $out/wifi-forgot.tsv
quit
EOF
run forget
is 'forget call' "$(grep -c '^wifi forget-id 3 Cafe$' "$work/calls")" 1
is 'after forget' "$(order wifi-forgot)" 'Wi-Fi|Country|Wi-Fi diagnostics|Scan networks|Home|Cafe|A very long saved network 32 ch.'

# A failed action refreshes the list without its scan rows. Confirm must not
# reach the device or network that took the old position, or a namesake.
: > "$work/twin"
: > "$work/calls"
cat > "$work/moved.txt" << EOF
$enter
key confirm
wait settings=Network
goto Bluetooth
key confirm
wait settings=Bluetooth
goto Scan devices
key confirm
wait settings=Bluetooth settings-result=verified
goto Headphones
key confirm
wait settings=Headphones at=Pair
key confirm
wait settings=Bluetooth settings-result=failed at=Scan devices
key back
wait settings=Network at=Bluetooth
key up
wait at=Wi-Fi
key confirm
wait settings=Wi-Fi
goto Scan networks
key confirm
wait settings=Wi-Fi settings-result=verified
goto Neighbour
key confirm
wait settings=Neighbour at=Enter Wi-Fi passcode
key confirm
wait picker=keyboard
key confirm
key aux
wait picker=none settings=Wi-Fi settings-result=failed at=Scan networks
quit
EOF
run moved
rm -f "$work/twin"
is 'failed pair' "$(grep '^bluetooth \(pair \|connect\|disconnect\|forget\)' "$work/calls")" 'bluetooth pair AA:BB:CC:DD:EE:04'
! grep -Eq '^wifi (reconnect|connect|disconnect|forget)' "$work/calls" || fail "a refused passcode reached a network"

# Disconnect names one network. Another one may be connected by then.
: > "$work/calls"
: > "$work/roamed"
cat > "$work/roam.txt" << EOF
$enter
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi
goto Home
key confirm
wait settings=Home at=Disconnect
key confirm
wait settings=Wi-Fi settings-result=failed settings-message=no longer at=Home
quit
EOF
run roam
rm -f "$work/roamed"
! grep -q '^wifi disconnect' "$work/calls" || fail "Disconnect dropped another network"
: > "$work/no-status"
sed 's/settings-message=no longer/settings-message=could not be read/' "$work/roam.txt" > "$work/unread.txt"
run unread
rm -f "$work/no-status"
! grep -q '^wifi disconnect' "$work/calls" || fail "Disconnect ran with an unread connection"

# Preference rows can disappear when their file stops being readable. The
# selection must not slide onto Backup now.
cp "$work/shell.conf" "$work/shell.keep" 2>/dev/null || : > "$work/shell.keep"
: > "$work/calls"
: > "$work/damage"
cat > "$work/gone.txt" << EOF
$enter
goto System
key confirm
wait settings=System
goto Show 24h time format
key right
key confirm
wait settings=System settings-result=failed at=Display
quit
EOF
run gone
rm -f "$work/damage" "$work/shell.conf"
[ ! -s "$work/shell.keep" ] || cp "$work/shell.keep" "$work/shell.conf"
! grep -q '^backup backup' "$work/calls" || fail "a vanished row ran a backup"

# Cards come and go while Storage is open. The selection and a question follow
# the chosen row, and a finished job reports behind Quick Menu.
: > "$work/calls"
: > "$work/slow"
cat > "$work/cards.txt" << EOF
$enter
goto System
key confirm
wait settings=System
goto Storage
key confirm
wait screen=storage at=Eject library card
shell : > "$work/libs"; printf '1.5\n' > "$work/gen"
wait at=Libraries
key right
shell printf '%s\n' "$work/none" > "$work/libs"; printf '2\n' > "$work/gen"
wait storage=$work/none:missing:uuid-none at=Eject library card
goto Create game folders
shell printf '%s\n%s\n' "$work/card" "$work/usb" > "$work/libs"; printf '3\n' > "$work/gen"
wait storage=$work/card:ok:uuid-tree-card|$work/usb:ok:uuid-tree-usb at=Create game folders
key confirm
wait at=USB: card
key down
wait at=USB: usb
key confirm
wait ask=USB: usb
shell printf '4\n' > "$work/gen"
wait storage=$work/card:ok:uuid-tree-card|$work/usb:ok:uuid-tree-usb at=USB: usb ask=none
key confirm
wait at=USB: usb ask=USB: usb
shell printf '%s\n' "$work/card" > "$work/libs"; printf '5\n' > "$work/gen"
wait storage=$work/card:ok:uuid-tree-card at=Create game folders ask=none
key confirm
wait at=USB: card ask=none
key menu
wait screen=quick
shell sed 's/uuid-tree-card/uuid-tree-other/' "$work/vol" > "$work/vol.new"; mv "$work/vol.new" "$work/vol"; printf '6\n' > "$work/gen"
wait storage=$work/card:ok:uuid-tree-other
key back
wait screen=storage at=USB: card storage-message=none
key confirm
wait ask=USB: card choice=Cancel
key right
key confirm
wait storage-message=Creating
key menu
wait screen=quick
shell rm "$work/slow"
wait storejob=idle
key back
wait screen=storage at=USB: card storage-message=Game folders created on USB: card
key back
wait at=Create game folders
key back
wait settings=System at=Storage
key confirm
wait screen=storage storage-message=none
quit
EOF
printf '%s\tuuid-none\n' "$work/none" >> "$work/vol"
run cards
is 'folder calls' "$(grep '^\(populate\|portmaster\)' "$work/calls")" "populate $work/card"
printf '%s\n' "$work/card" "$work/usb" > "$work/libs"

# PortMaster location shows what its owner reports: after a failed list, after a
# save that could not be read back, and after the chosen card changed.
cat > "$work/pm.txt" << EOF
$enter
goto System
key confirm
wait settings=System
goto Storage
key confirm
wait screen=storage
goto PortMaster location
wait storage-detail=Unavailable
key back
wait settings=System
key confirm
wait screen=storage
goto PortMaster location
wait storage-detail=USB: card
shell : > "$work/no-pm-get"
key right
wait storage-message=PortMaster location could not be checked
wait storage-detail=USB: usb
shell printf '%s\n' "$work/card" > "$work/pm"; printf '7\n' > "$work/gen"
wait storage=$work/card:ok:uuid-tree-other|$work/usb:ok:uuid-tree-usb
wait storage-detail=USB: card
quit
EOF
: > "$work/no-pm-list"
run pm
rm -f "$work/no-pm-list" "$work/no-pm-get" "$work/pm"

# A read that fails is not Off, Not set or Not authenticated.
mv "$bin/zlyme-wifi" "$work/wifi.keep"
mv "$bin/zlyme-proxy" "$work/proxy.keep"
printf '#!/bin/sh\nexit 1\n' > "$bin/zlyme-wifi"
cp "$bin/zlyme-wifi" "$bin/zlyme-proxy"
chmod 0755 "$bin/zlyme-wifi" "$bin/zlyme-proxy"
mv "$work/ra-policy" "$work/ra.keep" 2>/dev/null || :
mkdir "$work/ra-policy"
cat > "$work/unreadable.txt" << EOF
$enter
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi
dump $out/wifi-unread.tsv
key back
wait settings=Network
goto Proxy
key confirm
wait settings=Proxy
dump $out/proxy-unread.tsv
key back
wait settings=Network
key back
wait screen=settings
goto Games
key confirm
wait settings=Games
dump $out/games-unread.tsv
key confirm
wait settings=RetroAchievements
dump $out/ra-unread.tsv
key back
wait settings=Games
key back
wait screen=settings
goto System
key confirm
wait settings=System
goto Display
key confirm
wait settings=Display
dump $out/display-unread.tsv
quit
EOF
: > "$work/no-mode"
run unreadable
rm -f "$work/no-mode"
mv "$work/wifi.keep" "$bin/zlyme-wifi"
mv "$work/proxy.keep" "$bin/zlyme-proxy"
rmdir "$work/ra-policy"
mv "$work/ra.keep" "$work/ra-policy" 2>/dev/null || :
is 'unread Wi-Fi diagnostics' "$(choices wifi-unread 'Wi-Fi diagnostics')" Unavailable
is 'unread proxy host' "$(choices proxy-unread Host)" Unavailable
is 'unread proxy port' "$(choices proxy-unread Port)" Unavailable
is 'unread notification' "$(choices games-unread 'Save state notification')" Unavailable
is 'unread account order' "$(order ra-unread)" "$(order ra)"
is 'unread HDMI mode' "$(grep '^Display resolution' "$out/display-unread.tsv" | cut -f3)" Unavailable
is 'unread account' "$(cut -f3 "$out/ra-unread.tsv" | sort -u | paste -sd'|' -)" Unavailable

# Appearance starts clean on every visit.
cat > "$work/again.txt" << EOF
$enter
goto Appearance
key confirm
wait screen=appearance at=Theme
goto Font style
key right
shot $out/22-appearance-draft.png
key back
key back
wait screen=settings at=Appearance
key confirm
wait screen=appearance at=Theme
shot $out/22-appearance-again.png
quit
EOF
run again
cmp -s "$out/22-appearance-again.png" "$out/20-appearance.png" || fail "Appearance kept a message from an earlier visit"

# Custom colors sit beside the palette. A discarded Custom palette leaves no
# focus on a row that no longer exists.
cat > "$work/colors.txt" << EOF
$enter
goto Appearance
key confirm
wait screen=appearance
goto Color palette
key left
wait at=Color palette
key down
wait at=Main color
key down
wait at=Primary accent
key down
wait at=Secondary accent
key down
wait at=List text
key down
wait at=List text selected
key down
wait at=Hint info
key down
wait at=Background
shot $out/21-appearance-custom.png
key down
wait at=Show Recents
key up
wait at=Background
key back
wait at=Color palette
key back
wait screen=settings at=Appearance
quit
EOF
[ -n "${ZLYME_UI_TREE_APPEARANCE:-}" ] || run colors

# The Haptic preference turns the pulse off.
printf 'zlyme-shell 1\nhaptics=0\nend\n' > "$work/shell.conf"
: > "$work/calls"
printf '%s\nquit\n' "$enter" > "$work/quiet.txt"
run quiet
! grep -q '^ff ' "$work/calls" || fail "a pulse ran with Haptic feedback off"

# Actions that need a question. Nothing runs before the last Confirm.
open() {
	printf '%s\n' "$enter"
	for name_ in "$@"; do
		printf 'goto %s\nkey confirm\n' "$name_"
	done
}
called() { grep -v ' status' "$work/calls" | grep "^$1" | paste -sd'|' - || true; }

: > "$work/calls"
{ open System Storage; cat << EOF
wait screen=storage at=Eject library card
key confirm
wait ask=USB: card, USB: usb choice=Cancel
shot $out/70-eject-ask.png
key back
wait ask=none storage-message=Cancelled
shell : > "$work/busy"
key confirm
wait ask=Eject
key right
key confirm
wait storage-message=was not ejected
shell rm "$work/busy"
key confirm
wait ask=Eject choice=Cancel
key right
key confirm
wait storage-message=can be removed
goto Format removable storage
key confirm
wait at=GAMES storage-detail=exFAT
shot $out/70-format.png
key right
wait storage-detail=ext4
key confirm
wait ask=Erase GAMES? /dev/sda1 becomes an empty ext4 card. ALL DATA WILL BE LOST. choice=Cancel
shot $out/71-format-ask.png
key back
wait ask=none storage-message=Cancelled
key left
wait storage-detail=exFAT storage-message=none
key confirm
wait ask=Erase GAMES? /dev/sda1 becomes an empty exFAT card
shell printf '/dev/sda1\\tOTHER\\t9-100\\n' > "$work/media"
key right
key confirm
wait storage-message=Another card is in the slot
wait at=OTHER
key confirm
wait ask=Erase OTHER?
key right
key confirm
wait storage-message=Format finished
key back
wait at=Format removable storage
quit
EOF
} > "$work/media.txt"
run media
is 'eject calls' "$(called storage)" 'storage eject|storage eject'
is 'format calls' "$(called format)" \
	'format format /dev/sda1 exfat ZLYME-LIB 7-100|format format /dev/sda1 exfat ZLYME-LIB 9-100'

# No number of presses of A runs a destructive command. Quick Menu, a card that
# comes or goes, and leaving the page withdraw the question.
tool zlyme-game-cleanup << EOF
#!/bin/sh
[ "\${2:-}" = --dry-run ] && { printf 'COUNT=2\n'; exit 0; }
printf 'cleanup %s\n' "\$*" >> "$work/calls"
printf 'COUNT=2\n'
EOF
tool zlyme-reset << EOF
#!/bin/sh
printf 'reset %s\n' "\$*" >> "$work/calls"
EOF
rm -f "$work/task"
printf '/dev/sda1\tGAMES\t7-100\n' > "$work/media"
mkdir -p "$work/appear"
printf 'zlyme-appearance 1\ntheme\tdefault\nfont\tdejavu\nend\n' > "$work/appear/appearance.tsv"
while IFS='|' read -r name page title accept calls; do
	[ -n "$name" ] || continue
	: > "$work/calls"
	rm -f "$work/early"
	cp "$work/appear/appearance.tsv" "$work/appear.before"
	{
		case "$page" in
			Format) open System Storage; printf 'goto Format removable storage\nkey confirm\nwait at=GAMES\n' ;;
			-) open System ;;
			Games|Network|Appearance) open "$page" ;;
			*) open System "$page" ;;
		esac
		printf 'goto %s\n' "$title"
		for press in 1 2 3; do
			printf 'key confirm\nwait picker=confirm choice=Cancel\nkey confirm\nwait picker=none\n'
		done
		printf 'key confirm\nwait picker=confirm choice=Cancel\nkey right\nwait choice=%s\nkey menu\nwait picker=none\n' "$accept"
		if [ "$page" != Appearance ]; then
			printf 'key confirm\nwait picker=confirm choice=Cancel\nkey right\n'
			printf 'shell printf "%s-changed\\n" > "%s"\nwait picker=none\n' "$name" "$work/gen"
		fi
		printf 'shell { ! grep -qE "^(%s)" "%s" && [ ! -e "%s" ] && cmp -s "%s" "%s"; } || : > "%s"\n' "$calls" \
			"$work/calls" "$work/task" "$work/appear.before" "$work/appear/appearance.tsv" "$work/early"
		printf 'wait at=%s%s\n' "$title" "$([ "$page" != Format ] || echo ' format-list=ready')"
		printf 'key confirm\nwait picker=confirm choice=Cancel\nkey right\nkey confirm\n'
		case "$calls" in
			appearance) printf 'wait screen=appearance picker=none\nshell i=0; while [ $i -lt 100 ] && cmp -s "%s" "%s"; do sleep 0.05; i=$((i + 1)); done\nquit\n' \
				"$work/appear.before" "$work/appear/appearance.tsv" ;;
			task) printf 'wait closed=never\n' ;;
			*) printf 'shell i=0; while [ $i -lt 100 ] && ! grep -qE "^(%s)" "%s"; do sleep 0.05; i=$((i + 1)); done\nquit\n' \
				"$calls" "$work/calls" ;;
		esac
	} > "$work/repeat-$name.txt"
	run "repeat-$name"
	[ ! -e "$work/early" ] || fail "$name ran without a chosen answer"
	case "$calls" in
		appearance) ! cmp -s "$work/appear.before" "$work/appear/appearance.tsv" || fail "$name did not run when it was chosen" ;;
		task) [ -s "$work/task" ] || fail "$name did not run when it was chosen" ;;
		*) grep -qE "^($calls)" "$work/calls" || fail "$name did not run when it was chosen" ;;
	esac
	rm -f "$work/task"
done << 'EOF'
eject|Storage|Eject library card|Eject|storage eject
format|Format|GAMES|Erase|format format
backup|-|Backup now|Backup|backup backup
restore|-|Restore backup|Restore|task
reset|Advanced|Reset Settings|Reset|task
factory|Advanced|Factory Reset|Reset|task
system|-|Reset to defaults|Reset|ctl
display|Display|Reset to defaults|Reset|ctl
appearance|Appearance|Reset to defaults|Reset|appearance
ssh|Network|Clear SSH password|Clear|ssh clear
junk|Games|Clean junk|Delete|cleanup
saves|Games|Orphan saves / states|Delete|cleanup
art|Games|Orphan boxart|Delete|cleanup
prefs|Games|Orphan game preferences|Delete|cleanup
recents|Games|Clear Recents|Clear|cleanup
cores|Games|Reset RetroArch core options|Reset|cleanup
config|Games|Reset RetroArch configuration|Reset|cleanup
standalone|Games|Reset standalone settings|Reset|cleanup
romcfg|Games|Orphan per-ROM RetroArch configs|Delete|cleanup
portmaster|Games|Reset PortMaster|Reset|reset
EOF
rm -f "$work/appear/appearance.tsv"
printf '/dev/sda1\tGAMES\t7-100\n/dev/mmcblk1p1\tCARD\t8-100\n' > "$work/media"

# Reset, Factory Reset and Restore end the shell and leave the work to the session.
for item in 'reset|Advanced|Reset Settings|Reset Settings?' 'factory|Advanced|Factory Reset|Factory Reset?' \
	'restore||Restore backup|Restore backup?'; do
	IFS='|' read -r task page title ask << EOF
$item
EOF
	rm -f "$work/task"
	{
		if [ -n "$page" ]; then open System "$page"; else open System; fi
		cat << EOF
goto $title
key confirm
wait ask=$ask choice=Cancel
shell [ ! -e "$work/task" ]
shot $out/72-$task-ask.png
key back
wait ask=none settings-message=Cancelled
key confirm
wait ask=$ask choice=Cancel
key right
key confirm
wait closed=never
EOF
	} > "$work/$task.txt"
	run "$task"
	is "$task task" "$(cat "$work/task" 2>/dev/null)" "$task"
done
is 'restore checks the backup' "$(called backup)" 'backup stage-restore'
: > "$work/bad-backup"
rm -f "$work/task"
{ open System; printf 'goto Restore backup\nkey confirm\nwait ask=Restore backup?\nkey right\nkey confirm\nwait settings-message=Nothing was changed\nquit\n'; } > "$work/restore-bad.txt"
run restore-bad
[ ! -e "$work/task" ] || fail "a damaged backup was handed to the session"
rm -f "$work/bad-backup"
printf 'zlyme44\n' > "$work/backup-kind"
{ open System; printf 'goto Restore backup\nkey confirm\nwait ask=Restore backup? choice=Cancel\nkey right\nkey confirm\nwait closed=never\n'; } > "$work/restore-old.txt"
run restore-old
is 'zlyme44 backup' "$(cat "$work/task" 2>/dev/null)" restore
rm -f "$work/backup-kind" "$work/task"

# Recovery: Cancel is first, each write asks twice, and one verified write
# leaves only Shut down and Restart.
recovery() { open System Advanced Recovery; cat; }
: > "$work/calls"
recovery << EOF > "$work/arm.txt"
goto Arm MASKROM recovery
key confirm
wait settings=Arm MASKROM recovery at=Cancel
shot $out/73-arm.png
key confirm
wait settings=Recovery at=Arm MASKROM recovery
key confirm
wait at=Cancel
key down
key confirm
wait ask=Arm MASKROM recovery? choice=Cancel
shot $out/73-arm-final.png
key back
wait ask=none settings-message=Cancelled
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
wait settings=Recovery settings-result=verified at=Shut down settings-message=To enter MASKROM
shot $out/73-armed.png
key back
wait settings=Advanced
goto Recovery
key confirm
wait settings=Recovery
dump $out/recovery-armed.tsv
quit
EOF
run arm
is 'arm calls' "$(called preloader)" 'preloader prepare-recovery|preloader arm-recovery'
rm -f "$work/preloader-result"
is 'after a write' "$(cut -f3 "$out/recovery-armed.tsv" | grep -c Unavailable)" 3
printf 'recovery\n' > "$work/preloader-mode"
for item in 'disarm|Disarm MASKROM recovery|disarm-recovery' 'stock|Restore stock preloader|restore'; do
	IFS='|' read -r name title verb << EOF
$item
EOF
	: > "$work/calls"
	printf 'write attempt 1\nprevious preloader restored and verified.\n' > "$work/preloader-says"
	recovery << EOF > "$work/$name.txt"
goto $title
key confirm
wait at=Cancel
key down
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
wait settings=Recovery settings-result=failed settings-message=was restored and verified
shell printf 'CRITICAL: rollback could not be verified.\\n' > "$work/preloader-says"
goto $title
key confirm
wait at=Cancel
key down
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
key back
wait settings=Recovery settings-result=failed settings-message=CRITICAL
key back
wait settings=Advanced
goto Recovery
key confirm
wait settings=Recovery settings-message=CRITICAL
dump $out/recovery-$name.tsv
quit
EOF
	echo 1 > "$work/preloader-slow"
	run "$name"
	rm -f "$work/preloader-slow"
	is "$name calls" "$(called preloader)" "preloader $verb|preloader $verb"
	is "$name after a critical failure" "$(cut -f3 "$out/recovery-$name.tsv" | grep -c Unavailable)" 3
	# A game restarts the frontend. The warning stays until the next boot.
	recovery << EOF > "$work/again.txt"
wait settings=Recovery settings-message=CRITICAL
dump $out/recovery-again.tsv
quit
EOF
	run again
	is "$name after a restart of the frontend" "$(cut -f3 "$out/recovery-again.tsv" | grep -c Unavailable)" 3
	rm -f "$work/preloader-result"
done
# A refusal before any write names its reason and can be tried again.
printf 'zlyme-preloader: battery 10%% and no charger\n' > "$work/preloader-says"
recovery << EOF > "$work/refused.txt"
goto Disarm MASKROM recovery
key confirm
wait at=Cancel
key down
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
wait settings=Recovery settings-result=failed settings-message=Disarm failed. battery 10% and no charger
dump $out/recovery-refused.tsv
quit
EOF
run refused
is 'after a refusal' "$(cut -f3 "$out/recovery-refused.tsv" | grep -c Unavailable)" 1
rm -f "$work/preloader-says"
recovery << EOF > "$work/off.txt"
goto Disarm MASKROM recovery
key confirm
wait at=Cancel
key down
key confirm
wait picker=confirm choice=Cancel
key right
key confirm
wait at=Shut down
key confirm
wait closed=never
EOF
mkdir -p "$work/power"
run off
[ -e "$work/power/poweroff" ] || fail "Shut down after a write was not asked for"
rm -rf "$work/power" "$work/preloader-mode" "$work/preloader-result"

# Calibration saves the captured range and a stable center of that stick.
: > "$work/calls"
printf 'YL=%s XL=%s YR=128 XR=128\n' 20 128 128 20 230 128 128 230 128 128 60 60 200 200 128 40 > "$work/raw"
for n in 1 2 3 4; do printf 'YL=126 XL=129 YR=0 XR=0\nYL=127 XL=130 YR=0 XR=0\n'; done > "$work/raw-center"
{ open System Joysticks; cat << EOF
wait screen=controllers
goto Calibrate left
key confirm
wait screen=controller-tool sticks=live
sleep 900
shot $out/74-calibrate.png
key confirm
sleep 100
shell mv "$work/raw-center" "$work/raw"
sleep 1200
shot $out/74-calibrate-center.png
shell : > "$work/cal-refused"
key confirm
wait stick-message=Calibration was not saved
shell rm "$work/cal-refused"
key confirm
wait stick-message=Calibration saved
key confirm
wait screen=controllers at=Calibrate left
quit
EOF
} > "$work/calibrate.txt"
run calibrate
is 'calibration calls' "$(called cal)" \
	'cal set-calibration left 20 129 230 20 126 230|cal set-calibration left 20 129 230 20 126 230'
echo "zlyme-ui settings tree ok"
