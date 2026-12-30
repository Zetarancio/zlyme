# Stock Emus and Tools copy. The session sources this file.
# card_root defaults to /storage. A host test sets it to a scratch tree.
# shellcheck shell=sh

card_root=${card_root:-/storage}

tools_seed_selected() {
	_src=$seed/paks/Tools
	[ -d "$_src" ] || return 1
	for _pak in "$_src"/*.pak; do
		[ -d "$_pak" ] || continue
		return 0
	done
	return 1
}

copy_stock_paks() {
	srcdir=$1
	destdir=$2
	[ -d "$srcdir" ] || return 0
	overwrite=0
	[ "$factory" = 1 ] && overwrite=1
	[ "$interrupted" = 1 ] && overwrite=1
	[ -n "$img_ver" ] && [ "$img_ver" != "$card_ver" ] && overwrite=1
	if [ ! -d "$destdir" ]; then
		mkdir -p "$destdir"
		for src in "$srcdir"/*.pak; do
			[ -d "$src" ] || continue
			cp -a "$src" "$destdir/"
		done
		return 0
	fi
	for src in "$srcdir"/*.pak; do
		[ -d "$src" ] || continue
		base=$(basename "$src")
		dest="$destdir/$base"
		if [ "$overwrite" = 1 ]; then
			rm -rf "$dest"
			cp -a "$src" "$dest"
		elif [ ! -d "$dest" ] || [ ! -f "$dest/launch.sh" ]; then
			rm -rf "$dest"
			cp -a "$src" "$dest"
		fi
	done
}

stock_paks_ready() {
	[ ! -f "$lock" ] || return 1
	[ "$factory" = 1 ] && return 1
	[ -d "$card_root/Emus/my355" ] || return 1
	if tools_seed_selected; then
		[ -d "$card_root/Tools/my355" ] || return 1
	fi
	if [ -n "$img_ver" ]; then
		[ "$img_ver" = "$card_ver" ] || return 1
		# Stamp matches a finished copy. Do not stat every launch.sh
		# on squashfs+exFAT before the list (~50 paks).
		return 0
	fi
	for src in "$seed/paks/Emus"/*.pak "$seed/paks/Tools"/*.pak; do
		[ -d "$src" ] || continue
		base=$(basename "$src")
		case "$src" in
			*/paks/Emus/*.pak) dest="$card_root/Emus/my355/$base" ;;
			*) dest="$card_root/Tools/my355/$base" ;;
		esac
		[ -f "$dest/launch.sh" ] || return 1
	done
	return 0
}
