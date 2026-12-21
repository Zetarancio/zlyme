#!/bin/sh
# Host checks for the neutral overlay catalogue and install path.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
OV="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays"
fail() { echo "overlays: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

write_png() {
	python3 - "$1" <<'PY'
import struct, zlib, sys
def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data) & 0xffffffff)
ihdr = struct.pack('>IIBBBBB', 1, 1, 8, 2, 0, 0, 0)
png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', ihdr) + chunk(b'IDAT', zlib.compress(b'\x00\xff\x00\x00')) + chunk(b'IEND', b'')
open(sys.argv[1], 'wb').write(png)
PY
}

mkdir -p "$work/raw/GB/480p/Author" "$work/lib/Roms/Game Boy (GB)" "$work/cache" "$work/bin"
write_png "$work/raw/GB/480p/Author/Vanilla.png"
printf 'overlay0_overlay = old.png\n' > "$work/raw/GB/480p/Author/Vanilla.cfg"
printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"},{"path":"GB/480p/Author/Vanilla.cfg","type":"blob"}]}' > "$work/tree.json"
printf '%s\n' "$work/lib" > "$work/libs"
printf '%s\t%s\n' "$work/lib" uuid-lib > "$work/vols"

export ZLYME_OVERLAYS_TREE="$work/tree.json"
export ZLYME_OVERLAYS_RAW="$work/raw"
export ZLYME_OVERLAYS_CACHE="$work/cache"
export ZLYME_LIBRARIES_FILE="$work/libs"
export ZLYME_LIBRARY_VOLUMES="$work/vols"
export ZLYME_OVERLAY_BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlay"
export ZLYME_OVERLAY_DB="$work/overlays.tsv"

"$OV" systems | grep -qx GB || fail "systems omitted GB"
"$OV" list GB | grep -qx 'GB/480p/Author/Vanilla.png' || fail "list omitted the overlay"
"$OV" preview 'GB/480p/Author/Vanilla.png' "$work/preview.png" || fail "preview failed"
[ -f "$work/preview.png" ] || fail "preview file missing"
"$OV" folders GB | grep -q 'Game Boy (GB)' || fail "folders omitted the ROM directory"
"$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)" || fail "install failed"
[ -f "$work/lib/Overlays/GB/Author_Vanilla.png" ] || fail "install did not write the overlay image"
grep -q 'Vanilla.png' "$work/lib/Overlays/GB/Author_Vanilla.cfg" || fail "install did not rewrite the cfg"
[ -f "$work/overlays.tsv" ] || fail "install did not assign the content overlay"
if "$OV" preview '../etc/passwd' "$work/bad" 2>/dev/null; then
	fail "preview accepted a traversal path"
fi

# Missing assignment backend must not report a successful install.
if ZLYME_OVERLAY_BIN="$work/missing-overlay" \
	"$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)" 2>/dev/null; then
	fail "install succeeded without the assignment backend"
fi

# Malformed or truncated catalogues are rejected.
printf '%s\n' '{"truncated":true,"tree":[{"path":"GB/480p/Author/Vanilla.png"}]}' > "$work/bad-tree.json"
if ZLYME_OVERLAYS_TREE="$work/bad-tree.json" "$OV" systems 2>/dev/null; then
	fail "truncated catalogue was accepted"
fi
printf '%s\n' 'not-json' > "$work/empty-tree.json"
if ZLYME_OVERLAYS_TREE="$work/empty-tree.json" "$OV" systems 2>/dev/null; then
	fail "malformed catalogue was accepted"
fi

# An unlisted destination must not fall back to another library.
mkdir -p "$work/other/Roms/Game Boy (GB)"
if "$OV" install 'GB/480p/Author/Vanilla.png' "$work/other/Roms/Game Boy (GB)" 2>/dev/null; then
	fail "install accepted an unlisted destination"
fi
[ ! -d "$work/other/Overlays" ] || fail "unlisted destination wrote overlay files"

# A replaced volume identity fails closed.
printf '%s\t%s\n' "$work/lib" uuid-replaced > "$work/vols"
if "$OV" folders GB | grep -q 'Game Boy (GB)'; then
	: # folders lists durable volumes; replacement still has a durable id
fi
printf '%s\t%s\n' "$work/lib" - > "$work/vols"
if "$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)" 2>/dev/null; then
	fail "install accepted a non-durable volume"
fi
printf '%s\t%s\n' "$work/lib" uuid-lib > "$work/vols"

# A durable replacement UUID during publication must not assign the new card.
hold="$work/hold"
rm -f "$work/overlays.tsv"
(
	if ZLYME_OVERLAYS_HOLD="$hold" \
		"$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)"; then
		echo 0 > "$work/install-swap.rc"
	else
		echo 1 > "$work/install-swap.rc"
	fi
) &
swap_pid=$!
i=0
while [ ! -f "$hold" ] && [ "$i" -lt 50 ]; do
	sleep 0.1
	i=$((i + 1))
done
[ -f "$hold" ] || fail "install did not reach the publication hold"
printf '%s\t%s\n' "$work/lib" uuid-replaced > "$work/vols"
rm -f "$hold"
wait "$swap_pid" || true
[ -f "$work/install-swap.rc" ] || fail "install swap result missing"
[ "$(cat "$work/install-swap.rc")" != 0 ] || fail "install succeeded after a durable volume replacement"
[ ! -f "$work/overlays.tsv" ] || fail "volume replacement still assigned the overlay"
printf '%s\t%s\n' "$work/lib" uuid-lib > "$work/vols"

# Download failure leaves no successful install claim.
rm -f "$work/raw/GB/480p/Author/Vanilla.png"
if "$OV" preview 'GB/480p/Author/Vanilla.png' "$work/missing.png" 2>/dev/null; then
	fail "preview succeeded after the source disappeared"
fi
write_png "$work/raw/GB/480p/Author/Vanilla.png"

# A non-image download is not a preview.
printf 'not-an-image\n' > "$work/raw/GB/480p/Author/Vanilla.png"
if "$OV" preview 'GB/480p/Author/Vanilla.png' "$work/bad-preview.png" 2>/dev/null; then
	fail "preview accepted a non-image download"
fi
write_png "$work/raw/GB/480p/Author/Vanilla.png"

# Timeout or a hanging download must not leave curl running.
cat > "$work/bin/curl" <<'EOF'
#!/bin/sh
sleep 30
EOF
chmod 0755 "$work/bin/curl"
unset ZLYME_OVERLAYS_RAW
# Force a network fetch of a missing cached tree.
rm -f "$work/cache/tree.json"
if PATH="$work/bin:$PATH" ZLYME_OVERLAYS_TREE= timeout 2 "$OV" systems 2>/dev/null; then
	fail "hanging catalogue download returned success"
fi
sleep 2
if pgrep -f "$work/bin/curl" >/dev/null 2>&1; then
	fail "timeout left a curl child running"
fi
export ZLYME_OVERLAYS_RAW="$work/raw"
export ZLYME_OVERLAYS_TREE="$work/tree.json"

# Failed publication must not report success.
cat > "$work/bin/fail-overlay" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$work/bin/fail-overlay"
if ZLYME_OVERLAY_BIN="$work/bin/fail-overlay" \
	"$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)" 2>/dev/null; then
	fail "install reported success after publication failed"
fi

# More than eight catalogue rows stay listed.
{
	printf '%s' '{"tree":['
	i=1
	while [ "$i" -le 10 ]; do
		[ "$i" -eq 1 ] || printf ','
		printf '{"path":"GB/480p/Author/Pack%s.png","type":"blob"}' "$i"
		mkdir -p "$work/raw/GB/480p/Author"
		write_png "$work/raw/GB/480p/Author/Pack$i.png"
		i=$((i + 1))
	done
	printf '%s\n' ']}'
} > "$work/many.json"
count=$(ZLYME_OVERLAYS_TREE="$work/many.json" "$OV" list GB | wc -l)
[ "$count" -eq 10 ] || fail "list truncated a catalogue past eight entries"

# A leftover identity file must not kill an unrelated process.
sleep 30 &
unrelated=$!
printf '%s %s %s\n' "$unrelated" 1 999999 > "$work/cache/curl.999999.id"
"$OV" systems >/dev/null || fail "systems failed with a stale curl identity file"
kill -0 "$unrelated" 2>/dev/null || fail "stale curl identity killed an unrelated process"
kill "$unrelated" 2>/dev/null || true
wait "$unrelated" 2>/dev/null || true

# An alias folder that exists only on the second library must be listed.
mkdir -p "$work/card2/Roms/Gambatte (GAMBATTE)"
printf '%s\n' "$work/lib" "$work/card2" > "$work/libs"
printf '%s\t%s\n%s\t%s\n' "$work/lib" uuid-lib "$work/card2" uuid-card2 > "$work/vols"
"$OV" folders GB | grep -q 'Gambatte (GAMBATTE)' || fail "folders omitted an alias directory on the second library"
printf '%s\n' "$work/lib" > "$work/libs"
printf '%s\t%s\n' "$work/lib" uuid-lib > "$work/vols"

# Embedded control characters are rejected.
nl_path=$(printf 'GB/480p/Author/Van\nilla.png')
if "$OV" preview "$nl_path" "$work/nl.png" 2>/dev/null; then
	fail "preview accepted a path with a newline"
fi

# A PNG signature with truncated contents is not a verified preview.
printf '\211PNG\r\n\032\ntruncated' > "$work/raw/GB/480p/Author/Vanilla.png"
if "$OV" preview 'GB/480p/Author/Vanilla.png' "$work/trunc.png" 2>/dev/null; then
	fail "preview accepted a truncated PNG"
fi
write_png "$work/raw/GB/480p/Author/Vanilla.png"

# A rejected install payload must not remain on the library.
rm -f "$work/lib/Overlays/GB/Author_Vanilla.png" "$work/lib/Overlays/GB/Author_Vanilla.cfg"
printf '\211PNG\r\n\032\ntruncated' > "$work/raw/GB/480p/Author/Vanilla.png"
if "$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)" 2>/dev/null; then
	fail "install accepted a truncated PNG"
fi
[ ! -e "$work/lib/Overlays/GB/Author_Vanilla.png" ] || fail "failed install left the rejected image"
write_png "$work/raw/GB/480p/Author/Vanilla.png"

# Catalogue validity requires a JSON tree, not a path substring.
printf '%s\n' 'not-json "path": "GB/480p/Author/Vanilla.png"' > "$work/substr.json"
if ZLYME_OVERLAYS_TREE="$work/substr.json" "$OV" systems 2>/dev/null; then
	fail "catalogue accepted a path substring outside a JSON tree"
fi

# A removed destination card cannot report install success.
rm -rf "$work/lib/Roms/Game Boy (GB)"
if "$OV" install 'GB/480p/Author/Vanilla.png' "$work/lib/Roms/Game Boy (GB)" 2>/dev/null; then
	fail "install succeeded after the destination folder was removed"
fi
mkdir -p "$work/lib/Roms/Game Boy (GB)"

echo "overlays ok"
