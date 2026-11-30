#!/bin/sh
EMU_TAG=$(basename "$(dirname "$0")" .pak)
ROM="$1"
# Comment out to skip this pak's log (About → System logs).
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG"
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
# Same HOME the session uses. Do not set XDG_DATA_HOME: Amiberry's Linux
# default is $HOME/.local/share, and an amiberry.conf override wins.
if [ -n "${USERDATA_PATH:-}" ]; then
	HOME=$USERDATA_PATH
	export HOME
fi
cd "$HOME" || exit 1
# WHDLoad is not fetched from a game launch. Tools, Amiga WHDBoot does that.
exec amiberry "$ROM"
