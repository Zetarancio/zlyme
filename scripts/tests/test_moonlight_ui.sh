#!/bin/sh
# Host validation for zlyme-moonlight-ui config, parsing, cross-compile, and launcher routing.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "moonlight-ui: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 1. Host unit test for config persistence, keydir separation, host validation, and CLI parsing.
cat > "$work/test_cfg.c" << 'EOF'
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include "zlyme_moonlight_config.h"

int main(int argc, char **argv) {
	assert(argc == 2);
	const char *conf = argv[1];
	zml_config cfg;
	assert(zml_config_load(conf, &cfg) == 0);
	assert(cfg.width == 640 && cfg.height == 480 && cfg.fps == 60 && cfg.bitrate == 15000);
	assert(cfg.server_count == 0 && cfg.active_server == -1);

	assert(zml_host_valid("192.168.1.42"));
	assert(zml_host_valid("gaming-pc.local"));
	assert(!zml_host_valid("-badflag"));
	assert(!zml_host_valid("1.2.3.4;rm -rf /"));
	assert(!zml_host_valid("host name"));

	cfg.width = 1280;
	cfg.height = 720;
	cfg.fps = 60;
	cfg.bitrate = 20000;
	cfg.server_count = 2;
	cfg.active_server = 1;
	snprintf(cfg.servers[0].name, ZML_NAME_MAX, "Desk");
	snprintf(cfg.servers[0].host, ZML_HOST_MAX, "192.168.1.10");
	snprintf(cfg.servers[1].name, ZML_NAME_MAX, "Living");
	snprintf(cfg.servers[1].host, ZML_HOST_MAX, "sunshine.local");
	assert(zml_config_save(conf, &cfg) == 0);

	zml_config reloaded;
	assert(zml_config_load(conf, &reloaded) == 0);
	assert(reloaded.width == 1280 && reloaded.height == 720 && reloaded.bitrate == 20000);
	assert(reloaded.server_count == 2 && reloaded.active_server == 1);
	assert(strcmp(reloaded.servers[1].host, "sunshine.local") == 0);

	char pin[16] = {0};
	assert(zml_parse_pin_line("Please enter the following PIN on the target PC: 4829\n", pin, sizeof(pin)));
	assert(strcmp(pin, "4829") == 0);
	assert(!zml_parse_pin_line("Failed to pair to server\n", pin, sizeof(pin)));

	char apps[8][ZML_APP_MAX];
	int n = zml_parse_applist("Searching...\n1. Steam Big Picture\n2. Desktop\r\n", apps, 8);
	assert(n == 2);
	assert(strcmp(apps[0], "Steam Big Picture") == 0);
	assert(strcmp(apps[1], "Desktop") == 0);

	pid_t pid = fork();
	assert(pid >= 0);
	if (pid == 0) {
		sleep(30);
		_exit(0);
	}
	int st = 0;
	assert(zml_reap_child(pid, 200, &st) == -1);
	assert(waitpid(pid, &st, WNOHANG) == -1);
	return 0;
}
EOF

cc=${CC:-cc}
"$cc" -std=gnu11 -Wall -Wextra -Werror \
	-I"$ROOT/package/system/zlyme-moonlight-ui" \
	"$ROOT/package/system/zlyme-moonlight-ui/zlyme_moonlight_config.c" \
	"$work/test_cfg.c" -o "$work/test_cfg"
mkdir -p "$work/state/.config/moonlight/keydir"
printf 'keep-key\n' > "$work/state/.config/moonlight/keydir/client.pem"
"$work/test_cfg" "$work/state/.config/moonlight/ui.conf"
grep -qx 'keep-key' "$work/state/.config/moonlight/keydir/client.pem" || fail "keydir was modified"
[ ! -e "$work/state/.userdata" ] || fail "legacy .userdata created"

# 2. Target cross-compile check when Buildroot toolchain is present.
target_cc="$ROOT/output/host/bin/aarch64-buildroot-linux-gnu-gcc"
sysroot="$ROOT/output/host/aarch64-buildroot-linux-gnu/sysroot"
pkgcfg="$ROOT/output/host/bin/pkg-config"
if [ -x "$target_cc" ] && [ -x "$pkgcfg" ] && [ -r "$sysroot/usr/include/SDL2/SDL_ttf.h" ]; then
	# shellcheck disable=SC2046
	PKG_CONFIG_SYSROOT_DIR="$sysroot" PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" \
	"$target_cc" -O2 -std=gnu11 -Wall -Wextra -Werror \
		$(PKG_CONFIG_SYSROOT_DIR="$sysroot" PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" "$pkgcfg" --cflags sdl2 SDL2_ttf) \
		"$ROOT/package/system/zlyme-moonlight-ui/zlyme-moonlight-ui.c" \
		"$ROOT/package/system/zlyme-moonlight-ui/zlyme_moonlight_config.c" \
		$(PKG_CONFIG_SYSROOT_DIR="$sysroot" PKG_CONFIG_LIBDIR="$sysroot/usr/lib/pkgconfig" "$pkgcfg" --libs sdl2 SDL2_ttf) \
		-o "$work/zlyme-moonlight-ui"
	if readelf -d "$work/zlyme-moonlight-ui" | grep -q 'libmsettings'; then
		fail "zlyme-moonlight-ui links libmsettings"
	fi
	if strings "$work/zlyme-moonlight-ui" | grep -Eq 'nextval\.elf|minuisettings\.txt|/usr/share/nextui|apostrophe|\.userdata'; then
		fail "zlyme-moonlight-ui references NextUI/Apostrophe/.userdata"
	fi
fi

# 3. Launcher routing: native session uses zlyme-moonlight-ui without font1.ttf or show.elf.
mkdir -p "$work/bin" "$work/pak"
cp "$ROOT/package/system/nextui/paks/Tools/Moonlight.pak/launch.sh" "$work/pak/launch.sh"
chmod +x "$work/pak/launch.sh"
cat > "$work/bin/fake-moonlight" << 'EOF'
#!/bin/sh
exit 0
EOF
cat > "$work/bin/fake-ui" << EOF
#!/bin/sh
echo "native-ui-ran" > "$work/ui.log"
exit 0
EOF
chmod +x "$work/bin/fake-moonlight" "$work/bin/fake-ui"

ZLYME_SESSION_FRONTEND=zlyme-ui \
	ZLYME_MOONLIGHT_BIN="$work/bin/fake-moonlight" \
	ZLYME_MOONLIGHT_UI_BIN="$work/bin/fake-ui" \
	"$work/pak/launch.sh" >/dev/null
grep -qx 'native-ui-ran' "$work/ui.log" || fail "native session did not launch zlyme-moonlight-ui"
[ ! -e "$work/pak/font.ttf" ] || fail "native session copied NextUI font.ttf"

if ZLYME_SESSION_FRONTEND=zlyme-ui \
	ZLYME_MOONLIGHT_BIN="$work/missing-moonlight" \
	ZLYME_MOONLIGHT_UI_BIN="$work/bin/fake-ui" \
	"$work/pak/launch.sh" >/dev/null 2>&1; then
	fail "missing moonlight binary should fail"
fi

# 4. Host CLI: saved servers, add, discover fixture, and fake pair/list parsing.
if pkg-config --exists sdl2; then
	cc -std=gnu11 -Wall -Wextra -Werror \
		-I"$ROOT/scripts/tests/sdl2_ttf_stub" \
		$(pkg-config --cflags sdl2) \
		"$ROOT/package/system/zlyme-moonlight-ui/zlyme-moonlight-ui.c" \
		"$ROOT/package/system/zlyme-moonlight-ui/zlyme_moonlight_config.c" \
		$(pkg-config --libs sdl2) -o "$work/zlyme-moonlight-ui-host"
	export ZLYME_MOONLIGHT_UI_CONF="$work/state/.config/moonlight/ui.conf"
	"$work/zlyme-moonlight-ui-host" --add-server Lab 192.168.1.42
	"$work/zlyme-moonlight-ui-host" --list-servers | grep -q 'Lab	192.168.1.42' \
		|| fail "added server was not listed"
	cat > "$work/bin/avahi-browse" << 'EOF'
#!/bin/sh
printf '%s\n' '=;eth0;IPv4;Desk;_nvstream._tcp;local;desk.local;192.168.1.10;47989;'
EOF
	chmod +x "$work/bin/avahi-browse"
	ZLYME_AVAHI_BROWSE="$work/bin/avahi-browse" "$work/zlyme-moonlight-ui-host" --discover \
		| grep -q 'Desk	192.168.1.10' || fail "discovery fixture was not parsed"
	cat > "$work/bin/fake-moonlight" << 'EOF'
#!/bin/sh
if [ "$1" = pair ]; then
	printf '%s\n' 'Please enter the following PIN on the target PC: 4829'
	exit 0
fi
if [ "$1" = list ]; then
	printf '%s\n' '1. Steam Big Picture' '2. Desktop'
	exit 0
fi
exit 1
EOF
	chmod +x "$work/bin/fake-moonlight"
	ZLYME_MOONLIGHT_BIN="$work/bin/fake-moonlight" "$work/zlyme-moonlight-ui-host" --pair 192.168.1.10 \
		> "$work/pair.out"
	grep -q '^pin=4829$' "$work/pair.out" || fail "pairing PIN was not presented"
	grep -q '^result=ok$' "$work/pair.out" || fail "pairing fixture did not succeed"
	ZLYME_MOONLIGHT_BIN="$work/bin/fake-moonlight" "$work/zlyme-moonlight-ui-host" --list-apps 192.168.1.10 \
		| grep -q 'Steam Big Picture' || fail "application list was not parsed"
	"$work/zlyme-moonlight-ui-host" --set-settings 1280 720 30 10000 \
		|| fail "stream settings were not saved"
	"$work/zlyme-moonlight-ui-host" --get-settings | grep -qx 'width=1280' \
		|| fail "saved resolution was not read back"
	if ZLYME_MOONLIGHT_BIN="$work/bin/fake-moonlight" \
		"$work/zlyme-moonlight-ui-host" --stream 192.168.1.42 Desktop; then
		fail "a failed stream was reported as a normal end"
	fi
	ZLYME_MOONLIGHT_BIN=/bin/true "$work/zlyme-moonlight-ui-host" --stream 192.168.1.42 Desktop \
		|| fail "a normal stream was reported as a failure"

	# The menu gives the display to the stream and has to take it back.
	cat > "$work/menu.c" << 'EOF'
#include <assert.h>
#include <SDL2/SDL_ttf.h>
#define TTF_OpenFont(file, size) ((void)(file), (void)(size), (TTF_Font *)1)
#define main ui_main
#include "zlyme-moonlight-ui.c"
#undef main
int main(void)
{
	zml_config cfg;
	assert(zml_config_load(getenv("ZLYME_MOONLIGHT_UI_CONF"), &cfg) == 0);
	assert(video_init());
	assert(launch_stream(&cfg, "192.168.1.42", "Desktop") == 0);
	assert(!g_quit && g_ren && g_body && SDL_WasInit(SDL_INIT_VIDEO));
	video_quit();
	assert(launch_stream(&cfg, "192.168.1.42", "Desktop") == 0);
	assert(!g_ren && !SDL_WasInit(SDL_INIT_VIDEO));
	return 0;
}
EOF
	: > "$work/font.ttf"
	cc -std=gnu11 -Wall -Wextra -Wno-unused-function \
		-I"$ROOT/scripts/tests/sdl2_ttf_stub" -I"$ROOT/package/system/zlyme-moonlight-ui" \
		$(pkg-config --cflags sdl2) "$work/menu.c" \
		"$ROOT/package/system/zlyme-moonlight-ui/zlyme_moonlight_config.c" \
		$(pkg-config --libs sdl2) -o "$work/menu"
	SDL_VIDEODRIVER=dummy ZLYME_MOONLIGHT_FONT="$work/font.ttf" ZLYME_MOONLIGHT_BIN=/bin/true \
		"$work/menu" || fail "the menu did not come back after a stream"
	"$work/zlyme-moonlight-ui-host" --forget-server 192.168.1.42 \
		|| fail "saved server was not forgotten"
	if "$work/zlyme-moonlight-ui-host" --list-servers | grep -q '192.168.1.42'; then
		fail "forgotten server stayed in the list"
	fi
	grep -qx 'keep-key' "$work/state/.config/moonlight/keydir/client.pem" || fail "pair fixture modified keydir"
fi

echo "moonlight-ui ok"
