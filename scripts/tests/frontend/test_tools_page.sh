#!/bin/sh
# Tools: the list, stick navigation, the return, and what a launch names.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

game_card a uuid-b beta.gb

mkdir -p "$work/host-tools/RetroArch.pak" "$work/host-tools/Files.pak"
printf '#!/bin/sh\nexit 0\n' > "$work/host-tools/RetroArch.pak/launch.sh"
printf '#!/bin/sh\nexit 0\n' > "$work/host-tools/Files.pak/launch.sh"
cat > "$work/tools-stick.txt" << EOF
wait screen=library ready=1
stick 0 20000
wait screen=library row=0 focus=content
stick 0 0
key left
wait screen=library focus=rail
stick 0 20000
wait screen=tools focus=rail
stick 0 0
key right
wait screen=tools focus=content row=0
stick 0 20000
wait screen=tools row=1
stick 0 0
stick-off
wait screen=tools row=1
stick -20000 0
wait screen=tools focus=rail
stick 0 0
check-absent $work/next
key menu
wait screen=quick
stick 0 20000
wait screen=quick
stick 0 0
key back
wait screen=tools
quit
EOF
ZLYME_TOOLS_ROOT="$work/host-tools" \
	run_script tools-stick "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/tools-stick.txt" key
assert_no_launch "stick navigation"

cat > "$work/dir-repeat.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content row=0
dpad down
wait screen=settings row=1
sleep 350
wait screen=settings row=2
dpad-off
wait screen=settings row=2
stick 0 20000
wait screen=settings row=3
sleep 350
wait screen=settings row=4
stick 0 0
stick-off
wait screen=settings row=4
dpad down
stick 0 20000
wait screen=settings row=5
sleep 350
wait screen=settings row=5
dpad-off
stick 0 0
stick-off
wait screen=settings row=5
key up
key up
wait screen=settings row=3
dpad down
wait screen=settings row=4
key confirm
wait screen=settings-page row=0
sleep 350
wait screen=settings-page row=0
dpad-off
wait screen=settings-page row=0
quit
EOF
run_script dir-repeat "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" "$work/dir-repeat.txt" key
assert_no_launch "directional repeat"

printf 'kind=tool\nexe=%s\n' "$work/host-tools/Files.pak/launch.sh" > "$work/ui-return"
cat > "$work/tools-return.txt" << EOF
wait screen=tools focus=content row=7
boxes $visual_dir/tools-return.boxes
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_RETURN="$work/ui-return" ZLYME_TOOLS_ROOT="$work/host-tools" \
	run_script tools-return "$work/a-card" "$work/a-libs" "$work/a-gen" "$work/a-vol" \
	"$work/tools-return.txt" key
python3 - "$visual_dir/tools-return.boxes" << 'PY' || fail "Tools return left Files off screen"
import sys
rows = []
selected = None
for line in open(sys.argv[1], encoding="utf-8"):
    parts = line.split()
    if len(parts) == 5 and parts[0].startswith("row-"):
        box = tuple(int(part) for part in parts[1:])
        rows.append(box)
print("tools return rows", rows)
if len(rows) != 7:
    raise SystemExit("tools return did not keep seven visible rows")
if rows[-1][1] + rows[-1][3] > 428:
    raise SystemExit("the last visible Tools row left the page")
PY

game_card parity uuid-parity a.gb
for pak in 'Music Player' Moonlight ZcrapeGoat; do
	mkdir -p "$work/parity-tools/$pak.pak"
	printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/$pak.pak/launch.sh"
	chmod 0755 "$work/parity-tools/$pak.pak/launch.sh"
done
for program in musicplayer.elf zlyme-moonlight-ui zcrapegoat; do
	printf '#!/bin/sh\nexit 0\n' > "$work/$program"
	chmod 0755 "$work/$program"
done

# Tools a person installed follow the bundled ones.
mkdir -p "$work/parity-tools/Zebra.pak" "$work/parity-tools/apple tool.pak" "$work/parity-tools/Settings.pak" \
	"$work/parity-tools/Empty.pak" "$work/parity-tools/.hidden.pak"
for pak in Zebra 'apple tool' Settings .hidden; do
	printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/$pak.pak/launch.sh"
done
tool_launch() {
	rm -f "$work/next" "$work/next.meta"
	{
		printf '%s\n' 'wait screen=library ready=1' 'key left' 'key down' 'key right' \
			'wait screen=tools focus=content row=0'
		n=0
		while [ "$n" -lt "$1" ]; do
			n=$((n + 1))
			printf 'key down\nwait row=%s\n' "$n"
		done
		printf '%s\n' "${3:-key confirm}" quit
	} > "$work/tools-launch.txt"
	ZLYME_TOOLS_ROOT="$work/parity-tools" run_script "tools-$1" "$work/parity-card" "$work/parity-libs" \
		"$work/parity-gen" "$work/parity-vol" "$work/tools-launch.txt" key
	[ -z "$2" ] || grep -Fq "$2.pak/launch.sh" "$work/next" || fail "Confirm did not launch $2"
	[ -z "$2" ] || grep -q 'kind=tool' "$work/next.meta" || fail "the $2 launch omitted the tool kind"
}
tool_launch 4 ZcrapeGoat
tool_launch 5 Moonlight
tool_launch 6 'Music Player'
tool_launch 8 'apple tool'
tool_launch 9 Zebra
tool_launch 9 '' "key down
sleep 100
wait row=9"

# The artwork is optional and tied to the bundled row, not the user PAK name.
python3 "$ROOT/scripts/tests/lib/artbook.py" "$ROOT" "$work/tool-artbook"
cp "$work/tool-artbook/tools/Files.png" "$work/tool-artbook/tools/Overlays.png"
cp "$work/tool-artbook/tools/Files.png" "$work/tool-artbook/tools/apple tool.png"
tool_art_frames() {
    label=$1
    {
        printf '%s\n' 'wait screen=library ready=1' 'key left' 'key down' 'key right' \
            'wait screen=tools focus=content row=0'
        n=0
        while [ "$n" -lt 9 ]; do
            printf 'markup %s/%s-%s.rml\n' "$work" "$label" "$n"
            n=$((n + 1))
            [ "$n" -eq 9 ] || printf 'key down\nwait row=%s\n' "$n"
        done
        printf '%s\n' quit
    } > "$work/tool-art.txt"
    ZLYME_ARTBOOK_DIR="$work/tool-artbook/system" ZLYME_TOOLS_ROOT="$work/parity-tools" \
        run_script "$label" "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" \
        "$work/tool-art.txt" key
}
tool_art_frames art-good
rm "$work/tool-artbook/tools/RetroArch.png" "$work/tool-artbook/tools/PortMaster.png"
ln -s "Files.png" "$work/tool-artbook/tools/PortMaster.png"
printf 'broken' > "$work/tool-artbook/tools/USB Transfer.png"
tool_art_frames art-bad
python3 - "$work" << 'PY'
from html.parser import HTMLParser
from pathlib import Path
import sys

class Art(HTMLParser):
    def __init__(self):
        super().__init__()
        self.art = None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if attrs.get("id") == "system-art":
            self.art = attrs

root = Path(sys.argv[1])
names = ["RetroArch", "PortMaster", "USB Transfer", None, "ZcrapeGoat", "Moonlight", "Music Player", "Files", None]
for label in ("art-good", "art-bad"):
    for row, name in enumerate(names):
        parser = Art()
        parser.feed((root / ("%s-%d.rml" % (label, row))).read_text())
        if parser.art is None:
            sys.exit("missing artwork element")
        if label == "art-bad" and row < 3:
            name = None
        expected = str(root / "tool-artbook/tools" / (name + ".png")) if name else ""
        if parser.art.get("src", "") != expected or ("hidden" in parser.art.get("class", "").split()) != (not name):
            sys.exit("wrong Tool artwork: %s row %d: %r" % (label, row, parser.art))
PY
assert_no_launch "Tool artwork navigation"

echo "$suite ok"
