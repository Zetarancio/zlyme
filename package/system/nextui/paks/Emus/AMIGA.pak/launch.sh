#!/bin/sh
EMU_TAG=$(basename "$(dirname "$0")" .pak)
ROM="$1"
# Comment out to skip this pak's log (About → System logs).
[ -r /usr/share/nextui/bin/pak-log.sh ] && . /usr/share/nextui/bin/pak-log.sh
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG"
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
HOME="$USERDATA_PATH"
cd "$HOME"
# WHDLoad, JST, and the skick RTBs are not in the image. Their licences
# forbid redistribution. An .lha launch is the request to fetch them into
# the user's Amiberry data directory. Disk images do not take this path.
case "$ROM" in
  *.lha|*.LHA)
    data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
    whdboot="$data_home/amiberry/WHDBoot"
    # WHDLoad is written before the RTBs. Its presence is not a finished
    # fetch. A non-zero status, including a partial fetch, is retried.
    if [ ! -f "$whdboot/WHDLoad" ] || [ ! -f "$whdboot/.zlyme-fetch-ok" ]; then
      if amiberry --download-whdboot; then
        mkdir -p "$whdboot"
        touch "$whdboot/.zlyme-fetch-ok"
      fi
    fi
    ;;
esac
exec amiberry "$ROM"
