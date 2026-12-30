/* SPDX-License-Identifier: MIT
 *
 * Zlyme standalone SDL2/SDL2_ttf launcher UI for moonlight-embedded.
 * Invokes /usr/bin/moonlight via fork()+execv() (never shell interpolation),
 * releases SDL video before streaming so moonlight-embedded owns DRM/KMS,
 * and stores UI preferences in /storage/.config/moonlight/ui.conf without
 * touching moonlight-embedded's /storage/.config/moonlight/keydir.
 */

#include "zlyme_moonlight_config.h"

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include <SDL2/SDL.h>
#include <SDL2/SDL_ttf.h>

#define SCREEN_W 640
#define SCREEN_H 480
#define HEADER_H 46
#define FOOTER_H 42
#define ROW_H    46
#define PAD_X    18
#define MAX_PADS 8

#define COL_BG        ((SDL_Color){0x1a, 0x1b, 0x26, 0xff})
#define COL_CARD      ((SDL_Color){0x1f, 0x23, 0x35, 0xff})
#define COL_SURFACE   ((SDL_Color){0x24, 0x28, 0x3b, 0xff})
#define COL_ACCENT    ((SDL_Color){0x7a, 0xa2, 0xf7, 0xff})
#define COL_BORDER    ((SDL_Color){0x41, 0x48, 0x68, 0xff})
#define COL_TEXT      ((SDL_Color){0xc0, 0xca, 0xf5, 0xff})
#define COL_TEXT_DARK ((SDL_Color){0x15, 0x16, 0x1e, 0xff})
#define COL_MUTED     ((SDL_Color){0x9a, 0xa5, 0xce, 0xff})
#define COL_OK        ((SDL_Color){0x9e, 0xce, 0x6a, 0xff})
#define COL_ERR       ((SDL_Color){0xf7, 0x76, 0x8e, 0xff})

typedef enum {
	EV_NONE = 0,
	EV_UP,
	EV_DOWN,
	EV_LEFT,
	EV_RIGHT,
	EV_A,
	EV_B,
	EV_X,
	EV_Y,
	EV_START,
	EV_QUIT
} ui_ev;

static SDL_Window *g_win = NULL;
static SDL_Renderer *g_ren = NULL;
static TTF_Font *g_title = NULL;
static TTF_Font *g_body = NULL;
static TTF_Font *g_small = NULL;
static SDL_GameController *g_pads[MAX_PADS];
static int g_pad_count = 0;
static volatile sig_atomic_t g_quit = 0;

static void on_sig(int s) { (void)s; g_quit = 1; }

static const char *moonlight_bin(void)
{
	const char *env = getenv("ZLYME_MOONLIGHT_BIN");
	return (env && env[0]) ? env : "/usr/bin/moonlight";
}

static const char *find_font(void)
{
	static const char *cands[] = {
		"/usr/share/zlyme/ui/AtkinsonHyperlegible-Regular.ttf",
		"/usr/share/zlyme/ui/DejaVuSans.ttf",
		"/usr/share/fonts/TTF/DejaVuSans.ttf",
		"/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
		NULL
	};
	const char *env = getenv("ZLYME_MOONLIGHT_FONT");
	if (env && env[0] && access(env, R_OK) == 0)
		return env;
	for (int i = 0; cands[i]; i++) {
		if (access(cands[i], R_OK) == 0)
			return cands[i];
	}
	return NULL;
}

static void video_quit(void);

static void add_pad(int device_index)
{
	if (g_pad_count >= MAX_PADS || !SDL_IsGameController(device_index))
		return;
	SDL_JoystickID id = SDL_JoystickGetDeviceInstanceID(device_index);
	for (int i = 0; i < g_pad_count; i++) {
		if (!g_pads[i]) continue;
		SDL_Joystick *j = SDL_GameControllerGetJoystick(g_pads[i]);
		if (j && SDL_JoystickInstanceID(j) == id)
			return;
	}
	SDL_GameController *gc = SDL_GameControllerOpen(device_index);
	if (gc) g_pads[g_pad_count++] = gc;
}

static void remove_pad(SDL_JoystickID id)
{
	for (int i = 0; i < g_pad_count; i++) {
		if (!g_pads[i]) continue;
		SDL_Joystick *j = SDL_GameControllerGetJoystick(g_pads[i]);
		if (j && SDL_JoystickInstanceID(j) == id) {
			SDL_GameControllerClose(g_pads[i]);
			for (int k = i; k + 1 < g_pad_count; k++)
				g_pads[k] = g_pads[k + 1];
			g_pads[--g_pad_count] = NULL;
			return;
		}
	}
}

static bool video_init(void)
{
	if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_GAMECONTROLLER | SDL_INIT_JOYSTICK) < 0)
		return false;
	if (TTF_Init() < 0) {
		SDL_Quit();
		return false;
	}
	g_win = SDL_CreateWindow("Moonlight", SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
	                         SCREEN_W, SCREEN_H, SDL_WINDOW_SHOWN);
	if (!g_win) {
		video_quit();
		return false;
	}
	g_ren = SDL_CreateRenderer(g_win, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
	if (!g_ren)
		g_ren = SDL_CreateRenderer(g_win, -1, SDL_RENDERER_SOFTWARE);
	if (!g_ren) {
		video_quit();
		return false;
	}
	SDL_RenderSetLogicalSize(g_ren, SCREEN_W, SCREEN_H);
	SDL_SetRenderDrawBlendMode(g_ren, SDL_BLENDMODE_BLEND);

	const char *fp = find_font();
	if (fp) {
		g_title = TTF_OpenFont(fp, 22);
		g_body = TTF_OpenFont(fp, 17);
		g_small = TTF_OpenFont(fp, 13);
	}
	if (!g_body) {
		video_quit();
		return false;
	}

	g_pad_count = 0;
	for (int i = 0; i < SDL_NumJoysticks() && g_pad_count < MAX_PADS; i++)
		add_pad(i);
	return true;
}

static void video_quit(void)
{
	for (int i = 0; i < g_pad_count; i++) {
		if (g_pads[i]) SDL_GameControllerClose(g_pads[i]);
		g_pads[i] = NULL;
	}
	g_pad_count = 0;
	if (g_title) { TTF_CloseFont(g_title); g_title = NULL; }
	if (g_body)  { TTF_CloseFont(g_body);  g_body = NULL; }
	if (g_small) { TTF_CloseFont(g_small); g_small = NULL; }
	if (g_ren)   { SDL_DestroyRenderer(g_ren); g_ren = NULL; }
	if (g_win)   { SDL_DestroyWindow(g_win);   g_win = NULL; }
	if (TTF_WasInit()) TTF_Quit();
	SDL_Quit();
}

static void fill_r(int x, int y, int w, int h, SDL_Color c)
{
	SDL_SetRenderDrawColor(g_ren, c.r, c.g, c.b, c.a);
	SDL_Rect r = {x, y, w, h};
	SDL_RenderFillRect(g_ren, &r);
}

static void draw_txt(TTF_Font *f, const char *s, int x, int y, int max_w, SDL_Color c, bool right)
{
	if (!f || !s || !s[0] || max_w <= 4)
		return;
	SDL_Surface *surf = TTF_RenderUTF8_Blended(f, s, c);
	if (!surf)
		return;
	SDL_Texture *tex = SDL_CreateTextureFromSurface(g_ren, surf);
	if (tex) {
		int w = surf->w > max_w ? max_w : surf->w;
		SDL_Rect src = {0, 0, w, surf->h};
		SDL_Rect dst = {right ? (x + max_w - w) : x, y, w, surf->h};
		SDL_RenderCopy(g_ren, tex, &src, &dst);
		SDL_DestroyTexture(tex);
	}
	SDL_FreeSurface(surf);
}

static void draw_chrome(const char *title, const char *footer)
{
	fill_r(0, 0, SCREEN_W, SCREEN_H, COL_BG);
	fill_r(0, 0, SCREEN_W, HEADER_H, COL_CARD);
	fill_r(0, HEADER_H - 1, SCREEN_W, 1, COL_BORDER);
	draw_txt(g_title, title, PAD_X, (HEADER_H - TTF_FontHeight(g_title)) / 2,
	         SCREEN_W - PAD_X * 2, COL_TEXT, false);

	int fy = SCREEN_H - FOOTER_H;
	fill_r(0, fy, SCREEN_W, FOOTER_H, COL_CARD);
	fill_r(0, fy, SCREEN_W, 1, COL_BORDER);
	draw_txt(g_small, footer, PAD_X, fy + (FOOTER_H - TTF_FontHeight(g_small)) / 2,
	         SCREEN_W - PAD_X * 2, COL_MUTED, false);
}

static ui_ev wait_ev(int ms)
{
	if (g_quit)
		return EV_QUIT;
	SDL_Event e;
	if (!SDL_WaitEventTimeout(&e, ms))
		return g_quit ? EV_QUIT : EV_NONE;
	switch (e.type) {
	case SDL_QUIT: return EV_QUIT;
	case SDL_KEYDOWN:
		switch (e.key.keysym.sym) {
		case SDLK_UP:        return EV_UP;
		case SDLK_DOWN:      return EV_DOWN;
		case SDLK_LEFT:      return EV_LEFT;
		case SDLK_RIGHT:     return EV_RIGHT;
		case SDLK_RETURN:
		case SDLK_z:         return EV_A;
		case SDLK_ESCAPE:
		case SDLK_BACKSPACE:
		case SDLK_x:         return EV_B;
		case SDLK_c:         return EV_X;
		case SDLK_v:         return EV_Y;
		case SDLK_SPACE:     return EV_START;
		default:             return EV_NONE;
		}
	case SDL_CONTROLLERBUTTONDOWN:
		switch (e.cbutton.button) {
		case SDL_CONTROLLER_BUTTON_DPAD_UP:    return EV_UP;
		case SDL_CONTROLLER_BUTTON_DPAD_DOWN:  return EV_DOWN;
		case SDL_CONTROLLER_BUTTON_DPAD_LEFT:  return EV_LEFT;
		case SDL_CONTROLLER_BUTTON_DPAD_RIGHT: return EV_RIGHT;
		case SDL_CONTROLLER_BUTTON_A:          return EV_A;
		case SDL_CONTROLLER_BUTTON_B:          return EV_B;
		case SDL_CONTROLLER_BUTTON_X:          return EV_X;
		case SDL_CONTROLLER_BUTTON_Y:          return EV_Y;
		case SDL_CONTROLLER_BUTTON_START:      return EV_START;
		default:                               return EV_NONE;
		}
	case SDL_CONTROLLERDEVICEADDED:
		add_pad(e.cdevice.which);
		return EV_NONE;
	case SDL_CONTROLLERDEVICEREMOVED:
		remove_pad(e.cdevice.which);
		return EV_NONE;
	default:
		return EV_NONE;
	}
}

static void show_notice(const char *title, const char *line1, const char *line2)
{
	for (;;) {
		draw_chrome(title, "A / B: Back");
		fill_r(40, 140, SCREEN_W - 80, 160, COL_CARD);
		draw_txt(g_body, line1, 64, 178, SCREEN_W - 128, COL_TEXT, false);
		if (line2 && line2[0])
			draw_txt(g_small, line2, 64, 218, SCREEN_W - 128, COL_MUTED, false);
		SDL_RenderPresent(g_ren);
		ui_ev ev = wait_ev(250);
		if (ev == EV_A || ev == EV_B || ev == EV_QUIT)
			return;
	}
}

static bool keyboard_prompt(const char *title, const char *initial, char *out, size_t out_sz)
{
	static const char *rows[4] = {
		"1234567890",
		"qwertyuiop",
		"asdfghjkl-",
		"zxcvbnm.:_"
	};
	char buf[ZML_HOST_MAX];
	snprintf(buf, sizeof(buf), "%s", initial ? initial : "");
	int r = 0, c = 0;

	for (;;) {
		draw_chrome(title, "A: Type   X: Backspace   START: Save   B: Cancel");
		fill_r(PAD_X, HEADER_H + 14, SCREEN_W - PAD_X * 2, 42, COL_CARD);
		char shown[sizeof(buf) + 2];
		snprintf(shown, sizeof(shown), "%s_", buf);
		draw_txt(g_body, shown, PAD_X + 12, HEADER_H + 24, SCREEN_W - PAD_X * 2 - 24, COL_TEXT, false);

		int kw = 54, kh = 48, gap = 6;
		int sx = (SCREEN_W - (10 * kw + 9 * gap)) / 2;
		int sy = HEADER_H + 80;
		for (int rr = 0; rr < 4; rr++) {
			for (int cc = 0; cc < 10; cc++) {
				bool sel = (rr == r && cc == c);
				int kx = sx + cc * (kw + gap);
				int ky = sy + rr * (kh + gap);
				fill_r(kx, ky, kw, kh, sel ? COL_ACCENT : COL_SURFACE);
				char ch[2] = { rows[rr][cc], '\0' };
				int cw = 0, chh = 0;
				TTF_SizeUTF8(g_body, ch, &cw, &chh);
				draw_txt(g_body, ch, kx + (kw - cw) / 2, ky + (kh - chh) / 2,
				         kw, sel ? COL_TEXT_DARK : COL_TEXT, false);
			}
		}
		SDL_RenderPresent(g_ren);

		ui_ev ev = wait_ev(250);
		if (ev == EV_QUIT || ev == EV_B)
			return false;
		if (ev == EV_START) {
			snprintf(out, out_sz, "%s", buf);
			return true;
		}
		if (ev == EV_UP)    r = (r + 3) % 4;
		if (ev == EV_DOWN)  r = (r + 1) % 4;
		if (ev == EV_LEFT)  c = (c + 9) % 10;
		if (ev == EV_RIGHT) c = (c + 1) % 10;
		if (ev == EV_X) {
			size_t n = strlen(buf);
			if (n > 0) buf[n - 1] = '\0';
		}
		if (ev == EV_A) {
			size_t n = strlen(buf);
			if (n + 1 < sizeof(buf) && n + 1 < out_sz) {
				buf[n] = rows[r][c];
				buf[n + 1] = '\0';
			}
		}
	}
}

static void moonlight_keydir(char *out, size_t sz)
{
	const char *xdg = getenv("XDG_CONFIG_HOME");
	if (!xdg || !xdg[0]) xdg = "/storage/.config";
	char parent[PATH_MAX];
	snprintf(parent, sizeof(parent), "%s/moonlight", xdg);
	mkdir(parent, 0755);
	snprintf(out, sz, "%s/moonlight/keydir", xdg);
	mkdir(out, 0755);
}

static const char *moonlight_conf(void)
{
	const char *env = getenv("ZLYME_MOONLIGHT_CONF");
	if (env && env[0] && access(env, R_OK) == 0)
		return env;
	if (access("/usr/share/moonlight/moonlight.conf", R_OK) == 0)
		return "/usr/share/moonlight/moonlight.conf";
	return NULL;
}

static void save_or_warn(const char *conf_path, const zml_config *cfg)
{
	if (zml_config_save(conf_path, cfg) != 0)
		show_notice("Save Error", "Could not save Moonlight settings.", conf_path);
}

static void pair_host(const char *host)
{
	if (!zml_host_valid(host)) {
		show_notice("Pair Host", "Invalid host address.", host);
		return;
	}
	char keydir[PATH_MAX];
	moonlight_keydir(keydir, sizeof(keydir));
	const char *mconf = moonlight_conf();

	int pipefd[2];
	if (pipe(pipefd) != 0)
		return;
	pid_t pid = fork();
	if (pid < 0) {
		close(pipefd[0]);
		close(pipefd[1]);
		return;
	}
	if (pid == 0) {
		const char *bin = moonlight_bin();
		int devnull = open("/dev/null", O_RDONLY);
		if (devnull >= 0) { dup2(devnull, STDIN_FILENO); close(devnull); }
		dup2(pipefd[1], STDOUT_FILENO);
		dup2(pipefd[1], STDERR_FILENO);
		close(pipefd[0]);
		close(pipefd[1]);
		char *argv[10];
		int ac = 0;
		argv[ac++] = (char *)bin;
		argv[ac++] = "pair";
		if (mconf) { argv[ac++] = "-config"; argv[ac++] = (char *)mconf; }
		argv[ac++] = "-keydir";
		argv[ac++] = keydir;
		argv[ac++] = (char *)host;
		argv[ac] = NULL;
		execv(bin, argv);
		_exit(127);
	}
	close(pipefd[1]);
	int flags = fcntl(pipefd[0], F_GETFL, 0);
	if (flags >= 0) fcntl(pipefd[0], F_SETFL, flags | O_NONBLOCK);

	char pin[16] = "----";
	char status_line[160] = "Contacting Sunshine / GameStream host...";
	char acc[2048];
	size_t acc_len = 0;
	acc[0] = '\0';
	bool done = false;
	bool cancelled = false;
	int wstatus = 0;

	while (!done) {
		for (;;) {
			char chunk[256];
			ssize_t n = read(pipefd[0], chunk, sizeof(chunk) - 1);
			if (n > 0) {
				chunk[n] = '\0';
				if (acc_len + (size_t)n < sizeof(acc)) {
					memcpy(acc + acc_len, chunk, (size_t)n + 1);
					acc_len += (size_t)n;
				}
				char parsed[16];
				if (zml_parse_pin_line(acc, parsed, sizeof(parsed))) {
					snprintf(pin, sizeof(pin), "%s", parsed);
					snprintf(status_line, sizeof(status_line), "Enter PIN on your PC (%s)", host);
				}
				continue;
			}
			break;
		}

		pid_t wr = waitpid(pid, &wstatus, WNOHANG);
		if (wr == pid) {
			/* Drain any remaining bytes buffered before child closed stdout/stderr. */
			for (;;) {
				char chunk[256];
				ssize_t n = read(pipefd[0], chunk, sizeof(chunk) - 1);
				if (n > 0) {
					chunk[n] = '\0';
					if (acc_len + (size_t)n < sizeof(acc)) {
						memcpy(acc + acc_len, chunk, (size_t)n + 1);
						acc_len += (size_t)n;
					}
					continue;
				}
				break;
			}
			done = true;
			break;
		}

		draw_chrome("Pair Host", "B: Cancel");
		fill_r(60, 110, SCREEN_W - 120, 210, COL_CARD);
		draw_txt(g_body, status_line, 84, 142, SCREEN_W - 168, COL_TEXT, false);
		char pin_msg[48];
		snprintf(pin_msg, sizeof(pin_msg), "PIN: %s", pin);
		draw_txt(g_title, pin_msg, 84, 200, SCREEN_W - 168, COL_ACCENT, false);
		SDL_RenderPresent(g_ren);

		ui_ev ev = wait_ev(120);
		if (ev == EV_B || ev == EV_QUIT) {
			cancelled = true;
			kill(pid, SIGTERM);
			zml_reap_child(pid, 1500, &wstatus);
			break;
		}
	}
	close(pipefd[0]);
	if (cancelled)
		return;
	if (WIFEXITED(wstatus) && WEXITSTATUS(wstatus) == 0 && strstr(acc, "Failed") == NULL)
		show_notice("Pair Host", "Pairing succeeded.", host);
	else
		show_notice("Pair Host", "Pairing did not complete.", host);
}

static int fetch_apps(const char *host, char apps[][ZML_APP_MAX], int max_apps)
{
	char keydir[PATH_MAX];
	moonlight_keydir(keydir, sizeof(keydir));
	const char *mconf = moonlight_conf();

	int pipefd[2];
	if (pipe(pipefd) != 0)
		return -1;
	pid_t pid = fork();
	if (pid < 0) {
		close(pipefd[0]);
		close(pipefd[1]);
		return -1;
	}
	if (pid == 0) {
		if (setpgid(0, 0) != 0)
			_exit(127);
		const char *bin = moonlight_bin();
		int devnull = open("/dev/null", O_RDONLY);
		if (devnull >= 0) { dup2(devnull, STDIN_FILENO); close(devnull); }
		dup2(pipefd[1], STDOUT_FILENO);
		dup2(pipefd[1], STDERR_FILENO);
		close(pipefd[0]);
		close(pipefd[1]);
		char *argv[10];
		int ac = 0;
		argv[ac++] = (char *)bin;
		argv[ac++] = "list";
		if (mconf) { argv[ac++] = "-config"; argv[ac++] = (char *)mconf; }
		argv[ac++] = "-keydir";
		argv[ac++] = keydir;
		argv[ac++] = (char *)host;
		argv[ac] = NULL;
		execv(bin, argv);
		_exit(127);
	}
	setpgid(pid, pid);
	close(pipefd[1]);
	int flags = fcntl(pipefd[0], F_GETFL, 0);
	if (flags >= 0)
		fcntl(pipefd[0], F_SETFL, flags | O_NONBLOCK);
	char buf[8192];
	size_t used = 0;
	struct timespec start;
	clock_gettime(CLOCK_MONOTONIC, &start);
	int st = 0;
	bool stopped = false;
	while (!stopped) {
		if (used + 1 < sizeof(buf)) {
			ssize_t n = read(pipefd[0], buf + used, sizeof(buf) - 1 - used);
			if (n > 0)
				used += (size_t)n;
		}
		pid_t wr = waitpid(pid, &st, WNOHANG);
		if (wr == pid) {
			while (used + 1 < sizeof(buf)) {
				ssize_t n = read(pipefd[0], buf + used, sizeof(buf) - 1 - used);
				if (n > 0)
					used += (size_t)n;
				else
					break;
			}
			stopped = true;
			break;
		}
		struct timespec now;
		clock_gettime(CLOCK_MONOTONIC, &now);
		long elapsed = (long)(now.tv_sec - start.tv_sec) * 1000L +
		               (long)(now.tv_nsec - start.tv_nsec) / 1000000L;
		ui_ev ev = EV_NONE;
		if (SDL_WasInit(SDL_INIT_VIDEO))
			ev = wait_ev(20);
		else
			usleep(20000);
		if (ev == EV_B || ev == EV_QUIT || elapsed >= 8000) {
			kill(pid, SIGTERM);
			zml_reap_child(pid, 500, &st);
			close(pipefd[0]);
			return -1;
		}
	}
	buf[used] = '\0';
	close(pipefd[0]);
	if (!WIFEXITED(st) || WEXITSTATUS(st) != 0)
		return -1;
	return zml_parse_applist(buf, apps, max_apps);
}

/* 0 when the stream ended normally. */
static int launch_stream(const zml_config *cfg, const char *host, const char *app)
{
	if (!zml_host_valid(host) || !app || !app[0])
		return -1;

	char keydir[PATH_MAX];
	moonlight_keydir(keydir, sizeof(keydir));
	const char *mconf = moonlight_conf();
	const char *mapping = (access("/usr/lib/gamecontrollerdb.txt", R_OK) == 0)
	                      ? "/usr/lib/gamecontrollerdb.txt" : NULL;

	/* The stream needs the display, so the menu gives it up until then. */
	bool menu = SDL_WasInit(SDL_INIT_VIDEO) != 0;
	if (menu)
		video_quit();

	char w_s[16], h_s[16], fps_s[16], br_s[16];
	snprintf(w_s, sizeof(w_s), "%d", cfg->width);
	snprintf(h_s, sizeof(h_s), "%d", cfg->height);
	snprintf(fps_s, sizeof(fps_s), "%d", cfg->fps);
	snprintf(br_s, sizeof(br_s), "%d", cfg->bitrate);

	pid_t pid = fork();
	if (pid == 0) {
		const char *bin = moonlight_bin();
		char *argv[24];
		int ac = 0;
		argv[ac++] = (char *)bin;
		argv[ac++] = "stream";
		if (mconf) { argv[ac++] = "-config"; argv[ac++] = (char *)mconf; }
		argv[ac++] = "-keydir";
		argv[ac++] = keydir;
		argv[ac++] = "-platform";
		argv[ac++] = "sdl";
		if (mapping) { argv[ac++] = "-mapping"; argv[ac++] = (char *)mapping; }
		argv[ac++] = "-app";
		argv[ac++] = (char *)app;
		argv[ac++] = "-width";
		argv[ac++] = w_s;
		argv[ac++] = "-height";
		argv[ac++] = h_s;
		argv[ac++] = "-fps";
		argv[ac++] = fps_s;
		argv[ac++] = "-bitrate";
		argv[ac++] = br_s;
		argv[ac++] = (char *)host;
		argv[ac] = NULL;
		execv(bin, argv);
		_exit(127);
	}
	int rc = -1;
	if (pid > 0) {
		/* moonlight stream owns the display until it exits. This wait is
		 * the session, not a status probe, so it is not on the list timeout. */
		int st = 0;
		pid_t got;
		while ((got = waitpid(pid, &st, 0)) < 0 && errno == EINTR) {}
		if (got == pid && WIFEXITED(st) && WEXITSTATUS(st) == 0)
			rc = 0;
	}

	if (menu && !video_init())
		g_quit = 1;
	return rc;
}

static void stream_menu(const zml_config *cfg)
{
	if (cfg->server_count <= 0 || cfg->active_server < 0 || cfg->active_server >= cfg->server_count) {
		show_notice("Stream", "No server configured.", "Open Servers to add and pair a host.");
		return;
	}
	const zml_server *srv = &cfg->servers[cfg->active_server];
	draw_chrome("Loading Applications...", srv->host);
	SDL_RenderPresent(g_ren);

	static char apps[ZML_MAX_APPS][ZML_APP_MAX];
	int count = fetch_apps(srv->host, apps, ZML_MAX_APPS);
	if (count <= 0) {
		show_notice("Stream", "Could not retrieve app list.", "Make sure the host is online and paired.");
		return;
	}

	int sel = 0, top = 0;
	int vis = (SCREEN_H - HEADER_H - FOOTER_H - 16) / ROW_H;
	for (;;) {
		draw_chrome(srv->name, "A: Stream   B: Back");
		int y = HEADER_H + 8;
		for (int i = 0; i < vis && top + i < count; i++) {
			int idx = top + i;
			bool is_sel = (idx == sel);
			fill_r(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4,
			       is_sel ? COL_ACCENT : ((i & 1) ? COL_CARD : COL_BG));
			draw_txt(g_body, apps[idx], PAD_X + 12, y + 10, SCREEN_W - PAD_X * 2 - 24,
			         is_sel ? COL_TEXT_DARK : COL_TEXT, false);
			y += ROW_H;
		}
		SDL_RenderPresent(g_ren);

		ui_ev ev = wait_ev(250);
		if (ev == EV_QUIT || ev == EV_B)
			return;
		if (ev == EV_UP)   sel = (sel > 0) ? sel - 1 : count - 1;
		if (ev == EV_DOWN) sel = (sel + 1 < count) ? sel + 1 : 0;
		if (ev == EV_A) {
			int rc = launch_stream(cfg, srv->host, apps[sel]);
			if (g_quit) return;
			if (rc != 0)
				show_notice("Stream", "The stream stopped with an error.", "Make sure the host is online and paired.");
		}
		if (sel < top) top = sel;
		if (sel >= top + vis) top = sel - vis + 1;
	}
}

static void servers_menu(zml_config *cfg, const char *conf_path)
{
	int sel = cfg->active_server >= 0 ? cfg->active_server : 0;
	int top = 0;
	int vis = (SCREEN_H - HEADER_H - FOOTER_H - 16) / ROW_H;
	if (vis < 1) vis = 1;
	for (;;) {
		if (sel >= cfg->server_count) sel = cfg->server_count > 0 ? cfg->server_count - 1 : 0;
		if (sel < top) top = sel;
		if (sel >= top + vis) top = sel - vis + 1;
		if (top < 0) top = 0;
		draw_chrome("Servers", "A: Set Active   X: Add   Y: Pair   START: Delete   B: Back");
		int y = HEADER_H + 10;
		if (cfg->server_count == 0) {
			draw_txt(g_body, "No servers configured. Press X to add a host.",
			         PAD_X, y + 16, SCREEN_W - PAD_X * 2, COL_MUTED, false);
		} else {
			for (int row = 0; row < vis && top + row < cfg->server_count; row++) {
				int i = top + row;
				bool is_sel = (i == sel);
				fill_r(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4,
				       is_sel ? COL_ACCENT : ((row & 1) ? COL_CARD : COL_BG));
				char label[220];
				snprintf(label, sizeof(label), "%s (%s)", cfg->servers[i].name, cfg->servers[i].host);
				draw_txt(g_body, label, PAD_X + 12, y + 10, SCREEN_W - PAD_X * 2 - 110,
				         is_sel ? COL_TEXT_DARK : COL_TEXT, false);
				if (i == cfg->active_server) {
					draw_txt(g_small, "ACTIVE", SCREEN_W - PAD_X - 90, y + 12, 80,
					         is_sel ? COL_TEXT_DARK : COL_OK, true);
				}
				y += ROW_H;
			}
		}
		SDL_RenderPresent(g_ren);

		ui_ev ev = wait_ev(250);
		if (ev == EV_QUIT || ev == EV_B)
			return;
		if (cfg->server_count > 0 && ev == EV_UP)
			sel = (sel > 0) ? sel - 1 : cfg->server_count - 1;
		else if (cfg->server_count > 0 && ev == EV_DOWN)
			sel = (sel + 1 < cfg->server_count) ? sel + 1 : 0;
		else if (cfg->server_count > 0 && ev == EV_A) {
			cfg->active_server = sel;
			save_or_warn(conf_path, cfg);
		} else if (ev == EV_X && cfg->server_count < ZML_MAX_SERVERS) {
			char host[ZML_HOST_MAX] = {0};
			if (keyboard_prompt("Host IP or Hostname", "", host, sizeof(host))) {
				if (!zml_host_valid(host)) {
					show_notice("Invalid Host", "Use letters, digits, '.', '-', or ':'.", host);
				} else {
					char name[ZML_NAME_MAX] = {0};
					if (!keyboard_prompt("Server Name (optional)", host, name, sizeof(name)) || !name[0])
						snprintf(name, sizeof(name), "%.*s", (int)sizeof(name) - 1, host);
					int idx = cfg->server_count++;
					snprintf(cfg->servers[idx].name, ZML_NAME_MAX, "%s", name);
					snprintf(cfg->servers[idx].host, ZML_HOST_MAX, "%s", host);
					cfg->active_server = idx;
					sel = idx;
					save_or_warn(conf_path, cfg);
				}
			}
		} else if (cfg->server_count > 0 && ev == EV_Y) {
			pair_host(cfg->servers[sel].host);
		} else if (cfg->server_count > 0 && ev == EV_START) {
			for (int i = sel; i + 1 < cfg->server_count; i++)
				cfg->servers[i] = cfg->servers[i + 1];
			cfg->server_count--;
			if (cfg->server_count == 0) cfg->active_server = -1;
			else if (cfg->active_server >= cfg->server_count) cfg->active_server = cfg->server_count - 1;
			save_or_warn(conf_path, cfg);
		}
	}
}

static void settings_menu(zml_config *cfg, const char *conf_path)
{
	static const int widths[3] = {640, 1280, 1920};
	static const int heights[3] = {480, 720, 1080};
	static const int fps_vals[2] = {30, 60};
	static const int bitrates[6] = {5000, 10000, 15000, 20000, 25000, 30000};

	int res_i = (cfg->width == 1920) ? 2 : (cfg->width == 1280 ? 1 : 0);
	int fps_i = (cfg->fps == 30) ? 0 : 1;
	int br_i = 2;
	for (int i = 0; i < 6; i++) {
		if (bitrates[i] == cfg->bitrate) br_i = i;
	}
	int sel = 0;

	for (;;) {
		draw_chrome("Stream Settings", "Left/Right: Change   B: Save & Back");
		const char *labels[3] = { "Resolution", "Frame Rate", "Bitrate" };
		char vals[3][48];
		snprintf(vals[0], sizeof(vals[0]), "%dx%d", widths[res_i], heights[res_i]);
		snprintf(vals[1], sizeof(vals[1]), "%d fps", fps_vals[fps_i]);
		snprintf(vals[2], sizeof(vals[2]), "%d Mbps", bitrates[br_i] / 1000);

		int y = HEADER_H + 16;
		for (int i = 0; i < 3; i++) {
			bool is_sel = (i == sel);
			fill_r(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4,
			       is_sel ? COL_ACCENT : COL_CARD);
			draw_txt(g_body, labels[i], PAD_X + 12, y + 10, 280,
			         is_sel ? COL_TEXT_DARK : COL_TEXT, false);
			draw_txt(g_body, vals[i], SCREEN_W - PAD_X - 220, y + 10, 208,
			         is_sel ? COL_TEXT_DARK : COL_MUTED, true);
			y += ROW_H + 4;
		}
		SDL_RenderPresent(g_ren);

		ui_ev ev = wait_ev(250);
		if (ev == EV_QUIT || ev == EV_B) {
			cfg->width = widths[res_i];
			cfg->height = heights[res_i];
			cfg->fps = fps_vals[fps_i];
			cfg->bitrate = bitrates[br_i];
			save_or_warn(conf_path, cfg);
			return;
		}
		if (ev == EV_UP)   sel = (sel + 2) % 3;
		if (ev == EV_DOWN) sel = (sel + 1) % 3;
		if (ev == EV_LEFT || ev == EV_RIGHT || ev == EV_A) {
			int d = (ev == EV_LEFT) ? -1 : 1;
			if (sel == 0) res_i = (res_i + 3 + d) % 3;
			if (sel == 1) fps_i = (fps_i + 2 + d) % 2;
			if (sel == 2) br_i = (br_i + 6 + d) % 6;
		}
	}
}

int main(int argc, char **argv)
{
	signal(SIGINT, on_sig);
	signal(SIGTERM, on_sig);

	char conf_path[512];
	zml_config_path(conf_path, sizeof(conf_path));
	zml_config cfg;
	if (argc > 1 && strcmp(argv[1], "--list-servers") == 0) {
		if (zml_config_load(conf_path, &cfg) != 0) {
			fprintf(stderr, "zlyme-moonlight-ui: ui.conf is unreadable\n");
			return 1;
		}
		for (int i = 0; i < cfg.server_count; i++)
			printf("%s\t%s\n", cfg.servers[i].name, cfg.servers[i].host);
		return 0;
	}
	if (argc > 3 && strcmp(argv[1], "--add-server") == 0) {
		if (zml_config_load(conf_path, &cfg) != 0 || !zml_host_valid(argv[3]) ||
		    cfg.server_count >= ZML_MAX_SERVERS)
			return 1;
		snprintf(cfg.servers[cfg.server_count].name, ZML_NAME_MAX, "%s", argv[2]);
		snprintf(cfg.servers[cfg.server_count].host, ZML_HOST_MAX, "%s", argv[3]);
		cfg.server_count++;
		return zml_config_save(conf_path, &cfg) == 0 ? 0 : 1;
	}
	if (argc > 2 && strcmp(argv[1], "--list-apps") == 0) {
		char apps[ZML_MAX_APPS][ZML_APP_MAX];
		int n;
		if (!zml_host_valid(argv[2]))
			return 1;
		n = fetch_apps(argv[2], apps, ZML_MAX_APPS);
		if (n < 0)
			return 1;
		for (int i = 0; i < n; i++)
			printf("%s\n", apps[i]);
		return 0;
	}
	if (argc > 1 && strcmp(argv[1], "--discover") == 0) {
		const char *browse = getenv("ZLYME_AVAHI_BROWSE");
		FILE *p;
		char line[512];
		if (!browse || !browse[0])
			browse = "/usr/bin/avahi-browse";
		if (access(browse, X_OK) != 0) {
			fprintf(stderr, "discovery unavailable\n");
			return 2;
		}
		{
			char cmd[PATH_MAX];
			snprintf(cmd, sizeof(cmd), "%s -rptk _nvstream._tcp", browse);
			p = popen(cmd, "r");
		}
		if (!p)
			return 1;
		while (fgets(line, sizeof(line), p)) {
			char *save = NULL;
			char *kind = strtok_r(line, ";", &save);
			char *iface, *proto, *name, *type, *domain, *host, *addr;
			(void)iface;
			(void)proto;
			(void)type;
			(void)domain;
			(void)host;
			if (!kind || kind[0] != '=')
				continue;
			iface = strtok_r(NULL, ";", &save);
			proto = strtok_r(NULL, ";", &save);
			name = strtok_r(NULL, ";", &save);
			type = strtok_r(NULL, ";", &save);
			domain = strtok_r(NULL, ";", &save);
			host = strtok_r(NULL, ";", &save);
			addr = strtok_r(NULL, ";", &save);
			if (name && addr && zml_host_valid(addr))
				printf("%s\t%s\n", name, addr);
		}
		return pclose(p) == 0 ? 0 : 1;
	}
	if (argc > 2 && strcmp(argv[1], "--pair") == 0) {
		char keydir[PATH_MAX];
		const char *mconf = moonlight_conf();
		int pipefd[2];
		pid_t pid;
		char acc[2048];
		size_t used = 0;
		char pin[16];
		int st = 0;
		struct timespec start;
		if (!zml_host_valid(argv[2]))
			return 1;
		unlink("/tmp/zlyme-moonlight-cancel");
		unlink("/tmp/zlyme-moonlight-pin");
		moonlight_keydir(keydir, sizeof(keydir));
		if (pipe(pipefd) != 0)
			return 1;
		pid = fork();
		if (pid < 0) {
			close(pipefd[0]);
			close(pipefd[1]);
			return 1;
		}
		if (pid == 0) {
			const char *bin = moonlight_bin();
			int devnull = open("/dev/null", O_RDONLY);
			if (devnull >= 0) {
				dup2(devnull, STDIN_FILENO);
				close(devnull);
			}
			dup2(pipefd[1], STDOUT_FILENO);
			dup2(pipefd[1], STDERR_FILENO);
			close(pipefd[0]);
			close(pipefd[1]);
			{
				char *pair_argv[10];
				int ac = 0;
				pair_argv[ac++] = (char *)bin;
				pair_argv[ac++] = "pair";
				if (mconf) {
					pair_argv[ac++] = "-config";
					pair_argv[ac++] = (char *)mconf;
				}
				pair_argv[ac++] = "-keydir";
				pair_argv[ac++] = keydir;
				pair_argv[ac++] = argv[2];
				pair_argv[ac] = NULL;
				execv(bin, pair_argv);
			}
			_exit(127);
		}
		close(pipefd[1]);
		fcntl(pipefd[0], F_SETFL, O_NONBLOCK);
		acc[0] = '\0';
		pin[0] = '\0';
		clock_gettime(CLOCK_MONOTONIC, &start);
		for (;;) {
			char chunk[256];
			ssize_t n = read(pipefd[0], chunk, sizeof(chunk) - 1);
			struct timespec now;
			long elapsed;
			if (n > 0) {
				chunk[n] = '\0';
				if (used + (size_t)n < sizeof(acc)) {
					memcpy(acc + used, chunk, (size_t)n + 1);
					used += (size_t)n;
				}
				if (!pin[0] && zml_parse_pin_line(acc, pin, sizeof(pin))) {
					const char *pin_file = getenv("ZLYME_MOONLIGHT_PIN_FILE");
					if (!pin_file || !pin_file[0])
						pin_file = "/tmp/zlyme-moonlight-pin";
					printf("pin=%s\n", pin);
					fflush(stdout);
					if (pin_file && pin_file[0]) {
						FILE *pf = fopen(pin_file, "w");
						if (pf) {
							fprintf(pf, "%s\n", pin);
							fclose(pf);
						}
					}
				}
			}
			if (waitpid(pid, &st, WNOHANG) == pid) {
				for (;;) {
					n = read(pipefd[0], chunk, sizeof(chunk) - 1);
					if (n <= 0)
						break;
					chunk[n] = '\0';
					if (used + (size_t)n < sizeof(acc)) {
						memcpy(acc + used, chunk, (size_t)n + 1);
						used += (size_t)n;
					}
				}
				if (!pin[0] && zml_parse_pin_line(acc, pin, sizeof(pin))) {
					printf("pin=%s\n", pin);
					fflush(stdout);
				}
				break;
			}
			clock_gettime(CLOCK_MONOTONIC, &now);
			elapsed = (long)(now.tv_sec - start.tv_sec) * 1000L +
			          (long)(now.tv_nsec - start.tv_nsec) / 1000000L;
			{
				const char *cancel = getenv("ZLYME_MOONLIGHT_CANCEL_FILE");
				if (!cancel || !cancel[0])
					cancel = "/tmp/zlyme-moonlight-cancel";
				if (access(cancel, F_OK) == 0 || elapsed >= 30000) {
					kill(pid, SIGTERM);
					zml_reap_child(pid, 500, &st);
					close(pipefd[0]);
					puts(access(cancel, F_OK) == 0 ? "result=cancelled" : "result=timeout");
					return 1;
				}
			}
			usleep(50000);
		}
		close(pipefd[0]);
		if (WIFEXITED(st) && WEXITSTATUS(st) == 0 && strstr(acc, "Failed") == NULL) {
			puts("result=ok");
			return 0;
		}
		puts("result=failed");
		return 1;
	}
	if (argc > 3 && strcmp(argv[1], "--stream") == 0) {
		if (zml_config_load(conf_path, &cfg) != 0 || !zml_host_valid(argv[2]) || !argv[3][0])
			return 1;
		return launch_stream(&cfg, argv[2], argv[3]) == 0 ? 0 : 1;
	}
	if (argc > 2 && strcmp(argv[1], "--select-server") == 0) {
		if (zml_config_load(conf_path, &cfg) != 0 || !zml_host_valid(argv[2]))
			return 1;
		for (int i = 0; i < cfg.server_count; i++) {
			if (strcmp(cfg.servers[i].host, argv[2]) == 0) {
				cfg.active_server = i;
				return zml_config_save(conf_path, &cfg) == 0 ? 0 : 1;
			}
		}
		return 1;
	}
	if (argc > 2 && strcmp(argv[1], "--forget-server") == 0) {
		int i, found = -1;
		if (zml_config_load(conf_path, &cfg) != 0 || !zml_host_valid(argv[2]))
			return 1;
		for (i = 0; i < cfg.server_count; i++) {
			if (strcmp(cfg.servers[i].host, argv[2]) == 0)
				found = i;
		}
		if (found < 0)
			return 1;
		for (i = found; i + 1 < cfg.server_count; i++)
			cfg.servers[i] = cfg.servers[i + 1];
		cfg.server_count--;
		if (cfg.active_server == found)
			cfg.active_server = cfg.server_count > 0 ? 0 : -1;
		else if (cfg.active_server > found)
			cfg.active_server--;
		return zml_config_save(conf_path, &cfg) == 0 ? 0 : 1;
	}
	if (argc > 1 && strcmp(argv[1], "--get-settings") == 0) {
		if (zml_config_load(conf_path, &cfg) != 0)
			return 1;
		printf("width=%d\nheight=%d\nfps=%d\nbitrate=%d\nactive=%d\n",
		       cfg.width, cfg.height, cfg.fps, cfg.bitrate, cfg.active_server);
		return 0;
	}
	if (argc > 5 && strcmp(argv[1], "--set-settings") == 0) {
		int width = atoi(argv[2]);
		int height = atoi(argv[3]);
		int fps = atoi(argv[4]);
		int bitrate = atoi(argv[5]);
		if (zml_config_load(conf_path, &cfg) != 0)
			return 1;
		if (!((width == 640 && height == 480) || (width == 1280 && height == 720) ||
		      (width == 1920 && height == 1080)))
			return 1;
		if (fps != 30 && fps != 60)
			return 1;
		if (bitrate < 5000 || bitrate > 30000)
			return 1;
		cfg.width = width;
		cfg.height = height;
		cfg.fps = fps;
		cfg.bitrate = bitrate;
		return zml_config_save(conf_path, &cfg) == 0 ? 0 : 1;
	}
	zml_config_load(conf_path, &cfg);

	if (!video_init()) {
		fprintf(stderr, "zlyme-moonlight-ui: failed to initialize SDL2 video/font\n");
		return 1;
	}

	const char *menu[4] = { "Stream", "Servers", "Settings", "Quit" };
	int sel = 0;

	while (!g_quit) {
		char sub[320];
		if (cfg.active_server >= 0 && cfg.active_server < cfg.server_count) {
			snprintf(sub, sizeof(sub), "Active host: %s (%s)  |  %dx%d@%d %dMbps",
			         cfg.servers[cfg.active_server].name,
			         cfg.servers[cfg.active_server].host,
			         cfg.width, cfg.height, cfg.fps, cfg.bitrate / 1000);
		} else {
			snprintf(sub, sizeof(sub), "No active host configured  |  %dx%d@%d %dMbps",
			         cfg.width, cfg.height, cfg.fps, cfg.bitrate / 1000);
		}

		draw_chrome("Moonlight", "A: Open   B: Quit");
		draw_txt(g_small, sub, PAD_X, HEADER_H + 12, SCREEN_W - PAD_X * 2, COL_MUTED, false);

		int y = HEADER_H + 44;
		for (int i = 0; i < 4; i++) {
			bool is_sel = (i == sel);
			fill_r(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4,
			       is_sel ? COL_ACCENT : COL_CARD);
			draw_txt(g_body, menu[i], PAD_X + 14, y + 10, SCREEN_W - PAD_X * 2 - 28,
			         is_sel ? COL_TEXT_DARK : COL_TEXT, false);
			y += ROW_H + 4;
		}
		SDL_RenderPresent(g_ren);

		ui_ev ev = wait_ev(250);
		if (ev == EV_QUIT || ev == EV_B)
			break;
		if (ev == EV_UP)   sel = (sel + 3) % 4;
		if (ev == EV_DOWN) sel = (sel + 1) % 4;
		if (ev == EV_A) {
			if (sel == 0) stream_menu(&cfg);
			else if (sel == 1) servers_menu(&cfg, conf_path);
			else if (sel == 2) settings_menu(&cfg, conf_path);
			else break;
		}
	}

	video_quit();
	return 0;
}
