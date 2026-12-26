# Host SDL2_image for Music helper tests. Prefer pkg-config, then a
# persistent cache built from the local Buildroot extract. Do not use an
# accidental /tmp prefix.
# shellcheck shell=sh
# The caller reads ZLYME_SDL2_IMAGE_INC, ZLYME_SDL2_IMAGE_LIBS and
# ZLYME_SDL2_IMAGE_LIBDIR after this function returns.
# shellcheck disable=SC2034

zlyme_sdl2_image_host_lib_ok() {
	_lib=$1
	[ -e "$_lib" ] || return 1
	_machine=$(uname -m)
	if command -v readelf >/dev/null 2>&1; then
		_elf=$(readelf -h "$_lib" 2>/dev/null | awk '/Machine:/ {sub(/^[^:]*:[[:space:]]*/, ""); print}')
		case "$_machine" in
		x86_64) [ "$_elf" = "Advanced Micro Devices X86-64" ] || return 1 ;;
		aarch64) [ "$_elf" = "AArch64" ] || return 1 ;;
		arm*) case "$_elf" in ARM|AArch64) ;; *) return 1 ;; esac ;;
		*) return 1 ;;
		esac
	fi
	return 0
}

zlyme_sdl2_image_host_prepare() {
	_root=$1
	ZLYME_SDL2_IMAGE_INC=
	ZLYME_SDL2_IMAGE_LIBS=
	ZLYME_SDL2_IMAGE_LIBDIR=
	if pkg-config --exists SDL2_image; then
		_libdir=$(pkg-config --variable=libdir SDL2_image)
		if zlyme_sdl2_image_host_lib_ok "$_libdir/libSDL2_image-2.0.so.0" ||
			zlyme_sdl2_image_host_lib_ok "$_libdir/libSDL2_image.so"; then
			ZLYME_SDL2_IMAGE_INC=$(pkg-config --variable=includedir SDL2_image)
			ZLYME_SDL2_IMAGE_LIBS=$(pkg-config --libs SDL2_image)
			ZLYME_SDL2_IMAGE_LIBDIR=$_libdir
			return 0
		fi
	fi
	_cache=${ZLYME_SDL2_IMAGE_HOST:-$_root/.cache/zlyme-sdl2-image-host}
	if [ -f "$_cache/include/SDL2/SDL_image.h" ] &&
		zlyme_sdl2_image_host_lib_ok "$_cache/lib/libSDL2_image-2.0.so.0"; then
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
	zlyme_sdl2_image_host_lib_ok "$_cache/lib/libSDL2_image-2.0.so.0" || return 1
	ZLYME_SDL2_IMAGE_INC=$_cache/include
	ZLYME_SDL2_IMAGE_LIBS="-L$_cache/lib -lSDL2_image"
	ZLYME_SDL2_IMAGE_LIBDIR=$_cache/lib
	return 0
}
