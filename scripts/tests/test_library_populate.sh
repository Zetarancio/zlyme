#!/bin/sh
# Additive library skeleton. Existing files stay. Unknown roots are rejected.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BIN=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-library-populate
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
chmod 0755 "$BIN"
fail() { echo "library-populate: $*" >&2; exit 1; }

# The default manifest is the neutral systems table. The NextUI copy is
# a compatibility install and is not this command's default.
grep -F 'manifest=${ZLYME_ROM_DIRS:-/usr/share/zlyme/systems/rom-dirs.txt}' "$BIN" >/dev/null \
	|| fail "the default manifest is not the neutral systems table"
if grep -F '/usr/share/nextui/rom-dirs.txt' "$BIN" >/dev/null; then
	fail "the NextUI manifest path is still the default"
fi
cmp -s "$ROOT/package/system/zlyme-systems/rom-dirs.txt" \
	"$ROOT/package/system/nextui/rom-dirs.txt" \
	|| fail "the neutral and NextUI rom-dirs tables differ"

manifest=$work/rom-dirs.txt
cat > "$manifest" <<'EOF'
# comment
Game Boy (GB)
Flash (FLASH)
EOF
libs=$work/libs
card=$work/SD\ card
mkdir -p "$card"
printf '%s\n' "$card" > "$libs"

run() {
	ZLYME_LIBRARIES_FILE=$libs ZLYME_ROM_DIRS=$manifest "$BIN" "$1"
}

run "$card"
test -d "$card/Roms/Game Boy (GB)"
test -d "$card/Roms/Flash (FLASH)"
test -d "$card/Bios/PICO"
test -d "$card/Saves/GB"
test -d "$card/Saves/FLASH"
printf 'rom' > "$card/Roms/Game Boy (GB)/keep.gb"
printf 'sav' > "$card/Saves/GB/keep.srm"
printf 'bios' > "$card/Bios/keep.bin"
before=$(find "$card" -type f -exec sha256sum {} \; | sort)
run "$card"
after=$(find "$card" -type f -exec sha256sum {} \; | sort)
test "$before" = "$after"
test "$(cat "$card/Roms/Game Boy (GB)/keep.gb")" = rom

other=$work/other
mkdir -p "$other"
if ZLYME_LIBRARIES_FILE=$libs ZLYME_ROM_DIRS=$manifest "$BIN" "$other"; then
	echo "unlisted root was accepted" >&2
	exit 1
fi
gone=$work/gone
printf '%s\n' "$card" "$gone" > "$libs"
if ZLYME_LIBRARIES_FILE=$libs ZLYME_ROM_DIRS=$manifest "$BIN" "$gone"; then
	echo "missing root was accepted" >&2
	exit 1
fi

# Without the override, the command uses its default manifest path.
# A disposable copy points that default at a fixture table so the
# success case runs on a host that does not have the installed path.
default_manifest=$work/default-rom-dirs.txt
cp "$ROOT/package/system/zlyme-systems/rom-dirs.txt" "$default_manifest"
copy=$work/zlyme-library-populate
sed "s|/usr/share/zlyme/systems/rom-dirs.txt|$default_manifest|" "$BIN" > "$copy"
chmod 0755 "$copy"
grep -F "manifest=\${ZLYME_ROM_DIRS:-$default_manifest}" "$copy" >/dev/null \
	|| fail "the test copy did not take the fixture default"
empty=$work/empty
mkdir -p "$empty"
printf '%s\n' "$empty" > "$libs"
unset ZLYME_ROM_DIRS
ZLYME_LIBRARIES_FILE=$libs "$copy" "$empty" || fail "the default neutral manifest was not read"
test -d "$empty/Roms/Game Boy (GB)" || fail "the default manifest did not create a system folder"
test -d "$empty/Roms/Nintendo Entertainment System (FC)" \
	|| fail "the default manifest did not create a table-only system folder"
printf 'keep' > "$empty/Roms/Game Boy (GB)/keep.gb"
before=$(find "$empty" -type f -exec sha256sum {} \; | sort)
ZLYME_LIBRARIES_FILE=$libs "$copy" "$empty" || fail "the default manifest was not additive"
after=$(find "$empty" -type f -exec sha256sum {} \; | sort)
test "$before" = "$after"
test "$(cat "$empty/Roms/Game Boy (GB)/keep.gb")" = keep

missing=$work/missing
mkdir -p "$missing"
printf '%s\n' "$missing" > "$libs"
missing_copy=$work/missing-populate
sed "s|/usr/share/zlyme/systems/rom-dirs.txt|$work/missing-rom-dirs.txt|" "$BIN" > "$missing_copy"
chmod 0755 "$missing_copy"
grep -F "manifest=\${ZLYME_ROM_DIRS:-$work/missing-rom-dirs.txt}" "$missing_copy" >/dev/null \
	|| fail "the missing-default copy did not take the absent path"
if ZLYME_LIBRARIES_FILE=$libs "$missing_copy" "$missing"; then
	fail "a missing default manifest populated a library"
fi
test ! -d "$missing/Roms/Game Boy (GB)" || fail "a missing default manifest created a system folder"
if [ ! -f /usr/share/zlyme/systems/rom-dirs.txt ]; then
	if ZLYME_LIBRARIES_FILE=$libs "$BIN" "$missing"; then
		fail "the installed default populated a library when that file was absent"
	fi
fi

echo "library populate ok"
