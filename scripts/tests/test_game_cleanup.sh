#!/bin/sh
# Host checks for zlyme-game-cleanup. Does not touch /storage.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
CLEAN="$ROOT/package/system/nextui/zlyme/zlyme-game-cleanup.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

libA=$work/libA
libB=$work/libB
mkdir -p "$libA/Roms/GBA" "$libA/Saves/GBA" "$libB/Roms/GBA" "$libB/Saves/GBA"
printf 'rom\n' >"$libA/Roms/GBA/Mario.gba"
printf 'rom\n' >"$libA/Roms/GBA/Game.gba"
printf 'save\n' >"$libA/Saves/GBA/Mario.srm"
printf 'save\n' >"$libA/Saves/GBA/Gone.srm"
printf 'save\n' >"$libA/Saves/GBA/Game.gba.sav"
printf 'save\n' >"$libA/Saves/GBA/Game.state"
printf 'save\n' >"$libA/Saves/GBA/Game.state1"
printf 'save\n' >"$libA/Saves/GBA/Game.state.1"
printf 'save\n' >"$libA/Saves/GBA/Game.st0"
printf 'note\n' >"$libA/Saves/GBA/notes.txt"
printf 'rom\n' >"$libB/Roms/GBA/OnlyB.gba"
printf 'save\n' >"$libA/Saves/GBA/OnlyB.srm"
printf '%s\n%s\n' "$libA" "$libB" >"$work/libraries"

run() {
	ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_CLEANUP_ROOT="$work/os" \
	ZLYME_DEVICE_CONF= \
		"$CLEAN" "$@"
}

out=$(run orphan-saves --dry-run)
count=$(printf '%s\n' "$out" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$count" = 1 ] || {
	echo "expected 1 orphan, got: $out" >&2
	exit 1
}
for keep in Mario.srm Game.gba.sav Game.state Game.state1 Game.state.1 Game.st0 notes.txt; do
	cmp "$libA/Saves/GBA/$keep" "$libA/Saves/GBA/$keep" >/dev/null
	test -s "$libA/Saves/GBA/$keep"
done

run orphan-saves >/dev/null
test -f "$libA/Saves/GBA/Mario.srm"
test -f "$libA/Saves/GBA/Game.gba.sav"
test -f "$libA/Saves/GBA/Game.state"
test -f "$libA/Saves/GBA/Game.state1"
test -f "$libA/Saves/GBA/Game.state.1"
test -f "$libA/Saves/GBA/Game.st0"
test -f "$libA/Saves/GBA/notes.txt"
test ! -e "$libA/Saves/GBA/Gone.srm"
test -f "$libA/Saves/GBA/OnlyB.srm"
test -f "$libB/Roms/GBA/OnlyB.gba"

# Standalone settings reset. Sentinels are user data.
os=$work/os
pico=$os/.config/nextui/shared/Pico-8-native
mkdir -p "$pico/carts" "$pico/cdata" "$pico/bbs" "$pico/data" "$pico/config" \
	"$os/.config/nextui/my355" \
	"$os/.config/ppsspp/PSP/SYSTEM" \
	"$os/.config/ppsspp/PSP/SAVEDATA" \
	"$os/.config/ppsspp/PSP/PPSSPP_STATE" \
	"$os/.config/gzdoom/soundfonts" \
	"$os/.config/gzdoom/fm_banks" \
	"$os/.config/flycast" \
	"$os/.config/nextui/my355/.local/share/flycast" \
	"$os/.config/dolphin-emu" \
	"$os/.config/nextui/my355/.local/share/dolphin-emu/GC" \
	"$os/.config/drastic" \
	"$os/.config/dsperate" \
	"$os/.config/aethersx2/inis" \
	"$os/.config/aethersx2/cache" \
	"$os/.config/armsx2/inis" \
	"$os/.config/armsx2/cache" \
	"$os/Saves/PS2"
printf 'cart\n' >"$pico/carts/user.p8"
printf 'cdata\n' >"$pico/cdata/keep"
printf 'bbs\n' >"$pico/bbs/keep"
printf 'data\n' >"$pico/data/keep"
printf 'cfg\n' >"$pico/config/config.txt"
printf 'pad\n' >"$pico/sdl_controllers.txt"
printf 'marker\n' >"$pico/splore-installed"
printf 'wine-image\n' >"$os/.config/nextui/my355/wine-prefix.ext4"
mkdir -p "$os/.config/nextui/my355/wine"
printf 'unclear\n' >"$os/.config/nextui/my355/wine/keep"
printf 'sav\n' >"$os/.config/ppsspp/PSP/SAVEDATA/GAME"
printf 'state\n' >"$os/.config/ppsspp/PSP/PPSSPP_STATE/slot"
printf 'ini\n' >"$os/.config/ppsspp/PSP/SYSTEM/ppsspp.ini"
printf 'sf\n' >"$os/.config/gzdoom/soundfonts/user.sf2"
printf 'fm\n' >"$os/.config/gzdoom/fm_banks/user.opn"
printf 'ini\n' >"$os/.config/gzdoom/gzdoom.ini"
printf 'exec\n' >"$os/.config/gzdoom/autoexec.cfg"
printf 'cfg\n' >"$os/.config/flycast/emu.cfg"
printf 'vmu\n' >"$os/.config/nextui/my355/.local/share/flycast/vmu.bin"
printf 'ini\n' >"$os/.config/dolphin-emu/Dolphin.ini"
printf 'mem\n' >"$os/.config/nextui/my355/.local/share/dolphin-emu/GC/card.raw"
printf 'cfg\n' >"$os/.config/drastic/drastic.cfg"
printf 'cfg\n' >"$os/.config/dsperate/dsperate.ini"
printf 'ini\n' >"$os/.config/aethersx2/inis/PCSX2.ini"
printf 'cache\n' >"$os/.config/aethersx2/cache/keep"
printf 'ini\n' >"$os/.config/armsx2/inis/armsx2-libretro.ini"
printf 'cache\n' >"$os/.config/armsx2/cache/keep"
printf 'card\n' >"$os/Saves/PS2/Mcd001.ps2"

dry=$(run standalones --dry-run)
printf '%s\n' "$dry" | awk -F= '/^COUNT=/{if ($2+0 < 1) exit 1}'
test -f "$pico/carts/user.p8"
test -f "$os/.config/nextui/my355/wine-prefix.ext4"
test -f "$os/.config/ppsspp/PSP/SYSTEM/ppsspp.ini"

run standalones >/dev/null
test -f "$pico/carts/user.p8"
test -f "$pico/cdata/keep"
test -f "$pico/bbs/keep"
test -f "$pico/data/keep"
test -f "$pico/splore-installed"
test ! -e "$pico/config"
test ! -e "$pico/sdl_controllers.txt"
test -f "$os/.config/nextui/my355/wine-prefix.ext4"
test -f "$os/.config/nextui/my355/wine/keep"
test -f "$os/.config/ppsspp/PSP/SAVEDATA/GAME"
test -f "$os/.config/ppsspp/PSP/PPSSPP_STATE/slot"
test ! -e "$os/.config/ppsspp/PSP/SYSTEM"
test -f "$os/.config/gzdoom/soundfonts/user.sf2"
test -f "$os/.config/gzdoom/fm_banks/user.opn"
test -f "$os/.config/gzdoom/autoexec.cfg"
test ! -e "$os/.config/gzdoom/gzdoom.ini"
test ! -e "$os/.config/flycast"
test -f "$os/.config/nextui/my355/.local/share/flycast/vmu.bin"
test ! -e "$os/.config/dolphin-emu"
test -f "$os/.config/nextui/my355/.local/share/dolphin-emu/GC/card.raw"
test -f "$os/.config/drastic/drastic.cfg"
test ! -e "$os/.config/dsperate"
test ! -e "$os/.config/aethersx2/inis"
test -f "$os/.config/aethersx2/cache/keep"
test ! -e "$os/.config/armsx2/inis"
test -f "$os/.config/armsx2/cache/keep"
test -f "$os/Saves/PS2/Mcd001.ps2"

# A failing rm must not look like success.
bindir=$work/bin
mkdir -p "$bindir"
cat >"$bindir/rm" <<'EOF'
#!/bin/sh
echo "$*" | grep -q 'ppsspp/PSP/SYSTEM' && exit 1
exec /bin/rm "$@"
EOF
chmod 0755 "$bindir/rm"
mkdir -p "$os/.config/ppsspp/PSP/SYSTEM"
printf 'ini\n' >"$os/.config/ppsspp/PSP/SYSTEM/ppsspp.ini"
if PATH="$bindir:$PATH" ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_CLEANUP_ROOT="$work/os" ZLYME_DEVICE_CONF= \
	"$CLEAN" standalones >/dev/null; then
	echo "failed deletion was reported as success" >&2
	exit 1
fi
test -f "$os/.config/ppsspp/PSP/SYSTEM/ppsspp.ini"

# Indexed scan versus one grep per save. Same fixture, same orphans.
bench=$work/bench
mkdir -p "$bench/Roms/GBA" "$bench/Saves/GBA"
i=0
while [ "$i" -lt 5000 ]; do
	printf 'r\n' >"$bench/Roms/GBA/g$i.gba"
	printf 's\n' >"$bench/Saves/GBA/g$i.srm"
	i=$((i + 1))
done
i=0
while [ "$i" -lt 500 ]; do
	printf 'o\n' >"$bench/Saves/GBA/orphan$i.srm"
	i=$((i + 1))
done
printf '%s\n' "$bench" >"$work/bench-libs"

old_orphans() {
	stems=$(find "$bench/Roms" -type f | while IFS= read -r f; do
		b=$(basename "$f")
		stem=${b%.*}
		printf '%s\n' "$stem"
	done)
	find "$bench/Saves" -type f -name '*.srm' | while IFS= read -r f; do
		b=$(basename "$f")
		stem=${b%.*}
		printf '%s\n' "$stems" | grep -Fxq "$stem" && continue
		printf '%s\n' "$f"
	done
}

now_ns() { date +%s%N; }
t0=$(now_ns)
old_n=$(old_orphans | wc -l | tr -d ' ')
t1=$(now_ns)
old_ms=$(( (t1 - t0) / 1000000 ))
t2=$(now_ns)
new_out=$(ZLYME_LIBRARIES_FILE="$work/bench-libs" ZLYME_CLEANUP_ROOT="$work/os" \
	ZLYME_DEVICE_CONF= "$CLEAN" orphan-saves --dry-run)
t3=$(now_ns)
new_ms=$(( (t3 - t2) / 1000000 ))
new_n=$(printf '%s\n' "$new_out" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$old_n" = 500 ] || {
	echo "old scan count $old_n" >&2
	exit 1
}
[ "$new_n" = 500 ] || {
	echo "new scan count $new_n" >&2
	exit 1
}
test -f "$bench/Saves/GBA/g0.srm"
test -f "$bench/Saves/GBA/orphan0.srm"
echo "orphan-scan old=${old_ms}ms new=${new_ms}ms count=$new_n stems-in-shell=yes-for-old-only"
if [ "$new_ms" -ge "$old_ms" ]; then
	echo "indexed scan was slower than the per-file grep" >&2
	exit 1
fi

# Zero, one, and a path longer than the overlay row. Dry-run keeps the
# file. The dialog does not receive this list; the script still prints it.
zero=$work/zero
mkdir -p "$zero"
zout=$(ZLYME_LIBRARIES_FILE="$work/libraries" ZLYME_CLEANUP_ROOT="$zero" \
	ZLYME_DEVICE_CONF= "$CLEAN" standalones --dry-run)
zcount=$(printf '%s\n' "$zout" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$zcount" = 0 ] || {
	echo "empty standalone count: $zout" >&2
	exit 1
}

one=$work/one
mkdir -p "$one/.config/dsperate" "$one/.config/drastic"
printf 'cfg\n' >"$one/.config/dsperate/dsperate.ini"
printf 'old\n' >"$one/.config/drastic/drastic.cfg"
oout=$(ZLYME_LIBRARIES_FILE="$work/libraries" ZLYME_CLEANUP_ROOT="$one" \
	ZLYME_DEVICE_CONF= "$CLEAN" standalones --dry-run)
ocount=$(printf '%s\n' "$oout" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$ocount" = 1 ] || {
	echo "one standalone count: $oout" >&2
	exit 1
}
test -f "$one/.config/dsperate/dsperate.ini"
test -f "$one/.config/drastic/drastic.cfg"
ZLYME_LIBRARIES_FILE="$work/libraries" ZLYME_CLEANUP_ROOT="$one" \
	ZLYME_DEVICE_CONF= "$CLEAN" standalones >/dev/null
test ! -e "$one/.config/dsperate"
test -f "$one/.config/drastic/drastic.cfg"

long=$work
n=0
while [ "${#long}" -lt 280 ]; do
	long=$long/p$n
	n=$((n + 1))
done
mkdir -p "$long/.config/dsperate"
printf 'cfg\n' >"$long/.config/dsperate/dsperate.ini"
lout=$(ZLYME_LIBRARIES_FILE="$work/libraries" ZLYME_CLEANUP_ROOT="$long" \
	ZLYME_DEVICE_CONF= "$CLEAN" standalones --dry-run)
lcount=$(printf '%s\n' "$lout" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$lcount" = 1 ] || {
	echo "long standalone count: $lout" >&2
	exit 1
}
llen=$(printf '%s\n' "$lout" | awk 'NR==2 { print length($0) }')
[ "$llen" -gt 256 ] || {
	echo "long path was not a long line ($llen)" >&2
	exit 1
}
test -f "$long/.config/dsperate/dsperate.ini"

if ZLYME_LIBRARIES_FILE="$work/libraries" ZLYME_CLEANUP_ROOT="$zero" \
	ZLYME_DEVICE_CONF= "$CLEAN" not-a-cleanup --dry-run >/dev/null 2>&1; then
	echo "malformed action was accepted" >&2
	exit 1
fi

if [ -d /tmp/zlyme-sa.list ]; then
	echo "refusing to replace an existing /tmp/zlyme-sa.list directory" >&2
	exit 1
fi
rm -f /tmp/zlyme-sa.list
mkdir /tmp/zlyme-sa.list
if ZLYME_LIBRARIES_FILE="$work/libraries" ZLYME_CLEANUP_ROOT="$one" \
	ZLYME_DEVICE_CONF= "$CLEAN" standalones --dry-run >/dev/null 2>&1; then
	rmdir /tmp/zlyme-sa.list
	echo "dry-run succeeded when the list file could not be created" >&2
	exit 1
fi
rmdir /tmp/zlyme-sa.list

# A present NDS ROM keeps its DSperate battery save and the old DraStic
# files. Deleting that ROM removes the stem-matched .sav only.
nds=$work/nds
mkdir -p "$nds/Roms/Nintendo DS (NDS)" \
	"$nds/Saves/NDS/backup" "$nds/Saves/NDS/savestates" \
	"$nds/Saves/NDS/dsperate/states" \
	"$nds/.config/drastic"
printf 'rom\n' >"$nds/Roms/Nintendo DS (NDS)/Quest.nds"
printf 'sav\n' >"$nds/Saves/NDS/dsperate/Quest.sav"
printf 'st\n' >"$nds/Saves/NDS/dsperate/states/ABCD.0.dss"
printf 'old\n' >"$nds/Saves/NDS/backup/Quest.dsv"
printf 'old\n' >"$nds/Saves/NDS/savestates/Quest_1.dss"
printf 'cfg\n' >"$nds/.config/drastic/drastic.cfg"
printf '%s\n' "$nds" >"$work/nds-libs"
nout=$(ZLYME_LIBRARIES_FILE="$work/nds-libs" ZLYME_CLEANUP_ROOT="$nds" \
	ZLYME_DEVICE_CONF= "$CLEAN" orphan-saves --dry-run)
ncount=$(printf '%s\n' "$nout" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$ncount" = 0 ] || {
	echo "present NDS files were orphans: $nout" >&2
	exit 1
}
test -f "$nds/Saves/NDS/dsperate/Quest.sav"
test -f "$nds/Saves/NDS/dsperate/states/ABCD.0.dss"
test -f "$nds/Saves/NDS/backup/Quest.dsv"
test -f "$nds/Saves/NDS/savestates/Quest_1.dss"
test -f "$nds/.config/drastic/drastic.cfg"
ZLYME_LIBRARIES_FILE="$work/nds-libs" ZLYME_CLEANUP_ROOT="$nds" \
	ZLYME_DEVICE_CONF= "$CLEAN" rom "$nds/Roms/Nintendo DS (NDS)/Quest.nds" >/dev/null
test ! -e "$nds/Roms/Nintendo DS (NDS)/Quest.nds"
test ! -e "$nds/Saves/NDS/dsperate/Quest.sav"
test -f "$nds/Saves/NDS/dsperate/states/ABCD.0.dss"
test -f "$nds/Saves/NDS/backup/Quest.dsv"
test -f "$nds/Saves/NDS/savestates/Quest_1.dss"
test -f "$nds/.config/drastic/drastic.cfg"

# A missing ROM makes the stem-matched .sav an orphan. DraStic files and
# a game-code state stay, including when nothing names that game.
gone=$work/gone
mkdir -p "$gone/Roms/Nintendo DS (NDS)" \
	"$gone/Saves/NDS/backup" "$gone/Saves/NDS/savestates" \
	"$gone/Saves/NDS/dsperate/states"
printf 'sav\n' >"$gone/Saves/NDS/dsperate/Gone.sav"
printf 'old\n' >"$gone/Saves/NDS/backup/Gone.dsv"
printf 'old\n' >"$gone/Saves/NDS/savestates/Gone.dss"
printf 'st\n' >"$gone/Saves/NDS/dsperate/states/ZZZZ.1.dss"
printf '%s\n' "$gone" >"$work/gone-libs"
gout=$(ZLYME_LIBRARIES_FILE="$work/gone-libs" ZLYME_CLEANUP_ROOT="$gone" \
	ZLYME_DEVICE_CONF= "$CLEAN" orphan-saves --dry-run)
gcount=$(printf '%s\n' "$gout" | awk -F= '/^COUNT=/{print $2; exit}')
[ "$gcount" = 1 ] || {
	echo "missing-ROM NDS orphan count: $gout" >&2
	exit 1
}
grep -q 'dsperate/Gone.sav' /tmp/zlyme-orph.list || {
	echo "the orphan was not the DSperate battery save" >&2
	exit 1
}
if grep -q '/backup/\|/savestates/\|ZZZZ' /tmp/zlyme-orph.list; then
	echo "a retired or game-code file was listed" >&2
	exit 1
fi
ZLYME_LIBRARIES_FILE="$work/gone-libs" ZLYME_CLEANUP_ROOT="$gone" \
	ZLYME_DEVICE_CONF= "$CLEAN" orphan-saves >/dev/null
test ! -e "$gone/Saves/NDS/dsperate/Gone.sav"
test -f "$gone/Saves/NDS/backup/Gone.dsv"
test -f "$gone/Saves/NDS/savestates/Gone.dss"
test -f "$gone/Saves/NDS/dsperate/states/ZZZZ.1.dss"

# Deleting a ROM whose name is the game code must not take that code's state.
code=$work/code
mkdir -p "$code/Roms/Nintendo DS (NDS)" "$code/Saves/NDS/dsperate/states"
printf 'rom\n' >"$code/Roms/Nintendo DS (NDS)/ABCD.nds"
printf 'rom\n' >"$code/Roms/Nintendo DS (NDS)/Other.nds"
printf 'sav\n' >"$code/Saves/NDS/dsperate/Other.sav"
printf 'st\n' >"$code/Saves/NDS/dsperate/states/ABCD.0.dss"
printf '%s\n' "$code" >"$work/code-libs"
ZLYME_LIBRARIES_FILE="$work/code-libs" ZLYME_CLEANUP_ROOT="$code" \
	ZLYME_DEVICE_CONF= "$CLEAN" rom "$code/Roms/Nintendo DS (NDS)/ABCD.nds" >/dev/null
test ! -e "$code/Roms/Nintendo DS (NDS)/ABCD.nds"
test -f "$code/Roms/Nintendo DS (NDS)/Other.nds"
test -f "$code/Saves/NDS/dsperate/Other.sav"
test -f "$code/Saves/NDS/dsperate/states/ABCD.0.dss"

ui=${ZLYME_NEXTUI_SRC:-$ROOT/../NextUI}/workspace/all/settings/zlymemenu.cpp
if grep -n 'strncat(ask, extra' "$ui"; then
	echo "the reset dialog still appends the path list" >&2
	exit 1
fi
grep -q 'zlyme_cleanup_ask' "$ui" || {
	echo "the reset dialog is not count-only" >&2
	exit 1
}
cc -std=c11 -Wall -Wextra -Werror \
	-I"$ROOT/../NextUI/workspace/all/common" \
	-o "$work/textrow" "$ROOT/scripts/tests/test_textrow.c"
"$work/textrow" | grep -qx 'text row ok'

echo "game cleanup ok"
