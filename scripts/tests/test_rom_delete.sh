#!/bin/sh
# Delete Game removes one ROM and its own saves, art, options, and recent row.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
BIN="$ROOT/package/system/zlyme-session/zlyme-game-cleanup.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export ZLYME_CLEANUP_ROOT="$work/storage"
export ZLYME_LIBRARIES_FILE="$work/libraries"
export ZLYME_LIBRARY_SH="$ROOT/package/system/zlyme-session/zlyme-library.sh"
export ZLYME_RUN_DIR="$work/run"
export ZLYME_SD2_ROOT="$work/sd2"
export ZLYME_MEDIA_ROOT="$work/media"
printf '%s\n' "$work/storage" "$work/sd2" > "$work/libraries"
a="$work/storage/Roms/Game Boy Advance (GBA)"
b="$work/sd2/Roms/Game Boy Advance (GBA)"
nest="$work/storage/Roms/Game Boy (GB)/nested"
mkdir -p "$a/.media" "$b/.media" "$nest/.media" \
	"$work/storage/Saves/GBA" "$work/sd2/Saves/GBA" "$work/storage/Saves/GB" \
	"$work/storage/.config/paks/shared/Pico-8-native"

fail() {
	echo "rom delete: $*" >&2
	exit 1
}

rom="$a/It's a \"game\".gba"
printf 'rom' > "$rom"
printf 'save' > "$work/storage/Saves/GBA/It's a \"game\".sav"
printf 'state' > "$work/storage/Saves/GBA/It's a \"game\".state"
printf 'art' > "$a/.media/It's a \"game\".png"
printf 'note' > "$a/.media/It's a \"game\".txt"
printf 'other' > "$b/It's a \"game\".gba"
printf 'keep' > "$work/sd2/Saves/GBA/It's a \"game\".sav"
printf 'keepart' > "$b/.media/It's a \"game\".png"
printf 'bin' > "$a/disc.bin"
cue="$a/disc.cue"
printf 'FILE disc.bin BINARY\n' > "$cue"
printf 'shared' > "$a/Twin.gba"
printf 'also' > "$a/Twin.gbc"
printf 'box' > "$a/.media/Twin.png"
printf 'mine' > "$nest/only.gb"
printf 'box' > "$nest/.media/only.png"
printf 'side' > "$nest/.media/other.png"
"$BIN" rom "$rom" --dry-run > "$work/out"
test -f "$rom"
grep -F "$rom" "$work/out" >/dev/null || fail "dry-run omitted the rom"
grep -F 'game".sav' "$work/out" >/dev/null || fail "dry-run omitted the save"
# The save is Saves/GBA/, including the space in "Game Boy Advance".
# A check that treats the library root as the system tag rejects this file.
grep -F "$work/storage/Saves/GBA/It's a \"game\".sav" "$work/out" >/dev/null || fail "dry-run omitted the system save path"
grep -F 'game".png' "$work/out" >/dev/null || fail "dry-run omitted the art"
if grep -F '/sd2/' "$work/out" >/dev/null; then
	fail "other card was planned"
fi
if grep -F 'game".txt' "$work/out" >/dev/null; then
	fail "dry-run included a non-image"
fi
"$BIN" rom "$rom" > "$work/did"
test ! -e "$rom"
test ! -e "$work/storage/Saves/GBA/It's a \"game\".sav"
test ! -e "$a/.media/It's a \"game\".png"
test -f "$a/.media/It's a \"game\".txt"
test -f "$b/It's a \"game\".gba"
test -f "$work/sd2/Saves/GBA/It's a \"game\".sav"
test -f "$b/.media/It's a \"game\".png"
"$BIN" rom "$cue" --dry-run > "$work/cue.out"
if grep -F disc.bin "$work/cue.out" >/dev/null; then
	fail "cue delete included the referenced bin"
fi
test -f "$a/disc.bin"

# Same image stem, two ROMs. Art stays while the other ROM exists.
"$BIN" rom "$a/Twin.gba" >/dev/null
test ! -e "$a/Twin.gba"
test -f "$a/Twin.gbc"
test -f "$a/.media/Twin.png"
"$BIN" rom "$a/Twin.gbc" >/dev/null
test ! -e "$a/.media/Twin.png"

# Nested ROM on the primary card, and the same basename is not the match.
"$BIN" rom "$nest/only.gb" >/dev/null
test ! -e "$nest/only.gb"
test ! -e "$nest/.media/only.png"
test -f "$nest/.media/other.png"
# Second card.
sd2rom="$b/only.gba"
printf 'x' > "$sd2rom"
printf 's' > "$work/sd2/Saves/GBA/only.sav"
printf 'p' > "$b/.media/only.png"
"$BIN" rom "$sd2rom" >/dev/null
test ! -e "$sd2rom"
test ! -e "$work/sd2/Saves/GBA/only.sav"
test ! -e "$b/.media/only.png"
test -f "$b/It's a \"game\".gba"
# Multiple dots: only the full stem's image goes.
dots="$a/My.Game.gba"
printf 'd' > "$dots"
printf 'wide' > "$a/.media/My.Game.png"
printf 'narrow' > "$a/.media/My.png"
"$BIN" rom "$dots" >/dev/null
test ! -e "$a/.media/My.Game.png"
test -f "$a/.media/My.png"

# Another game whose name goes on after a dot keeps its saves.
nes="$work/storage/Roms/Nintendo (FC)"
saves="$work/storage/Saves/FC"
mkdir -p "$nes" "$saves"
for name in 'Super Mario Bros' 'Super Mario Bros. 3'; do
	printf 'r' > "$nes/$name.nes"
	for ext in srm state state1 state.1 state.auto rtc nes.sav; do
		printf 's' > "$saves/$name.$ext"
	done
done
"$BIN" rom "$nes/Super Mario Bros.nes" >/dev/null
[ "$(find "$saves" -name 'Super Mario Bros. 3.*' | wc -l)" = 7 ] || fail "another game's saves were deleted"
[ "$(find "$saves" -type f | wc -l)" = 7 ] || fail "a save of the deleted game stayed"

printf 'r' > "$nes/Zelda.nes"
printf 'r' > "$nes/Zelda.nes.zip"
printf 's' > "$saves/Zelda.srm"
printf 's' > "$saves/Zelda.nes.srm"
"$BIN" rom "$nes/Zelda.nes" >/dev/null
[ ! -e "$saves/Zelda.srm" ] && [ -e "$saves/Zelda.nes.srm" ] || fail "the save of a packed game was deleted"

# Refusals leave the card alone.
keep="$a/keep.gba"
printf 'k' > "$keep"
config="$work/storage/.config/paks/shared/keep.txt"
printf 'c' > "$config"
if "$BIN" rom "$config" >/dev/null 2>"$work/err"; then
	fail "config path was accepted"
fi
test -f "$config"
ln -s "$keep" "$a/link.gba"
if "$BIN" rom "$a/link.gba" >/dev/null 2>>"$work/err"; then
	fail "symlink was accepted"
fi
test -f "$keep"
test -L "$a/link.gba"
if "$BIN" rom "$work/storage/Roms/Game Boy Advance (GBA)/../../outside.gba" >/dev/null 2>>"$work/err"; then
	fail "traversal was accepted"
fi
printf 'out' > "$work/outside.gba"
if "$BIN" rom "$work/outside.gba" >/dev/null 2>>"$work/err"; then
	fail "path outside the libraries was accepted"
fi
test -f "$work/outside.gba"
rmdir "$a/empty-dir" 2>/dev/null || true
mkdir -p "$a/empty-dir"
if "$BIN" rom "$a/empty-dir" >/dev/null 2>>"$work/err"; then
	fail "directory was accepted"
fi
if "$BIN" rom-apply "$work/out" >/dev/null 2>>"$work/err"; then
	fail "external plan was accepted"
fi

# Repeated delete of a missing ROM refuses.
if "$BIN" rom "$dots" >/dev/null 2>>"$work/err"; then
	fail "missing rom was deleted again"
fi

splore="$a/Splore.p8"
printf 'splore' > "$splore"
marker="$work/storage/.config/paks/shared/Pico-8-native/splore-installed"
: > "$marker"
"$BIN" rom "$splore" --dry-run > "$work/splore.out"
grep -F "$marker" "$work/splore.out" >/dev/null || fail "splore marker was not planned"
"$BIN" rom "$splore" >/dev/null
test ! -e "$marker"
test ! -e "$splore"

# Same basename in three systems. Only the GBA save folder is touched.
gba="$work/storage/Roms/Game Boy Advance (GBA)"
gb="$work/storage/Roms/Game Boy (GB)"
nes="$work/storage/Roms/Nintendo Entertainment System (NES)"
mkdir -p "$gba" "$gb" "$nes" \
	"$work/storage/Saves/GBA" "$work/storage/Saves/GB" "$work/storage/Saves/NES" \
	"$work/sd2/Roms/Game Boy Advance (GBA)" "$work/sd2/Saves/GBA"
printf 'g' > "$gba/Mario.gba"
printf 'b' > "$gb/Mario.gb"
printf 'n' > "$nes/Mario.nes"
printf 'gba-save' > "$work/storage/Saves/GBA/Mario.srm"
printf 'slot' > "$work/storage/Saves/GBA/Mario.state.1"
printf 'gb-save' > "$work/storage/Saves/GB/Mario.srm"
printf 'nes-save' > "$work/storage/Saves/NES/Mario.srm"
"$BIN" rom "$gba/Mario.gba" >/dev/null
test ! -e "$gba/Mario.gba"
test ! -e "$work/storage/Saves/GBA/Mario.srm"
test ! -e "$work/storage/Saves/GBA/Mario.state.1"
test -f "$work/storage/Saves/GB/Mario.srm"
test -f "$work/storage/Saves/NES/Mario.srm"
test -f "$gb/Mario.gb"
test -f "$nes/Mario.nes"

# Same system, two extensions. The shared save stays.
printf 'g' > "$gba/Mario.gba"
printf 'c' > "$gba/Mario.gbc"
printf 'again' > "$work/storage/Saves/GBA/Mario.srm"
"$BIN" rom "$gba/Mario.gba" >/dev/null
test ! -e "$gba/Mario.gba"
test -f "$gba/Mario.gbc"
test -f "$work/storage/Saves/GBA/Mario.srm"

# Each card has its own ROM and its own save. Only this card's save goes.
rm -f "$gba/Mario.gbc"
printf 'g' > "$gba/Mario.gba"
printf '2' > "$work/sd2/Roms/Game Boy Advance (GBA)/Mario.gba"
printf 'sd1' > "$work/storage/Saves/GBA/Mario.srm"
printf 'sd2' > "$work/sd2/Saves/GBA/Mario.srm"
"$BIN" rom "$gba/Mario.gba" >/dev/null
test ! -e "$work/storage/Saves/GBA/Mario.srm"
test -f "$work/sd2/Saves/GBA/Mario.srm"
test -f "$work/sd2/Roms/Game Boy Advance (GBA)/Mario.gba"

# The other card has the only save and also its own ROM. Do not guess.
printf 'g' > "$gba/Mario.gba"
"$BIN" rom "$gba/Mario.gba" >/dev/null
test -f "$work/sd2/Saves/GBA/Mario.srm"
test -f "$work/sd2/Roms/Game Boy Advance (GBA)/Mario.gba"

# ZlymeUI names the card it saw. Its rows for that game go, all others stay.
export ZLYME_LIBRARY_VOLUMES="$work/volumes"
export ZLYME_CONFIG_CHECK=/bin/true
printf '%s\tuuid-os\n%s\tuuid-two\n' "$work/storage" "$work/sd2" > "$ZLYME_LIBRARY_VOLUMES"
ui="$work/storage/.config/zlyme-ui"
mkdir -p "$ui"
rel='Roms/Game Boy Advance (GBA)/Mario.gba'
printf 'zlyme-prefs 1\nuuid-os\t%s\tmgba\tplay\nuuid-two\t%s\tmgba\t-\nuuid-os\tRoms/Game Boy Advance (GBA)\tmgba\t-\nend\n' \
	"$rel" "$rel" > "$ui/prefs.tsv"
printf 'zlyme-recents 1\nuuid-two\t%s\tb\nuuid-os\t%s\ta\nend\n' "$rel" "$rel" > "$ui/recents.tsv"
printf 'g' > "$gba/Mario.gba"
if "$BIN" rom "$gba/Mario.gba" --volume uuid-two > "$work/out" 2>&1; then
	fail "a game on another card was deleted"
fi
grep -q 'another card' "$work/out" || fail "a changed card was not named"
if "$BIN" rom "$gba/Mario.gba" --volume '' >/dev/null 2>&1; then
	fail "an empty card identity was accepted"
fi
test -f "$gba/Mario.gba"
grep -q "^uuid-os	$rel	" "$ui/prefs.tsv" || fail "a refused deletion changed the game options"
"$BIN" rom "$gba/Mario.gba" --volume uuid-os > /dev/null
test ! -e "$gba/Mario.gba"
if grep -q "^uuid-os	$rel	" "$ui/prefs.tsv" "$ui/recents.tsv"; then
	fail "the deleted game kept its options or Recents row"
fi
[ "$(wc -l < "$ui/prefs.tsv")" = 4 ] || fail "another row left the game options"
grep -q "^uuid-two	$rel	b\$" "$ui/recents.tsv" || fail "the other card's Recents row is gone"

# A failed rename leaves the options file and the game.
printf 'zlyme-prefs 1\nuuid-os\t%s\tmgba\nend\n' "$rel" > "$ui/prefs.tsv"
cat > "$work/mv" << EOF
#!/bin/sh
for last in "\$@"; do :; done
[ "\$last" != "$ui/prefs.tsv" ] || exit 1
exec /usr/bin/mv "\$@"
EOF
chmod 755 "$work/mv"
printf 'g' > "$gba/Mario.gba"
if PATH="$work:$PATH" "$BIN" rom "$gba/Mario.gba" --volume uuid-os >/dev/null 2>&1; then
	fail "a failed options rename was ignored"
fi
grep -q Mario "$ui/prefs.tsv" || fail "a failed rename replaced the options"
test -f "$gba/Mario.gba"

printf '%s\tuuid-os\n%s\tuuid-os\n' "$work/storage" "$work/sd2" > "$ZLYME_LIBRARY_VOLUMES"
printf 'g' > "$gba/Mario.gba"
if "$BIN" rom "$gba/Mario.gba" --volume uuid-os >/dev/null 2>&1; then
	fail "a card identity shared by two cards was accepted"
fi

echo "rom delete ok"
