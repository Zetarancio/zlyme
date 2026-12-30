#!/bin/sh
# Settings → Game housekeeping. Walk /run/zlyme/libraries.
# First line of stdout is COUNT=n. Rest is a short summary.
#
# ZLYME_LIBRARIES_FILE, ZLYME_LIBRARY_VOLUMES, ZLYME_CLEANUP_ROOT,
# ZLYME_UI_PREFS and ZLYME_CONFIG_CHECK are test seams.
# Production leaves them unset.

set -u

DRY=0
ACTION=${1:-}
ROM_PATH=
[ "${2:-}" = "--dry-run" ] && DRY=1
[ "${1:-}" = "--dry-run" ] && DRY=1 && ACTION=${2:-}
# The card the caller saw. Another card at the same path is refused.
ROM_VOLUME=
if [ "$ACTION" = rom ]; then
	ROM_PATH=${2:-}
	[ "${3:-}" = "--dry-run" ] && DRY=1
	if [ "${3:-}" = "--volume" ]; then
		ROM_VOLUME=${4:-}
		[ -n "$ROM_VOLUME" ] || exit 1
	fi
fi

LIBRARIES=${ZLYME_LIBRARIES_FILE:-/run/zlyme/libraries}
STORAGE=${ZLYME_CLEANUP_ROOT:-/storage}

list_roots() {
	if [ -f "$LIBRARIES" ]; then
		cat "$LIBRARIES"
	else
		echo "$STORAGE"
	fi
}

remove_listed() {
	list=$1
	miss=0
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		rm -rf -- "$f" || miss=1
	done < "$list"
	return "$miss"
}

do_junk() {
	n=0
	: > /tmp/zlyme-junk.list || return 1
	list_roots | while IFS= read -r root; do
		[ -d "$root" ] || continue
		find "$root" \( -name '.DS_Store' -o -name 'Thumbs.db' -o -name 'desktop.ini' \
			-o -name '._*' -o -name '__MACOSX' -o -name '.Trash' -o -name '.Trash-*' \
			-o -name '$RECYCLE.BIN' -o -name '$Recycle.Bin' \) 2>/dev/null
	done > /tmp/zlyme-junk.list
	n=$(wc -l < /tmp/zlyme-junk.list | tr -d ' ')
	miss=0
	if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
		remove_listed /tmp/zlyme-junk.list || miss=1
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

rom_stems() {
	root=$1
	roms=
	if [ -d "$root/Roms" ]; then
		roms=$root/Roms
	elif [ -d "$root/roms" ]; then
		roms=$root/roms
	else
		return 0
	fi
	# One awk process. A shell basename per ROM is what made large libraries stall.
	find "$roms" -type f ! -path '*/.media/*' ! -name '.*' 2>/dev/null |
	awk '
	function base(p) { n = split(p, a, "/"); return a[n] }
	function strip(s) { sub(/\.[^.]*$/, "", s); return s }
	{
		s1 = strip(base($0))
		print s1
		s2 = strip(s1)
		if (s2 != s1)
			print s2
	}
	' | sort -u
}

is_save_name() {
	b=$1
	case "$b" in
		*.sav|*.srm|*.state|*.state[0-9]|*.state.[0-9]|*.st[0-9]|*.auto) return 0 ;;
		*.rtc|*.mcr|*.eep|*.fla|*.nv) return 0 ;;
	esac
	return 1
}

# Candidates are stem, second stem, path, separated by ASCII unit separator.
# Stems are loaded once. An empty stem file matches nothing, so every
# candidate is an orphan. That is the same rule as an empty ROM set.
filter_unmatched() {
	stems=$1
	cands=$2
	[ -s "$cands" ] || return 0
	awk -F '\037' -v stems="$stems" '
	BEGIN {
		while ((getline line < stems) > 0) {
			if (line != "")
				have[line] = 1
		}
		close(stems)
	}
	{
		if (!($1 in have) && !($2 in have))
			print $3
	}
	' "$cands"
}

do_orphan_saves() {
	n=0
	command -v awk >/dev/null 2>&1 || return 1
	: > /tmp/zlyme-orph.list || return 1
	stems=/tmp/zlyme-stems.$$
	cands=/tmp/zlyme-cands.$$
	: > "$stems" || return 1
	: > "$cands" || return 1
	# Stems from every mounted library. A save is not an orphan when
	# its ROM is on a different active card.
	list_roots | while IFS= read -r root; do
		[ -d "$root" ] || continue
		rom_stems "$root"
	done > "$stems"
	list_roots | while IFS= read -r root; do
		[ -d "$root" ] || continue
		: > "$cands"
		if [ -d "$root/Saves" ]; then
			find "$root/Saves" -type f 2>/dev/null |
			awk -v stems="$stems" '
			BEGIN {
				while ((getline line < stems) > 0) {
					if (line != "")
						have[line] = 1
				}
				close(stems)
			}
			function base(p) { n = split(p, a, "/"); return a[n] }
			function strip(s) { sub(/\.[^.]*$/, "", s); return s }
			function is_save(name) {
				return name ~ /\.(sav|srm|state|state[0-9]|state\.[0-9]|st[0-9]|auto|rtc|mcr|eep|fla|nv)$/
			}
			{
				name = base($0)
				if (!is_save(name))
					next
				s1 = strip(name)
				s2 = strip(s1)
				if (!(s1 in have) && !(s2 in have))
					print
			}
			'
		fi
		# DraStic .dsv/.dst files and DSperate game-code .dss states are
		# not stem names. This scan does not list them.
		# OpenBOR saves live in Saves/OPENBOR. Files left in the ROM
		# folder are not collected and not deleted.
		filter_unmatched "$stems" "$cands"
		# PortMaster savedata: sibling of a missing .sh
		for ports in "$root/Roms/Ports (PORTS)" "$root/Roms/ports" "$root/roms/ports"; do
			[ -d "$ports" ] || continue
			find "$ports" -type d \( -name savedata -o -name saves \) 2>/dev/null |
			while IFS= read -r sd; do
				parent=$(dirname "$sd")
				sh=
				for c in "$parent"/*.sh "$parent"/*.SH; do
					[ -f "$c" ] && sh=$c && break
				done
				[ -n "$sh" ] && continue
				printf '%s\n' "$sd"
			done
		done
	done >> /tmp/zlyme-orph.list
	rm -f "$stems" "$cands"
	n=$(wc -l < /tmp/zlyme-orph.list | tr -d ' ')
	miss=0
	if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
		remove_listed /tmp/zlyme-orph.list || miss=1
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

do_orphan_media() {
	: > /tmp/zlyme-media.list || return 1
	list_roots | while IFS= read -r root; do
		roms=
		[ -d "$root/Roms" ] && roms=$root/Roms
		[ -d "$root/roms" ] && roms=$root/roms
		[ -n "$roms" ] || continue
		find "$roms" -type d -name '.media' 2>/dev/null |
		while IFS= read -r md; do
			parent=$(dirname "$md")
			find "$md" -maxdepth 1 -type f \( -name '*.png' -o -name '*.jpg' -o -name '*.jpeg' \) 2>/dev/null |
			while IFS= read -r img; do
				stem=$(basename "$img")
				stem=${stem%.*}
				found=0
				for f in "$parent/$stem".*; do
					[ -f "$f" ] || continue
					case "$f" in
						*/.media/*) continue ;;
					esac
					found=1
					break
				done
				[ "$found" = 0 ] && printf '%s\n' "$img"
			done
		done
	done >> /tmp/zlyme-media.list
	n=$(wc -l < /tmp/zlyme-media.list | tr -d ' ')
	miss=0
	if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
		remove_listed /tmp/zlyme-media.list || miss=1
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

do_recents() {
	# Rows from the older frontend can still wait for a card that is out.
	native=${ZLYME_UI_RECENTS:-$STORAGE/.config/zlyme-ui/recents.tsv}
	legacy=$(dirname "$native")/recents-legacy.txt
	n=0
	miss=0
	if [ -L "$native" ]; then
		echo "zlyme-game-cleanup: recents file is not writable" >&2
		return 1
	fi
	if [ -f "$native" ]; then
		# Invalid, unreadable and newer native tables stay. The frontend
		# writer refuses those files, and Clear Recents must not replace them.
		check=${ZLYME_CONFIG_CHECK:-/usr/sbin/zlyme-config-check}
		if [ ! -x "$check" ] || ! "$check" recents "$native"; then
			echo "zlyme-game-cleanup: recents file is not writable" >&2
			return 1
		fi
		nn=$(awk '
			$0 == "end" { exit }
			$0 ~ /^zlyme-recents / { next }
			NF { c++ }
			END { print c+0 }
		' "$native")
		n=$((n + nn))
	fi
	if [ -f "$legacy" ]; then
		ln=$(wc -l < "$legacy" | tr -d ' ')
		n=$((n + ln))
		if [ "$DRY" = 0 ] && [ ! -w "$legacy" ]; then
			echo "zlyme-game-cleanup: recents file is not writable" >&2
			return 1
		fi
	fi
	if [ -f "$native" ] && [ "$DRY" = 0 ]; then
		dir=$(dirname "$native")
		mkdir -p "$dir" || return 1
		tmp=$(mktemp "$dir/.zlyme-recents.XXXXXX") || return 1
		if ! printf 'zlyme-recents 1\nend\n' > "$tmp"; then
			rm -f "$tmp"
			return 1
		fi
		if ! mv -f "$tmp" "$native"; then
			rm -f "$tmp"
			return 1
		fi
	fi
	if [ -f "$legacy" ] && [ "$DRY" = 0 ]; then
		rm -f "$legacy" || miss=1
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

do_ra_cores() {
	d=$STORAGE/.config/retroarch/config
	n=0
	miss=0
	if [ -d "$d" ]; then
		n=$(find "$d" -type f | wc -l | tr -d ' ')
		if [ "$DRY" = 0 ]; then
			rm -rf -- "$d" || miss=1
		fi
	fi
	if [ "$DRY" = 0 ] && [ "$miss" = 0 ]; then
		stock_seed options || miss=1
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

do_ra_cfg() {
	# The settings menu treats a count of 0 as nothing to do. Restoring
	# the stock file is still the action when the copy is missing.
	n=1
	miss=0
	if [ "$DRY" = 0 ]; then
		bin=${ZLYME_STOCK_SEED:-/usr/sbin/zlyme-stock-seed}
		if [ ! -f "$bin" ]; then
			miss=1
		else
			stock_seed reset-ra || miss=1
		fi
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

# Missing stock files are copied again. A missing seed tool leaves the
# delete in place so a host run without the image still reports it.
stock_seed() {
	bin=${ZLYME_STOCK_SEED:-/usr/sbin/zlyme-stock-seed}
	[ -f "$bin" ] || return 0
	ZLYME_STOCK_ROOT=$STORAGE sh "$bin" "$1"
}

# Settings only. User carts, saves, prefixes, and soundfonts are not listed.
# GZDoom g4.14.2 writes $HOME/.config/gzdoom/gzdoom.ini. DOOM.pak sets
# HOME to the storage root. Soundfonts, FM banks, and autoexec.cfg in
# that directory are not the settings file.
standalone_targets() {
	printf '%s\n' \
		"$STORAGE/.config/ppsspp/PSP/SYSTEM" \
		"$STORAGE/.config/flycast" \
		"$STORAGE/.config/dolphin-emu" \
		"$STORAGE/.config/dsperate" \
		"$STORAGE/.config/aethersx2/inis" \
		"$STORAGE/.config/armsx2/inis" \
		"$STORAGE/.config/gzdoom/gzdoom.ini" \
		"$STORAGE/.config/paks/shared/Pico-8-native/config" \
		"$STORAGE/.config/paks/shared/Pico-8-native/sdl_controllers.txt"
}

do_standalones() {
	: > /tmp/zlyme-sa.list || return 1
	standalone_targets | while IFS= read -r p; do
		[ -e "$p" ] || continue
		printf '%s\n' "$p"
	done > /tmp/zlyme-sa.list
	n=$(wc -l < /tmp/zlyme-sa.list | tr -d ' ')
	miss=0
	if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
		remove_listed /tmp/zlyme-sa.list || miss=1
	fi
	if [ "$DRY" = 0 ] && [ "$miss" = 0 ]; then
		stock_seed standalones || miss=1
	fi
	printf '%s\n' "$n"
	if [ "$n" -gt 0 ]; then
		tr '\n' ',' < /tmp/zlyme-sa.list | sed 's/,$/\n/'
	fi
	[ "$miss" = 0 ] || return 1
}

do_ra_rom_cfg() {
	d=$STORAGE/.config/retroarch/config
	command -v awk >/dev/null 2>&1 || return 1
	: > /tmp/zlyme-racfg.list || return 1
	stems=/tmp/zlyme-stems.$$
	cands=/tmp/zlyme-cands.$$
	: > "$stems" || return 1
	: > "$cands" || return 1
	list_roots | while IFS= read -r root; do
		rom_stems "$root"
	done > "$stems"
	if [ -d "$d" ]; then
		find "$d" -type f -name '*.cfg' ! -name '*libretro.cfg' 2>/dev/null |
		while IFS= read -r f; do
			b=$(basename "$f" .cfg)
			printf '%s\037%s\037%s\n' "$b" "$b" "$f"
		done > "$cands"
		filter_unmatched "$stems" "$cands" >> /tmp/zlyme-racfg.list
	fi
	rm -f "$stems" "$cands"
	n=$(wc -l < /tmp/zlyme-racfg.list | tr -d ' ')
	miss=0
	if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
		remove_listed /tmp/zlyme-racfg.list || miss=1
	fi
	printf '%s\n' "$n"
	[ "$miss" = 0 ] || return 1
}

rom_library() {
	p=$1
	libs=${ZLYME_LIBRARIES_FILE:-/run/zlyme/libraries}
	best=
	if [ -f "$libs" ]; then
		while IFS= read -r root; do
			[ -n "$root" ] || continue
			case "$p" in
				"$root"|"$root"/*)
					if [ "${#root}" -gt "${#best}" ]; then
						best=$root
					fi
					;;
			esac
		done < "$libs"
	fi
	if [ -n "$best" ]; then
		printf '%s\n' "$best"
		return 0
	fi
	case "$p" in
		/mnt/sd2|/mnt/sd2/*) printf '%s\n' /mnt/sd2 ;;
		/mnt/media/*/*) printf '%s\n' "$(printf '%s' "$p" | awk -F/ '{ print "/" $2 "/" $3 "/" $4 }')" ;;
		/storage|/storage/*) printf '%s\n' /storage ;;
		*) return 1 ;;
	esac
}

# Delete Game builds its own file list from the selected ROM.
# It does not read a plan another process could replace.

lib_is_present() {
	_lp_root=$1
	[ -n "$_lp_root" ] || return 1
	[ -d "$_lp_root" ] || return 1
	if [ ! -f "$LIBRARIES" ]; then
		[ "$_lp_root" = "$STORAGE" ]
		return
	fi
	while IFS= read -r _lp_row || [ -n "$_lp_row" ]; do
		_lp_row=$(printf '%s' "$_lp_row" | tr -d '\r')
		[ "$_lp_row" = "$_lp_root" ] && return 0
	done < "$LIBRARIES"
	return 1
}

fold_text() {
	printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

tag_of_console() {
	base=$(basename "$1")
	case "$base" in
		*'('*) ;;
		*) return 1 ;;
	esac
	t=${base##*(}
	t=${t%%)*}
	[ -n "$t" ] || return 1
	printf '%s\n' "$t"
}

# fsync one file or its directory.
# Linux 7.2 exfat_dir_operations uses exfat_file_fsync, which flushes
# the block device. EINVAL means the file operations have no fsync
# (vfs_fsync_range). That is not a failed write. ENOTSUP is the same.
# A different errno after the rename is a durability failure. The new
# file stays.
fsync_path() {
	_fs_path=$1
	_fs_kind=$2
	python3 - "$_fs_path" "$_fs_kind" << 'PY'
import errno
import os
import sys

path, kind = sys.argv[1], sys.argv[2]
if kind not in ("file", "dir"):
    sys.exit(2)
flags = os.O_RDONLY
if kind == "dir":
    flags |= os.O_DIRECTORY
try:
    fd = os.open(path, flags)
except OSError:
    sys.exit(0 if kind == "dir" else 1)
allowed = {errno.EINVAL, errno.EOPNOTSUPP}
enotsup = getattr(errno, "ENOTSUP", None)
if enotsup is not None:
    allowed.add(enotsup)
try:
    try:
        os.fsync(fd)
    except OSError as exc:
        if exc.errno not in allowed:
            sys.exit(1)
finally:
    os.close(fd)
sys.exit(0)
PY
}

# BusyBox 1.38 dd has no conv=fsync. Python is on the image.
# The rename stays in this directory, so it stays on this filesystem.
same_fs_replace() {
	_sr_dest=$1
	_sr_tmp=$2
	_sr_dir=$(dirname "$_sr_dest")
	case "$_sr_tmp" in
		"$_sr_dir"/*) ;;
		*)
			rm -f "$_sr_tmp"
			return 1
			;;
	esac
	if ! command -v python3 >/dev/null 2>&1; then
		rm -f "$_sr_tmp"
		return 1
	fi
	if ! fsync_path "$_sr_tmp" file; then
		rm -f "$_sr_tmp"
		return 1
	fi
	if ! mv -f "$_sr_tmp" "$_sr_dest"; then
		rm -f "$_sr_tmp"
		return 1
	fi
	fsync_path "$_sr_dir" dir
}

# Caller holds native_prefs_hold.
rewrite_prefs() {
	_rw_file=$1
	_rw_body=$2
	_rw_dir=$(dirname "$_rw_file")
	_rw_tmp=$(mktemp "$_rw_dir/.zlyme-prefs.XXXXXX") || return 1
	if ! cat "$_rw_body" > "$_rw_tmp"; then
		rm -f "$_rw_tmp"
		return 1
	fi
	same_fs_replace "$_rw_file" "$_rw_tmp"
}

native_prefs_path() {
	if [ -n "${ZLYME_UI_PREFS:-}" ]; then
		printf '%s\n' "$ZLYME_UI_PREFS"
		return 0
	fi
	printf '%s\n' "$STORAGE/.config/zlyme-ui/prefs.tsv"
}

# Count or rewrite native prefs.tsv. Prints the orphan count.
# Invalid, unreadable and newer tables stay.
filter_native_prefs() {
	_fn_file=$1
	_fn_body=$2
	check=${ZLYME_CONFIG_CHECK:-/usr/sbin/zlyme-config-check}
	if [ -L "$_fn_file" ]; then
		echo "zlyme-game-cleanup: preferences file is not writable" >&2
		return 1
	fi
	if [ ! -x "$check" ] || ! "$check" prefs "$_fn_file"; then
		echo "zlyme-game-cleanup: preferences file is not writable" >&2
		return 1
	fi
	if ! command -v python3 >/dev/null 2>&1; then
		return 1
	fi
	python3 - "$_fn_file" "$_fn_body" \
		"${ZLYME_LIBRARY_VOLUMES:-/run/zlyme/library-volumes}" \
		"$LIBRARIES" << 'PY'
import os
import stat
import sys

prefs, body, volumes, libraries = sys.argv[1:5]

def unescape(text):
    out = []
    i = 0
    while i < len(text):
        ch = text[i]
        if ch in "\0\n\r\t":
            raise ValueError("field")
        if ch != "\\":
            out.append(ch)
            i += 1
            continue
        if i + 1 >= len(text):
            raise ValueError("escape")
        esc = text[i + 1]
        mapping = {"\\": "\\", "t": "\t", "n": "\n", "r": "\r"}
        if esc not in mapping:
            raise ValueError("escape")
        out.append(mapping[esc])
        i += 2
    return "".join(out)

volmap = {}
dup = set()
if os.path.isfile(volumes) and not os.path.islink(volumes):
    with open(volumes, encoding="utf-8") as handle:
        for raw in handle:
            line = raw.rstrip("\n")
            if not line or "\t" not in line:
                continue
            root, vid = line.split("\t", 1)
            if vid in volmap:
                dup.add(vid)
            volmap[vid] = root
for vid in dup:
    volmap.pop(vid, None)

listed = set()
if os.path.isfile(libraries):
    with open(libraries, encoding="utf-8") as handle:
        listed = {row.rstrip("\n") for row in handle if row.strip()}

with open(prefs, encoding="utf-8") as handle:
    lines = handle.read().splitlines()
kept = []
count = 0
for line in lines[1:-1]:
    raw = line.split("\t")
    volume = unescape(raw[0])
    relative = unescape(raw[1])
    root = volmap.get(volume)
    orphan = False
    if root and (not listed or root in listed) and os.path.isdir(root) and not os.path.islink(root):
        target = os.path.join(root, relative)
        # A ROM is a regular file. A folder or system preference names a
        # directory. A symlink is not a present target.
        try:
            mode = os.lstat(target).st_mode
        except OSError:
            orphan = True
        else:
            if stat.S_ISLNK(mode) or not (stat.S_ISREG(mode) or stat.S_ISDIR(mode)):
                orphan = True
    if orphan:
        count += 1
    else:
        kept.append(line)
with open(body, "w", encoding="utf-8") as handle:
    handle.write(lines[0] + "\n")
    for line in kept:
        handle.write(line + "\n")
    handle.write("end\n")
print(count)
PY
}

native_prefs_locked=0
native_prefs_hold() {
	_nph_dir=$(dirname "$1")
	if [ "$native_prefs_locked" = 1 ]; then
		return 0
	fi
	if ! command -v flock >/dev/null 2>&1; then
		return 1
	fi
	mkdir -p "$_nph_dir" || return 1
	exec 8>>"$_nph_dir/.zlyme-prefs.lock" || return 1
	if ! flock 8; then
		exec 8>&-
		return 1
	fi
	native_prefs_locked=1
}

native_prefs_release() {
	if [ "$native_prefs_locked" != 1 ]; then
		return 0
	fi
	flock -u 8 2>/dev/null || true
	exec 8>&-
	native_prefs_locked=0
}

do_orphan_prefs() {
	file=$(native_prefs_path)
	if [ ! -e "$file" ] && [ ! -L "$file" ]; then
		printf '%s\n' 0
		return 0
	fi
	if [ "$DRY" = 0 ]; then
		native_prefs_hold "$file" || return 1
	fi
	body=$(mktemp) || {
		native_prefs_release
		return 1
	}
	n=$(filter_native_prefs "$file" "$body") || {
		rm -f "$body"
		native_prefs_release
		return 1
	}
	if [ "$DRY" = 0 ] && [ "$n" -gt 0 ]; then
		rewrite_prefs "$file" "$body" || {
			rm -f "$body"
			native_prefs_release
			return 1
		}
	fi
	rm -f "$body"
	native_prefs_release
	printf '%s\n' "$n"
}

path_parts_safe() {
	_pp=$1
	case "$_pp" in
		/*) ;;
		*) return 1 ;;
	esac
	case "$_pp" in
		*'//'*) return 1 ;;
	esac
	_pp_rest=${_pp#/}
	while [ -n "$_pp_rest" ]; do
		_pp_part=${_pp_rest%%/*}
		[ "$_pp_part" = . ] && return 1
		[ "$_pp_part" = .. ] && return 1
		[ "$_pp_rest" = "$_pp_part" ] && break
		_pp_rest=${_pp_rest#*/}
	done
	return 0
}

path_walk_file() {
	_pw_root=$1
	_pw_full=$2
	_pw_cur=$_pw_root
	_pw_rest=${_pw_full#"$_pw_root"/}
	while [ -n "$_pw_rest" ]; do
		_pw_part=${_pw_rest%%/*}
		_pw_cur="$_pw_cur/$_pw_part"
		[ -L "$_pw_cur" ] && return 1
		[ "$_pw_rest" = "$_pw_part" ] && break
		_pw_rest=${_pw_rest#*/}
	done
	[ -f "$_pw_cur" ] || return 1
	[ -L "$_pw_cur" ] && return 1
	return 0
}

file_mark() {
	_fm_in=$(ls -id "$1" 2>/dev/null | awk '{ print $1 }') || return 1
	_fm_sz=$(wc -c < "$1" | tr -d ' ') || return 1
	[ -n "$_fm_in" ] || return 1
	printf '%s:%s\n' "$_fm_in" "$_fm_sz"
}

# ROM_TAG is the tag of the console folder that holds this game.
rom_scope() {
	_rs_rom=$1
	_rs_lib=$2
	case "$_rs_rom" in
		"$_rs_lib"/Roms/*) _rs_roms=$_rs_lib/Roms ;;
		"$_rs_lib"/roms/*) _rs_roms=$_rs_lib/roms ;;
		*) return 1 ;;
	esac
	case "$_rs_rom" in
		*/.media/*|*/.config/*) return 1 ;;
	esac
	_rs_rest=${_rs_rom#"$_rs_roms"/}
	_rs_console=${_rs_rest%%/*}
	[ "$_rs_console" != "$_rs_rest" ] || return 1
	ROM_TAG=$(tag_of_console "$_rs_console") || return 1
	return 0
}

art_is_shared() {
	_as_dir=$1
	_as_stem=$2
	_as_self=$3
	_as_list=$(mktemp) || return 1
	find "$_as_dir" -maxdepth 1 -type f ! -name '.*' > "$_as_list" 2>/dev/null || true
	_as_yes=0
	while IFS= read -r _as_f; do
		[ "$_as_f" = "$_as_self" ] && continue
		_as_b=${_as_f##*/}
		_as_s=${_as_b%.*}
		if [ "$_as_s" = "$_as_stem" ]; then
			_as_yes=1
			break
		fi
	done < "$_as_list"
	rm -f "$_as_list"
	[ "$_as_yes" = 1 ]
}

# 0 when another ROM of this tag on the save-root library uses the same stem.
# A same-named ROM on a different card does not share this card's save file.
save_stem_taken() {
	_ss_stem=$1
	_ss_tag=$2
	_ss_self=$3
	_ss_root=$4
	[ -d "$_ss_root" ] || return 1
	_ss_yes=0
	for _ss_roms in "$_ss_root/Roms" "$_ss_root/roms"; do
		[ -d "$_ss_roms" ] || continue
		for _ss_dir in "$_ss_roms"/*; do
			[ -d "$_ss_dir" ] || continue
			_ss_got=$(tag_of_console "$_ss_dir") || continue
			[ "$(fold_text "$_ss_got")" = "$(fold_text "$_ss_tag")" ] || continue
			_ss_files=$(mktemp) || return 1
			find "$_ss_dir" -type f ! -path '*/.media/*' ! -name '.*' > "$_ss_files" 2>/dev/null || true
			while IFS= read -r _ss_f; do
				[ "$_ss_f" = "$_ss_self" ] && continue
				_ss_b=${_ss_f##*/}
				_ss_s=${_ss_b%.*}
				if [ "$_ss_s" = "$_ss_stem" ]; then
					_ss_yes=1
					break
				fi
			done < "$_ss_files"
			rm -f "$_ss_files"
			[ "$_ss_yes" = 1 ] && break
		done
		[ "$_ss_yes" = 1 ] && break
	done
	[ "$_ss_yes" = 1 ]
}

# The UUID published for one library. Empty when it has none or shares it.
library_volume_id() {
	awk -F '\t' -v root="$1" '
		{ count[$2]++ }
		$1 == root { id = $2; rows++ }
		END { if (rows == 1 && count[id] == 1 && id != "-") print id }
	' "${ZLYME_LIBRARY_VOLUMES:-/run/zlyme/library-volumes}" 2>/dev/null
}

# Drops the row of one ROM from prefs.tsv or recents.tsv.
drop_native_row() {
	_dn_file=$1
	_dn_kind=$2
	_dn_volume=$3
	_dn_rel=$4
	[ -e "$_dn_file" ] || [ -L "$_dn_file" ] || return 0
	check=${ZLYME_CONFIG_CHECK:-/usr/sbin/zlyme-config-check}
	if [ -L "$_dn_file" ] || [ ! -x "$check" ] || ! "$check" "$_dn_kind" "$_dn_file"; then
		echo "zlyme-game-cleanup: $_dn_kind file is not writable" >&2
		return 1
	fi
	_dn_tmp=$(mktemp "$(dirname "$_dn_file")/.zlyme-$_dn_kind.XXXXXX") || return 1
	if ! python3 - "$_dn_file" "$_dn_volume" "$_dn_rel" > "$_dn_tmp" << 'PY'
import sys

path, volume, relative = sys.argv[1:4]
def escape(text):
    for old, new in (("\\", "\\\\"), ("\t", "\\t"), ("\n", "\\n"), ("\r", "\\r")):
        text = text.replace(old, new)
    return text
prefix = escape(volume) + "\t" + escape(relative) + "\t"
with open(path, encoding="utf-8", newline="") as handle:
    for line in handle:
        if not line.startswith(prefix):
            sys.stdout.write(line)
PY
	then
		rm -f "$_dn_tmp"
		return 1
	fi
	if cmp -s "$_dn_file" "$_dn_tmp"; then
		rm -f "$_dn_tmp"
		return 0
	fi
	same_fs_replace "$_dn_file" "$_dn_tmp"
}

drop_native_rom() {
	[ -n "$1" ] || return 0
	_nr_prefs=$(native_prefs_path)
	native_prefs_hold "$_nr_prefs" || return 1
	drop_native_row "$_nr_prefs" prefs "$1" "$2" || {
		native_prefs_release
		return 1
	}
	native_prefs_release
	drop_native_row "${ZLYME_UI_RECENTS:-$STORAGE/.config/zlyme-ui/recents.tsv}" recents "$1" "$2"
}

delete_allowed() {
	_da_f=$1
	_da_rom=$2
	_da_tag=$3
	_da_sroot=$4
	_da_parent=$5
	_da_stem=$6
	_da_marker=$7
	[ -f "$_da_f" ] || return 1
	[ -L "$_da_f" ] && return 1
	[ "$_da_f" = "$_da_rom" ] && return 0
	[ -n "$_da_marker" ] && [ "$_da_f" = "$_da_marker" ] && return 0
	# Same directory the planner uses: Saves/<tag>/, not the library root.
	case "$_da_f" in
		"$_da_sroot"/Saves/"$_da_tag"/*) return 0 ;;
		"$_da_parent"/.media/*)
			_da_base=$(basename "$_da_f")
			case "$_da_base" in
				"$_da_stem".png|"$_da_stem".jpg|"$_da_stem".jpeg) return 0 ;;
			esac
			return 1
			;;
	esac
	return 1
}

delete_rom() {
	_del=$1
	path_parts_safe "$_del" || {
		echo "zlyme-game-cleanup: not a game file" >&2
		return 1
	}
	_del_lib=$(rom_library "$_del") || {
		echo "zlyme-game-cleanup: not a game file" >&2
		return 1
	}
	lib_is_present "$_del_lib" || {
		echo "zlyme-game-cleanup: library is not available" >&2
		return 1
	}
	_del_volume=$(library_volume_id "$_del_lib")
	if [ -n "$ROM_VOLUME" ] && [ "$_del_volume" != "$ROM_VOLUME" ]; then
		echo "zlyme-game-cleanup: another card is in the slot" >&2
		return 1
	fi
	path_walk_file "$_del_lib" "$_del" || {
		echo "zlyme-game-cleanup: not a game file" >&2
		return 1
	}
	rom_scope "$_del" "$_del_lib" || {
		echo "zlyme-game-cleanup: not a game file" >&2
		return 1
	}
	_del_mark=$(file_mark "$_del") || return 1
	_del_stem=$(basename "$_del")
	_del_stem=${_del_stem%.*}
	_del_parent=$(dirname "$_del")
	_del_list=$(mktemp) || return 1
	printf '%s\n' "$_del" >> "$_del_list"
	_del_sroot=$_del_lib
	_del_libsh=${ZLYME_LIBRARY_SH:-/usr/share/zlyme/zlyme-library.sh}
	if [ -r "$_del_libsh" ]; then
		# shellcheck disable=SC1090
		. "$_del_libsh"
		_del_sroot=$(zlyme_save_root "$_del" "$ROM_TAG") || _del_sroot=$_del_lib
	fi
	# Only this system's save folder. Another system's same basename stays.
	# A second ROM of this system with the same stem keeps the shared save.
	# A save is named after the game or after its file, and a state may add
	# its slot. "Game 1.5.srm" is not a save of "Game 1".
	# "Game.sfc.srm" can also belong to "Game.sfc.zip".
	_del_name=$(basename "$_del")
	if save_stem_taken "$_del_name" "$ROM_TAG" "$_del" "$_del_sroot"; then
		_del_name=$_del_stem
	fi
	if [ -d "$_del_sroot/Saves/$ROM_TAG" ] && ! save_stem_taken "$_del_stem" "$ROM_TAG" "$_del" "$_del_sroot"; then
		find "$_del_sroot/Saves/$ROM_TAG" -type f 2>/dev/null |
		while IFS= read -r _del_f; do
			_del_b=$(basename "$_del_f")
			is_save_name "$_del_b" || continue
			_del_s1=${_del_b%.*}
			_del_s1=${_del_s1%.state}
			if [ "$_del_s1" = "$_del_stem" ] || [ "$_del_s1" = "$_del_name" ]; then
				printf '%s\n' "$_del_f"
			fi
		done >> "$_del_list"
	fi
	if [ -d "$_del_parent/.media" ] && ! art_is_shared "$_del_parent" "$_del_stem" "$_del"; then
		for _del_ext in png jpg jpeg; do
			_del_img="$_del_parent/.media/$_del_stem.$_del_ext"
			[ -f "$_del_img" ] && [ ! -L "$_del_img" ] && printf '%s\n' "$_del_img"
		done >> "$_del_list"
	fi
	_del_marker=
	case "$(basename "$_del")" in
		*[Ss]plore*)
			_del_marker=$STORAGE/.config/paks/shared/Pico-8-native/splore-installed
			[ -f "$_del_marker" ] && [ ! -L "$_del_marker" ] && printf '%s\n' "$_del_marker" >> "$_del_list"
			;;
	esac
	sort -u "$_del_list" -o "$_del_list"
	_del_n=$(wc -l < "$_del_list" | tr -d ' ')
	echo "COUNT=$_del_n"
	cat "$_del_list"
	if [ "$DRY" = 1 ]; then
		rm -f "$_del_list"
		return 0
	fi
	_del_now=$(file_mark "$_del") || {
		rm -f "$_del_list"
		return 1
	}
	if [ "$_del_now" != "$_del_mark" ]; then
		echo "zlyme-game-cleanup: game changed" >&2
		rm -f "$_del_list"
		return 1
	fi
	while IFS= read -r _del_f; do
		[ -n "$_del_f" ] || continue
		[ "$_del_f" = "$_del" ] && continue
		delete_allowed "$_del_f" "$_del" "$ROM_TAG" "$_del_sroot" "$_del_parent" "$_del_stem" "$_del_marker" || {
			echo "zlyme-game-cleanup: refused $_del_f" >&2
			rm -f "$_del_list"
			return 1
		}
	done < "$_del_list"
	drop_native_rom "$_del_volume" "${_del#"$_del_lib"/}" || {
		rm -f "$_del_list"
		return 1
	}
	_del_now=$(file_mark "$_del") || {
		rm -f "$_del_list"
		return 1
	}
	if [ "$_del_now" != "$_del_mark" ]; then
		echo "zlyme-game-cleanup: game changed" >&2
		rm -f "$_del_list"
		return 1
	fi
	while IFS= read -r _del_f; do
		[ -n "$_del_f" ] || continue
		[ "$_del_f" = "$_del" ] && continue
		delete_allowed "$_del_f" "$_del" "$ROM_TAG" "$_del_sroot" "$_del_parent" "$_del_stem" "$_del_marker" || {
			echo "zlyme-game-cleanup: refused $_del_f" >&2
			rm -f "$_del_list"
			return 1
		}
		rm -f -- "$_del_f" || {
			rm -f "$_del_list"
			return 1
		}
	done < "$_del_list"
	_del_now=$(file_mark "$_del") || {
		rm -f "$_del_list"
		return 1
	}
	if [ "$_del_now" != "$_del_mark" ]; then
		echo "zlyme-game-cleanup: game changed" >&2
		rm -f "$_del_list"
		return 1
	fi
	rm -f -- "$_del" || {
		rm -f "$_del_list"
		return 1
	}
	rm -f "$_del_list"
	return 0
}

st=0
case "$ACTION" in
	rom)
		[ -n "$ROM_PATH" ] || exit 1
		delete_rom "$ROM_PATH" || exit 1
		exit 0
		;;
	rom-apply)
		echo "zlyme-game-cleanup: rom-apply is not used" >&2
		exit 1
		;;
	junk) n=$(do_junk) || st=$?; echo "COUNT=$n"; echo "junk files" ;;
	orphan-saves) n=$(do_orphan_saves) || st=$?; echo "COUNT=$n"; echo "orphan saves" ;;
	orphan-media) n=$(do_orphan_media) || st=$?; echo "COUNT=$n"; echo "orphan boxart" ;;
	recents) n=$(do_recents) || st=$?; echo "COUNT=$n"; echo "recents" ;;
	ra-cores) n=$(do_ra_cores) || st=$?; echo "COUNT=$n"; echo "RetroArch core options" ;;
	ra-cfg) n=$(do_ra_cfg) || st=$?; echo "COUNT=$n"; echo "RetroArch configuration" ;;
	standalones) n=$(do_standalones) || st=$?; echo "COUNT=$n" ;;
	ra-rom-cfg) n=$(do_ra_rom_cfg) || st=$?; echo "COUNT=$n"; echo "per-ROM RetroArch configs" ;;
	orphan-prefs) n=$(do_orphan_prefs) || st=$?; echo "COUNT=$n"; echo "orphan game preferences" ;;
	*)
		echo "usage: $0 {junk|orphan-saves|orphan-media|recents|ra-cores|ra-cfg|standalones|ra-rom-cfg|orphan-prefs|rom PATH [--volume ID]} [--dry-run]" >&2
		exit 1
		;;
esac
exit "$st"
