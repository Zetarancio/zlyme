#!/bin/sh
# USB Transfer in the shell.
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

cat > "$work/zlyme-usb-transfer" <<'EOF'
#!/bin/sh
case "$1" in
status)
	state=$(cat "$0.state")
	printf 'state=%s\n' "$state"
	case "$state" in
	waiting) printf 'host=unbound\nresponder=running\n' ;;
	bound) printf 'host=configured\nresponder=running\n' ;;
	esac ;;
start-owned) printf 'waiting\n' > "$0.state" ;;
stop-owned)
	if [ -f "$0.failed" ]; then
		rm "$0.failed"
		exit 1
	fi
	# Stop verified the caller under its lock. An unrelated PAK can
	# start before the frontend's subsequent status sample.
	touch "$0.stopped"
	printf 'bound\n' > "$0.state" ;;
*) exit 1 ;;
esac
EOF
chmod +x "$work/zlyme-usb-transfer"
printf 'off\n' > "$work/zlyme-usb-transfer.state"
touch "$work/zlyme-usb-transfer.failed"
cat > "$f/usb" <<EOF
wait screen=usb usb=off
shot $visual_dir/usb-off.png
key confirm
wait usb=waiting
shell printf 'bound\n' > "$work/zlyme-usb-transfer.state"
wait usb=bound
key back
wait screen=usb usb=failed
key back
wait usb=off
EOF
run_script features-usb "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/usb" key --usb-transfer
[ -f "$visual_dir/usb-off.png" ] || fail "USB Transfer did not capture the Games-style screen"
[ -f "$work/zlyme-usb-transfer.stopped" ] || fail "USB tool returned before verified Stop"
grep -qx bound "$work/zlyme-usb-transfer.state" || fail "USB tool disturbed the next owner's transfer"

echo "$suite ok"
