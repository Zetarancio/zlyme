#!/bin/sh
# The volume and brightness notice.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

game_card a uuid-b beta.gb

# Quick Menu volume and brightness adjustments are the native HUD trigger.
# Hardware volume keys stay with zlyme-keylidmon and are not a frontend event.
# The fake commands keep one stored value and change it only after a successful set.
cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
store=$0.vol
[ -f "$store" ] || printf '%s\n' 40 > "$store"
if [ "$1" = getSystemVolume ]; then
	if [ -f "$0.slow" ]; then
		sleep 1
	fi
	if [ -f "$0.getfail" ]; then
		exit 1
	fi
	cat "$store"
	exit 0
fi
if [ "$1" = setSystemVolume ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	cur=$(cat "$store")
	case "$2" in
	+5) cur=$((cur + 5)) ;;
	-5) cur=$((cur - 5)) ;;
	*) exit 1 ;;
	esac
	[ "$cur" -lt 0 ] && cur=0
	[ "$cur" -gt 100 ] && cur=100
	printf '%s\n' "$cur" > "$store"
	exit 0
fi
exit 1
EOF
cat > "$work/zlyme-brightness" << 'EOF'
#!/bin/sh
store=$0.step
[ -f "$store" ] || printf '%s\n' 5 > "$store"
if [ "$1" = get ]; then
	if [ -f "$0.getfail" ]; then
		exit 1
	fi
	cat "$store"
	exit 0
fi
if [ "$1" = adjust ]; then
	if [ -f "$0.fail" ]; then
		exit 1
	fi
	cur=$(cat "$store")
	case "$2" in
	+1) cur=$((cur + 1)) ;;
	-1) cur=$((cur - 1)) ;;
	*) exit 1 ;;
	esac
	[ "$cur" -lt 0 ] && cur=0
	[ "$cur" -gt 10 ] && cur=10
	printf '%s\n' "$cur" > "$store"
	exit 0
fi
if [ "$1" = unblank ] || [ "$1" = blank ]; then
	exit 0
fi
exit 1
EOF
chmod 0755 "$work/zlyme-audio" "$work/zlyme-brightness"
rm -f "$work/zlyme-audio.fail" "$work/zlyme-audio.getfail" "$work/zlyme-audio.slow" \
	"$work/zlyme-brightness.fail" "$work/zlyme-brightness.getfail"
printf '%s\n' 40 > "$work/zlyme-audio.vol"
printf '%s\n' 5 > "$work/zlyme-brightness.step"
cat > "$work/hud.txt" << EOF
wait screen=library ready=1
key confirm
wait screen=games row=0 focus=content
key menu
wait screen=quick
key right
wait screen=quick qsaved0=saved 45
key left
wait screen=quick qsaved0=saved 40
key down
wait row=1
key right
wait screen=quick qsaved1=saved 6
key left
wait screen=quick qsaved1=saved 5
shell touch "$work/zlyme-brightness.fail"
key right
wait screen=quick qsaved1=saved 5
shell rm -f "$work/zlyme-brightness.fail"
key back
wait screen=games row=0 focus=content
wait hud=none
shell printf '%s\n' 'seq=1' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=45%
shot $visual_dir/hud-volume.png
boxes $visual_dir/hud-volume.boxes
shell sleep 2
wait hud=none
shot $visual_dir/hud-dismissed.png
quit
EOF
run_script hud "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud.txt" key
printf '%s\n' 'seq=9' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
cat > "$work/hud-restart.txt" << EOF
wait screen=library ready=1
wait hud=none
shell printf '%s\n' 'seq=10' 'kind=volume' 'value=50' 'saved=50' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=50%
quit
EOF
run_script hud-restart "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud-restart.txt" key
[ -s "$visual_dir/hud-volume.png" ] || fail "the volume HUD screenshot was not written"
[ -s "$visual_dir/hud-dismissed.png" ] || fail "the dismissed HUD screenshot was not written"
grep -F 'hud 160 361 320 79' "$visual_dir/hud-volume.boxes" >/dev/null || fail "the volume HUD box left the approved 160,40,320 placement ($(grep '^hud ' "$visual_dir/hud-volume.boxes"))"

printf '%s\n' 40 > "$work/zlyme-audio.vol"
touch "$work/zlyme-audio.slow"
cat > "$work/hud-deferred.txt" << EOF
wait screen=library ready=1
key menu
wait screen=quick
key right
wait screen=quick qsaved0=saved 45
key back
wait screen=library
wait hud=none
quit
EOF
run_script hud-deferred "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud-deferred.txt" key
grep -F ' qd=1 ' "$work/hud-deferred.err" >/dev/null || fail "a deferred HUD press was not queued ($(tail -n 20 "$work/hud-deferred.err"))"
rm -f "$work/zlyme-audio.slow"
echo "zlyme-ui hud: $visual_dir/hud-volume.png"

printf '%s\n' 'seq=20' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
cat > "$work/osd-rapid.txt" << EOF
wait screen=library ready=1
wait hud=none
shell printf '%s\n' 'seq=21' 'kind=volume' 'value=50' 'saved=50' 'effective=unknown' 'status=ok' > "$work/osd"
shell printf '%s\n' 'seq=22' 'kind=volume' 'value=55' 'saved=55' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=55%
shell sleep 2
wait hud=none
shell printf '%s\n' 'seq=22' 'kind=volume' 'value=55' 'saved=55' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=none
shell printf '%s\n' 'seq=23' 'kind=brightness' 'value=failed' 'saved=-1' 'effective=unknown' 'status=failed' > "$work/osd"
wait hud=failed
key menu
wait screen=quick
wait hud=none
shell printf '%s\n' 'seq=24' 'kind=volume' 'value=60' 'saved=60' 'effective=unknown' 'status=ok' > "$work/osd"
wait screen=quick hud=none
key back
wait screen=library
wait hud=none
quit
EOF
run_script osd-rapid "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/osd-rapid.txt" key

# Entering Quick Menu while a hardware HUD is still visible must hide that
# notice in the rendered frame. Closing Quick before 1400 ms must not restore it.
printf '%s\n' 'seq=30' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
cat > "$work/hud-quick.txt" << EOF
wait screen=library ready=1
wait hud=none
shell printf '%s\n' 'seq=31' 'kind=volume' 'value=45' 'saved=45' 'effective=unknown' 'status=ok' > "$work/osd"
wait hud=volume hudvalue=45%
shot $visual_dir/hud-quick-before.png
shell date +%s%3N > "$work/hud-quick.t0"
key menu
wait screen=quick
shot $visual_dir/hud-quick-open.png
wait screen=quick hud=none
key back
wait screen=library
shot $visual_dir/hud-quick-closed.png
wait hud=none
shell date +%s%3N > "$work/hud-quick.t1"
quit
EOF
run_script hud-quick "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/hud-quick.txt" key
python3 - "$visual_dir" "$work/hud-quick.t0" "$work/hud-quick.t1" << 'PY' || fail "Quick Menu did not suppress the hardware HUD in the rendered frame"
import sys
from PIL import Image
root, t0, t1 = sys.argv[1], sys.argv[2], sys.argv[3]

def orange_fill(path):
    image = Image.open(path).convert("RGB")
    hits = 0
    for y in range(418, 429):
        for x in range(180, 321):
            r, g, b = image.getpixel((x, y))
            if r > 180 and 80 < g < 180 and b < 60:
                hits += 1
    return hits

before = orange_fill(root + "/hud-quick-before.png")
opened = orange_fill(root + "/hud-quick-open.png")
closed = orange_fill(root + "/hud-quick-closed.png")
print("hud-quick orange", before, opened, closed)
if before < 20:
    raise SystemExit("hardware HUD fill was not in the frame before Quick Menu")
if opened != 0:
    raise SystemExit("Quick Menu still rendered the hardware HUD fill")
if closed != 0:
    raise SystemExit("the old hardware HUD returned after Quick Menu closed")
start = int(open(t0, encoding="utf-8").read().strip())
end = int(open(t1, encoding="utf-8").read().strip())
elapsed = end - start
print("hud-quick elapsed_ms", elapsed)
if elapsed >= 1400:
    raise SystemExit("elapsed %d ms" % elapsed)
PY

echo "$suite ok"
