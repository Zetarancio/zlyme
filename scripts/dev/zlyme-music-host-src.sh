# Prepare Music Player host sources with the Zlyme artwork patch applied.
# The extracted Buildroot tree may predate that patch.
# shellcheck shell=sh

zlyme_music_host_src() {
	_root=$1
	_dest=$2
	_src=
	for _cand in \
		"$_root/output-coexist/build/music-player-1.17.0/src" \
		"$_root/output/build/music-player-1.17.0/src"
	do
		[ -f "$_cand/player.c" ] && _src=$_cand && break
	done
	[ -n "$_src" ] || return 1
	mkdir -p "$_dest"
	cp -a "$_src/." "$_dest/"
	if grep -q 'payload_bytes -= 16;' "$_dest/audio/minimp4.h"; then
		patch -d "$_dest" -p2 < "$_root/package/system/music-player/0003-embedded-art-bounds.patch" >/dev/null ||
			return 1
	fi
	grep -q 'SKIP already reduces payload_bytes' "$_dest/audio/minimp4.h" || return 1
	return 0
}
