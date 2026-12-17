#!/bin/sh
# Phase 9 state paths. Pre-release trees are not migrated.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
if [ -e "$ROOT/package/system/nextui/zlyme/zlyme-migrate-tree.sh" ]; then
	echo "migrate helper is still in the tree" >&2
	exit 1
fi
if grep -R -n 'zlyme_migrate_tree' "$ROOT/package" "$ROOT/board" >/dev/null; then
	echo "a production file still calls the migrate helper" >&2
	exit 1
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Ruffle keeps the SWF in Roms and names companion data under Saves.
lib=$work/card
mkdir -p "$lib/Roms/Flash (FLASH)" "$lib/flash_data/storage"
printf 'swf' > "$lib/Roms/Flash (FLASH)/Game.swf"
printf 'progress' > "$lib/flash_data/storage/game"
printf '%s\n' "$lib" > "$work/libs"
out=$(ZLYME_RUFFLE_DRY=1 ZLYME_STATE_ROOT=$work/os \
	ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$ROOT/package/system/zlyme-session/zlyme-library.sh \
	ZLYME_LIBRARIES_FILE=$work/libs \
	ZLYME_RUN_DIR=$work/run \
	ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
	ROM="$lib/Roms/Flash (FLASH)/Game.swf" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/FLASH.pak/launch.sh" \
	"$lib/Roms/Flash (FLASH)/Game.swf")
printf '%s\n' "$out" | grep -F -q "data=$lib/Saves/FLASH/flash_data"
printf '%s\n' "$out" | grep -F -q "romroot=$lib"
printf '%s\n' "$out" | grep -F -q "flash=$lib/Roms/Flash (FLASH)"
test -f "$lib/Roms/Flash (FLASH)/Game.swf"
test -f "$lib/flash_data/storage/game"
test ! -d "$lib/Saves/FLASH/flash"
grep -q 'RUFFLE_DATA_DIR' \
	"$ROOT/package/system/ruffle-handheld/0001-save-under-data-dir.patch"

# Music state is the config directory. auto_update is forced off.
out=$(ZLYME_MUSIC_DRY=1 ZLYME_STATE_ROOT=$work/music \
	"$ROOT/package/system/nextui/paks/Tools/Music Player.pak/launch.sh")
printf '%s\n' "$out" | grep -F -q "state=$work/music/.config/music-player"
grep -q '^auto_update=0$' "$work/music/.config/music-player/settings.cfg"
test ! -d "$work/music/.userdata"
grep -q 'bestaudio\[ext=m4a\]/bestaudio' \
	"$ROOT/package/system/music-player/0002-audio-fallback-and-silent-cfg.patch"
grep -q '/dev/null' \
	"$ROOT/package/system/music-player/0002-audio-fallback-and-silent-cfg.patch"
grep -q 'auto_update=0' \
	"$ROOT/package/system/nextui/paks/Tools/Music Player.pak/launch.sh"

# GZDoom config follows HOME and does not hardcode a card path.
mkdir -p "$work/doom/Saves"
printf '%s\n' 'return 0 2>/dev/null || exit 0' > "$work/prep-ok.sh"
out=$(ZLYME_DOOM_DRY=1 ZLYME_STATE_ROOT=$work/doom \
	ZLYME_LAUNCH_PREP_SH=$work/prep-ok.sh \
	BIOS_PATH=$work/doom/Bios SAVES_PATH=$work/doom/Saves \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/DOOM.pak/launch.sh" "$work/doom/game.wad")
printf '%s\n' "$out" | grep -F -q "home=$work/doom"
printf '%s\n' "$out" | grep -F -q "config=$work/doom/.config/gzdoom"
if grep -q 'menu_confirm\|menu_back' \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/DOOM.pak/launch.sh"
then
	echo "doom launcher still sets menu_confirm" >&2
	exit 1
fi
if [ -e "$ROOT/package/emulators/gzdoom/0005-configurable-menu-confirm-back.patch" ]; then
	echo "gzdoom menu_confirm patch is still present" >&2
	exit 1
fi
if grep -q '/mnt/SDCARD' "$ROOT/package/emulators/gzdoom/0001-Fix-file-paths.patch"; then
	echo "gzdoom patch still hardcodes a card path" >&2
	exit 1
fi

if [ -d "$ROOT/package/system/cheat-downloader" ] || \
	[ -d "$ROOT/package/system/nextui/paks/Tools/Cheat Downloader.pak" ] || \
	[ -d "$ROOT/package/system/nextui/paks/Tools/Artwork Scraper.pak" ]; then
	echo "removed tool is still in the tree" >&2
	exit 1
fi
if grep -q 'BR2_PACKAGE_CHEAT_DOWNLOADER' "$ROOT/configs/zlyme_my355_defconfig"; then
	echo "cheat-downloader is still selected" >&2
	exit 1
fi

echo "persist paths ok"
