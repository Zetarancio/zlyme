#!/bin/sh
# Comment out to skip this pak's log (About → System logs).
# Library preparation is not logging. A missing log script must not skip it.
if [ -n "${ROM:-}" ]; then
	_prep=${ZLYME_LAUNCH_PREP_SH:-/usr/share/zlyme/launch-prep.sh}
	# shellcheck disable=SC1090
	. "$_prep" || exit 1
fi
if [ -r /usr/share/zlyme/pak-log.sh ]; then
	. /usr/share/zlyme/pak-log.sh
elif [ -r /usr/share/nextui/bin/pak-log.sh ]; then
	. /usr/share/nextui/bin/pak-log.sh
fi
native_frontend() {
	if [ -n "${ZLYME_SESSION_FRONTEND:-}" ]; then
		[ "$ZLYME_SESSION_FRONTEND" = zlyme-ui ]
		return
	fi
	_marker=${ZLYME_FRONTEND_MARKER:-/usr/share/zlyme/frontend}
	[ -r "$_marker" ] && grep -qx 'name=zlyme-ui' "$_marker"
}
msg() {
	echo "$1"
	# Native launches use the session ui-error contract.
	if native_frontend; then
		return 0
	fi
	if command -v show.elf >/dev/null 2>&1; then
		show.elf "$1" 3
	else
		sleep 2
	fi
}

# Immutable defaults live under SHARE. RUN is the user's copy.
# ZLYME_VTREE_SHARE, ZLYME_VTREE_RUN, and ZLYME_VTREE_TEST=1 are test seams.
SHARE=${ZLYME_VTREE_SHARE:-/usr/share/vtree}
LEGACY_RUN=${ZLYME_VTREE_LEGACY_RUN:-/storage/.config/nextui/shared/vtree}
RUN=${ZLYME_VTREE_RUN:-/storage/.config/vtree}
MARKER=$RUN/.zlyme-vtree-v1

set_ini() {
	file=$1
	key=$2
	val=$3
	if grep -q "^${key}=" "$file"; then
		sed -i "s|^${key}=.*|${key}=${val}|" "$file"
	else
		printf '%s\n' "${key}=${val}" >> "$file"
	fi
}

seed_vtree() {
	if [ ! -e "$RUN" ] && [ ! -L "$RUN" ] && [ -d "$LEGACY_RUN" ] && [ ! -L "$LEGACY_RUN" ]; then
		mkdir -p "$(dirname "$RUN")"
		tmp=$RUN.migrating
		rm -rf "$tmp"
		if cp -a "$LEGACY_RUN" "$tmp" && [ -f "$tmp/config.ini" ]; then
			mv "$tmp" "$RUN"
		else
			rm -rf "$tmp"
		fi
	fi
	mkdir -p "$RUN/theme"
	if [ ! -f "$RUN/config.ini" ]; then
		cp -a "$SHARE/config.ini" "$RUN/config.ini"
		set_ini "$RUN/config.ini" ShowHidden true
		set_ini "$RUN/config.ini" ActiveTheme Zlyme
		: > "$MARKER"
	elif [ ! -f "$MARKER" ]; then
		# Older Files.pak replaced this file every launch, so a saved
		# ShowHidden=false was the packaged default, not a user choice.
		set_ini "$RUN/config.ini" ShowHidden true
		: > "$MARKER"
	fi
	if [ ! -f "$RUN/theme.ini" ] && [ -f "$SHARE/theme.ini" ]; then
		cp -a "$SHARE/theme.ini" "$RUN/theme.ini"
	fi
	if [ -d "$SHARE/theme" ] && [ ! -d "$RUN/theme" ]; then
		mkdir -p "$RUN/theme"
		cp -a "$SHARE/theme/." "$RUN/theme/"
	fi
	if [ -f "$SHARE/theme/Zlyme.ini" ] && [ ! -f "$RUN/theme/Zlyme.ini" ]; then
		mkdir -p "$RUN/theme"
		cp -a "$SHARE/theme/Zlyme.ini" "$RUN/theme/Zlyme.ini"
	fi
	if [ -e "$SHARE/res" ]; then
		ln -sfn "$SHARE/res" "$RUN/res"
	fi
	if [ -e "$SHARE/fonts" ]; then
		ln -sfn "$SHARE/fonts" "$RUN/fonts"
	fi
	# vtree loads lang next to its binary. This link is the same
	# directory, so the runtime folder resolves the same strings.
	if [ -e "$SHARE/lang" ]; then
		ln -sfn "$SHARE/lang" "$RUN/lang"
	fi
}

if [ "${ZLYME_VTREE_TEST:-}" = 1 ]; then
	seed_vtree
	exit 0
fi

if [ ! -x /usr/bin/vtree ] && [ ! -x "$SHARE/vtree" ]; then
	msg "vtree is not installed"
	exit 1
fi
seed_vtree
sleep 0.4
cd "$RUN" || exit 1
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor play >/dev/null 2>&1 || true
if [ -x "$SHARE/vtree" ]; then
	exec "$SHARE/vtree"
fi
exec /usr/share/vtree/vtree
