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

neutral_ready() {
	[ -d "$RUN" ] && [ ! -L "$RUN" ]
}

legacy_ready() {
	[ -d "$LEGACY_RUN" ] && [ ! -L "$LEGACY_RUN" ] &&
		[ -f "$LEGACY_RUN/config.ini" ] && [ ! -L "$LEGACY_RUN/config.ini" ]
}

clear_migrating() {
	path=$1
	[ -e "$path" ] || [ -L "$path" ] || return 0
	[ -L "$path" ] && return 1
	[ -d "$path" ] || return 1
	rm -rf "$path"
}

proc_starttime() {
	statfile="/proc/$1/stat"
	[ -r "$statfile" ] || return 1
	# Field 22 (after the last ')' of comm) is process starttime in clock ticks.
	awk '{ sub(/^.*\)[ \t]+/, ""); print $20 }' "$statfile" 2>/dev/null
}

lock_alive() {
	pidfile=$1/pid
	[ -f "$pidfile" ] && [ ! -L "$pidfile" ] || return 1
	IFS=' ' read -r pid start _extra < "$pidfile" || return 1
	case "$pid" in
	'' | *[!0-9]*) return 1 ;;
	esac
	kill -0 "$pid" 2>/dev/null || return 1
	if [ -n "${start:-}" ]; then
		case "$start" in
		*[!0-9]*) return 1 ;;
		esac
		live_start=$(proc_starttime "$pid") || return 1
		[ "$live_start" = "$start" ] || return 1
	fi
	return 0
}

migrate_legacy() {
	# Temporary launcher copy until zlyme-migrate-45 owns the 21H upgrade.
	# Do not overwrite a neutral folder, follow a symlink, or delete the
	# legacy source. A leftover migrating directory is not published.
	neutral_ready && return 0
	[ ! -e "$RUN" ] && [ ! -L "$RUN" ] || return 1
	legacy_ready || return 0
	mkdir -p "$(dirname "$RUN")" || return 1
	lock=$RUN.migrate-lock
	if [ -L "$lock" ]; then
		return 1
	fi
	my_start=$(proc_starttime "$$" 2>/dev/null || true)
	if ! mkdir "$lock" 2>/dev/null; then
		waited=0
		while [ "$waited" -lt 50 ]; do
			neutral_ready && return 0
			if [ ! -d "$lock" ] || [ -L "$lock" ]; then
				break
			fi
			if [ "$waited" -ge 10 ] && ! lock_alive "$lock"; then
				break
			fi
			waited=$((waited + 1))
			sleep 0.1
		done
		neutral_ready && return 0
		if [ "$waited" -ge 10 ] && [ -d "$lock" ] && [ ! -L "$lock" ] && ! lock_alive "$lock"; then
			rm -rf "$lock"
		fi
		neutral_ready && return 0
		mkdir "$lock" 2>/dev/null || return 1
	fi
	printf '%s %s\n' "$$" "$my_start" > "$lock/pid.$$" && mv -f "$lock/pid.$$" "$lock/pid" || {
		rm -rf "$lock"
		return 1
	}
	if [ -e "$RUN" ] || [ -L "$RUN" ]; then
		rm -rf "$lock"
		return 0
	fi
	clear_migrating "$RUN.migrating" || {
		rm -rf "$lock"
		return 1
	}
	tmp=$RUN.migrating.$$
	clear_migrating "$tmp" || {
		rm -rf "$lock"
		return 1
	}
	mkdir "$tmp" || {
		rm -rf "$lock"
		return 1
	}
	if cp -a "$LEGACY_RUN/." "$tmp" && [ -f "$tmp/config.ini" ] && [ ! -L "$tmp/config.ini" ]; then
		if [ ! -e "$RUN" ] && [ ! -L "$RUN" ]; then
			mv "$tmp" "$RUN" || rm -rf "$tmp"
		else
			rm -rf "$tmp"
		fi
	else
		rm -rf "$tmp"
	fi
	rm -rf "$lock"
	neutral_ready
}

seed_vtree() {
	if [ -L "$RUN" ]; then
		echo "vtree runtime path is a symlink" >&2
		exit 1
	fi
	migrate_legacy || true
	if [ -e "$RUN" ] && ! neutral_ready; then
		echo "vtree runtime path is not a directory" >&2
		exit 1
	fi
	# A usable legacy folder must publish before defaults are seeded.
	# Otherwise a later launch would treat the default folder as migrated.
	if legacy_ready && ! neutral_ready; then
		echo "vtree migration did not publish" >&2
		exit 1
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
