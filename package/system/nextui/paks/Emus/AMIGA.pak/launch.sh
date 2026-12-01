#!/bin/sh
EMU_EXE=amiberry
EMU_TAG=$(basename "$(dirname "$0")" .pak)
ROM="$1"
# Comment out to skip this pak's log (About → System logs).
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG"
# The v8.5.0 core reads WHDBoot from its save directory. Copy the bundled
# seed once. It does not include the user's helper programs.
SEED=/usr/share/amiberry/whdboot
DEST="$SAVES_PATH/$EMU_TAG/Amiberry/WHDBoot"
if [ -d "$SEED" ] && [ ! -f "$DEST/host-quit" ]; then
	mkdir -p "$DEST"
	cp -a "$SEED/." "$DEST/"
fi
HOME="$USERDATA_PATH"
cd "$HOME"
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
exec ra-run -L "$CORES_PATH/${EMU_EXE}_libretro.so" "$ROM"
