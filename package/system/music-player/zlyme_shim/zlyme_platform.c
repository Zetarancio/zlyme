/* SPDX-License-Identifier: MIT
 *
 * Independent SDL2 + Zlyme runtime adapter for Music Player v1.17.0.
 * Replaces NextUI's api.c / config.c / platform.c / libmsettings coupling
 * with direct SDL2 video/input and Zlyme's neutral hardware command contracts.
 */

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdarg.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "api.h"
#include "config.h"
#include "msettings.h"

#define MAX_LAYERS 6
#define MAX_CONTROLLERS 8
#define STICK_DEADZONE 16000
#define TRIGGER_THRESHOLD 16000

uint32_t RGB_WHITE = 0xffffffffu;
uint32_t RGB_BLACK = 0xff000000u;
int on_hdmi = 0;
PAD_Context pad;

typedef struct {
	SDL_Window *window;
	SDL_Renderer *renderer;
	SDL_Surface *screen;
	SDL_Texture *screen_tex;
	SDL_Surface *layers[MAX_LAYERS];
	SDL_Texture *layer_tex[MAX_LAYERS];
	bool layer_dirty[MAX_LAYERS];
	bool layer_used[MAX_LAYERS];
	uint32_t clear_color;
	uint32_t frame_start;
	TTF_Font *ui_font;
	TTF_Font *badge_font;
} VideoState;

static VideoState vid;
static SDL_GameController *controllers[MAX_CONTROLLERS];
static int controller_count = 0;
static uint32_t key_mask = 0;
static uint32_t pad_mask = 0;
static uint32_t axis_mask = 0;

static int cached_volume = 12; /* 0..20 scale, default 60% */
static uint32_t cached_volume_at = 0;
static int cached_sink = AUDIO_SINK_DEFAULT;
static uint32_t cached_sink_at = 0;
static bool cached_wifi_enabled = false;
static bool cached_wifi_connected = false;
static uint32_t cached_wifi_at = 0;
static int cached_battery = -1;
static uint32_t cached_battery_at = 0;

static const char *helper_path(const char *env_override, const char *fallback)
{
	const char *p = getenv(env_override);
	if (p && p[0] != '\0')
		return p;
	return fallback;
}

static long helper_elapsed_ms(const struct timespec *start)
{
	struct timespec now;
	if (clock_gettime(CLOCK_MONOTONIC, &now) != 0)
		return 0;
	return (long)(now.tv_sec - start->tv_sec) * 1000L +
	       (long)(now.tv_nsec - start->tv_nsec) / 1000000L;
}

/* Status helpers are bounded. enable/disable may wait for the adapter. */
static int run_helper_capture(const char *exe, char *const argv[], char *out, size_t out_sz,
                              int timeout_ms)
{
	int pipefd[2];
	pid_t pid;
	int status = 0;
	int signaled = 0;
	struct timespec start;

	if (out && out_sz > 0)
		out[0] = '\0';
	if (!exe || access(exe, X_OK) != 0 || timeout_ms < 1)
		return -1;
	if (pipe(pipefd) != 0)
		return -1;
	if (fcntl(pipefd[0], F_SETFL, O_NONBLOCK) != 0) {
		close(pipefd[0]);
		close(pipefd[1]);
		return -1;
	}

	pid = fork();
	if (pid < 0) {
		close(pipefd[0]);
		close(pipefd[1]);
		return -1;
	}
	if (pid == 0) {
		if (setpgid(0, 0) != 0)
			_exit(127);
		int devnull = open("/dev/null", O_RDWR);
		if (devnull >= 0) {
			dup2(devnull, STDIN_FILENO);
			dup2(devnull, STDERR_FILENO);
			close(devnull);
		}
		dup2(pipefd[1], STDOUT_FILENO);
		close(pipefd[0]);
		close(pipefd[1]);
		execv(exe, argv);
		_exit(127);
	}
	setpgid(pid, pid);
	close(pipefd[1]);
	if (clock_gettime(CLOCK_MONOTONIC, &start) != 0) {
		kill(pid, SIGKILL);
		close(pipefd[0]);
		while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {}
		return -1;
	}
	size_t used = 0;
	for (;;) {
		if (out && out_sz > 1 && used + 1 < out_sz) {
			ssize_t n = read(pipefd[0], out + used, out_sz - 1 - used);
			if (n > 0)
				used += (size_t)n;
		} else {
			char discard[64];
			(void)read(pipefd[0], discard, sizeof(discard));
		}
		pid_t wr = waitpid(pid, &status, WNOHANG);
		if (wr == pid)
			break;
		if (wr < 0 && errno != EINTR) {
			close(pipefd[0]);
			return -1;
		}
		long elapsed = helper_elapsed_ms(&start);
		int limit = timeout_ms + (signaled ? 300 : 0);
		if (elapsed >= limit) {
			if (!signaled) {
				kill(-pid, SIGTERM);
				signaled = 1;
			} else {
				kill(-pid, SIGKILL);
				for (int i = 0; i < 30; i++) {
					if (waitpid(pid, &status, WNOHANG) == pid)
						break;
					struct timespec pause = {0, 10 * 1000 * 1000};
					nanosleep(&pause, NULL);
				}
				close(pipefd[0]);
				if (out && out_sz > 0)
					out[used < out_sz ? used : out_sz - 1] = '\0';
				return -1;
			}
		}
		struct timespec pause = {0, 20 * 1000 * 1000};
		nanosleep(&pause, NULL);
	}
	close(pipefd[0]);
	if (out && out_sz > 0)
		out[used < out_sz ? used : out_sz - 1] = '\0';
	if (signaled)
		return -1;
	if (WIFEXITED(status))
		return WEXITSTATUS(status);
	return -1;
}

static bool probe_hdmi_connected(void)
{
	DIR *dir = opendir("/sys/class/drm");
	struct dirent *de;
	bool connected = false;

	if (!dir)
		return false;
	while ((de = readdir(dir)) != NULL) {
		if (!strstr(de->d_name, "HDMI-A-"))
			continue;
		char path[320];
		snprintf(path, sizeof(path), "/sys/class/drm/%s/status", de->d_name);
		FILE *f = fopen(path, "r");
		if (f) {
			char buf[32] = {0};
			if (fgets(buf, sizeof(buf), f) && strncmp(buf, "connected", 9) == 0)
				connected = true;
			fclose(f);
		}
		if (connected)
			break;
	}
	closedir(dir);
	return connected;
}

static int probe_battery_percent(void)
{
	uint32_t now = SDL_GetTicks();
	if (cached_battery >= 0 && now - cached_battery_at < 15000)
		return cached_battery;
	cached_battery_at = now;

	DIR *dir = opendir("/sys/class/power_supply");
	if (!dir)
		return cached_battery;
	struct dirent *de;
	while ((de = readdir(dir)) != NULL) {
		if (de->d_name[0] == '.')
			continue;
		char type_path[320];
		char cap_path[320];
		char buf[32] = {0};
		snprintf(type_path, sizeof(type_path), "/sys/class/power_supply/%s/type", de->d_name);
		FILE *tf = fopen(type_path, "r");
		if (!tf)
			continue;
		bool is_bat = (fgets(buf, sizeof(buf), tf) && strncmp(buf, "Battery", 7) == 0);
		fclose(tf);
		if (!is_bat)
			continue;
		snprintf(cap_path, sizeof(cap_path), "/sys/class/power_supply/%s/capacity", de->d_name);
		FILE *cf = fopen(cap_path, "r");
		if (cf) {
			int pct = -1;
			if (fscanf(cf, "%d", &pct) == 1 && pct >= 0 && pct <= 100)
				cached_battery = pct;
			fclose(cf);
			break;
		}
	}
	closedir(dir);
	return cached_battery;
}

void LOG_note(int level, const char *fmt, ...)
{
	const char *tag = (level == LOG_LEVEL_ERROR) ? "ERR" : (level == LOG_LEVEL_WARN ? "WRN" : "INF");
	va_list ap;
	fprintf(stderr, "[music-player:%s] ", tag);
	va_start(ap, fmt);
	vfprintf(stderr, fmt, ap);
	va_end(ap);
}

/* Zlyme Tokyo Night dark palette (packed 0x00RRGGBB for uintToColour) */
uint32_t CFG_getColor(int id)
{
	switch (id) {
	case COLOR_MAIN:               return 0x7aa2f7u;
	case COLOR_ACCENT:             return 0x24283bu;
	case COLOR_ACCENT2:            return 0x1f2335u;
	case COLOR_BACKGROUND:         return 0x1a1b26u;
	case COLOR_LIST_TEXT:          return 0xc0caf5u;
	case COLOR_LIST_TEXT_SELECTED: return 0x15161eu;
	case COLOR_HINT:               return 0x9aa5ceu;
	default:                       return 0xc0caf5u;
	}
}

const char *CFG_getFontFile(void)
{
	const char *env = getenv("ZLYME_MP_FONT_FILE");
	if (env && env[0] != '\0')
		return env;
	char candidate[MAX_PATH];
	snprintf(candidate, sizeof(candidate), "%s/AtkinsonHyperlegible-Regular.ttf", RES_PATH);
	if (access(candidate, R_OK) == 0)
		return "AtkinsonHyperlegible-Regular.ttf";
	return "DejaVuSans.ttf";
}

int CFG_getFontStyle(void)
{
	return TTF_STYLE_NORMAL;
}

SDL_Color uintToColour(uint32_t colour)
{
	SDL_Color c;
	c.r = (uint8_t)((colour >> 16) & 0xffu);
	c.g = (uint8_t)((colour >> 8) & 0xffu);
	c.b = (uint8_t)(colour & 0xffu);
	c.a = 255;
	return c;
}

static void open_ui_fonts(void)
{
	if (vid.ui_font && vid.badge_font)
		return;
	char path[MAX_PATH];
	const char *candidates[] = {
		RES_PATH "/AtkinsonHyperlegible-Regular.ttf",
		RES_PATH "/DejaVuSans.ttf",
		"/usr/share/fonts/TTF/DejaVuSans.ttf",
		"/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
		NULL
	};
	const char *chosen = NULL;
	for (int i = 0; candidates[i]; i++) {
		if (access(candidates[i], R_OK) == 0) {
			chosen = candidates[i];
			break;
		}
	}
	if (!chosen) {
		snprintf(path, sizeof(path), "%s/%s", RES_PATH, CFG_getFontFile());
		chosen = path;
	}
	if (!vid.ui_font)
		vid.ui_font = TTF_OpenFont(chosen, SCALE1(FONT_SMALL));
	if (!vid.badge_font)
		vid.badge_font = TTF_OpenFont(chosen, SCALE1(FONT_TINY));
}

static void free_layers(void)
{
	for (int i = 0; i < MAX_LAYERS; i++) {
		if (vid.layer_tex[i]) {
			SDL_DestroyTexture(vid.layer_tex[i]);
			vid.layer_tex[i] = NULL;
		}
		if (vid.layers[i]) {
			SDL_FreeSurface(vid.layers[i]);
			vid.layers[i] = NULL;
		}
		vid.layer_dirty[i] = false;
		vid.layer_used[i] = false;
	}
}

static bool ensure_layer(int layer)
{
	if (layer < 0 || layer >= MAX_LAYERS || !vid.screen)
		return false;
	if (!vid.layers[layer]) {
		vid.layers[layer] = SDL_CreateRGBSurfaceWithFormat(
			0, vid.screen->w, vid.screen->h, 32, SDL_PIXELFORMAT_ARGB8888);
		if (!vid.layers[layer])
			return false;
		SDL_SetSurfaceBlendMode(vid.layers[layer], SDL_BLENDMODE_BLEND);
		SDL_FillRect(vid.layers[layer], NULL, 0);
	}
	if (!vid.layer_tex[layer] && vid.renderer) {
		vid.layer_tex[layer] = SDL_CreateTexture(
			vid.renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING,
			vid.screen->w, vid.screen->h);
		if (vid.layer_tex[layer])
			SDL_SetTextureBlendMode(vid.layer_tex[layer], SDL_BLENDMODE_BLEND);
	}
	return true;
}

SDL_Surface *PLAT_initVideo(void)
{
	if (vid.screen)
		return vid.screen;
	if (!(SDL_WasInit(SDL_INIT_VIDEO) & SDL_INIT_VIDEO)) {
		if (SDL_InitSubSystem(SDL_INIT_VIDEO) < 0) {
			LOG_error("SDL video init failed: %s\n", SDL_GetError());
			return NULL;
		}
	}
	if (!TTF_WasInit()) {
		if (TTF_Init() < 0) {
			LOG_error("SDL_ttf init failed: %s\n", TTF_GetError());
			return NULL;
		}
	}
	IMG_Init(IMG_INIT_PNG | IMG_INIT_JPG);

	on_hdmi = probe_hdmi_connected() ? 1 : 0;

	vid.window = SDL_CreateWindow("Music Player",
	                              SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
	                              FIXED_WIDTH, FIXED_HEIGHT, SDL_WINDOW_SHOWN);
	if (!vid.window) {
		LOG_error("SDL_CreateWindow failed: %s\n", SDL_GetError());
		return NULL;
	}
	vid.renderer = SDL_CreateRenderer(
		vid.window, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
	if (!vid.renderer)
		vid.renderer = SDL_CreateRenderer(vid.window, -1, SDL_RENDERER_SOFTWARE);
	if (!vid.renderer) {
		LOG_error("SDL_CreateRenderer failed: %s\n", SDL_GetError());
		SDL_DestroyWindow(vid.window);
		vid.window = NULL;
		return NULL;
	}
	SDL_RenderSetLogicalSize(vid.renderer, FIXED_WIDTH, FIXED_HEIGHT);

	vid.screen = SDL_CreateRGBSurfaceWithFormat(
		0, FIXED_WIDTH, FIXED_HEIGHT, 32, SDL_PIXELFORMAT_ARGB8888);
	if (!vid.screen) {
		LOG_error("SDL_CreateRGBSurfaceWithFormat failed: %s\n", SDL_GetError());
		SDL_DestroyRenderer(vid.renderer);
		SDL_DestroyWindow(vid.window);
		vid.renderer = NULL;
		vid.window = NULL;
		return NULL;
	}
	SDL_SetSurfaceBlendMode(vid.screen, SDL_BLENDMODE_BLEND);

	vid.screen_tex = SDL_CreateTexture(
		vid.renderer, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING,
		FIXED_WIDTH, FIXED_HEIGHT);
	if (vid.screen_tex)
		SDL_SetTextureBlendMode(vid.screen_tex, SDL_BLENDMODE_BLEND);

	RGB_WHITE = SDL_MapRGBA(vid.screen->format, 255, 255, 255, 255);
	RGB_BLACK = SDL_MapRGBA(vid.screen->format, 0, 0, 0, 255);
	vid.clear_color = SDL_MapRGBA(vid.screen->format, 0x1a, 0x1b, 0x26, 255);
	SDL_FillRect(vid.screen, NULL, 0);
	open_ui_fonts();
	return vid.screen;
}

void PLAT_quitVideo(void)
{
	free_layers();
	if (vid.ui_font) {
		TTF_CloseFont(vid.ui_font);
		vid.ui_font = NULL;
	}
	if (vid.badge_font) {
		TTF_CloseFont(vid.badge_font);
		vid.badge_font = NULL;
	}
	if (vid.screen_tex) {
		SDL_DestroyTexture(vid.screen_tex);
		vid.screen_tex = NULL;
	}
	if (vid.screen) {
		SDL_FreeSurface(vid.screen);
		vid.screen = NULL;
	}
	if (vid.renderer) {
		SDL_DestroyRenderer(vid.renderer);
		vid.renderer = NULL;
	}
	if (vid.window) {
		SDL_DestroyWindow(vid.window);
		vid.window = NULL;
	}
	SDL_QuitSubSystem(SDL_INIT_VIDEO);
}

SDL_Surface *GFX_init(int mode)
{
	(void)mode;
	return PLAT_initVideo();
}

void GFX_quit(void)
{
	PLAT_quitVideo();
	if (TTF_WasInit())
		TTF_Quit();
	IMG_Quit();
}

void PLAT_setClearColor(uint32_t color)
{
	vid.clear_color = color;
}

void GFX_setClearColor(uint32_t color)
{
	PLAT_setClearColor(color);
}

void PLAT_clearVideo(SDL_Surface *surface)
{
	if (!surface)
		return;
	SDL_FillRect(surface, NULL, 0);
}

void GFX_clear(SDL_Surface *surface)
{
	PLAT_clearVideo(surface);
}

void PLAT_clearLayers(int layer)
{
	if (layer == 0) {
		for (int i = 1; i < MAX_LAYERS; i++) {
			if (vid.layers[i])
				SDL_FillRect(vid.layers[i], NULL, 0);
			vid.layer_dirty[i] = true;
			vid.layer_used[i] = false;
		}
		return;
	}
	if (layer > 0 && layer < MAX_LAYERS) {
		if (vid.layers[layer])
			SDL_FillRect(vid.layers[layer], NULL, 0);
		vid.layer_dirty[layer] = true;
		vid.layer_used[layer] = false;
	}
}

void PLAT_clearAll(void)
{
	if (vid.screen)
		SDL_FillRect(vid.screen, NULL, 0);
	PLAT_clearLayers(0);
}

void GFX_clearAll(void)
{
	PLAT_clearAll();
}

void PLAT_drawOnLayer(SDL_Surface *inputSurface, int x, int y, int width, int height,
                      float brightness, bool maintainAspectRatio, int layer)
{
	(void)brightness;
	(void)maintainAspectRatio;
	if (!inputSurface || layer <= 0 || layer >= MAX_LAYERS)
		return;
	if (!ensure_layer(layer))
		return;
	SDL_Rect dst = { x, y, width > 0 ? width : inputSurface->w, height > 0 ? height : inputSurface->h };
	SDL_SetSurfaceBlendMode(inputSurface, SDL_BLENDMODE_BLEND);
	if (dst.w == inputSurface->w && dst.h == inputSurface->h)
		SDL_BlitSurface(inputSurface, NULL, vid.layers[layer], &dst);
	else
		SDL_BlitScaled(inputSurface, NULL, vid.layers[layer], &dst);
	vid.layer_dirty[layer] = true;
	vid.layer_used[layer] = true;
}

static void present_layers(bool upload_screen)
{
	if (!vid.renderer || !vid.screen)
		return;
	uint8_t r = 0x1a, g = 0x1b, b = 0x26, a = 0xff;
	SDL_GetRGBA(vid.clear_color, vid.screen->format, &r, &g, &b, &a);
	SDL_SetRenderDrawColor(vid.renderer, r, g, b, 255);
	SDL_RenderClear(vid.renderer);

	if (upload_screen && vid.screen_tex)
		SDL_UpdateTexture(vid.screen_tex, NULL, vid.screen->pixels, vid.screen->pitch);

	for (int i = 1; i <= 2; i++) {
		if (vid.layer_used[i] && vid.layers[i] && vid.layer_tex[i]) {
			if (vid.layer_dirty[i]) {
				SDL_UpdateTexture(vid.layer_tex[i], NULL, vid.layers[i]->pixels, vid.layers[i]->pitch);
				vid.layer_dirty[i] = false;
			}
			SDL_RenderCopy(vid.renderer, vid.layer_tex[i], NULL, NULL);
		}
	}

	if (vid.screen_tex)
		SDL_RenderCopy(vid.renderer, vid.screen_tex, NULL, NULL);

	for (int i = 3; i < MAX_LAYERS; i++) {
		if (vid.layer_used[i] && vid.layers[i] && vid.layer_tex[i]) {
			if (vid.layer_dirty[i]) {
				SDL_UpdateTexture(vid.layer_tex[i], NULL, vid.layers[i]->pixels, vid.layers[i]->pitch);
				vid.layer_dirty[i] = false;
			}
			SDL_RenderCopy(vid.renderer, vid.layer_tex[i], NULL, NULL);
		}
	}

	SDL_RenderPresent(vid.renderer);
}

void GFX_startFrame(void)
{
	vid.frame_start = SDL_GetTicks();
}

void GFX_flip(SDL_Surface *surface)
{
	(void)surface;
	present_layers(true);
}

void PLAT_GPU_Flip(void)
{
	present_layers(false);
}

void GFX_sync(void)
{
	uint32_t elapsed = SDL_GetTicks() - vid.frame_start;
	if (elapsed < 16)
		SDL_Delay(16 - elapsed);
}

static void draw_filled_rounded_rect(SDL_Surface *dst, const SDL_Rect *r, uint32_t color)
{
	if (!dst || !r || r->w <= 0 || r->h <= 0)
		return;
	int radius = r->h / 2;
	if (radius > r->w / 2)
		radius = r->w / 2;
	if (radius <= 1) {
		SDL_FillRect(dst, r, color);
		return;
	}
	SDL_Rect mid = { r->x + radius, r->y, r->w - 2 * radius, r->h };
	if (mid.w > 0)
		SDL_FillRect(dst, &mid, color);

	for (int dy = 0; dy < r->h; dy++) {
		double cy = (double)dy + 0.5 - (double)radius;
		double rr = (double)radius;
		double disc = rr * rr - cy * cy;
		int dx = disc > 0.0 ? (int)(rr - SDL_sqrt(disc)) : radius;
		if (dx < 0)
			dx = 0;
		if (dx > radius)
			dx = radius;
		SDL_Rect left_span = { r->x + dx, r->y + dy, radius - dx, 1 };
		SDL_Rect right_span = { r->x + r->w - radius, r->y + dy, radius - dx, 1 };
		if (left_span.w > 0)
			SDL_FillRect(dst, &left_span, color);
		if (right_span.w > 0)
			SDL_FillRect(dst, &right_span, color);
	}
}

void GFX_blitPillColor(int asset, SDL_Surface *dst, SDL_Rect *dst_rect,
                       uint32_t fill_color, uint32_t border_color)
{
	(void)asset;
	(void)border_color;
	if (!dst || !dst_rect)
		return;
	draw_filled_rounded_rect(dst, dst_rect, fill_color);
}

void GFX_blitAsset(int asset, SDL_Rect *src_rect, SDL_Surface *dst, SDL_Rect *dst_rect)
{
	(void)src_rect;
	if (!dst || !dst_rect)
		return;
	int x0 = dst_rect->x;
	int y0 = dst_rect->y;
	int w = SCALE1(24);
	int h = SCALE1(6);
	uint32_t white = SDL_MapRGBA(dst->format, 255, 255, 255, 255);

	if (asset == ASSET_SCROLL_UP || asset == ASSET_SCROLL_DOWN) {
		for (int row = 0; row < h; row++) {
			int span = (asset == ASSET_SCROLL_UP)
				? ((row + 1) * w) / h
				: ((h - row) * w) / h;
			if (span < 2)
				span = 2;
			SDL_Rect line = { x0 + (w - span) / 2, y0 + row, span, 1 };
			SDL_FillRect(dst, &line, white);
		}
	}
}

int GFX_truncateText(TTF_Font *font, const char *in_name, char *out_name, int max_width, int padding)
{
	if (!out_name)
		return 0;
	if (!in_name || !font) {
		out_name[0] = '\0';
		return 0;
	}
	int w = 0, h = 0;
	int avail = max_width - padding;
	if (avail < 0)
		avail = 0;
	TTF_SizeUTF8(font, in_name, &w, &h);
	if (w <= avail) {
		snprintf(out_name, MAX_PATH, "%s", in_name);
		return w + padding;
	}
	size_t len = strlen(in_name);
	if (len >= MAX_PATH - 4)
		len = MAX_PATH - 5;
	char buf[MAX_PATH];
	while (len > 0) {
		/* Step back to a valid UTF-8 codepoint boundary */
		len--;
		while (len > 0 && (((unsigned char)in_name[len]) & 0xc0u) == 0x80u)
			len--;
		memcpy(buf, in_name, len);
		memcpy(buf + len, "...", 4);
		TTF_SizeUTF8(font, buf, &w, &h);
		if (w <= avail || len == 0) {
			snprintf(out_name, MAX_PATH, "%s", buf);
			return w + padding;
		}
	}
	snprintf(out_name, MAX_PATH, "...");
	TTF_SizeUTF8(font, out_name, &w, &h);
	return w + padding;
}

int GFX_blitButtonGroup(char **hints, int primary, SDL_Surface *dst, int align_right)
{
	(void)primary;
	if (!hints || !dst)
		return 0;
	open_ui_fonts();
	if (!vid.ui_font || !vid.badge_font)
		return 0;

	int item_count = 0;
	while (hints[item_count * 2] && hints[item_count * 2 + 1])
		item_count++;
	if (item_count == 0)
		return 0;

	int gap = SCALE1(8);
	int pad_x = SCALE1(6);
	int badge_h = SCALE1(BUTTON_SIZE);
	int y = dst->h - SCALE1(PADDING) - badge_h;

	int total_w = 0;
	int badge_w[8] = {0};
	int label_w[8] = {0};
	if (item_count > 8)
		item_count = 8;

	for (int i = 0; i < item_count; i++) {
		int bw = 0, bh = 0, lw = 0, lh = 0;
		TTF_SizeUTF8(vid.badge_font, hints[i * 2], &bw, &bh);
		TTF_SizeUTF8(vid.ui_font, hints[i * 2 + 1], &lw, &lh);
		badge_w[i] = bw + pad_x * 2;
		if (badge_w[i] < badge_h)
			badge_w[i] = badge_h;
		label_w[i] = lw;
		total_w += badge_w[i] + SCALE1(4) + label_w[i];
		if (i + 1 < item_count)
			total_w += gap;
	}

	int x = align_right ? (dst->w - SCALE1(PADDING) - total_w) : SCALE1(PADDING);
	uint32_t badge_bg = SDL_MapRGBA(dst->format, 0x24, 0x28, 0x3b, 255);
	SDL_Color badge_fg = { 0xc0, 0xca, 0xf5, 255 };
	SDL_Color label_fg = { 0x9a, 0xa5, 0xce, 255 };

	for (int i = 0; i < item_count; i++) {
		SDL_Rect br = { x, y, badge_w[i], badge_h };
		draw_filled_rounded_rect(dst, &br, badge_bg);

		SDL_Surface *bs = TTF_RenderUTF8_Blended(vid.badge_font, hints[i * 2], badge_fg);
		if (bs) {
			SDL_Rect tr = { br.x + (br.w - bs->w) / 2, br.y + (br.h - bs->h) / 2, bs->w, bs->h };
			SDL_BlitSurface(bs, NULL, dst, &tr);
			SDL_FreeSurface(bs);
		}
		x += badge_w[i] + SCALE1(4);

		SDL_Surface *ls = TTF_RenderUTF8_Blended(vid.ui_font, hints[i * 2 + 1], label_fg);
		if (ls) {
			SDL_Rect tr = { x, y + (badge_h - ls->h) / 2, ls->w, ls->h };
			SDL_BlitSurface(ls, NULL, dst, &tr);
			SDL_FreeSurface(ls);
		}
		x += label_w[i] + gap;
	}
	return total_w;
}

int GFX_blitHardwareGroup(SDL_Surface *dst, int show_setting)
{
	(void)show_setting;
	if (!dst)
		return 0;
	open_ui_fonts();
	if (!vid.ui_font)
		return 0;

	time_t now = time(NULL);
	struct tm tm_now;
	localtime_r(&now, &tm_now);
	int bat = probe_battery_percent();
	char text[64];
	if (bat >= 0)
		snprintf(text, sizeof(text), "%02d:%02d  %d%%", tm_now.tm_hour, tm_now.tm_min, bat);
	else
		snprintf(text, sizeof(text), "%02d:%02d", tm_now.tm_hour, tm_now.tm_min);

	SDL_Color fg = { 0x9a, 0xa5, 0xce, 255 };
	SDL_Surface *ts = TTF_RenderUTF8_Blended(vid.ui_font, text, fg);
	if (!ts)
		return 0;

	int pill_h = SCALE1(PILL_SIZE);
	int pill_w = ts->w + SCALE1(BUTTON_PADDING * 2);
	SDL_Rect pr = { dst->w - SCALE1(PADDING) - pill_w, SCALE1(PADDING), pill_w, pill_h };
	uint32_t pill_bg = SDL_MapRGBA(dst->format, 0x24, 0x28, 0x3b, 255);
	draw_filled_rounded_rect(dst, &pr, pill_bg);
	SDL_Rect tr = { pr.x + (pr.w - ts->w) / 2, pr.y + (pr.h - ts->h) / 2, ts->w, ts->h };
	SDL_BlitSurface(ts, NULL, dst, &tr);
	SDL_FreeSurface(ts);
	return pill_w;
}

void GFX_blitHardwareHints(SDL_Surface *dst, int show_setting)
{
	(void)dst;
	(void)show_setting;
}

static uint32_t key_to_btn(SDL_Keycode sym)
{
	switch (sym) {
	case SDLK_UP:        return BTN_UP;
	case SDLK_DOWN:      return BTN_DOWN;
	case SDLK_LEFT:      return BTN_LEFT;
	case SDLK_RIGHT:     return BTN_RIGHT;
	case SDLK_RETURN:
	case SDLK_z:         return BTN_A;
	case SDLK_ESCAPE:
	case SDLK_BACKSPACE:
	case SDLK_x:         return BTN_B;
	case SDLK_c:         return BTN_X;
	case SDLK_v:         return BTN_Y;
	case SDLK_SPACE:     return BTN_START;
	case SDLK_TAB:       return BTN_SELECT;
	case SDLK_q:         return BTN_L1;
	case SDLK_e:         return BTN_R1;
	case SDLK_1:         return BTN_L2;
	case SDLK_3:         return BTN_R2;
	case SDLK_m:         return BTN_MENU;
	case SDLK_EQUALS:
	case SDLK_KP_PLUS:   return BTN_PLUS;
	case SDLK_MINUS:
	case SDLK_KP_MINUS:  return BTN_MINUS;
	default:             return BTN_NONE;
	}
}

static uint32_t cbtn_to_btn(uint8_t button)
{
	switch (button) {
	case SDL_CONTROLLER_BUTTON_DPAD_UP:       return BTN_UP;
	case SDL_CONTROLLER_BUTTON_DPAD_DOWN:     return BTN_DOWN;
	case SDL_CONTROLLER_BUTTON_DPAD_LEFT:     return BTN_LEFT;
	case SDL_CONTROLLER_BUTTON_DPAD_RIGHT:    return BTN_RIGHT;
	case SDL_CONTROLLER_BUTTON_A:             return BTN_A;
	case SDL_CONTROLLER_BUTTON_B:             return BTN_B;
	case SDL_CONTROLLER_BUTTON_X:             return BTN_X;
	case SDL_CONTROLLER_BUTTON_Y:             return BTN_Y;
	case SDL_CONTROLLER_BUTTON_START:         return BTN_START;
	case SDL_CONTROLLER_BUTTON_BACK:          return BTN_SELECT;
	case SDL_CONTROLLER_BUTTON_LEFTSHOULDER:  return BTN_L1;
	case SDL_CONTROLLER_BUTTON_RIGHTSHOULDER: return BTN_R1;
	case SDL_CONTROLLER_BUTTON_LEFTSTICK:     return BTN_L3;
	case SDL_CONTROLLER_BUTTON_RIGHTSTICK:    return BTN_R3;
	case SDL_CONTROLLER_BUTTON_GUIDE:         return BTN_MENU;
	default:                                  return BTN_NONE;
	}
}

static void add_controller(int device_index)
{
	if (controller_count >= MAX_CONTROLLERS || !SDL_IsGameController(device_index))
		return;
	SDL_JoystickID id = SDL_JoystickGetDeviceInstanceID(device_index);
	for (int i = 0; i < controller_count; i++) {
		if (!controllers[i]) continue;
		SDL_Joystick *j = SDL_GameControllerGetJoystick(controllers[i]);
		if (j && SDL_JoystickInstanceID(j) == id)
			return;
	}
	SDL_GameController *gc = SDL_GameControllerOpen(device_index);
	if (gc)
		controllers[controller_count++] = gc;
}

static void remove_controller(SDL_JoystickID id)
{
	for (int i = 0; i < controller_count; i++) {
		if (!controllers[i]) continue;
		SDL_Joystick *j = SDL_GameControllerGetJoystick(controllers[i]);
		if (j && SDL_JoystickInstanceID(j) == id) {
			SDL_GameControllerClose(controllers[i]);
			for (int k = i; k + 1 < controller_count; k++)
				controllers[k] = controllers[k + 1];
			controllers[--controller_count] = NULL;
			pad_mask = 0;
			axis_mask = 0;
			return;
		}
	}
}

static void open_all_controllers(void)
{
	int n = SDL_NumJoysticks();
	for (int i = 0; i < n && controller_count < MAX_CONTROLLERS; i++)
		add_controller(i);
}

void PLAT_initInput(void)
{
	SDL_InitSubSystem(SDL_INIT_GAMECONTROLLER | SDL_INIT_JOYSTICK);
	open_all_controllers();
	PAD_reset();
}

void PLAT_quitInput(void)
{
	for (int i = 0; i < controller_count; i++) {
		if (controllers[i])
			SDL_GameControllerClose(controllers[i]);
		controllers[i] = NULL;
	}
	controller_count = 0;
	SDL_QuitSubSystem(SDL_INIT_GAMECONTROLLER | SDL_INIT_JOYSTICK);
}

void PAD_init(void)
{
	PLAT_initInput();
}

void PAD_quit(void)
{
	PLAT_quitInput();
}

void PAD_reset(void)
{
	memset(&pad, 0, sizeof(pad));
	key_mask = 0;
	pad_mask = 0;
	axis_mask = 0;
}

void PAD_poll(void)
{
	uint32_t now = SDL_GetTicks();
	uint32_t prev = pad.is_pressed;
	SDL_Event ev;

	pad.select_tapped = false;
	while (SDL_PollEvent(&ev)) {
		switch (ev.type) {
		case SDL_QUIT:
			raise(SIGTERM);
			break;
		case SDL_KEYDOWN:
			if (!ev.key.repeat)
				key_mask |= key_to_btn(ev.key.keysym.sym);
			break;
		case SDL_KEYUP:
			key_mask &= ~key_to_btn(ev.key.keysym.sym);
			break;
		case SDL_CONTROLLERBUTTONDOWN:
			pad_mask |= cbtn_to_btn(ev.cbutton.button);
			break;
		case SDL_CONTROLLERBUTTONUP:
			pad_mask &= ~cbtn_to_btn(ev.cbutton.button);
			break;
		case SDL_CONTROLLERAXISMOTION:
			if (ev.caxis.axis == SDL_CONTROLLER_AXIS_LEFTX) {
				axis_mask &= ~(BTN_LEFT | BTN_RIGHT);
				if (ev.caxis.value < -STICK_DEADZONE) axis_mask |= BTN_LEFT;
				else if (ev.caxis.value > STICK_DEADZONE) axis_mask |= BTN_RIGHT;
			} else if (ev.caxis.axis == SDL_CONTROLLER_AXIS_LEFTY) {
				axis_mask &= ~(BTN_UP | BTN_DOWN);
				if (ev.caxis.value < -STICK_DEADZONE) axis_mask |= BTN_UP;
				else if (ev.caxis.value > STICK_DEADZONE) axis_mask |= BTN_DOWN;
			} else if (ev.caxis.axis == SDL_CONTROLLER_AXIS_TRIGGERLEFT) {
				if (ev.caxis.value > TRIGGER_THRESHOLD) axis_mask |= BTN_L2;
				else axis_mask &= ~BTN_L2;
			} else if (ev.caxis.axis == SDL_CONTROLLER_AXIS_TRIGGERRIGHT) {
				if (ev.caxis.value > TRIGGER_THRESHOLD) axis_mask |= BTN_R2;
				else axis_mask &= ~BTN_R2;
			}
			break;
		case SDL_CONTROLLERDEVICEADDED:
			add_controller(ev.cdevice.which);
			break;
		case SDL_CONTROLLERDEVICEREMOVED:
			remove_controller(ev.cdevice.which);
			break;
		default:
			break;
		}
	}

	uint32_t curr = key_mask | pad_mask | axis_mask;
	pad.just_pressed = curr & ~prev;
	pad.just_released = prev & ~curr;
	pad.is_pressed = curr;
	pad.just_repeated = pad.just_pressed;

	for (int i = 0; i < BTN_ID_COUNT; i++) {
		uint32_t bit = (1u << i);
		if (pad.just_pressed & bit) {
			pad.repeat_at[i] = now + PAD_REPEAT_DELAY;
		} else if (pad.is_pressed & bit) {
			if (pad.repeat_at[i] && now >= pad.repeat_at[i]) {
				pad.just_repeated |= bit;
				pad.repeat_at[i] = now + PAD_REPEAT_INTERVAL;
			}
		} else {
			pad.repeat_at[i] = 0;
		}
	}

	if (pad.just_pressed & BTN_SELECT)
		pad.select_pressed_at = now;
	if ((pad.just_released & BTN_SELECT) && pad.select_pressed_at != 0) {
		if (now - pad.select_pressed_at < 400)
			pad.select_tapped = true;
		pad.select_pressed_at = 0;
	}
}

int PAD_anyPressed(void)         { return pad.is_pressed != 0; }
int PAD_isPressed(uint32_t btn)  { return (pad.is_pressed & btn) != 0; }
int PAD_justPressed(uint32_t b)  { return (pad.just_pressed & b) != 0; }
int PAD_justReleased(uint32_t b) { return (pad.just_released & b) != 0; }
int PAD_justRepeated(uint32_t b) { return (pad.just_repeated & b) != 0; }
int PAD_tappedSelect(uint32_t now)
{
	(void)now;
	return pad.select_tapped ? 1 : 0;
}

void PWR_init(void) {}
void PWR_quit(void) {}
void PWR_enableAutosleep(void) {}
void PWR_disableAutosleep(void) {}
void PWR_pinToCores(int core_type) { (void)core_type; }

void PWR_update(int *dirty, int *show_setting, void (*before_sleep)(void), void (*after_sleep)(void))
{
	(void)dirty;
	(void)show_setting;
	(void)before_sleep;
	(void)after_sleep;
}

void PLAT_enableBacklight(int enable)
{
	const char *exe = helper_path("ZLYME_BRIGHTNESS_BIN", "/usr/sbin/zlyme-brightness");
	char *argv[] = { (char *)exe, (char *)(enable ? "unblank" : "blank"), NULL };
	run_helper_capture(exe, argv, NULL, 0, 2000);
}

void PLAT_audioDeviceWatchRegister(AudioDeviceWatchCallback cb)   { (void)cb; }
void PLAT_audioDeviceWatchUnregister(void) {}

void InitSettings(void)
{
	cached_volume_at = 0;
	cached_sink_at = 0;
	(void)GetVolume();
}

void QuitSettings(void) {}

int GetVolume(void)
{
	uint32_t now = SDL_GetTicks();
	if (cached_volume_at != 0 && now - cached_volume_at < 1000)
		return cached_volume;
	cached_volume_at = now;

	const char *exe = helper_path("ZLYME_AUDIO_BIN", "/usr/sbin/zlyme-audio");
	char *argv[] = { (char *)exe, "getSystemVolume", NULL };
	char buf[64];
	if (run_helper_capture(exe, argv, buf, sizeof(buf), 2000) == 0) {
		int pct = -1;
		if (sscanf(buf, "%d", &pct) == 1 && pct >= 0 && pct <= 100)
			cached_volume = (pct + 2) / 5;
	}
	return cached_volume;
}

void SetVolume(int volume)
{
	if (volume < 0) volume = 0;
	if (volume > 20) volume = 20;
	cached_volume = volume;
	cached_volume_at = SDL_GetTicks();

	char pct_str[16];
	snprintf(pct_str, sizeof(pct_str), "%d", volume * 5);
	const char *exe = helper_path("ZLYME_AUDIO_BIN", "/usr/sbin/zlyme-audio");
	char *argv[] = { (char *)exe, "setSystemVolume", pct_str, NULL };
	run_helper_capture(exe, argv, NULL, 0, 2000);
}

void SetRawVolume(int volume)
{
	/* PipeWire owns mixer routing; do not mute the system mixer on open. */
	(void)volume;
}

int GetAudioSink(void)
{
	uint32_t now = SDL_GetTicks();
	if (cached_sink_at != 0 && now - cached_sink_at < 2000)
		return cached_sink;
	cached_sink_at = now;

	const char *exe = helper_path("ZLYME_AUDIO_BIN", "/usr/sbin/zlyme-audio");
	char *argv[] = { (char *)exe, "status", NULL };
	char buf[512];
	if (run_helper_capture(exe, argv, buf, sizeof(buf), 2000) == 0) {
		cached_sink = AUDIO_SINK_DEFAULT;
		char *line = buf;
		while (line && *line) {
			char *nl = strchr(line, '\n');
			if (nl) *nl = '\0';
			if (strncmp(line, "sink: ", 6) == 0) {
				const char *v = line + 6;
				if (strcmp(v, "bt") == 0 || strncmp(v, "bluez", 5) == 0)
					cached_sink = AUDIO_SINK_BLUETOOTH;
				break;
			}
			line = nl ? nl + 1 : NULL;
		}
	}
	return cached_sink;
}

static void refresh_wifi_status(void)
{
	uint32_t now = SDL_GetTicks();
	if (cached_wifi_at != 0 && now - cached_wifi_at < 2000)
		return;
	cached_wifi_at = now;

	const char *exe = helper_path("ZLYME_WIFI_BIN", "/usr/sbin/zlyme-wifi");
	char *argv[] = { (char *)exe, "link", NULL };
	char buf[256];
	if (run_helper_capture(exe, argv, buf, sizeof(buf), 2000) == 0) {
		char *nl = strpbrk(buf, "\r\n");
		if (nl) *nl = '\0';
		if (strcmp(buf, "wifi=connected") == 0) {
			cached_wifi_enabled = true;
			cached_wifi_connected = true;
		} else if (strcmp(buf, "wifi=disconnected") == 0) {
			cached_wifi_enabled = true;
			cached_wifi_connected = false;
		} else {
			cached_wifi_enabled = false;
			cached_wifi_connected = false;
		}
	} else {
		cached_wifi_enabled = false;
		cached_wifi_connected = false;
	}
}

void PLAT_wifiInit(void) { cached_wifi_at = 0; }
void WIFI_init(void)     { PLAT_wifiInit(); }

bool PLAT_wifiEnabled(void)
{
	refresh_wifi_status();
	return cached_wifi_enabled;
}

bool PLAT_wifiConnected(void)
{
	refresh_wifi_status();
	return cached_wifi_connected;
}

void PLAT_wifiEnable(bool on)
{
	const char *exe = helper_path("ZLYME_WIFI_BIN", "/usr/sbin/zlyme-wifi");
	char *argv[] = { (char *)exe, (char *)(on ? "enable" : "disable"), NULL };
	run_helper_capture(exe, argv, NULL, 0, 8000);
	cached_wifi_at = 0;
}
