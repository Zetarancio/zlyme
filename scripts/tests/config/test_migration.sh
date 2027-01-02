#!/bin/sh
# Upgrade of a card from the NextUI frontend, on scratch trees only.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
TOOL=$ROOT/package/system/zlyme-migrate-45/zlyme-migrate-45
export PYTHONDONTWRITEBYTECODE=1

src=$ROOT/package/system/zlyme-ui/src
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/zlyme-config-check" \
	"$src/config_check.cpp" "$src/shell_prefs.cpp" "$src/prefs.cpp" "$src/recents.cpp" \
	"$src/text_store.cpp" "$src/shell_appearance.cpp" "$src/theme_ids.cpp"
export ZLYME_CONFIG_CHECK="$work/zlyme-config-check"

# One card tree: $1/cfg is /storage/.config and $1/run is /run/zlyme.
card() {
	c=$work/$1
	mkdir -p "$c/cfg/nextui/shared/.minui" "$c/cfg/nextui/my355" "$c/run"
}
migrate() {
	ZLYME_CONFIG_ROOT="$c/cfg" ZLYME_RUN_DIR="$c/run" python3 "$ROOT/scripts/tests/lib/migrate_45.py" "$TOOL" "$@"
}
grep -q environ "$TOOL" && fail "the tool takes a path from its environment"
status() { migrate --status; }
has() { grep -qxF -- "$2" "$c/cfg/$1" || fail "$c: $1 has no line: $2"; }
publish() {
	: > "$c/run/libraries"
	: > "$c/run/library-volumes"
	while [ "$#" -gt 0 ]; do
		printf '%s\n' "$1" >> "$c/run/libraries"
		printf '%s\t%s\n' "$1" "$2" >> "$c/run/library-volumes"
		shift 2
	done
}

# A new card has nothing to convert.
c=$work/clean
mkdir -p "$c/cfg" "$c/run"
[ "$(status)" = pending ] || fail "a new card is not pending"
migrate
[ "$(status)" = committed ] || fail "a new card was not finished"
has zlyme-ui/migration source_version=clean
[ ! -e "$c/cfg/zlyme-ui/shell.conf" ] || fail "a new card received settings"

# Everything a zlyme44.6 card can hold.
card full
cat > "$c/cfg/nextui/shared/minuisettings.txt" << 'EOF'
font=font1.ttf
fontStyle=0
palette=Forest Lime
color1=0x10AB20FF
color2=0x111111FF
color3=0x222222FF
color4=0x333333FF
color5=0x444444FF
color6=0x555555FF
color7=0x666666FF
showclock=0
clock24h=0
recents=0
romfolderbg=0
inputPromptStyle=2
haptics=0
screentimeout=60
keepAwakeWhenUSB=0
raEnable=1
raUsername=player=1
raPassword=supersecret
raToken=tok123
raShowChallengeIndicators=0
raProgressNotificationDuration=0
notifyLoad=0
some_future_key=1
this line is not a setting
EOF
printf 'TZif2 zone' > "$c/cfg/nextui/shared/localtime"
printf 'Europe/Rome\n' > "$c/cfg/nextui/shared/localtime.zone"
mkdir -p "$c/cfg/nextui/shared/vtree/theme" "$c/cfg/nextui/shared/.ra/offline" \
	"$c/cfg/nextui/shared/Pico-8-native/bbs" "$c/cfg/nextui/shared/My Pak" \
	"$c/cfg/nextui/my355/wine-prefix/drive_c" "$c/cfg/nextui/my355/.config/flycast" "$c/cfg/nextui/my355/logs"
printf 'theme=dark\n' > "$c/cfg/nextui/shared/vtree/config.ini"
printf 'mine\n' > "$c/cfg/nextui/shared/vtree/theme/Mine.ini"
printf 'ledger\n' > "$c/cfg/nextui/shared/.ra/offline/ledger.bin"
mkdir -p "$c/cfg/nextui/shared/moonlight"
printf 'width=1280\nheight=720\nserver.0.name=PC\nserver.0.host=10.0.0.2\n' > "$c/cfg/nextui/shared/moonlight/config.txt"
printf 'cart\n' > "$c/cfg/nextui/shared/Pico-8-native/bbs/cart.png"
printf 'pak\n' > "$c/cfg/nextui/shared/My Pak/state"
printf 'exe\n' > "$c/cfg/nextui/my355/wine-prefix/drive_c/a.exe"
printf 'emu\n' > "$c/cfg/nextui/my355/.config/flycast/emu.cfg"
python3 -c 'import struct,sys; sys.stdout.buffer.write(struct.pack("<9i",2,7,8,9,0,0,0,0,0))' \
	> "$c/cfg/nextui/my355/msettings.bin"
before=$(cd "$c/cfg/nextui/shared" && cat minuisettings.txt localtime vtree/config.ini .ra/offline/ledger.bin | sha256sum)
migrate
[ "$(status)" = committed ] || fail "a full card was not finished ($(status))"
for line in clock=0 clock_24h=0 haptics=0 screen_timeout=60 suspend_timeout=600 keep_awake_usb=0; do
	has zlyme-ui/shell.conf "$line"
done
"$ZLYME_CONFIG_CHECK" shell "$c/cfg/zlyme-ui/shell.conf" || fail "shell.conf is not readable"
"$ZLYME_CONFIG_CHECK" appearance "$c/cfg/zlyme-ui/appearance.tsv" || fail "appearance.tsv is not readable"
tab=$(printf '\t')
for line in "weight${tab}normal" "palette${tab}custom" "recents${tab}off" "folder-backgrounds${tab}off" \
	"prompts${tab}shapes" "color-selected${tab}#10AB20" "color-background${tab}#666666"; do
	has zlyme-ui/appearance.tsv "$line"
done
for line in raEnable=1 raUsername=player=1 raPassword=supersecret raToken=tok123 raChallengeIndicators=0 \
	raProgressNotificationDuration=0 notifyLoad=0; do
	has zlyme/ra-policy "$line"
done
if grep -q 'clock\|future' "$c/cfg/zlyme/ra-policy"; then
	fail "ra-policy took unrelated settings"
fi
[ "$(stat -c %a "$c/cfg/zlyme/ra-policy")" = 600 ] || fail "ra-policy can be read by others"
has zlyme/brightness 7
has zlyme/localtime.zone Europe/Rome
cmp -s "$c/cfg/nextui/shared/localtime" "$c/cfg/zlyme/localtime" || fail "the time zone was not kept"
has zlyme/ra-offline/ledger.bin ledger
has moonlight/ui.conf server.0.host=10.0.0.2
has vtree/config.ini theme=dark
has vtree/theme/Mine.ini mine
has paks/shared/Pico-8-native/bbs/cart.png cart
has "paks/shared/My Pak/state" pak
has paks/home/wine-prefix/drive_c/a.exe exe
has paks/home/.config/flycast/emu.cfg emu
[ ! -e "$c/cfg/nextui/my355/wine-prefix" ] || fail "the Wine prefix is on the card twice"
[ -d "$c/cfg/nextui/my355/logs" ] && [ ! -e "$c/cfg/paks/home/msettings.bin" ] || fail "a NextUI file was moved"
[ "$before" = "$(cd "$c/cfg/nextui/shared" && cat minuisettings.txt localtime vtree/config.ini .ra/offline/ledger.bin | sha256sum)" ] ||
	fail "a NextUI file was changed"

# A second run and a later edit.
printf 'zlyme-shell 1\nclock=1\nend\n' > "$c/cfg/zlyme-ui/shell.conf"
migrate
has zlyme-ui/shell.conf clock=1
[ -z "$(find "$c/cfg" -name '.migrate-*')" ] || fail "temporary files were left"

# Defaults: a card whose timeouts were never saved, and one set to Never.
card defaults
printf 'palette=Zlyme\ncolor1=0xFA7C08FF\n' > "$c/cfg/nextui/shared/minuisettings.txt"
migrate
has zlyme-ui/shell.conf screen_timeout=120
has zlyme-ui/shell.conf suspend_timeout=600
has zlyme-ui/appearance.tsv "palette${tab}theme"
card never
printf 'screentimeout=0\nsuspendTimeout=0\nhaptics=maybe\n' > "$c/cfg/nextui/shared/minuisettings.txt"
migrate
has zlyme-ui/shell.conf screen_timeout=0
has zlyme-ui/shell.conf suspend_timeout=0
has zlyme-ui/shell.conf haptics=1

# Destinations that exist are kept, and a folder an emulator already made is filled.
card existing
printf 'showclock=0\n' > "$c/cfg/nextui/shared/minuisettings.txt"
mkdir -p "$c/cfg/zlyme-ui" "$c/cfg/zlyme" "$c/cfg/paks/home/.config/ppsspp" "$c/cfg/nextui/my355/.config/flycast" \
	"$c/cfg/nextui/my355/.config/ppsspp"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$c/cfg/zlyme-ui/shell.conf"
printf 'raUsername=native\n' > "$c/cfg/zlyme/ra-policy"
printf 'new\n' > "$c/cfg/paks/home/.config/ppsspp/controls.ini"
printf 'old\n' > "$c/cfg/nextui/my355/.config/ppsspp/controls.ini"
printf 'old\n' > "$c/cfg/nextui/my355/.config/flycast/emu.cfg"
migrate
has zlyme-ui/shell.conf clock=1
has zlyme/ra-policy raUsername=native
has paks/home/.config/ppsspp/controls.ini new
has paks/home/.config/flycast/emu.cfg old
has nextui/my355/.config/ppsspp/controls.ini old

# A run that stops at any write or rename is finished by the next one.
card stop
base=$c
printf 'showclock=0\nraUsername=player\n' > "$base/cfg/nextui/shared/minuisettings.txt"
printf 'TZif2 zone' > "$base/cfg/nextui/shared/localtime"
printf 'Europe/Rome\n' > "$base/cfg/nextui/shared/localtime.zone"
mkdir -p "$base/cfg/nextui/my355/OpenBOR" "$base/cfg/nextui/shared/Pico-8-native"
printf 'bor\n' > "$base/cfg/nextui/my355/OpenBOR/a"
printf 'pico\n' > "$base/cfg/nextui/shared/Pico-8-native/a"
n=0
while :; do
	c=$work/stop.$n
	cp -a "$base" "$c"
	st=0
	ZLYME_STOP_AFTER=$n migrate || st=$?
	[ "$st" = 0 ] || [ "$st" = 9 ] || fail "stop $n ended with $st"
	[ "$st" = 0 ] || [ "$(status)" = pending ] || fail "stop $n looked finished"
	migrate
	[ "$(status)" = committed ] || fail "stop $n was not continued"
	has zlyme-ui/shell.conf clock=0
	has zlyme/ra-policy raUsername=player
	has zlyme/localtime 'TZif2 zone'
	has zlyme/localtime.zone Europe/Rome
	has paks/home/OpenBOR/a bor
	has paks/shared/Pico-8-native/a pico
	[ "$st" = 9 ] || break
	n=$((n + 1))
done
[ "$n" -ge 6 ] || fail "only $n stops were tried"

# Damaged input is named, the rest is converted, and it is not tried forever.
card damaged
printf 'showclock=0\0\n' > "$c/cfg/nextui/shared/minuisettings.txt"
printf 'not a zone' > "$c/cfg/nextui/shared/localtime"
printf 'short' > "$c/cfg/nextui/my355/msettings.bin"
ln -s /etc/passwd "$c/cfg/nextui/shared/zlyme-prefs.txt"
mkdir "$c/cfg/nextui/shared/Pico-8-native"
if migrate 2> "$c/err"; then
	fail "damaged input was reported as complete"
fi
[ "$(status)" = committed ] || fail "a damaged card would be converted at every start"
[ "$(grep -c '^skipped=' "$c/cfg/zlyme-ui/migration")" = 3 ] || fail "skipped input is not recorded"
[ -d "$c/cfg/paks/shared/Pico-8-native" ] || fail "damaged settings stopped the PAK folders"
[ ! -e "$c/cfg/zlyme/localtime" ] && [ ! -e "$c/cfg/zlyme/brightness" ] || fail "damaged input was converted"

# A linked configuration folder and a newer card are left alone.
card linked
mkdir "$work/elsewhere"
ln -s "$work/elsewhere" "$c/cfg/zlyme-ui"
if migrate 2>/dev/null; then
	fail "a linked folder was accepted"
fi
[ -z "$(ls "$work/elsewhere")" ] || fail "a linked folder was written"
card newer
mkdir -p "$c/cfg/zlyme-ui"
printf 'schema_version=2\nstatus=committed\n' > "$c/cfg/zlyme-ui/migration"
printf 'showclock=0\n' > "$c/cfg/nextui/shared/minuisettings.txt"
st=0
migrate 2>/dev/null || st=$?
[ "$st" = 3 ] && [ ! -e "$c/cfg/zlyme-ui/shell.conf" ] || fail "a newer card was changed"

# A damaged completion record must not be treated as a completed conversion
# or trigger another conversion of a potentially already-migrated card.
for value in 'schema_version=1' 'schema_version=0\nstatus=committed' \
	'schema_version=1\nstatus=pending' \
	'schema_version=1\nstatus=committed\nstatus=pending' \
	'schema_version=1\nstatus=committed\nstatus=committed' \
	'schema_version=1\nschema_version=1\nstatus=committed' \
	'status=committed' 'schema_version=one\nstatus=committed' ''; do
	card bad-marker
	mkdir -p "$c/cfg/zlyme-ui"
	printf '%b\n' "$value" > "$c/cfg/zlyme-ui/migration"
	cp "$c/cfg/zlyme-ui/migration" "$c/original-marker"
	mkdir -p "$c/cfg/nextui/my355/wine-prefix"
	st=0
	result=$(status 2>/dev/null) || st=$?
	[ "$st" = 1 ] && [ "$result" = corrupt ] || fail "invalid marker accepted"
	if migrate 2>/dev/null; then
		fail "invalid marker permitted migration"
	fi
	cmp "$c/original-marker" "$c/cfg/zlyme-ui/migration" || fail "invalid marker replaced"
	[ -d "$c/cfg/nextui/my355/wine-prefix" ] &&
		[ ! -e "$c/cfg/paks" ] || fail "invalid marker permitted PAK move"
done

# A linked record is not proof, and neither is a folder.
for kind in link folder; do
	card "marker-$kind"
	mkdir -p "$c/cfg/zlyme-ui"
	printf 'schema_version=1\nstatus=committed\n' > "$c/elsewhere"
	if [ "$kind" = link ]; then ln -s "$c/elsewhere" "$c/cfg/zlyme-ui/migration"; else mkdir "$c/cfg/zlyme-ui/migration"; fi
	printf 'showclock=0\n' > "$c/cfg/nextui/shared/minuisettings.txt"
	[ "$(status 2>/dev/null || true)" = corrupt ] || fail "a $kind was taken as the record"
	if migrate 2>/dev/null; then
		fail "a $kind as the record permitted a conversion"
	fi
	[ ! -e "$c/cfg/zlyme-ui/shell.conf" ] || fail "a $kind as the record was ignored"
done

# Only an exact normal completion record takes the fast boot path. The
# migrator decides about every other record, including skipped rows.
eval "$(sed -n '/^migration_done() {/,/^}/p' "$ROOT/board/my355/fsoverlay/etc/init.d/S15bootpart")"
schema=$(sed -n 's/^SCHEMA = //p' "$TOOL")
ZLYME_CFG=$work/boot
mkdir -p "$ZLYME_CFG/zlyme-ui"
record=$ZLYME_CFG/zlyme-ui/migration
if migration_done; then fail "a missing record was taken as finished"; fi
for source in clean zlyme44; do
	printf 'schema_version=%s\nsource_version=%s\nstatus=committed\n' "$schema" "$source" > "$record"
	migration_done || fail "a normal finished card starts Python at every boot"
done
for value in '' 'schema_version=1' 'schema_version=1\nstatus=pending' 'schema_version=2\nstatus=committed' \
	'schema_version=1\nstatus=committed\nstatus=committed' 'schema_version=1\nstatus=committed\nstatus=pending' \
	'schema_version=1\nschema_version=2\nstatus=committed' 'status=committed' \
	'schema_version=1;status=committed' \
	'schema_version=1\nsource_version=zlyme44\nstatus=committed\nskipped=status=x\n'; do
	printf '%b' "$value" > "$record"
	if migration_done; then fail "S15 bypassed the migrator for: $value"; fi
done
printf 'schema_version=1\nsource_version=zlyme44\nstatus=committed\n\000' > "$record"
if migration_done; then fail "S15 bypassed the migrator for a NUL-containing record"; fi
printf 'schema_version=1\nsource_version=zlyme44\nstatus=committed\n' > "$work/boot-record"
rm "$record"
ln -s "$work/boot-record" "$record"
if migration_done; then fail "S15 took a linked record as finished"; fi

# Game choices and Recents follow the card. NextUI named the second slot SD2.
card games
os=$c/storage
sd2=$c/usb/SD2
mkdir -p "$os/Roms/Game Boy Advance (GBA)/Hacks" "$sd2/Roms/Game Boy Advance (GBA)"
: > "$os/Roms/Game Boy Advance (GBA)/Game.gba"
: > "$os/Roms/Game Boy Advance (GBA)/Hacks/Hack.gba"
: > "$sd2/Roms/Game Boy Advance (GBA)/Game.gba"
{
	printf 'rom\tGBA\tstorage/Game.gba\tplay\tmgba\n'
	printf 'rom\tGBA\tSD2/Game.gba\t\tgpsp\n'
	printf 'folder\tGBA\tHacks\tsmart\t\n'
	printf 'tag\tgba\t\t\tvba_next\n'
	printf 'rom\tGBA\tCARD/Away.gba\theavy\tmgba\n'
	printf 'broken\n'
} > "$c/cfg/nextui/shared/zlyme-prefs.txt"
printf '%s\n' "$sd2/Roms/Game Boy Advance (GBA)/Game.gba	Game" "$os/Roms/Game Boy Advance (GBA)/Game.gba" \
	"$c/usb/CARD/Roms/Game Boy Advance (GBA)/Away.gba" > "$c/cfg/nextui/shared/.minui/recent.txt"
gba='Roms/Game Boy Advance (GBA)'
migrate
[ "$(status)" = committed ] || fail "game choices kept the card pending"
[ ! -e "$c/cfg/zlyme-ui/prefs.tsv" ] || fail "choices were written without a card"
publish "$os" uuid-os "$sd2" uuid-os
migrate --resume-identity
[ ! -e "$c/cfg/zlyme-ui/prefs.tsv" ] || fail "a shared card id was used"

# The first card is there. One without an identity does not hold it up.
publish "$os" uuid-os "$sd2" -
migrate --resume-identity
for line in "uuid-os	$gba/Game.gba	mgba	governor=play" "uuid-os	$gba/Hacks	inherit	governor=smart" \
	"uuid-os	$gba	vba_next"; do
	has zlyme-ui/prefs.tsv "$line"
done
has zlyme-ui/legacy-cards uuid-os

# The person clears one choice, then the second card is seen.
grep -v 'vba_next' "$c/cfg/zlyme-ui/prefs.tsv" > "$c/prefs"
cp "$c/prefs" "$c/cfg/zlyme-ui/prefs.tsv"
publish "$os" uuid-os "$sd2" uuid-two
migrate --resume-identity
for line in "uuid-two	$gba/Game.gba	gpsp" "uuid-two	$gba	vba_next"; do
	has zlyme-ui/prefs.tsv "$line"
done
if grep -q "^uuid-os	$gba	" "$c/cfg/zlyme-ui/prefs.tsv"; then
	fail "a cleared choice came back"
fi
has zlyme-ui/recents.tsv "uuid-os	$gba/Game.gba	legacy"
has zlyme-ui/recents.tsv "uuid-two	$gba/Game.gba	legacy"
"$ZLYME_CONFIG_CHECK" prefs "$c/cfg/zlyme-ui/prefs.tsv" || fail "prefs.tsv is not readable"
"$ZLYME_CONFIG_CHECK" recents "$c/cfg/zlyme-ui/recents.tsv" || fail "recents.tsv is not readable"

# A third card gets its own rows, and nothing else changes.
mkdir -p "$c/usb/CARD/$gba"
: > "$c/usb/CARD/$gba/Away.gba"
publish "$os" uuid-os "$c/usb/CARD" uuid-away
migrate --resume-identity
has zlyme-ui/prefs.tsv "uuid-away	$gba/Away.gba	mgba	governor=heavy"
has zlyme-ui/recents.tsv "uuid-away	$gba/Away.gba	legacy"
[ ! -e "$c/cfg/zlyme-ui/recents-legacy.txt" ] || fail "every Recents row has its card, but some still wait"
before=$(cat "$c/cfg/zlyme-ui/prefs.tsv" "$c/cfg/zlyme-ui/recents.tsv")
migrate --resume-identity
[ "$before" = "$(cat "$c/cfg/zlyme-ui/prefs.tsv" "$c/cfg/zlyme-ui/recents.tsv")" ] || fail "a known card was handled twice"

# All cards at once: Recents keeps its order.
card order
printf '%s\n' "$sd2/$gba/Game.gba	Game" "$os/$gba/Game.gba" > "$c/cfg/nextui/shared/.minui/recent.txt"
publish "$os" uuid-os "$sd2" uuid-two
migrate
[ "$(sed -n 2,3p "$c/cfg/zlyme-ui/recents.tsv")" = "uuid-two	$gba/Game.gba	legacy
uuid-os	$gba/Game.gba	legacy" ] || fail "Recents lost its order"

# One damaged row does not cost the others, and a row is not taken twice.
card rows
{
	printf 'rom\tGBA\tstorage/Game.gba\tplay\tmgba \n'
	printf 'tag\tGBA\t\t\tnot an id\n'
} > "$c/cfg/nextui/shared/zlyme-prefs.txt"
printf '%s\n' "$os/$gba/Game.gba	Game" "$os/$gba/Game.gba" > "$c/cfg/nextui/shared/.minui/recent.txt"
publish "$os" uuid-os
if migrate 2>/dev/null; then
	fail "a damaged row was not reported"
fi
[ "$(status)" = committed ] || fail "a damaged row kept the card pending"
has zlyme-ui/prefs.tsv "uuid-os	$gba/Game.gba	mgba	governor=play"
"$ZLYME_CONFIG_CHECK" prefs "$c/cfg/zlyme-ui/prefs.tsv" || fail "a damaged row made the choices unreadable"
"$ZLYME_CONFIG_CHECK" recents "$c/cfg/zlyme-ui/recents.tsv" || fail "a repeated row made Recents unreadable"

# More choices than a native table can hold.
card many
mkdir -p "$c/big/$gba"
python3 - "$c" "$gba" << 'PY'
import sys
root, gba = sys.argv[1:]
with open(root + "/cfg/nextui/shared/zlyme-prefs.txt", "w") as out:
    for n in range(900):
        name = "A game with a name of its own %04d.gba" % n
        open("%s/big/%s/%s" % (root, gba, name), "w").close()
        out.write("rom\tGBA\tbig/%s\t\tmgba\n" % name)
PY
printf '%s\n' "$c/big/$gba/A game with a name of its own 0001.gba" > "$c/cfg/nextui/shared/.minui/recent.txt"
publish "$c/big" uuid-with-a-usual-length-0001
if migrate 2>/dev/null; then
	fail "choices that do not fit were not reported"
fi
"$ZLYME_CONFIG_CHECK" prefs "$c/cfg/zlyme-ui/prefs.tsv" || fail "too many choices made the table unreadable"
[ "$(wc -l < "$c/cfg/zlyme-ui/prefs.tsv")" -gt 500 ] || fail "choices that fit were dropped"
[ -s "$c/cfg/zlyme-ui/recents.tsv" ] && [ -s "$c/cfg/zlyme-ui/legacy-cards" ] || fail "the card would be tried again"

# A row cannot leave its card, and a folder name that is not UTF-8 does not
# stop the conversion of the others.
card outside
mkdir -p "$c/lib/$gba" "$c/lib/Roms/$(printf '\377') (GBA)"
: > "$c/lib/$gba/Game.gba"
: > "$c/secret"
{
	printf 'rom\tGBA\tlib/../../../secret\t\tmgba\n'
	printf 'folder\tGBA\t../../../secret\tplay\t\n'
	printf 'tag\tGBA\t\t\tmgba\n'
	printf 'rom\tGBA\tlib/Game.gba\t\tgpsp\n'
} > "$c/cfg/nextui/shared/zlyme-prefs.txt"
printf '%s\n' "$c/lib/../secret" "$c/lib/$gba/Game.gba" > "$c/cfg/nextui/shared/.minui/recent.txt"
publish "$c/lib" uuid-lib
migrate
[ "$(grep -c secret "$c/cfg/zlyme-ui/prefs.tsv" "$c/cfg/zlyme-ui/recents.tsv" | grep -vc ':0$')" = 0 ] ||
	fail "a row left its card"
has zlyme-ui/prefs.tsv "uuid-lib	$gba/Game.gba	gpsp"
has zlyme-ui/prefs.tsv "uuid-lib	$gba	mgba"
has zlyme-ui/recents.tsv "uuid-lib	$gba/Game.gba	legacy"

# A link that a PAK keeps in its folder moves with it and is not followed.
card links
mkdir -p "$c/cfg/nextui/my355/wine-prefix/dosdevices" "$c/cfg/nextui/my355/wine-prefix/drive_c"
ln -s ../drive_c "$c/cfg/nextui/my355/wine-prefix/dosdevices/c:"
ln -s "$c/secret-target" "$c/cfg/nextui/my355/link"
migrate
[ "$(readlink "$c/cfg/paks/home/wine-prefix/dosdevices/c:")" = ../drive_c ] || fail "a link of a Wine prefix was lost"
[ -L "$c/cfg/paks/home/link" ] && [ ! -e "$c/secret-target" ] || fail "a link was followed"

# Another card in the second slot does not take the first one's Recents.
card swapped
slot=$c/usb/SD2
mkdir -p "$slot/$gba"
printf '%s\n' "$slot/$gba/Mine.gba" > "$c/cfg/nextui/shared/.minui/recent.txt"
publish "$slot" uuid-other
migrate
[ ! -e "$c/cfg/zlyme-ui/recents.tsv" ] || fail "another card took a Recents row"
: > "$slot/$gba/Mine.gba"
publish "$slot" uuid-mine
migrate --resume-identity
has zlyme-ui/recents.tsv "uuid-mine	$gba/Mine.gba	legacy"

# A development card kept its choices in the zlyme folder.
card development
mkdir -p "$c/cfg/zlyme"
printf 'rom\tGBA\tstorage/Game.gba\t\tmgba\n' > "$c/cfg/zlyme/zlyme-prefs.txt"
publish "$os" uuid-os
migrate
has zlyme-ui/prefs.tsv "uuid-os	$gba/Game.gba	mgba"

# The session asks for that only when a card is new, and does not wait for a
# list that it has already seen once.
mkdir -p "$work/session/.config/zlyme-ui"
eval "$(sed -n '/^resume_migration() {/,/^}/p' "$ROOT/package/system/zlyme-session/zlyme-session")"
card_root=$work/session
ui=$card_root/.config/zlyme-ui
SESSION_LOG=$work/session.log
ZLYME_MIGRATE_BIN=$work/called
ZLYME_LIBRARY_VOLUMES=$work/session/volumes
printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "%s"\n' "$work/calls" > "$work/called"
chmod +x "$work/called"
calls() { wc -l < "$work/calls" | tr -d ' '; }
: > "$work/calls"
printf '/storage\tuuid-os\n/mnt/sd2\t-\n' > "$ZLYME_LIBRARY_VOLUMES"
resume_migration
[ "$(calls)" = 0 ] || fail "the session converted a card without waiting rows"
: > "$ui/prefs-legacy.txt"
resume_migration
[ "$(cat "$work/calls")" = --resume-identity ] || fail "the session did not finish a new card"
printf 'uuid-os\n' > "$ui/legacy-cards"
resume_migration
[ "$(calls)" = 1 ] || fail "the session handled a known card again"
printf '/mnt/sd2\tuuid-two\n' >> "$ZLYME_LIBRARY_VOLUMES"
resume_migration
[ "$(calls)" = 2 ] || fail "the session missed the second card"
printf '/storage\tuuid-os\n/mnt/sd2\tuuid-two\n/media/a\tuuid-two\n' > "$ZLYME_LIBRARY_VOLUMES"
resume_migration
[ "$(calls)" = 2 ] || fail "the session asked for cards that share an id"

# A newer native table is not rewritten, and nothing is lost.
card table
mkdir -p "$c/lib/Roms/GBA" "$c/cfg/zlyme-ui"
: > "$c/lib/Roms/GBA/Game.gba"
printf 'rom\tGBA\tlib/Game.gba\t\tmgba\n' > "$c/cfg/nextui/shared/zlyme-prefs.txt"
printf 'zlyme-prefs 2\nend\n' > "$c/cfg/zlyme-ui/prefs.tsv"
publish "$c/lib" uuid-lib
if migrate 2>/dev/null; then
	fail "a newer table was merged"
fi
has zlyme-ui/prefs.tsv 'zlyme-prefs 2'
[ "$(status)" = pending ] || fail "a refused table was reported as done"

echo "zlyme-migrate-45 ok"
