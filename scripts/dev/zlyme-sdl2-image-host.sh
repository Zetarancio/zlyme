# Host SDL2_image for Music helper tests. Prefer pkg-config, then a
# persistent cache built from the local Buildroot extract. Do not use an
# accidental /tmp prefix.
# shellcheck shell=sh
# The caller reads ZLYME_SDL2_IMAGE_INC, ZLYME_SDL2_IMAGE_LIBS and
# ZLYME_SDL2_IMAGE_LIBDIR after this function returns.
# shellcheck disable=SC2034

zlyme_sdl2_image_host_prepare() {
	_root=$1
	ZLYME_SDL2_IMAGE_INC=
	ZLYME_SDL2_IMAGE_LIBS=
	ZLYME_SDL2_IMAGE_LIBDIR=
	if pkg-config --exists SDL2_image; then
		ZLYME_SDL2_IMAGE_INC=$(pkg-config --variable=includedir SDL2_image)
		ZLYME_SDL2_IMAGE_LIBS=$(pkg-config --libs SDL2_image)
		ZLYME_SDL2_IMAGE_LIBDIR=$(pkg-config --variable=libdir SDL2_image)
		return 0
	fi
	_cache=${ZLYME_SDL2_IMAGE_HOST:-$_root/.cache/zlyme-sdl2-image-host}
	if [ -f "$_cache/include/SDL2/SDL_image.h" ] && [ -e "$_cache/lib/libSDL2_image-2.0.so.0" ]; then
		ZLYME_SDL2_IMAGE_INC=$_cache/include
		ZLYME_SDL2_IMAGE_LIBS="-L$_cache/lib -lSDL2_image"
		ZLYME_SDL2_IMAGE_LIBDIR=$_cache/lib
		return 0
	fi
	_src=
	for _cand in \
		"$_root/output-coexist/build/sdl2_image-2.8.12" \
		"$_root/output/build/sdl2_image-2.8.12"
	do
		[ -f "$_cand/configure" ] && _src=$_cand && break
	done
	[ -n "$_src" ] || return 1
	pkg-config --exists sdl2 || return 1
	_build=$(mktemp -d)
	# Copy the extract so a cross-configured Buildroot tree is left alone.
	cp -a "$_src/." "$_build/"
	(
		cd "$_build" &&
			make distclean >/dev/null 2>&1 || true
		./configure --prefix="$_cache" --disable-sdltest \
			--disable-jpg-shared --disable-png-shared --disable-tif-shared \
			--disable-webp-shared >/dev/null &&
			make -j"$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 2)" >/dev/null &&
			make install >/dev/null
	) || {
		rm -rf "$_build"
		return 1
	}
	rm -rf "$_build"
	[ -f "$_cache/include/SDL2/SDL_image.h" ] || return 1
	ZLYME_SDL2_IMAGE_INC=$_cache/include
	ZLYME_SDL2_IMAGE_LIBS="-L$_cache/lib -lSDL2_image"
	ZLYME_SDL2_IMAGE_LIBDIR=$_cache/lib
	return 0
}
