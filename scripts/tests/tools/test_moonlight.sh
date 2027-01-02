#!/bin/sh
# Host validation for zlyme-moonlight-ui config, parsing, cross-compile, and launcher routing.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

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
cp "$ROOT/package/system/zlyme-session/paks/Tools/Moonlight.pak/launch.sh" "$work/pak/launch.sh"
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

ZLYME_MOONLIGHT_BIN="$work/bin/fake-moonlight" \
	ZLYME_MOONLIGHT_UI_BIN="$work/bin/fake-ui" \
	"$work/pak/launch.sh" >/dev/null
grep -qx 'native-ui-ran' "$work/ui.log" || fail "native session did not launch zlyme-moonlight-ui"
[ ! -e "$work/pak/font.ttf" ] || fail "native session copied NextUI font.ttf"

if ZLYME_MOONLIGHT_BIN="$work/missing-moonlight" \
	ZLYME_MOONLIGHT_UI_BIN="$work/bin/fake-ui" \
	"$work/pak/launch.sh" >/dev/null 2>&1; then
	fail "missing moonlight binary should fail"
fi

# 4. The menu itself: a typed host is saved, pairs, streams, and is deleted.
if pkg-config --exists sdl2; then
	cat > "$work/bin/fake-moonlight" << 'EOF'
#!/bin/sh
printf '%s\n' "$*" >> "$ZLYME_TEST_CALLS"
case "$1" in
	pair) printf '%s\n' 'Please enter the following PIN on the target PC: 4829' ;;
	list) printf '%s\n' '1. Steam Big Picture' '2. Desktop' ;;
	stream) [ ! -e "$ZLYME_TEST_CALLS.fail" ] ;;
esac
EOF
	cat > "$work/menu.c" << 'EOF'
#include <assert.h>
#include <SDL2/SDL_ttf.h>
#include <sys/wait.h>

/* A queued Back can cancel the child before exec, depending on scheduling.
 * Dismiss the pairing result only once the real child has been collected. */
static int pair_notice_pending;
static pid_t fixture_waitpid(pid_t pid, int *status, int options)
{
	pid_t result = waitpid(pid, status, options);
	if (pair_notice_pending && result == pid && pid > 0) {
		assert(WIFEXITED(*status) && WEXITSTATUS(*status) == 0);
		pair_notice_pending = 0;
		SDL_Event event = {.type = SDL_KEYDOWN};
		event.key.keysym.sym = SDLK_x;
		assert(SDL_PushEvent(&event) == 1);
	}
	return result;
}
#define waitpid fixture_waitpid
#define TTF_OpenFont(file, size) ((void)(file), (void)(size), (TTF_Font *)1)
#define main ui_main
#include "zlyme-moonlight-ui.c"
#undef main
#undef waitpid
static void keys(const SDL_Keycode *list)
{
	for (; *list; list++) {
		SDL_Event event = {.type = SDL_KEYDOWN};
		event.key.keysym.sym = *list;
		assert(SDL_PushEvent(&event) == 1);
	}
}
int main(void)
{
	static const SDL_Keycode add[] = {SDLK_c, SDLK_z, SDLK_SPACE, SDLK_SPACE, SDLK_x, 0};
	static const SDL_Keycode drop[] = {SDLK_SPACE, SDLK_x, 0};
	const char *conf = getenv("ZLYME_MOONLIGHT_UI_CONF");
	char apps[ZML_MAX_APPS][ZML_APP_MAX];
	char marker[512];
	zml_config cfg, saved;

	assert(zml_config_load(conf, &cfg) == 0);
	cfg.server_count = 0;
	cfg.active_server = -1;
	assert(video_init());
	keys(add);
	servers_menu(&cfg, conf);
	assert(zml_config_load(conf, &saved) == 0);
	assert(saved.server_count == 1 && saved.active_server == 0);
	assert(strcmp(saved.servers[0].host, "1") == 0);

	pair_notice_pending = 1;
	pair_host(saved.servers[0].host);
	assert(!pair_notice_pending);
	assert(zml_config_load(conf, &saved) == 0 && saved.server_count == 1);
	assert(fetch_apps("1", apps, ZML_MAX_APPS) == 2 && strcmp(apps[1], "Desktop") == 0);

	/* The menu gives the display to the stream and has to take it back. */
	assert(launch_stream(&cfg, "1", "Desktop") == 0);
	assert(!g_quit && g_ren && g_body && SDL_WasInit(SDL_INIT_VIDEO));
	snprintf(marker, sizeof(marker), "%s.fail", getenv("ZLYME_TEST_CALLS"));
	fclose(fopen(marker, "w"));
	assert(launch_stream(&cfg, "1", "Desktop") != 0);
	assert(!g_quit && g_ren);

	keys(drop);
	servers_menu(&cfg, conf);
	assert(zml_config_load(conf, &saved) == 0 && saved.server_count == 0);
	video_quit();
	return 0;
}
EOF
	: > "$work/font.ttf"
	: > "$work/moonlight.conf"
	# shellcheck disable=SC2046
	cc -std=gnu11 -Wall -Wextra -Wno-unused-function \
		-I"$ROOT/scripts/tests/tools/sdl2_ttf_stub" -I"$ROOT/package/system/zlyme-moonlight-ui" \
		$(pkg-config --cflags sdl2) "$work/menu.c" \
		"$ROOT/package/system/zlyme-moonlight-ui/zlyme_moonlight_config.c" \
		$(pkg-config --libs sdl2) -o "$work/menu"
	SDL_VIDEODRIVER=dummy ZLYME_MOONLIGHT_FONT="$work/font.ttf" ZLYME_MOONLIGHT_BIN="$work/bin/fake-moonlight" \
		ZLYME_MOONLIGHT_UI_CONF="$work/state/.config/moonlight/ui.conf" XDG_CONFIG_HOME="$work/state/.config" \
		ZLYME_MOONLIGHT_CONF="$work/moonlight.conf" \
		ZLYME_TEST_CALLS="$work/calls" timeout 60 "$work/menu" || fail "the menu did not add, pair, stream and delete a host"
	grep -Fqx "pair -config $work/moonlight.conf -keydir $work/state/.config/moonlight/keydir 1" "$work/calls" || fail "pairing did not use the expected configuration and key folder ($(cat "$work/calls"))"
	grep -qx 'keep-key' "$work/state/.config/moonlight/keydir/client.pem" || fail "the menu changed the pairing keys"
fi

echo "moonlight-ui ok"
