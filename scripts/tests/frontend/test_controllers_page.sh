#!/bin/sh
# Settings > Controllers: what the pads report, damaged reports, and the sticks page.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# Controllers Settings reads the existing status commands off the frame thread.
mkdir -p "$work/ctrl-card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/ctrl-card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/ctrl-card" > "$work/ctrl-libs"
printf '%s\n' 1 > "$work/ctrl-gen"
printf '%s\t%s\n' "$work/ctrl-card" uuid-ctrl > "$work/ctrl-vol"
cat > "$work/ctrl.txt" << EOF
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
shot $visual_dir/controllers-list.png
goto Values
key confirm
wait screen=values controllers=on:virtual:composite0:cal cal=left-valid
shot $visual_dir/controllers-present.png
boxes $visual_dir/controllers-present.boxes
key menu
wait screen=quick
key back
wait screen=values
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-present "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl.txt" key
[ -s "$visual_dir/controllers-present.png" ] || fail "the present controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' unavailable
EOF
cat > "$work/ctrl-unavail.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=unavailable:cal
shot $visual_dir/controllers-unavailable.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-unavailable "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-unavail.txt" key
[ -s "$visual_dir/controllers-unavailable.png" ] || fail "the unavailable controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=0 builtin=released'
EOF
cat > "$work/ctrl-released.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=off:released:-:cal
shot $visual_dir/controllers-released.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-released "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-released.txt" key
[ -s "$visual_dir/controllers-released.png" ] || fail "the released controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
printf '%s\n' 'extra leftover line'
EOF
cat > "$work/ctrl-multi.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=unreadable:cal
shot $visual_dir/controllers-multiline.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-multiline "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-multi.txt" key
[ -s "$visual_dir/controllers-multiline.png" ] || fail "the multiline controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'not a status line'
EOF
cat > "$work/ctrl-bad.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=unreadable:cal
shot $visual_dir/controllers-malformed.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-malformed "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-bad.txt" key
[ -s "$visual_dir/controllers-malformed.png" ] || fail "the malformed controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
exit 1
EOF
cat > "$work/ctrl-fail.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=unreadable:cal
shot $visual_dir/controllers-failed.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-failed "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-fail.txt" key
[ -s "$visual_dir/controllers-failed.png" ] || fail "the failed controllers screenshot was not written"

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf 'manage=1 builtin=virtual devices=composite0\001\n'
EOF
cat > "$work/ctrl-ctrl.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=unreadable:cal
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-control "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices='
EOF
run_script controllers-empty-devices "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual manage=0 builtin=released'
EOF
run_script controllers-duplicate "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
sleep 3
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
run_script controllers-timeout "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
i=0
while [ "$i" -lt 300 ]; do
	printf 'x'
	i=$((i + 1))
done
printf '\n'
EOF
run_script controllers-truncated "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-ctrl.txt" key

cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left /tmp/joypad.config'
printf '%s\n' 'not a calibration'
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
cat > "$work/ctrl-badcal.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=on:virtual:composite0:cal cal=left-invalid
shot $visual_dir/controllers-badcal.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-badcal "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-badcal.txt" key
[ -s "$visual_dir/controllers-badcal.png" ] || fail "the malformed calibration screenshot was not written"

cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left /tmp/joypad.config'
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
cat > "$work/ctrl-emptycal.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=on:virtual:composite0:cal cal=left-invalid
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-emptycal "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-emptycal.txt" key

# The restore helper rejects CR-contaminated values. Values must not call that file valid.
printf 'x_min=2\r\nx_max=223\r\ny_min=25\r\ny_max=239\r\nx_zero=103\r\ny_zero=139\r\n' > "$work/joypad-crlf.config"
awk 'BEGIN{p=1} /^show\(\)/{exit} {print}' "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-gamepad-cal" > "$work/parse-cal.sh"
printf '\nparse_cal "$1"\n' >> "$work/parse-cal.sh"
if sh "$work/parse-cal.sh" "$work/joypad-crlf.config" >/dev/null 2>"$work/parse-cal.err"; then
	fail "the restore helper accepted a CRLF calibration file"
fi
grep -F 'invalid value for x_min' "$work/parse-cal.err" >/dev/null || fail "the restore helper did not reject the CRLF value ($(cat "$work/parse-cal.err"))"
cat > "$work/zlyme-gamepad-cal" << EOF
#!/bin/sh
printf '%s\n' 'driver /sys/bus/serial/drivers/miyoo-flip-gamepad/0'
printf '%s\n' 'persistent-left $work/joypad-crlf.config'
cat "$work/joypad-crlf.config"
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
chmod 0755 "$work/zlyme-gamepad-cal"
cat > "$work/ctrl-crlf.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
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
wait screen=values controllers=on:virtual:composite0:cal cal=left-invalid
shot $visual_dir/controllers-crlf.png
key back
wait screen=controllers
key back
wait screen=settings-page settings=System
quit
EOF
run_script controllers-crlf "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/ctrl-crlf.txt" key
[ -s "$visual_dir/controllers-crlf.png" ] || fail "the CRLF calibration screenshot was not written"
echo "zlyme-ui controllers: $visual_dir/controllers-present.png"

cat > "$work/zlyme-gamepad-cal" << 'EOF'
#!/bin/sh
case "$1" in
sticks)
	if [ -f "$0.mode" ]; then
		mode=$(cat "$0.mode")
		case "$mode" in
		missing) echo 'stick test unavailable' >&2; exit 1 ;;
		malformed) printf '%s\n' 'not-a-sample'; exit 0 ;;
		failed) exit 1 ;;
		live) printf '%s\n' 'YL=128 XL=220 YR=30 XR=128'; exit 0 ;;
		range) printf '%s\n' 'YL=10 XL=10 YR=128 XR=128'; exit 0 ;;
		center) printf '%s\n' 'YL=128 XL=128 YR=128 XR=128'; exit 0 ;;
		esac
	fi
	printf '%s\n' 'YL=128 XL=200 YR=40 XR=128'
	exit 0 ;;
deadzone)
	if [ -f "$0.dz" ]; then cat "$0.dz"; else printf '%s\n' '8 8'; fi
	exit 0 ;;
set-deadzone)
	printf '%s %s\n' "$2" "$3" > "$0.dz"
	exit 0 ;;
show)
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
	if [ -f "$0.dz" ]; then
		printf 'left=%s\n' "$(cut -d ' ' -f 1 "$0.dz")"
		printf 'right=%s\n' "$(cut -d ' ' -f 2 "$0.dz")"
	else
		printf '%s\n' '(none)'
	fi
	printf '%s\n' 'active-deadzone-left'
	if [ -f "$0.dz" ]; then cut -d ' ' -f 1 "$0.dz"; else printf '%s\n' 8; fi
	printf '%s\n' 'active-deadzone-right'
	if [ -f "$0.dz" ]; then cut -d ' ' -f 2 "$0.dz"; else printf '%s\n' 8; fi
	exit 0 ;;
esac
exit 1
EOF
chmod 0755 "$work/zlyme-gamepad-cal"
printf '%s\n' live > "$work/zlyme-gamepad-cal.mode"
cat > "$work/zlyme-input" << 'EOF'
#!/bin/sh
printf '%s\n' 'manage=1 builtin=virtual devices=composite0'
EOF
chmod 0755 "$work/zlyme-input"
cat > "$work/controllers-graphics.txt" << EOF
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
shot $visual_dir/controllers-graphics-list.png
goto Values
key confirm
wait screen=values
shot $visual_dir/controllers-graphics-values.png
key down
key down
key down
key down
key down
key down
key down
shot $visual_dir/controllers-graphics-values-scroll.png
key back
wait screen=controllers
key up
key up
key up
key up
key up
wait at=Test sticks
key confirm
wait screen=controller-tool sticks=live
shot $visual_dir/controllers-sticks.png
shell printf '%s\n' 'LX=12000 LY=-8000 RX=-4000 RY=16000' > "$work/stick-out"
shot $visual_dir/controllers-sticks-offset.png
shell printf '%s\n' 'LX=0 LY=0 RX=0 RY=0' > "$work/stick-out"
key back
wait screen=controllers
shell printf '%s\n' range > "$work/zlyme-gamepad-cal.mode"
key down
key confirm
wait screen=controller-tool
shot $visual_dir/controllers-calibrate-range.png
key confirm
shell printf '%s\n' center > "$work/zlyme-gamepad-cal.mode"
shot $visual_dir/controllers-calibrate-center.png
key confirm
key back
wait screen=controllers
goto Tune left deadzone
key confirm
wait screen=controller-tool sticks=live
shot $visual_dir/controllers-deadzone.png
key right
key confirm
key back
wait screen=controllers
shell printf '%s\n' 'not-a-stick-sample' > "$work/stick-out"
key up
key up
key up
wait at=Test sticks
key confirm
wait screen=controller-tool sticks=malformed
shot $visual_dir/controllers-sticks-malformed.png
key back
wait screen=controllers
quit
EOF
run_script controllers-graphics "$work/ctrl-card" "$work/ctrl-libs" "$work/ctrl-gen" "$work/ctrl-vol" "$work/controllers-graphics.txt" key
[ -s "$visual_dir/controllers-sticks.png" ] || fail "live dual-stick screenshot missing"
[ -s "$visual_dir/controllers-calibrate-range.png" ] || fail "calibration range screenshot missing"
[ -s "$visual_dir/controllers-deadzone.png" ] || fail "deadzone screenshot missing"
[ -s "$visual_dir/controllers-graphics-values.png" ] || fail "values screenshot missing"
[ ! -f "$work/joypad.config" ] || fail "calibration preview wrote a persistent file"

echo "$suite ok"
