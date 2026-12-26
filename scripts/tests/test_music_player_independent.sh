#!/bin/sh
# Host validation for Music Player independent Zlyme runtime adapter.
# Verifies zero NextUI SDK / libmsettings coupling in packaging, clean
# compilation of zlyme_platform.c with -Wall -Wextra -Werror, SDL2 video/
# layer/font/input lifecycle under SDL_VIDEODRIVER=dummy, mock zlyme-audio/
# zlyme-brightness/zlyme-wifi helper delegation, and launcher isolation.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "music-player-independent: $*" >&2; exit 1; }

# 1. Packaging metadata must not depend on NextUI or libmsettings.
if grep -q 'BR2_PACKAGE_NEXTUI' "$ROOT/package/system/music-player/Config.in"; then
	fail "Config.in still depends on BR2_PACKAGE_NEXTUI"
fi
if sed 's/#.*//' "$ROOT/package/system/music-player/music-player.mk" \
	"$ROOT/package/system/music-player/Makefile.zlyme" | \
	grep -v 'nextui-music-player' | \
	grep -Eq '(NEXTUI_ROOT|NEXTUI_DIR|libmsettings|-lmsettings|\bnextui\b)'; then
	fail "music-player build files still reference NextUI or libmsettings"
fi
recipe="$ROOT/package/system/music-player/music-player.mk"
grep -q -- '--exists sdl2 SDL2_image samplerate opus' "$recipe" || \
	fail "helper pkg-config check is missing"
grep -q -- '--libs sdl2 SDL2_image samplerate opus' "$recipe" || \
	fail "helper link does not use the SDL2_image module"
if grep -Eq -- '--(libs|exists).*sdl2_image' "$recipe"; then
	fail "helper pkg-config query uses sdl2_image"
fi
grep -q 'select BR2_PACKAGE_OPUS' "$ROOT/package/system/music-player/Config.in" || \
	fail "music-player does not select opus"
grep -q 'libsamplerate opus alsa-lib' "$recipe" || \
	fail "music-player does not depend on opus"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 2. Mock neutral Zlyme helpers (zlyme-audio, zlyme-brightness, zlyme-wifi).
mkdir -p "$work/bin" "$work/state"
cat > "$work/bin/zlyme-audio" << EOF
#!/bin/sh
echo "audio:\$*" >> "$work/helper.log"
case "\$1" in
getSystemVolume) echo "60" ;;
setSystemVolume) exit 0 ;;
status) printf 'sink: bt\npreference: bt\n' ;;
*) exit 1 ;;
esac
EOF
cat > "$work/bin/zlyme-brightness" << EOF
#!/bin/sh
echo "brightness:\$*" >> "$work/helper.log"
exit 0
EOF
cat > "$work/bin/zlyme-wifi" << EOF
#!/bin/sh
echo "wifi:\$*" >> "$work/helper.log"
case "\$1" in
link) echo "wifi=connected" ;;
enable|disable) exit 0 ;;
*) exit 1 ;;
esac
EOF
chmod +x "$work/bin/zlyme-audio" "$work/bin/zlyme-brightness" "$work/bin/zlyme-wifi"

# 3. Compile zlyme_platform.c + harness with strict warnings.
cat > "$work/harness.c" << 'EOF'
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "api.h"
#include "config.h"
#include "msettings.h"

int main(void) {
	SDL_Surface *screen = GFX_init(MODE_MAIN);
	assert(screen != NULL);
	assert(screen->w == FIXED_WIDTH && screen->h == FIXED_HEIGHT);

	GFX_setClearColor(SDL_MapRGBA(screen->format, 0x1a, 0x1b, 0x26, 255));
	GFX_clearAll();

	SDL_Rect pill = { 20, 20, 200, SCALE1(PILL_SIZE) };
	GFX_blitPillColor(ASSET_WHITE_PILL, screen, &pill, RGB_WHITE, RGB_WHITE);

	SDL_Surface *ov = SDL_CreateRGBSurfaceWithFormat(0, 40, 20, 32, SDL_PIXELFORMAT_ARGB8888);
	assert(ov != NULL);
	SDL_FillRect(ov, NULL, RGB_WHITE);
	PLAT_drawOnLayer(ov, 10, 10, 40, 20, 1.0f, false, 4);
	SDL_FreeSurface(ov);

	char *hints[] = { "A", "SELECT", "B", "BACK", NULL };
	GFX_blitButtonGroup(hints, 1, screen, 1);
	GFX_blitHardwareGroup(screen, 0);

	GFX_startFrame();
	GFX_flip(screen);
	PLAT_GPU_Flip();
	PLAT_clearLayers(4);

	/* DisplayHelper suspend/recover cycle */
	PLAT_quitVideo();
	screen = PLAT_initVideo();
	assert(screen != NULL);

	/* Neutral hardware helper delegation */
	InitSettings();
	assert(GetVolume() == 12);
	SetVolume(15);
	assert(GetVolume() == 15);
	assert(GetAudioSink() == AUDIO_SINK_BLUETOOTH);
	PLAT_enableBacklight(0);
	PLAT_enableBacklight(1);
	PLAT_wifiInit();
	assert(PLAT_wifiEnabled());
	assert(PLAT_wifiConnected());
	PLAT_wifiEnable(true);

	const char *slow = getenv("ZLYME_AUDIO_SLOW");
	if (slow && slow[0]) {
		setenv("ZLYME_AUDIO_BIN", slow, 1);
		SDL_Delay(1100);
		struct timespec a, b;
		clock_gettime(CLOCK_MONOTONIC, &a);
		(void)GetVolume();
		clock_gettime(CLOCK_MONOTONIC, &b);
		long ms = (long)(b.tv_sec - a.tv_sec) * 1000L + (long)(b.tv_nsec - a.tv_nsec) / 1000000L;
		assert(ms < 3500);
	}

	PAD_init();
	PAD_poll();
	PAD_reset();
	assert(!PAD_anyPressed());
	PAD_quit();

	QuitSettings();
	GFX_quit();
	return 0;
}
EOF
if pkg-config --exists sdl2 SDL2_ttf SDL2_image 2>/dev/null; then
	cc=${CC:-cc}
	# shellcheck disable=SC2046
	"$cc" -std=gnu99 -Wall -Wextra -Werror \
		-DRES_PATH="\"$ROOT/package/system/zlyme-ui/theme\"" \
		-I"$ROOT/package/system/music-player/zlyme_shim" \
		$(pkg-config --cflags sdl2 SDL2_ttf SDL2_image) \
		"$ROOT/package/system/music-player/zlyme_shim/zlyme_platform.c" \
		"$work/harness.c" \
		$(pkg-config --libs sdl2 SDL2_ttf SDL2_image) -lm \
		-o "$work/mp_shim_test"

	SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy \
		ZLYME_AUDIO_BIN="$work/bin/zlyme-audio" \
		ZLYME_BRIGHTNESS_BIN="$work/bin/zlyme-brightness" \
		ZLYME_WIFI_BIN="$work/bin/zlyme-wifi" \
		"$work/mp_shim_test"

	grep -qx 'audio:getSystemVolume' "$work/helper.log" || fail "GetVolume did not call zlyme-audio"
	grep -qx 'audio:setSystemVolume 75' "$work/helper.log" || fail "SetVolume did not call zlyme-audio"
	grep -qx 'audio:status' "$work/helper.log" || fail "GetAudioSink did not call zlyme-audio"
	grep -qx 'brightness:blank' "$work/helper.log" || fail "PLAT_enableBacklight(0) did not call zlyme-brightness blank"
	grep -qx 'brightness:unblank' "$work/helper.log" || fail "PLAT_enableBacklight(1) did not call zlyme-brightness unblank"
	grep -qx 'wifi:link' "$work/helper.log" || fail "PLAT_wifiConnected did not call zlyme-wifi link"
	grep -qx 'wifi:enable' "$work/helper.log" || fail "PLAT_wifiEnable(true) did not call zlyme-wifi enable"
	cat > "$work/bin/zlyme-audio-slow" << EOF
#!/bin/sh
sleep 8
echo 10
EOF
	chmod +x "$work/bin/zlyme-audio-slow"
	SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy \
		ZLYME_AUDIO_BIN="$work/bin/zlyme-audio" \
		ZLYME_AUDIO_SLOW="$work/bin/zlyme-audio-slow" \
		ZLYME_BRIGHTNESS_BIN="$work/bin/zlyme-brightness" \
		ZLYME_WIFI_BIN="$work/bin/zlyme-wifi" \
		"$work/mp_shim_test"
else
	echo "music-player-independent: host SDL2_ttf/SDL2_image absent; checking Buildroot target cross-compile" >&2
	target_cc="$ROOT/output/host/bin/aarch64-buildroot-linux-gnu-gcc"
	sysroot="$ROOT/output/host/aarch64-buildroot-linux-gnu/sysroot"
	if [ -x "$target_cc" ] && [ -r "$sysroot/usr/include/SDL2/SDL_ttf.h" ]; then
		"$target_cc" -std=gnu99 -Wall -Wextra -Werror \
			-I"$ROOT/package/system/music-player/zlyme_shim" \
			-I"$sysroot/usr/include" \
			"$ROOT/package/system/music-player/zlyme_shim/zlyme_platform.c" \
			"$work/harness.c" \
			-L"$sysroot/usr/lib" -lSDL2 -lSDL2_ttf -lSDL2_image -lm \
			-o "$work/mp_shim_target"
		if readelf -d "$work/mp_shim_target" | grep -q 'libmsettings'; then
			fail "target binary unexpectedly links libmsettings"
		fi
	fi
fi

# 4. Launcher contract: native session must not invoke show.elf when binary missing.
cat > "$work/bin/show.elf" << EOF
#!/bin/sh
echo "show-called" >> "$work/show.log"
EOF
chmod +x "$work/bin/show.elf"

if PATH="$work/bin:$PATH" ZLYME_SESSION_FRONTEND=zlyme-ui ZLYME_STATE_ROOT="$work/state" \
	"$ROOT/package/system/nextui/paks/Tools/Music Player.pak/launch.sh" >/dev/null 2>&1; then
	fail "missing binary should exit non-zero"
fi
[ ! -e "$work/show.log" ] || fail "native session invoked show.elf on missing Music Player"

echo "music-player-independent ok"
