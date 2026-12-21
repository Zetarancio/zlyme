# Host-only SDL3_image discovery for the workstation preview.
# Sourced by the preview launcher, the host builder, and host tests.
# This does not change the product recipe or the system linker path.

zlyme_ui_host_fail() {
	echo "zlyme-ui host libs: $*" >&2
	return 1
}

zlyme_ui_host_pc_exists() {
	pkg-config --exists "$1" 2>/dev/null
}

zlyme_ui_host_add_pc_dir() {
	dir=$1
	[ -d "$dir" ] || return 1
	[ ! -L "$dir" ] || return 1
	case ":${PKG_CONFIG_PATH:-}:" in
	*:"$dir":*) ;;
	*)
		if [ -n "${PKG_CONFIG_PATH:-}" ]; then
			PKG_CONFIG_PATH=$dir:$PKG_CONFIG_PATH
		else
			PKG_CONFIG_PATH=$dir
		fi
		export PKG_CONFIG_PATH
		;;
	esac
}

zlyme_ui_host_discover_image_pc() {
	ZLYME_UI_HOST_IMAGE_PC=
	for candidate in sdl3-image SDL3_image sdl3_image; do
		if zlyme_ui_host_pc_exists "$candidate"; then
			ZLYME_UI_HOST_IMAGE_PC=$candidate
			return 0
		fi
	done
	# The selected host prefix is private. A normal terminal does not
	# search it unless this helper adds the matching pkg-config directory.
	home=${HOME:-}
	if [ -n "$home" ] && [ -d "$home/.local" ]; then
		for pcdir in "$home"/.local/zlyme-sdl3-image-*/lib/pkgconfig; do
			[ -f "$pcdir/sdl3-image.pc" ] || continue
			zlyme_ui_host_add_pc_dir "$pcdir" || continue
			for candidate in sdl3-image SDL3_image sdl3_image; do
				if zlyme_ui_host_pc_exists "$candidate"; then
					ZLYME_UI_HOST_IMAGE_PC=$candidate
					return 0
				fi
			done
		done
	fi
	return 1
}

zlyme_ui_host_lib_is_x86_64() {
	libfile=$1
	[ -f "$libfile" ] || return 1
	[ ! -L "$libfile" ] || libfile=$(readlink -f "$libfile") || return 1
	file "$libfile" | grep -q 'ELF 64-bit LSB.*x86-64'
}

zlyme_ui_host_resolve_image() {
	zlyme_ui_host_discover_image_pc || {
		zlyme_ui_host_fail "pkg-config module sdl3-image is missing; libSDL3_image.so.0 was not selected"
		return 1
	}
	libdir=$(pkg-config --variable=libdir "$ZLYME_UI_HOST_IMAGE_PC") || {
		zlyme_ui_host_fail "pkg-config module $ZLYME_UI_HOST_IMAGE_PC has no libdir"
		return 1
	}
	case "$libdir" in
	"" | *..* | /storage | /storage/* | /boot | /boot/*)
		zlyme_ui_host_fail "pkg-config module $ZLYME_UI_HOST_IMAGE_PC selected an unsafe libdir"
		return 1
		;;
	esac
	[ -d "$libdir" ] || {
		zlyme_ui_host_fail "pkg-config module $ZLYME_UI_HOST_IMAGE_PC libdir $libdir is missing"
		return 1
	}
	[ ! -L "$libdir" ] || {
		zlyme_ui_host_fail "pkg-config module $ZLYME_UI_HOST_IMAGE_PC libdir $libdir is a symlink"
		return 1
	}
	soname=$libdir/libSDL3_image.so.0
	[ -e "$soname" ] || {
		zlyme_ui_host_fail "libSDL3_image.so.0 is absent from $libdir (pkg-config $ZLYME_UI_HOST_IMAGE_PC)"
		return 1
	}
	zlyme_ui_host_lib_is_x86_64 "$soname" || {
		zlyme_ui_host_fail "libSDL3_image.so.0 in $libdir is not an x86-64 host library"
		return 1
	}
	ZLYME_UI_HOST_IMAGE_LIBDIR=$libdir
	export ZLYME_UI_HOST_IMAGE_PC ZLYME_UI_HOST_IMAGE_LIBDIR
}

zlyme_ui_host_apply_runtime_path() {
	zlyme_ui_host_resolve_image || return 1
	case ":${LD_LIBRARY_PATH:-}:" in
	*:"$ZLYME_UI_HOST_IMAGE_LIBDIR":*) ;;
	*)
		if [ -n "${LD_LIBRARY_PATH:-}" ]; then
			LD_LIBRARY_PATH=$ZLYME_UI_HOST_IMAGE_LIBDIR:$LD_LIBRARY_PATH
		else
			LD_LIBRARY_PATH=$ZLYME_UI_HOST_IMAGE_LIBDIR
		fi
		export LD_LIBRARY_PATH
		;;
	esac
}

zlyme_ui_host_check_binary() {
	bin=$1
	[ -x "$bin" ] || {
		zlyme_ui_host_fail "host binary $bin is missing"
		return 1
	}
	zlyme_ui_host_apply_runtime_path || return 1
	missing=$(ldd "$bin" | awk '/not found/ { print $1 }')
	if [ -n "$missing" ]; then
		zlyme_ui_host_fail "unresolved shared library: $missing (pkg-config ${ZLYME_UI_HOST_IMAGE_PC:-none}, libdir ${ZLYME_UI_HOST_IMAGE_LIBDIR:-none})"
		return 1
	fi
}
