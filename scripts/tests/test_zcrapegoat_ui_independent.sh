#!/bin/sh
# Host validation for ZcrapeGoat's standalone SDL2 UI (zero Apostrophe / NextUI).
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zcrapegoat-ui-independent: $*" >&2; exit 1; }

# 1. Source, Buildroot recipe, and PAK launcher must not depend on Apostrophe or NextUI fonts.
if sed 's/#.*//' "$ROOT/package/system/zcrapegoat/zcrapegoat.mk" | grep -q 'apostrophe'; then
	fail "zcrapegoat.mk still references apostrophe"
fi
if grep -rn 'apostrophe\.h\|apostrophe_widgets\.h' "$ROOT/package/system/zcrapegoat/src/src/"; then
	fail "ZcrapeGoat sources still include Apostrophe headers"
fi
if grep -q '/usr/share/nextui/res/font1\.ttf' \
	"$ROOT/package/system/zlyme-session/paks/Tools/ZcrapeGoat.pak/launch.sh"; then
	fail "ZcrapeGoat.pak launcher still copies NextUI font1.ttf"
fi

# 2. Cross-compile full ZcrapeGoat binary when Buildroot toolchain is available
#    and assert zero NextUI / Apostrophe / libmsettings coupling.
target_cc="$ROOT/output/host/bin/aarch64-buildroot-linux-gnu-gcc"
sysroot="$ROOT/output/host/aarch64-buildroot-linux-gnu/sysroot"
pkgcfg="$ROOT/output/host/bin/pkg-config"
if [ -x "$target_cc" ] && [ -x "$pkgcfg" ] && [ -r "$sysroot/usr/include/SDL2/SDL_ttf.h" ]; then
	work=$(mktemp -d)
	trap 'rm -rf "$work"' EXIT
	python3 "$ROOT/package/system/zcrapegoat/gen-credentials-header.py" \
		"$work/zlyme_credentials.h" "$ROOT/package/system/zcrapegoat/credentials.local"
	# shellcheck disable=SC2046
	PKG_CONFIG_SYSROOT_DIR="$sysroot" PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" \
	"$target_cc" -O2 -std=gnu11 -Wall -Wextra -Wno-unused-parameter \
		-DPLATFORM_MY355 -DAP_ENABLE_CURL \
		-DZCRAPEGOAT_CREDENTIALS_HEADER=\"zlyme_credentials.h\" \
		-I"$work" \
		-I"$ROOT/package/system/zcrapegoat/src/src" \
		-I"$ROOT/package/system/zcrapegoat/src/third_party/cJSON" \
		-I"$ROOT/package/system/zcrapegoat/src/third_party/md5" \
		-I"$ROOT/package/system/zcrapegoat/src/third_party/miniz" \
		-I"$ROOT/package/system/zcrapegoat/src/third_party/stb" \
		$(PKG_CONFIG_SYSROOT_DIR="$sysroot" PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" "$pkgcfg" --cflags sdl2 SDL2_ttf SDL2_image libcurl) \
		-o "$work/zcrapegoat" \
		$(find "$ROOT/package/system/zcrapegoat/src/src" \
			"$ROOT/package/system/zcrapegoat/src/third_party/cJSON" \
			"$ROOT/package/system/zcrapegoat/src/third_party/md5" \
			"$ROOT/package/system/zcrapegoat/src/third_party/miniz" \
			-name '*.c' -print | sort) \
		$(PKG_CONFIG_SYSROOT_DIR="$sysroot" PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" "$pkgcfg" --libs sdl2 SDL2_ttf SDL2_image libcurl) \
		-lcrypto -lm -lpthread
	rm -f "$work/zlyme_credentials.h"
	if readelf -d "$work/zcrapegoat" | grep -q 'libmsettings'; then
		fail "zcrapegoat binary unexpectedly links libmsettings"
	fi
	if strings "$work/zcrapegoat" | grep -Eq 'nextval\.elf|minuisettings\.txt|/usr/share/nextui|apostrophe'; then
		fail "zcrapegoat binary still contains NextUI/Apostrophe references"
	fi
fi

echo "zcrapegoat-ui-independent ok"
