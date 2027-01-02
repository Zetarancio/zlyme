#!/bin/sh
# Moonlight. The menu is zlyme-moonlight-ui, and it streams with this image's
# moonlight-embedded. Its settings are /storage/.config/moonlight/ui.conf and
# the pairing keys stay in /storage/.config/moonlight/keydir.

if [ -r /usr/share/zlyme/pak-log.sh ]; then
	. /usr/share/zlyme/pak-log.sh
fi
export SDL_VIDEODRIVER="${SDL_VIDEODRIVER:-kmsdrm}"
if [ -r /usr/share/zlyme/pak-input.sh ]; then
	# shellcheck disable=SC1091
	. /usr/share/zlyme/pak-input.sh
fi
export SDL_GAMECONTROLLERCONFIG_FILE="${SDL_GAMECONTROLLERCONFIG_FILE:-/usr/lib/gamecontrollerdb.txt}"
export PATH="/usr/bin:/usr/sbin:/bin:/sbin:${PATH:-}"
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-/storage/.config}"
export XDG_CACHE_HOME="${XDG_CACHE_HOME:-/storage/.config}"

for bin in "${ZLYME_MOONLIGHT_BIN:-/usr/bin/moonlight}" \
	"${ZLYME_MOONLIGHT_UI_BIN:-/usr/lib/zlyme/moonlight/zlyme-moonlight-ui}"; do
	if [ ! -x "$bin" ]; then
		echo "missing $bin" >&2
		exit 1
	fi
done
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true
exec "$bin" "$@"
