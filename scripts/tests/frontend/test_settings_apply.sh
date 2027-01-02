#!/bin/sh
# Settings that prepare the boot files, logs, backup and display: failures and long work.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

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

# Overlay flags prepare FDTOVERLAYS. A failed prepare is partial. GPU does not.
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.fail-apply-overlays"
cat > "$work/settings-overlay.txt" << EOF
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
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
wait settings-result=partial
shot $visual_dir/settings-overlay-partial.png
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-overlay "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "undervolt preference was not saved after overlay failure"
[ -s "$visual_dir/settings-overlay-partial.png" ] || fail "overlay failure screenshot missing"
rm -f "$work/zlyme-ctl.fail-apply-overlays"

# Failed preference write or readback must not prepare overlays.
printf '%s\n' off > "$work/zlyme-ctl.hdmi"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
: > "$work/zlyme-ctl.fail-set-hdmi"
cat > "$work/settings-save-fail.txt" << EOF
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
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
goto HDMI port
key right
key confirm
wait settings-result=failed
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-save-fail "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-save-fail.txt" key
[ ! -s "$work/zlyme-ctl.overlays" ] || fail "failed preference write prepared overlays"
rm -f "$work/zlyme-ctl.fail-set-hdmi"
printf '%s\n' off > "$work/zlyme-ctl.hdmi"
printf '%s\n' off > "$work/zlyme-ctl.lie-hdmi"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
run_script settings-readback-fail "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-save-fail.txt" key
[ ! -s "$work/zlyme-ctl.overlays" ] || fail "failed saved-value readback prepared overlays"
rm -f "$work/zlyme-ctl.lie-hdmi"

# A saved overlay flag can retry preparation without rewriting the preference.
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
: > "$work/zlyme-ctl.fail-apply-overlays"
cat > "$work/settings-overlay-retry.txt" << EOF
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
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
wait settings-result=partial
shell rm -f "$work/zlyme-ctl.fail-apply-overlays"
key confirm
wait settings-result=verified
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-overlay-retry "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay-retry.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "overlay retry lost the saved undervolt preference"
[ "$(grep -c '^undervolt=' "$work/zlyme-ctl.writes")" -eq 1 ] || fail "overlay retry rewrote the saved preference"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 2 ] || fail "overlay retry did not prepare overlays again"

# An accepted overlay apply waits past the old 15 s frontend deadline.
# Leaving Settings does not kill that write. A second Confirm is ignored
# while the worker is still pending. Host _exit is not production shutdown.
printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
rm -f "$work/zlyme-ctl.apply-overlays.started" "$work/zlyme-ctl.apply-overlays.done"
: > "$work/zlyme-ctl.hang-apply-overlays"
cat > "$work/settings-overlay-wait.txt" << EOF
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
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
shell sh -c 'i=0; while [ ! -f "\$1.apply-overlays.started" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.apply-overlays.started" && test ! -f "\$1.apply-overlays.done"' sh "$work/zlyme-ctl"
key confirm
shell test ! -f "$work/zlyme-ctl.apply-overlays.done"
wait settings-result=verified
shell test -f "$work/zlyme-ctl.apply-overlays.done"
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-overlay-wait "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay-wait.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "slow overlay apply lost the saved undervolt preference"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 1 ] || fail "a pending overlay apply started a second preparation"
[ -f "$work/zlyme-ctl.apply-overlays.done" ] || fail "accepted overlay apply did not wait for completion"
rm -f "$work/zlyme-ctl.hang-apply-overlays"

printf '%s\n' off > "$work/zlyme-ctl.undervolt"
: > "$work/zlyme-ctl.overlays"
: > "$work/zlyme-ctl.writes"
rm -f "$work/zlyme-ctl.apply-overlays.started" "$work/zlyme-ctl.apply-overlays.done"
: > "$work/zlyme-ctl.hang-apply-overlays-short"
cat > "$work/settings-overlay-leave.txt" << EOF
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
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
key down
key right
key confirm
shell sh -c 'i=0; while [ ! -f "\$1.apply-overlays.started" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.apply-overlays.started" && test ! -f "\$1.apply-overlays.done"' sh "$work/zlyme-ctl"
key back
key back
key back
key back
wait screen=library
shell test -f "$work/zlyme-ctl.apply-overlays.started"
shell test ! -f "$work/zlyme-ctl.apply-overlays.done"
shell sh -c 'i=0; while [ ! -f "\$1.apply-overlays.done" ] && [ "\$i" -lt 80 ]; do sleep 0.25; i=\$((i+1)); done; test -f "\$1.apply-overlays.done"' sh "$work/zlyme-ctl"
key left
key down
key down
key right
wait screen=settings focus=content
key confirm
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
quit
EOF
run_script settings-overlay-leave "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-overlay-leave.txt" key
grep -qx l1 "$work/zlyme-ctl.undervolt" || fail "leaving Settings lost the saved undervolt preference"
[ "$(grep -c '^apply-overlays$' "$work/zlyme-ctl.overlays")" -eq 1 ] || fail "leaving Settings started or killed the overlay apply"
[ -f "$work/zlyme-ctl.apply-overlays.done" ] || fail "leaving Settings killed the accepted overlay apply"
rm -f "$work/zlyme-ctl.hang-apply-overlays-short"

# Accepted apply-logs also waits for the boot writer.
printf '%s\n' off > "$work/zlyme-ctl.logs"
rm -f "$work/zlyme-ctl.apply-logs.started" "$work/zlyme-ctl.apply-logs.done"
: > "$work/zlyme-ctl.hang-apply-logs"
cat > "$work/settings-logs-wait.txt" << EOF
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
wait settings=System
goto Advanced
key confirm
wait settings=Advanced
wait settings-result=read
goto System logs
key right
key confirm
shell sh -c 'i=0; while [ ! -f "\$1.apply-logs.started" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i+1)); done; test -f "\$1.apply-logs.started" && test ! -f "\$1.apply-logs.done"' sh "$work/zlyme-ctl"
wait settings-result=verified
shell test -f "$work/zlyme-ctl.apply-logs.done"
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-logs-wait "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-logs-wait.txt" key
grep -qx on "$work/zlyme-ctl.logs" || fail "slow apply-logs lost the saved logs preference"
[ -f "$work/zlyme-ctl.apply-logs.done" ] || fail "accepted apply-logs did not wait for completion"
rm -f "$work/zlyme-ctl.hang-apply-logs"
printf '%s\n' off > "$work/zlyme-ctl.logs"

# Backup now must finish this operation. A pre-existing archive is not success.
touch "$work/zlyme-config-backup.present"
touch "$work/zlyme-config-backup.fail"
cat > "$work/settings-backup-fail.txt" << EOF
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
wait settings=System
goto Backup now
key confirm
wait ask=Backup now? choice=Cancel
key right
key confirm
wait settings-result=failed
shot $visual_dir/settings-backup-failed.png
quit
EOF
run_script settings-backup-fail "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-backup-fail.txt" key
[ -f "$work/zlyme-config-backup.present" ] || fail "failed replacement removed the existing backup fixture"
[ -s "$visual_dir/settings-backup-failed.png" ] || fail "failed backup screenshot missing"
rm -f "$work/zlyme-config-backup.fail"

mv "$work/zlyme-config-backup" "$work/zlyme-config-backup.saved"
cat > "$work/settings-backup-missing.txt" << EOF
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
wait settings=System
goto Backup now
key confirm
wait ask=Backup now? choice=Cancel
key right
key confirm
wait settings-result=failed
quit
EOF
run_script settings-backup-missing "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-backup-missing.txt" key
mv "$work/zlyme-config-backup.saved" "$work/zlyme-config-backup"

touch "$work/zlyme-config-backup.hang"
ZLYME_UI_BACKUP_TIMEOUT_MS=800 \
	run_script settings-backup-timeout "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-backup-missing.txt" key
rm -f "$work/zlyme-config-backup.hang"

# Panel refresh and HDMI resolution use the existing zlyme-ctl owner.
printf '%s\n' 60 > "$work/zlyme-ctl.refresh"
: > "$work/zlyme-ctl.display_mode"
: > "$work/zlyme-ctl.writes"
cat > "$work/settings-display-empty.txt" << EOF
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
wait settings=System
goto Display
key confirm
wait settings=Display
wait settings-result=read
goto Display resolution
key confirm
wait settings-result=verified
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-display-empty "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-display-empty.txt" key
grep -qx 1280x720 "$work/zlyme-ctl.display_mode" || fail "empty HDMI mode was not saved from the shown first mode"
: > "$work/zlyme-ctl.display_mode"
cat > "$work/settings-display.txt" << EOF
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
wait settings=System
goto Display
key confirm
wait settings=Display
wait settings-result=read
goto Panel refresh
key right
key confirm
wait settings-result=verified
goto Display resolution
key right
key confirm
wait settings-result=verified
key back
wait settings=System
key back
wait screen=settings row=3
quit
EOF
run_script settings-display "$work/set-card" "$work/set-libs" "$work/set-gen" "$work/set-vol" "$work/settings-display.txt" key
grep -qx 50 "$work/zlyme-ctl.refresh" || fail "panel refresh was not saved"
grep -qx 1920x1080 "$work/zlyme-ctl.display_mode" || fail "HDMI display resolution was not saved"

echo "$suite ok"
