#!/bin/sh
# About: reads its helpers in the background, and leaving does not wait for them.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

: > "$work/about-helpers.log"
for tool in zlyme-wifi zlyme-ssh-auth zlyme-samba-auth zlyme-syncthing-gui busybox; do
	cat > "$work/$tool" <<EOF
#!/bin/sh
printf '%s %s\n' "$tool" "\$*" >> "$work/about-helpers.log"
case "\$1" in
	link) printf 'wifi=disconnected\n' ;;
	status)
		if [ "$tool" = zlyme-wifi ]; then
			printf 'wifi=disconnected\nip_address=192.0.2.8\n'
		else
			printf 'empty\n'
		fi
		;;
	about) printf 'gui-user\n(set)\n' ;;
	*)
		if [ "$tool" = busybox ]; then
			printf 'BusyBox v0.0.0\n'
		fi
		;;
esac
exit 0
EOF
	chmod 0755 "$work/$tool"
done

mkdir -p "$work/card/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/card/Roms/Game Boy (GB)/a.gb"
printf '%s\n' "$work/card" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"

printf '%s\t%s\n' "$work/card" uuid-about > "$work/about-vol"
cat > "$work/about-open.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=ready
quit
EOF
: > "$work/about-helpers.log"
run_script about-open "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-open.txt" key
grep -q '^zlyme-wifi status' "$work/about-helpers.log" || fail "About did not read Wi-Fi status"
grep -q '^busybox' "$work/about-helpers.log" || fail "About did not read BusyBox"
grep -q '^zlyme-ssh-auth status' "$work/about-helpers.log" || fail "About did not read SSH password presence"
grep -q '^zlyme-samba-auth status' "$work/about-helpers.log" || fail "About did not read Samba password presence"
grep -q '^zlyme-syncthing-gui about' "$work/about-helpers.log" || fail "About did not read Syncthing account presence"

# Leaving About while a helper is still running must not stall the frame thread.
for tool in zlyme-wifi zlyme-ssh-auth zlyme-samba-auth zlyme-syncthing-gui busybox; do
	cat > "$work/$tool" <<EOF
#!/bin/sh
printf '%s %s\n' "$tool" "\$*" >> "$work/about-helpers.log"
sleep 2
exit 1
EOF
	chmod 0755 "$work/$tool"
done
cat > "$work/about-leave.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=loading
key back
wait screen=settings focus=content
key confirm
wait screen=about about=loading
key back
wait screen=settings focus=content
quit
EOF
: > "$work/about-helpers.log"
run_script about-leave "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-leave.txt" key

# A failed helper becomes ready without hanging the page.
cat > "$work/about-unavailable.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=ready
quit
EOF
run_script about-unavailable "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-unavailable.txt" key

mkdir -p "$work/about-scroll"
cat > "$work/about-scroll.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key down
key down
key confirm
wait screen=about about=ready row=0 window=0
markup $visual_dir/about-top.rml
boxes $visual_dir/about-top.boxes
shot $visual_dir/about-top.png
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
key down
wait screen=about row=11 window=6
markup $visual_dir/about-bottom.rml
boxes $visual_dir/about-bottom.boxes
shot $visual_dir/about-bottom.png
key back
wait screen=settings focus=content row=5 window=0
markup $visual_dir/settings-after-about.rml
boxes $visual_dir/settings-after-about.boxes
shot $visual_dir/settings-after-about.png
quit
EOF
run_script about-scroll "$work/card" "$work/libraries" "$work/generation" "$work/about-vol" \
	"$work/about-scroll.txt" key
grep -F 'Version' "$visual_dir/about-top.rml" >/dev/null || fail "About top did not render Version"
if grep -F 'Syncthing password' "$visual_dir/about-top.rml" >/dev/null; then
	fail "About top already rendered the last row"
fi
grep -F 'Syncthing password' "$visual_dir/about-bottom.rml" >/dev/null || fail "About bottom did not render the last row"
if grep -F '>Version<' "$visual_dir/about-bottom.rml" >/dev/null; then
	fail "About bottom still rendered the first row"
fi
grep -F 'Network' "$visual_dir/settings-after-about.rml" >/dev/null || fail "Settings after About did not render Network"
grep -F '>About<' "$visual_dir/settings-after-about.rml" >/dev/null || fail "Settings after About did not render About"
python3 - "$visual_dir/about-bottom.boxes" "$visual_dir/about-bottom.png" "$visual_dir/about-top.boxes" << 'PY'
import sys
from pathlib import Path

def load(path):
    boxes = {}
    for line in Path(path).read_text().splitlines():
        parts = line.split()
        if len(parts) == 5:
            boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes

def inside(inner, outer):
    return (inner[0] >= outer[0] and inner[1] >= outer[1] and
            inner[0] + inner[2] <= outer[0] + outer[2] and
            inner[1] + inner[3] <= outer[1] + outer[3])

bottom = load(sys.argv[1])
top = load(sys.argv[3])
page = bottom.get("about")
body = bottom.get("about-body")
help_box = bottom.get("help-0")
if page is None or body is None:
    raise SystemExit("About page boxes missing")
if help_box is None:
    raise SystemExit("About bottom help is missing")
rows = [bottom[name] for name in bottom if name.startswith("value-row-")]
if len(rows) != 6:
    raise SystemExit("About bottom did not keep six visible rows")
last = max(rows, key=lambda box: box[1])
if not inside(last, page) or last[1] + last[3] > body[1] + body[3]:
    raise SystemExit("About last visible row is outside the page viewport")
if not inside(help_box, page):
    raise SystemExit("About help is outside the page viewport")
top_rows = [top[name] for name in top if name.startswith("value-row-")]
if len(top_rows) != 6:
    raise SystemExit("About top did not keep six visible rows")
print("about-bottom", last, "help", help_box, "page", page)
PY
python3 - "$visual_dir/settings-after-about.boxes" "$visual_dir/settings-after-about.png" << 'PY'
import sys
from pathlib import Path

def load(path):
    boxes = {}
    for line in Path(path).read_text().splitlines():
        parts = line.split()
        if len(parts) == 5:
            boxes[parts[0]] = tuple(int(part) for part in parts[1:])
    return boxes

def inside(inner, outer):
    return (inner[0] >= outer[0] and inner[1] >= outer[1] and
            inner[0] + inner[2] <= outer[0] + outer[2] and
            inner[1] + inner[3] <= outer[1] + outer[3])

boxes = load(sys.argv[1])
page = boxes.get("settings")
help_box = boxes.get("help-0")
if page is None:
    raise SystemExit("Settings page box missing after About")
if help_box is None:
    raise SystemExit("Settings help is missing after About")
rows = [boxes[name] for name in boxes if name.startswith("row-")]
if len(rows) != 6:
    raise SystemExit("Settings after About did not keep six visible rows")
last = max(rows, key=lambda box: box[1])
if not inside(last, page):
    raise SystemExit("Settings last row is outside the page viewport")
if not inside(help_box, page):
    raise SystemExit("Settings help is outside the page viewport")
print("settings-after-about", last, "help", help_box, "page", page)
PY

echo "$suite ok"
