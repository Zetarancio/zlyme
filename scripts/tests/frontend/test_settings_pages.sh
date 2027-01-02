#!/bin/sh
# Settings: drafts, saved values, cleanup actions and the restart question.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

game_card a uuid-b beta.gb

cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
if [ "\$1" = link ]; then
	touch "\$0.started"
	sleep 1
	touch "\$0.done"
fi
if [ "\$1" = status ]; then
	printf '%s\n' 'bssid=00:11:22:33:44:55' 'wpa_state=COMPLETED'
	exit 0
fi
printf '%s\n' 'wifi=connected'
EOF
chmod 0755 "$work/zlyme-wifi"
rm -f "$work/zlyme-wifi.started" "$work/zlyme-wifi.done"
cat > "$work/settings-page.txt" << EOF
wait screen=library ready=1
key left
wait screen=library focus=rail
key down
key down
wait screen=settings focus=rail
key right
wait screen=settings focus=content
wait screen=settings row=0
key confirm
wait screen=settings-page
shell sh -c 'i=0; while [ ! -f "\$1.started" ] && [ "\$i" -lt 8 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.started" && test ! -f "\$1.done"' sh "$work/zlyme-wifi"
key back
wait screen=settings row=0
quit
EOF
run_script settings-page "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/settings-page.txt" key
cat > "$work/settings-after-controllers.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Joysticks
key confirm
wait screen=controllers
goto Values
key confirm
wait screen=values
key back
key back
key back
wait screen=settings row=3
quit
EOF
run_script settings-after-controllers "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/settings-after-controllers.txt" key

# Settings drafts, country preservation, and controller graphics.
mkdir -p "$work/set-card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/set-card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/set-card" > "$work/set-libs"
printf '%s\n' 1 > "$work/set-gen"
printf '%s\t%s\n' "$work/set-card" uuid-set > "$work/set-vol"
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
cfg_write() {
	[ -n "${ZLYME_CFG:-}" ] || return 0
	mkdir -p "$ZLYME_CFG/zlyme"
	printf '%s\n' "$2" > "$ZLYME_CFG/zlyme/$1"
}
if [ "$1" = get ]; then
	if [ -f "$0.fail-$2" ]; then
		exit 1
	fi
	if [ -f "$0.lie-$2" ]; then
		cat "$0.lie-$2"
		exit 0
	fi
	if [ -f "$0.$2" ]; then
		cat "$0.$2"
		exit 0
	fi
	printf '%s\n' off
	exit 0
fi
if [ "$1" = set ]; then
	printf '%s\n' "$2=$3" >> "$0.writes"
	if [ -f "$0.fail-set-$2" ]; then
		exit 1
	fi
	printf '%s\n' "$3" > "$0.$2"
	cfg_write "$2" "$3"
	exit 0
fi
if [ "$1" = apply-led ] || [ "$1" = apply-zram ] || [ "$1" = apply-refresh ] || [ "$1" = apply-hdmi-mode ]; then
	if [ -f "$0.fail-$1" ]; then
		exit 1
	fi
	exit 0
fi
if [ "$1" = hdmi-modes ]; then
	if [ -f "$0.hdmi-modes" ]; then
		cat "$0.hdmi-modes"
	fi
	exit 0
fi
if [ "$1" = apply-logs ]; then
	printf '%s\n' started > "$0.apply-logs.started"
	if [ -f "$0.hang-apply-logs" ]; then
		sleep 4
	fi
	printf '%s\n' done > "$0.apply-logs.done"
	if [ -f "$0.fail-apply-logs" ]; then
		exit 1
	fi
	exit 0
fi
if [ "$1" = apply-overlays ]; then
	printf '%s\n' apply-overlays >> "$0.overlays"
	printf '%s\n' started > "$0.apply-overlays.started"
	if [ -f "$0.hang-apply-overlays" ]; then
		sleep 16
	elif [ -f "$0.hang-apply-overlays-short" ]; then
		sleep 3
	fi
	printf '%s\n' done > "$0.apply-overlays.done"
	if [ -f "$0.fail-apply-overlays" ]; then
		exit 1
	fi
	exit 0
fi
exit 1
EOF
printf '%s\n' off > "$work/zlyme-ctl.hdmi"
printf '%s\n' battery > "$work/zlyme-ctl.led"
printf '%s\n' off > "$work/zlyme-ctl.zram"
printf '%s\n' 60 > "$work/zlyme-ctl.refresh"
: > "$work/zlyme-ctl.display_mode"
printf '%s\n' 1280x720 1920x1080 > "$work/zlyme-ctl.hdmi-modes"
printf '%s\n' off > "$work/zlyme-ctl.logs"
printf '%s\n' libmali > "$work/zlyme-ctl.gpu"
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
printf '%s\n' on > "$work/zlyme-ctl.otg"
printf '%s\n' on > "$work/zlyme-ctl.sd2"
cat > "$work/zlyme-bootcfg" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-bootcfg.calls"
case "\$1" in
capture)
	printf 'captured\n' > "\$2"
	exit 0
	;;
dirty)
	[ -f "$work/bootcfg.dirty" ] && exit 0
	exit 1
	;;
esac
exit 2
EOF
chmod 0755 "$work/zlyme-bootcfg"
: > "$work/zlyme-bootcfg.calls"
rm -f "$work/bootcfg.dirty"
cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
case "$1" in
link) printf 'wifi=disconnected\n' ;;
country)
	if [ -n "${2:-}" ]; then
		printf '%s\n' "$2" >> "$0.writes"
		printf '%s\n' "$2" > "$0.code"
		printf '%s\n' "$2"
	else
		cat "$0.code" 2>/dev/null || printf 'FR\n'
	fi ;;
profiles) printf 'network id / ssid / bssid / flags\n' ;;
status) printf 'wpa_state=DISCONNECTED\n' ;;
*) exit 1 ;;
esac
EOF
printf '%s\n' FR > "$work/zlyme-wifi.code"
chmod 0755 "$work/zlyme-ctl" "$work/zlyme-wifi"

cat > "$work/settings-draft.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
goto System
key confirm
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
goto HDMI port
shot $visual_dir/settings-hdmi-saved.png
key right
wait settings-draft=1
shot $visual_dir/settings-hdmi-draft.png
key confirm
wait settings-result=verified
wait settings-draft=0
key confirm
wait settings-result=verified
wait settings-draft=0
key right
wait settings-draft=1
key back
wait settings-draft=0
shot $visual_dir/settings-hdmi-cancelled.png
key back
wait settings=System
key back
wait screen=settings row=3
key down
key confirm
wait settings=Update
key back
wait screen=settings row=4
key up
key up
key up
key up
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi
goto Country
shot $visual_dir/settings-country-fr.png
key confirm
shot $visual_dir/settings-country-keyboard.png
key back
key back
wait settings=Network
key back
wait screen=settings row=0
goto System
key confirm
wait settings=System
shell touch "$work/zlyme-ctl.fail-hdmi"
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
shot $visual_dir/settings-hdmi-unavailable.png
key back
wait settings=System
shell rm -f "$work/zlyme-ctl.fail-hdmi"
shell touch "$work/zlyme-ctl.fail-apply-led"
goto Status LED
key right
key confirm
wait settings-result=partial
shot $visual_dir/settings-led-partial.png
quit
EOF
run_script settings-draft "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-draft.txt" key
[ "$(grep -c '^hdmi=' "$work/zlyme-ctl.writes")" -eq 1 ] || fail "unchanged HDMI Confirm wrote again"
grep -qx on "$work/zlyme-ctl.hdmi" || fail "HDMI draft was not committed"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 2 ] || fail "HDMI save and unchanged retry did not prepare overlays"
grep -q '^capture ' "$work/zlyme-bootcfg.calls" || fail "Settings entry did not capture boot state"
[ ! -f "$work/zlyme-wifi.writes" ] || fail "opening and leaving the country keyboard wrote a code"
grep -qx FR "$work/zlyme-wifi.code" || fail "the saved FR country was not preserved"
[ -s "$visual_dir/settings-hdmi-saved.png" ] || fail "HDMI saved screenshot missing"
[ -s "$visual_dir/settings-hdmi-draft.png" ] || fail "HDMI draft screenshot missing"
[ -s "$visual_dir/settings-country-fr.png" ] || fail "saved FR country screenshot missing"

printf '%s\n' libmali > "$work/zlyme-ctl.gpu"
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
printf '%s\n' on > "$work/zlyme-ctl.otg"
printf '%s\n' on > "$work/zlyme-ctl.sd2"
cat > "$work/zlyme-config-backup" << 'EOF'
#!/bin/sh
case "$1" in
status)
	if [ -f "$0.present" ]; then
		printf 'backup=present\n'
	else
		printf 'backup=absent\n'
	fi
	printf 'restore=absent\n'
	;;
backup)
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	if [ -f "$0.hang" ]; then
		sleep 8
		exit 1
	fi
	printf 'backup=staged\n' > "$0.present"
	printf 'backup=staged\n'
	printf 'scope=/storage/.config\n'
	printf 'credentials=included\n'
	;;
*) exit 1 ;;
esac
EOF
chmod 0755 "$work/zlyme-config-backup"
mkdir -p "$work/themes"
cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor" "$work/themes/harbor"
cat > "$work/settings-parity.txt" << EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools focus=content
shot $visual_dir/tools.png
key left
key down
key right
wait screen=settings focus=content
key confirm
wait settings=Network
shot $visual_dir/settings-network.png
key back
key down
wait screen=settings row=1
key confirm
wait settings=Games
shot $visual_dir/settings-games.png
key back
key down
key down
key confirm
wait screen=settings-page settings=System
shot $visual_dir/settings-system.png
goto Backup now
key confirm
wait ask=Backup now? choice=Cancel
key right
key confirm
wait settings-result=verified
shot $visual_dir/settings-backup.png
key back
wait screen=settings row=3
key confirm
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
shot $visual_dir/settings-advanced.png
key right
key confirm
wait settings-result=verified
key back
wait settings=System
key back
wait screen=settings row=3
key up
key confirm
wait screen=appearance
key right
key confirm
wait theme=harbor
key back
wait screen=settings row=2
shot $visual_dir/settings-harbor.png
quit
EOF
run_script settings-parity "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-parity.txt" key
[ -f "$work/zlyme-config-backup.present" ] || fail "Backup now did not write the archive fixture"
grep -qx panfrost "$work/zlyme-ctl.gpu" || fail "Advanced GPU save was not recorded"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 2 ] || fail "GPU save prepared overlays"
grep -q '^capture ' "$work/zlyme-bootcfg.calls" || fail "Settings entry did not capture boot state"

[ -s "$visual_dir/tools.png" ] || fail "Tools screenshot missing"
[ -s "$visual_dir/settings-network.png" ] || fail "Network screenshot missing"
[ -s "$visual_dir/settings-games.png" ] || fail "Games Settings screenshot missing"
[ -s "$visual_dir/settings-system.png" ] || fail "System screenshot missing"
[ -s "$visual_dir/settings-advanced.png" ] || fail "Advanced screenshot missing"
[ -s "$visual_dir/settings-harbor.png" ] || fail "Harbor Settings screenshot missing"
rm -f "$work/appearance.tsv"

game_card parity uuid-parity a.gb

printf 'zlyme-recents 1\nuuid-parity\tRoms/Game Boy (GB)/a.gb\tabc\nend\n' > "$work/parity-recents.tsv"

cat > "$work/zlyme-game-cleanup" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-game-cleanup.calls"
action=\$1
dry=0
[ "\${2:-}" = --dry-run ] && dry=1
if [ "\$action" = recents ]; then
	if [ "\$dry" = 1 ]; then
		printf 'COUNT=1\n'
	else
		printf 'zlyme-recents 1\nend\n' > "$work/parity-recents.tsv"
		printf 'COUNT=1\n'
	fi
	exit 0
fi
printf 'COUNT=0\n'
exit 0
EOF
chmod 0755 "$work/zlyme-game-cleanup"
: > "$work/zlyme-game-cleanup.calls"
cat > "$work/zlyme-reset" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-reset.calls"
[ "\$1" = portmaster ] || exit 1
exit 0
EOF
chmod 0755 "$work/zlyme-reset"
: > "$work/zlyme-reset.calls"

cat > "$work/settings-cleanup.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key confirm
wait settings=Games
goto Clear Recents
wait settings=Games
key confirm
wait settings-result=read choice=Cancel
key right
key confirm
wait settings-result=verified
goto Reset PortMaster
key confirm
wait settings-result=read choice=Cancel
key right
key confirm
wait settings-result=verified
key back
wait screen=settings row=1
key left
wait screen=settings focus=rail
key back
wait screen=library
quit
EOF
ZLYME_UI_RECENTS="$work/parity-recents.tsv" \
	run_script settings-cleanup "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/settings-cleanup.txt" key
grep -q '^recents --dry-run$' "$work/zlyme-game-cleanup.calls" || fail "Clear Recents did not dry-run"
grep -q '^recents$' "$work/zlyme-game-cleanup.calls" || fail "Clear Recents did not apply"
grep -qx 'zlyme-recents 1' "$work/parity-recents.tsv" || fail "Clear Recents did not rewrite native recents"
grep -q '^portmaster$' "$work/zlyme-reset.calls" || fail "Reset PortMaster did not call zlyme-reset"

: > "$work/bootcfg.dirty"
cat > "$work/settings-restart.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content restart=none
key left
wait screen=settings focus=rail
key back
wait restart=ask
key back
wait screen=library restart=none
quit
EOF
run_script settings-restart "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/settings-restart.txt" key
rm -f "$work/bootcfg.dirty"

echo "$suite ok"
