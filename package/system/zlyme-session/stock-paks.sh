# Stock Emus and Tools copy. The session sources this file.
# card_root defaults to /storage. A host test sets it to a scratch tree.
# shellcheck shell=sh

card_root=${card_root:-/storage}

# Native startup does not create the NextUI configuration tree.
prepare_frontend_dirs() {
	_name=$1
	_logs=$2
	_hooks=$3
	_shared=$4
	if [ "$(basename "$_name")" = zlyme-ui ]; then
		return 0
	fi
	mkdir -p "$_logs" "$_hooks" "$_shared/.minui"
}

tools_seed_selected() {
	_src=$seed/paks/Tools
	[ -d "$_src" ] || return 1
	for _pak in "$_src"/*.pak; do
		[ -d "$_pak" ] || continue
		[ "$(basename "$_pak")" = Update.pak ] && continue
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
			[ "$(basename "$src")" = "Update.pak" ] && continue
			cp -a "$src" "$destdir/"
		done
		return 0
	fi
	for src in "$srcdir"/*.pak; do
		[ -d "$src" ] || continue
		base=$(basename "$src")
		[ "$base" = "Update.pak" ] && continue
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

# map.txt is not a pak directory, so the stock copy does not install it.
# Keep a user map's other lines. Settings.pak always uses the seed alias
# so it sorts first and still displays as Settings. No Tools seed means
# no directory is created.
ensure_tools_map() {
	seed_map=$seed/paks/Tools/map.txt
	dest=$card_root/Tools/my355/map.txt
	[ -f "$seed_map" ] || return 0
	mkdir -p "$card_root/Tools/my355" || return 0
	line=$(grep '^Settings.pak	' "$seed_map" | head -n 1)
	[ -n "$line" ] || return 0
	if [ ! -f "$dest" ]; then
		cp "$seed_map" "$dest"
		return 0
	fi
	tmp=$(mktemp /tmp/zlyme-map.XXXXXX) || return 0
	awk -v line="$line" '
		BEGIN { found = 0 }
		$0 ~ /^Settings\.pak\t/ { print line; found = 1; next }
		{ print }
		END { if (!found) print line }
	' "$dest" > "$tmp" || {
		rm -f "$tmp"
		return 0
	}
	mv -f "$tmp" "$dest"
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
		[ "$base" = "Update.pak" ] && continue
		case "$src" in
			*/paks/Emus/*.pak) dest="$card_root/Emus/my355/$base" ;;
			*) dest="$card_root/Tools/my355/$base" ;;
		esac
		[ -f "$dest/launch.sh" ] || return 1
	done
	return 0
}
