#!/bin/sh
# Settings: Wi-Fi, Bluetooth and Audio pages. A passphrase goes through stdin.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

f=$work/features
mkdir -p "$f/SD1/Roms/Game Boy (GB)" "$f/SD2/Roms/Game Boy (GB)" "$work/themes"
cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/tide" "$work/themes/tide"
cp -R "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor" "$work/themes/harbor"
printf '%s\n' "$f/SD1" "$f/SD2" > "$f/libs"
printf '%s\t%s\n' "$f/SD1" uuid-a "$f/SD2" uuid-b > "$f/vol"
printf '1\n' > "$f/gen"
touch "$f/SD1/Roms/Game Boy (GB)/0 Start.gb" "$f/SD1/Roms/Game Boy (GB)/Élan.gb" \
	"$f/SD2/Roms/Game Boy (GB)/Élan.gb"

cat > "$work/zlyme-wifi" <<'EOF'
#!/bin/sh
case "$1" in
link) printf 'wifi=%s\n' "$(cat "$0.link")" ;;
country) printf 'IT\n' ;;
profiles) printf 'network id / ssid / bssid / flags\n7\tHome\tany\t\n' ;;
scan-details) printf 'bssid / frequency / signal level / flags / ssid\n00:11:22:33:44:55\t2412\t-42\t[WPA2]\tLocal\n' ;;
status)
	printf 'wpa_state=COMPLETED\n'
	printf 'id=7\n'
	printf 'ssid=%s\n' "$(cat "$0.ssid" 2>/dev/null || echo Home)" ;;
reconnect)
	[ "$2" = 7 ] && [ "$3" = Home ] || exit 1
	printf 'connected\n' > "$0.link"
	printf 'Home\n' > "$0.ssid" ;;
connect-psk)
	[ "$2" = Local ] || exit 1
	IFS= read -r psk
	[ "$psk" = aaaaaaaa ] || exit 1
	printf '%s\n' "$psk" > "$0.psk-seen"
	printf 'connected\n' > "$0.link"
	printf 'Local\n' > "$0.ssid" ;;
connect)
	[ "$2" = OpenNet ] || exit 1
	printf 'connected\n' > "$0.link"
	printf 'OpenNet\n' > "$0.ssid" ;;
disconnect) printf 'disconnected\n' > "$0.link" ;;
*) exit 1 ;;
esac
EOF
printf 'disconnected\n' > "$work/zlyme-wifi.link"
cat > "$work/zlyme-audio" <<'EOF'
#!/bin/sh
case "$1" in
get) [ ! -f "$0.no-get" ] && cat "$0.pref" ;;
status) printf 'sink: codec\nstate: available\n' ;;
list) printf 'codec\tSpeaker\nhdmi\tHDMI (unavailable: no output)\n' ;;
set)
	printf '%s\n' "$2" >> "$0.writes"
	[ "$2" = codec ] || exit 1
	printf 'codec\n' > "$0.pref" ;;
*) exit 1 ;;
esac
EOF
printf 'auto\n' > "$work/zlyme-audio.pref"
chmod +x "$work/zlyme-audio" "$work/zlyme-wifi"
cat > "$f/settings" <<EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings row=0
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi
wait settings-result=read
goto Home
key confirm
wait at=Connect
key confirm
wait settings-result=verified
key back
wait settings=Network
key back
wait screen=settings row=0
key down
key down
key down
key confirm
wait settings=System
goto Audio
key confirm
wait settings=Audio
key down
key right
key confirm
wait settings-result=verified
key right
key confirm
wait settings-result=failed
shell touch "$work/zlyme-audio.no-get"
key confirm
wait settings-result=failed
quit
EOF
run_script features-settings "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/settings" key
grep -qx connected "$work/zlyme-wifi.link" || fail "saved profile was not associated"
grep -qx codec "$work/zlyme-audio.pref" || fail "failed HDMI write did not retain the verified sink"
[ "$(wc -l < "$work/zlyme-audio.writes")" -eq 2 ] || fail "unreadable sink preference still permitted a write"

# New secured network: passphrase travels on stdin, never argv.
cat > "$work/zlyme-bluetooth" <<'EOF'
#!/bin/sh
case "$1" in
status) printf 'bluetooth=disconnected\n' ;;
paired) printf 'address\tconnected\tname\nAA:BB:CC:DD:EE:FF\tfalse\tPad\n' ;;
scan) printf 'address\tpaired\ttrusted\tconnected\tname\n11:22:33:44:55:66\tfalse\tfalse\tfalse\tHeadset\n' ;;
pair) [ "$2" = 11:22:33:44:55:66 ] || exit 1 ;;
connect|disconnect) exit 0 ;;
*) exit 1 ;;
esac
EOF
chmod +x "$work/zlyme-bluetooth"
printf 'disconnected\n' > "$work/zlyme-wifi.link"
cat > "$f/join" <<EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings row=0
key confirm
wait settings=Network
key confirm
wait settings=Wi-Fi
wait settings-result=read
goto Scan networks
key confirm
wait settings-result=verified
goto Local
key confirm
wait at=Enter Wi-Fi passcode
key confirm
wait picker=keyboard
key confirm
key confirm
key confirm
key confirm
key confirm
key confirm
key confirm
key confirm
key down
key down
key down
key down
key right
key right
key right
key right
key right
key right
key right
key confirm
wait settings-result=verified
key back
wait settings=Network
key down
key confirm
wait settings=Bluetooth
wait settings-result=read
goto Scan devices
key confirm
wait settings-result=verified
goto Headset
key confirm
wait at=Pair
quit
EOF
run_script features-join "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/join" key
grep -qx aaaaaaaa "$work/zlyme-wifi.psk-seen" || fail "secured join did not read the passphrase from stdin"
grep -q aaaaaaaa "$work/features-join.err" && fail "passphrase leaked into the shell log"

echo "$suite ok"
