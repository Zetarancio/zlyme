#!/bin/sh
# Overlays: install, cancel a slow list, and a list that is missing.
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

# Native Overlays uses zlyme-overlays, not minui-list or minui-presenter.
mkdir -p "$work/ov-raw/GB/480p/Author" "$f/SD1/Roms/Game Boy (GB)"
printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"}]}' > "$work/ov-tree.json"
python3 - "$work/ov-raw/GB/480p/Author/Vanilla.png" <<'PY'
import struct, zlib, sys
def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
ihdr = struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(b'\x00\xff\x00\x00')) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
PY
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$work/zlyme-overlays"
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$work/zlyme-overlay"
chmod 0755 "$work/zlyme-overlays" "$work/zlyme-overlay"
cat > "$f/overlays" <<EOF
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key confirm
wait screen=overlays
wait overlays=ready
shot $visual_dir/overlays.png
key confirm
wait overlays=ready
key confirm
wait overlays=ready
key confirm
wait overlays=ready
key confirm
wait overlays=ready
key confirm
wait screen=tools
quit
EOF
export ZLYME_OVERLAYS_TREE="$work/ov-tree.json"
export ZLYME_OVERLAYS_RAW="$work/ov-raw"
export ZLYME_OVERLAYS_CACHE="$work/ov-cache"
export ZLYME_OVERLAY_BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay"
export ZLYME_OVERLAY_DB="$work/ov.tsv"
run_script features-overlays "$f/SD1" "$f/libs" "$f/gen" "$f/vol" "$f/overlays" key
unset ZLYME_OVERLAYS_TREE ZLYME_OVERLAYS_RAW ZLYME_OVERLAYS_CACHE ZLYME_OVERLAY_BIN ZLYME_OVERLAY_DB
[ -f "$f/SD1/Overlays/GB/Author_Vanilla.png" ] || fail "native Overlays did not install the fixture"
grep -R minui-list "$work/features-overlays.err" && fail "native Overlays invoked minui-list"

game_card corr uuid-corr alpha.gb

mkdir -p "$work/ov-raw/GB/480p/Author" "$work/ov-raw/GBA/480p/Author" "$work/corr-card/Roms/Game Boy (GB)"
printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"},{"path":"GBA/480p/Author/Vanilla.png","type":"blob"}]}' > "$work/ov-tree.json"
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays" "$work/zlyme-overlays.real"
chmod 0755 "$work/zlyme-overlays.real"
cp "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" "$work/zlyme-overlay"
chmod 0755 "$work/zlyme-overlay"
cat > "$work/zlyme-overlays" << EOF
#!/bin/sh
if [ "\$1" = list ]; then
	sleep 30 &
	child=\$!
	printf '%s\n' "\$child" > "$work/ov-sleep.pid"
	parent=\$\$
	(
		while kill -0 "\$parent" 2>/dev/null; do
			sleep 0.2
		done
		kill "\$child" 2>/dev/null || true
	) &
	wait "\$child"
	exit 0
fi
exec "$work/zlyme-overlays.real" "\$@"
EOF
chmod 0755 "$work/zlyme-overlays"
cat > "$work/ov-cancel.txt" << 'EOF'
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key confirm
wait screen=overlays
wait overlays=ready orow=0
key down
wait orow=1
key up
wait orow=0
key confirm
wait overlays=busy
key down
wait orow=1
key back
wait overlays=ready
key back
wait screen=tools
quit
EOF
ZLYME_OVERLAYS_TREE="$work/ov-tree.json" \
ZLYME_OVERLAYS_CACHE="$work/ov-cache" \
ZLYME_OVERLAY_BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay" \
	run_script ov-cancel "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/ov-cancel.txt" key
if [ -f "$work/ov-sleep.pid" ]; then
	_sleep=$(cat "$work/ov-sleep.pid")
	if kill -0 "$_sleep" 2>/dev/null; then
		sleep 1
	fi
	if kill -0 "$_sleep" 2>/dev/null; then
		kill "$_sleep" 2>/dev/null || true
		fail "cancelled overlay list left a sleep running"
	fi
fi
rm -f "$work/zlyme-overlays"
cp "$work/zlyme-overlays.real" "$work/zlyme-overlays"
chmod 0755 "$work/zlyme-overlays"
cat > "$work/ov-miss.txt" << 'EOF'
wait screen=library ready=1
key left
key down
key right
wait screen=tools
key down
key down
key down
key confirm
wait screen=overlays overlays=ready
key back
wait screen=tools
quit
EOF
ZLYME_OVERLAYS_TREE="$work/missing-tree.json" \
ZLYME_OVERLAYS_CACHE="$work/ov-cache-miss" \
	run_script ov-miss "$work/corr-card" "$work/corr-libs" "$work/corr-gen" "$work/corr-vol" "$work/ov-miss.txt" key
echo "correction batch: power handoff and overlay cancel ok"

echo "$suite ok"
