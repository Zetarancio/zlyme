#!/bin/sh
# Quick Menu: Wi-Fi and Bluetooth, the saved choice and the live radio.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

game_card a uuid-b beta.gb

cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
if [ "$1" = enable ] || [ "$1" = disable ]; then
	: > "$0.toggled"
	exit 0
fi
if [ "$1" = link ]; then
	if [ -f "$0.toggled" ]; then
		printf 'wifi=off\n'
	else
		printf 'wifi=connected\n'
	fi
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-bluetooth" << 'EOF'
#!/bin/sh
if [ "$1" = enable ] || [ "$1" = disable ] || [ "$1" = adapter-on ] || [ "$1" = adapter-off ]; then
	: > "$0.toggled"
	exit 0
fi
if [ "$1" = status ]; then
	if [ -f "$0.toggled" ]; then
		printf 'bluetooth=disconnected\n'
	else
		printf 'bluetooth=connected\n'
	fi
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-wifi" "$work/zlyme-bluetooth"
cat > "$work/quick-radio.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games ready=1 row=0
key menu
wait screen=quick
key down
key down
wait row=2 qeffective=connected
key confirm
wait row=2 qeffective=off qsaved=saved off
key right
key confirm
wait row=3 qeffective=disconnected
key down
key right
wait row=6 qsaved=saved on qwifi=off
check-absent $work/next
quit
EOF
run_script quick-radio "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio.txt" key
grep -F 'qwifi=off' "$work/quick-radio.err" >/dev/null || fail "Wi-Fi off did not stay the live link result"
grep -F 'associated' "$work/quick-radio.err" >/dev/null && fail "a radio confirm stored an association word"
grep -F 'adapter unread' "$work/quick-radio.err" >/dev/null && fail "a radio confirm stored adapter unread"

# Saved intent and the live radio are separate words.
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	if [ -f "$0.fail-$2" ]; then
		exit 1
	fi
	if [ -f "$0.count-$2" ]; then
		n=$(cat "$0.count-$2")
		n=$((n + 1))
		printf '%s\n' "$n" > "$0.count-$2"
		limit=$(cat "$0.limit-$2")
		if [ "$n" -gt "$limit" ]; then
			exit 1
		fi
	fi
	cat "$0.$2"
	exit 0
fi
if [ "$1" = set ]; then
	printf '%s\n' "$3" > "$0.$2"
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-wifi" << 'EOF'
#!/bin/sh
if [ "$1" = link ]; then
	cat "$0.out"
	exit 0
fi
if [ "$1" = enable ] || [ "$1" = disable ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-bluetooth" << 'EOF'
#!/bin/sh
if [ "$1" = status ]; then
	printf '%s\n' bluetooth=disconnected
	exit 0
fi
exit 0
EOF
chmod 0755 "$work/zlyme-ctl" "$work/zlyme-wifi" "$work/zlyme-bluetooth"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
printf '%s\n' off > "$work/zlyme-ctl.bluetooth"
printf '%s\n' off > "$work/zlyme-ctl.ssh"
printf '%s\n' off > "$work/zlyme-ctl.samba"
printf '%s\n' off > "$work/zlyme-ctl.syncthing"
printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
cat > "$work/quick-radio-words.txt" << EOF
wait screen=library ready=1
key menu
key down
key down
wait row=2 qshow=Connected qsaved=saved on qeff2=connected
key back
shell printf '%s\n' 'wifi=disconnected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=On · disconnected qsaved=saved on
key back
shell printf '%s\n' 'wifi=off' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=On · off qsaved=saved on
key back
shell printf '%s\n' off > "$work/zlyme-ctl.wifi" && printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off · connected qsaved=saved off qeff2=connected
key back
shell printf '%s\n' 'wifi=off' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off qsaved=saved off
key back
shell printf '%s\n' 'wifi=unknown' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off · unknown qsaved=saved off
key back
shell printf '%s\n' on > "$work/zlyme-ctl.wifi"
key menu
key down
key down
wait row=2 qshow=On · unknown qsaved=saved on
key back
shell printf '%s\n' off > "$work/zlyme-ctl.wifi" && printf '%s\n' 'wifi=unavailable' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Off · unavailable qsaved=saved off
key back
shell touch "$work/zlyme-ctl.fail-wifi" && printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Failed qsaved=readback failed
key back
shell rm -f "$work/zlyme-ctl.fail-wifi" && printf '%s\n' on > "$work/zlyme-ctl.wifi"
key menu
key down
key down
wait row=2 qshow=Connected qresult=current
key confirm
wait row=2 qshow=Failed
key back
shell rm -f "$work/zlyme-wifi.fail" && printf '%s\n' on > "$work/zlyme-ctl.wifi" && printf '%s\n' 'wifi=connected' > "$work/zlyme-wifi.out"
key menu
key down
key down
wait row=2 qshow=Connected qsaved=saved on
shell printf '%s\n' 0 > "$work/zlyme-ctl.count-wifi" && printf '%s\n' 1 > "$work/zlyme-ctl.limit-wifi"
key confirm
wait row=2 qsaved=readback failed qshow=Failed
check-absent $work/next
quit
EOF
# The confirm toggles Wi-Fi. enable fails, so the command result stays Failed
# even though link can still be read.
touch "$work/zlyme-wifi.fail"
run_script quick-radio-words "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio-words.txt" key

# A delayed successful helper stays pending, then publishes the live result.
# Closing Quick Menu does not cancel that accepted operation. A second
# confirm cannot start another transition while the first is still running.
cat > "$work/zlyme-ctl" << 'EOF'
#!/bin/sh
if [ "$1" = get ]; then
	cat "$0.$2"
	exit 0
fi
if [ "$1" = set ]; then
	printf '%s\n' "$3" > "$0.$2"
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
if [ "\$1" = link ]; then
	if [ "\$(cat "$work/zlyme-ctl.wifi")" = off ]; then
		printf 'wifi=off\n'
	else
		printf 'wifi=connected\n'
	fi
	exit 0
fi
if [ "\$1" = enable ] || [ "\$1" = disable ]; then
	n=\$(cat "$work/zlyme-wifi.calls" 2>/dev/null || printf '0')
	n=\$((n + 1))
	printf '%s\n' "\$n" > "$work/zlyme-wifi.calls"
	sleep 0.4
	if [ "\$1" = disable ]; then
		printf '%s\n' off > "$work/zlyme-ctl.wifi"
	else
		printf '%s\n' on > "$work/zlyme-ctl.wifi"
	fi
	: > "$work/zlyme-wifi.done"
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-ctl" "$work/zlyme-wifi"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
printf '%s\n' 0 > "$work/zlyme-wifi.calls"
rm -f "$work/zlyme-wifi.done"
cat > "$work/quick-radio-delay.txt" << EOF
wait screen=library ready=1
key menu
key down
key down
wait row=2 qshow=Connected
key confirm
wait row=2 qshow=Pending
key confirm
key back
wait screen=library
shell i=0; while [ ! -f "$work/zlyme-wifi.done" ] && [ "\$i" -lt 40 ]; do sleep 0.05; i=\$((i + 1)); done; test -f "$work/zlyme-wifi.done"
key menu
wait screen=quick
key down
key down
wait row=2 qshow=Off qsaved=saved off qeffective=off
check-absent $work/next
quit
EOF
run_script quick-radio-delay "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio-delay.txt" key
[ "$(cat "$work/zlyme-wifi.calls")" = 1 ] || fail "a second radio confirm started another transition"

# Normal init diagnostics longer than 64 bytes must not be reported as failure.
cat > "$work/zlyme-wifi" << EOF
#!/bin/sh
if [ "\$1" = link ]; then
	if [ "\$(cat "$work/zlyme-ctl.wifi")" = off ]; then
		printf 'wifi=off\n'
	else
		printf 'wifi=connected\n'
	fi
	exit 0
fi
if [ "\$1" = enable ] || [ "\$1" = disable ]; then
	printf '%s\n' 'Starting wlan0: OK'
	printf '%s\n' 'Waiting for wlan0: OK'
	printf '%s\n' 'WiFi: already running'
	printf '%s\n' 'Starting wpa_supplicant on wlan0: OK'
	printf '%s\n' 'Starting udhcpc on wlan0: OK'
	if [ "\$1" = disable ]; then
		printf '%s\n' off > "$work/zlyme-ctl.wifi"
	else
		printf '%s\n' on > "$work/zlyme-ctl.wifi"
	fi
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-wifi"
printf '%s\n' on > "$work/zlyme-ctl.wifi"
cat > "$work/quick-radio-diag.txt" << EOF
wait screen=library ready=1
key menu
key down
key down
wait row=2 qshow=Connected
key confirm
wait row=2 qshow=Off qsaved=saved off qeffective=off
check-absent $work/next
quit
EOF
run_script quick-radio-diag "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/quick-radio-diag.txt" key
diag_bytes=$(printf '%s\n' 'Starting wlan0: OK' 'Waiting for wlan0: OK' 'WiFi: already running' 'Starting wpa_supplicant on wlan0: OK' 'Starting udhcpc on wlan0: OK' | wc -c)
[ "$diag_bytes" -gt 64 ] || fail "the diagnostic fixture did not exceed 64 bytes"

echo "$suite ok"
