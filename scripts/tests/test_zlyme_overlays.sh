#!/bin/sh
# Host checks for the neutral overlay catalogue and install path.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
OV="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-overlays"
fail() { echo "overlays: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/raw/GB/480p/Author" "$work/lib/Roms/Game Boy (GB)" "$work/cache"
printf '%s\n' '{"tree":[{"path":"GB/480p/Author/Vanilla.png","type":"blob"},{"path":"GB/480p/Author/Vanilla.cfg","type":"blob"}]}' > "$work/tree.json"
printf 'png\n' > "$work/raw/GB/480p/Author/Vanilla.png"
printf 'overlay0_overlay = old.png\n' > "$work/raw/GB/480p/Author/Vanilla.cfg"
printf '%s\n' "$work/lib" > "$work/libs"

export ZLYME_OVERLAYS_TREE="$work/tree.json"
export ZLYME_OVERLAYS_RAW="$work/raw"
export ZLYME_OVERLAYS_CACHE="$work/cache"
export ZLYME_LIBRARIES_FILE="$work/libs"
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
echo "overlays ok"
