#!/bin/sh
# Search over two cards, its return, and themes: the pages that switch them and the
# ones that are refused.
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

cat > "$f/games" << EOF
wait screen=library ready=1
wait theme=default
shot $visual_dir/feature-default.png
pad aux
wait picker=keyboard
pad right
pad right
pad right
pad right
pad confirm
pad aux
wait screen=search searchcount=2
boxes $visual_dir/feature-search.boxes
pad down
wait row=1
pad search
wait screen=details held=0
pad back
wait screen=search row=1
pad back
wait screen=library row=0
pad confirm
wait screen=games ready=1 row=0
pad aux
wait picker=keyboard
pad confirm
pad aux
wait screen=search
pad aux
wait picker=alphabet
pad right
pad right
pad right
pad right
pad confirm
wait screen=search picker=none
pad back
wait screen=games
pad back
wait screen=library
pad left
pad down
pad down
wait screen=settings focus=rail
pad right
pad down
pad down
pad confirm
wait screen=appearance
pad right
pad confirm
wait theme=harbor
shot $visual_dir/feature-harbor.png
boxes $visual_dir/feature-harbor.boxes
pad right
pad confirm
wait theme=tide
shot $visual_dir/feature-tide.png
pad back
wait screen=settings row=2
quit
EOF
# Keep this visual baseline independent of Art Book fixtures created earlier
# by the full suite. The black-background assertion below stays unchanged.
mkdir -p "$f/empty-artbook"
ZLYME_ARTBOOK_DIR="$f/empty-artbook" \
	run_script features-games "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/games" pad
grep -F 'ident=Roms/Game Boy (GB)/Élan.gb@uuid-b' "$work/features-games.err" >/dev/null ||
	fail "search did not open Details for the matching second card"
python3 - "$visual_dir" <<'PY'
from pathlib import Path
from PIL import Image
import sys
root = Path(sys.argv[1])
def bg(name):
    return Image.open(root / name).convert("RGB").getpixel((631, 329))
assert bg("feature-default.png") == (12, 13, 16), bg("feature-default.png")
assert bg("feature-tide.png") == (9, 23, 27), bg("feature-tide.png")
assert bg("feature-harbor.png") == (13, 20, 28), bg("feature-harbor.png")
harbor = {line[0]: tuple(map(int, line[1:])) for line in
          map(str.split, (root / "feature-harbor.boxes").read_text().splitlines()) if len(line) == 5}
assert harbor["rail"][0] > harbor["stage"][0], harbor
boxes = {line[0]: tuple(map(int, line[1:])) for line in
         map(str.split, (root / "feature-search.boxes").read_text().splitlines()) if len(line) == 5}
for row in range(2):
    _, y, _, h = boxes[f"search-row-{row}"]
    _, name_y, _, name_h = boxes[f"search-name-{row}"]
    _, source_y, _, source_h = boxes[f"search-source-{row}"]
    assert y <= name_y < name_y + name_h <= source_y < source_y + source_h <= y + h
PY
mv "$work/themes/tide" "$work/tide-outside"
ln -s "$work/tide-outside" "$work/themes/tide"
printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/fallback"
run_script features-fallback "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/fallback" key
grep -q tide "$work/appearance.tsv" || fail "fallback overwrote the saved theme"

# Malformed custom layout falls back without rewriting the saved theme.
mkdir -p "$work/themes/broken"
cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/broken/"
printf 'id=broken\nname=Broken\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/broken/theme.manifest"
printf '<rml><body><div id="shell"></div></body></rml>\n' > "$work/themes/broken/shell.rml"
printf 'theme\tbroken\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/broken"
run_script features-broken "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/broken" key
grep -q broken "$work/appearance.tsv" || fail "malformed theme overwrote the saved preference"
mkdir -p "$work/themes/commented"
cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/commented/"
printf 'id=commented\nname=Commented\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/commented/theme.manifest"
python3 - "$work/themes/commented/shell.rml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text().replace('id="rail"', 'id="rail-x"', 1)
path.write_text("<!-- id=\"rail\" -->\n" + text)
PY
printf 'theme\tcommented\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/commented"
run_script features-commented "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/commented" key
mkdir -p "$work/themes/escape"
cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/escape/"
printf 'id=escape\nname=Escape\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/escape/theme.manifest"
python3 - "$work/themes/escape/shell.rml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
path.write_text(path.read_text().replace('src="rail-games.png"', 'src="/storage/.config/wpa_supplicant.conf"', 1))
PY
printf 'theme\tescape\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/escape"
run_script features-escape "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/escape" key
mkdir -p "$work/themes/dupid"
cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/dupid/"
printf 'id=dupid\nname=Dup\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/dupid/theme.manifest"
python3 - "$work/themes/dupid/shell.rml" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
path.write_text(path.read_text().replace('id="stage"', 'id="rail"', 1))
PY
printf 'theme\tdupid\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/dupid"
run_script features-dupid "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/dupid" key
mkdir -p "$work/themes/cssabs"
cp "$ROOT/package/system/zlyme-ui/theme/fixtures/harbor/"* "$work/themes/cssabs/"
printf 'id=cssabs\nname=CssAbs\nauthor=Zlyme contributors\nlicense=MIT\ntheme_api=1\nlayout=custom\nbadge=none\n' > "$work/themes/cssabs/theme.manifest"
printf '\nbody { background-image: url(/etc/passwd); }\n' >> "$work/themes/cssabs/shell.rcss"
printf 'theme\tcssabs\nfont\tatkinson\nweight\tbold\npalette\ttheme\nrecents\ton\nfolder-backgrounds\ton\nprompts\ttext\nend\n' > "$work/appearance.tsv"
printf '%s\n' 'wait screen=library ready=1 theme=default' quit > "$f/cssabs"
run_script features-cssabs "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/cssabs" key

# Search context survives a launch return when the catalog identity still matches.
printf 'query=elan\nrow=1\nlibrary=%s\nrelative=Roms/Game Boy (GB)/Élan.gb\nvolume=uuid-b\norigin_screen=2\norigin_row=-1\norigin_focus=1\norigin_system=0\norigin_place=2\norigin_tag=GB\norigin_held=1\n' "$f/SD2" > "$work/ui-search"
printf 'library=%s\nrelative=Roms/Game Boy (GB)/Élan.gb\nvolume=uuid-b\ntag=GB\n' "$f/SD2" > "$work/ui-return"
cat > "$f/restore" <<EOF
wait screen=search searchcount=2 row=1
key back
wait screen=games row=-1 held=1
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_RETURN="$work/ui-return" ZLYME_UI_SEARCH="$work/ui-search" \
	run_script features-restore "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/restore" key

echo "$suite ok"
