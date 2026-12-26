/* SPDX-License-Identifier: MIT
 *
 * ZcrapeGoat standalone SDL2/SDL2_ttf/SDL2_image UI implementation.
 * Self-contained presentation boundary with zero Apostrophe or NextUI runtime
 * dependencies.
 */

#include "zg_ui.h"

#include <ctype.h>
#include <dirent.h>
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

#include <SDL2/SDL_image.h>
#include <SDL2/SDL_ttf.h>

#define SCREEN_W 640
#define SCREEN_H 480
#define HEADER_H 46
#define FOOTER_H 42
#define ROW_H    44
#define PAD_X    18
#define MAX_PADS 8

#define COL_BG        ((SDL_Color){0x1a, 0x1b, 0x26, 0xff})
#define COL_SURFACE   ((SDL_Color){0x24, 0x28, 0x3b, 0xff})
#define COL_CARD      ((SDL_Color){0x1f, 0x23, 0x35, 0xff})
#define COL_ACCENT    ((SDL_Color){0x7a, 0xa2, 0xf7, 0xff})
#define COL_BORDER    ((SDL_Color){0x41, 0x48, 0x68, 0xff})
#define COL_TEXT      ((SDL_Color){0xc0, 0xca, 0xf5, 0xff})
#define COL_TEXT_DARK ((SDL_Color){0x15, 0x16, 0x1e, 0xff})
#define COL_MUTED     ((SDL_Color){0x9a, 0xa5, 0xce, 0xff})
#define COL_OK        ((SDL_Color){0x9e, 0xce, 0x6a, 0xff})
#define COL_WARN      ((SDL_Color){0xe0, 0xaf, 0x68, 0xff})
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
	EV_L1,
	EV_R1,
	EV_START,
	EV_SELECT,
	EV_REDRAW,
	EV_QUIT
} zg_ev;

static SDL_Window *g_win = NULL;
static SDL_Renderer *g_ren = NULL;
static TTF_Font *g_font_title = NULL;
static TTF_Font *g_font_body = NULL;
static TTF_Font *g_font_small = NULL;
static SDL_GameController *g_pads[MAX_PADS];
static int g_pad_count = 0;
static volatile sig_atomic_t g_sig_quit = 0;
static int g_bat_pct = -1;
static uint32_t g_bat_at = 0;

static void on_signal(int sig)
{
	(void)sig;
	g_sig_quit = 1;
}

static const char *resolve_font_path(const char *override_path)
{
	static const char *candidates[] = {
		"/usr/share/zlyme/ui/AtkinsonHyperlegible-Regular.ttf",
		"/usr/share/zlyme/ui/DejaVuSans.ttf",
		"/usr/share/fonts/TTF/DejaVuSans.ttf",
		"/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
		"./font.ttf",
		NULL
	};
	const char *env = getenv("ZLYME_ZCRAPEGOAT_FONT");
	if (env && env[0] && access(env, R_OK) == 0)
		return env;
	if (override_path && override_path[0] && access(override_path, R_OK) == 0)
		return override_path;
	for (int i = 0; candidates[i]; i++) {
		if (access(candidates[i], R_OK) == 0)
			return candidates[i];
	}
	return NULL;
}

static int read_battery(void)
{
	uint32_t now = SDL_GetTicks();
	if (g_bat_pct >= 0 && now - g_bat_at < 15000)
		return g_bat_pct;
	g_bat_at = now;
	DIR *d = opendir("/sys/class/power_supply");
	if (!d)
		return g_bat_pct;
	struct dirent *de;
	while ((de = readdir(d)) != NULL) {
		if (de->d_name[0] == '.')
			continue;
		char p[320], buf[32] = {0};
		snprintf(p, sizeof(p), "/sys/class/power_supply/%s/type", de->d_name);
		FILE *f = fopen(p, "r");
		if (!f)
			continue;
		bool is_bat = (fgets(buf, sizeof(buf), f) && strncmp(buf, "Battery", 7) == 0);
		fclose(f);
		if (!is_bat)
			continue;
		snprintf(p, sizeof(p), "/sys/class/power_supply/%s/capacity", de->d_name);
		f = fopen(p, "r");
		if (f) {
			int v = -1;
			if (fscanf(f, "%d", &v) == 1 && v >= 0 && v <= 100)
				g_bat_pct = v;
			fclose(f);
			break;
		}
	}
	closedir(d);
	return g_bat_pct;
}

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
	if (gc)
		g_pads[g_pad_count++] = gc;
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

int ap_init(const ap_config *cfg)
{
	signal(SIGINT, on_signal);
	signal(SIGTERM, on_signal);
	g_sig_quit = 0;

	if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_TIMER | SDL_INIT_GAMECONTROLLER | SDL_INIT_JOYSTICK) < 0) {
		fprintf(stderr, "zcrapegoat: SDL_Init failed: %s\n", SDL_GetError());
		return AP_ERROR;
	}
	if (TTF_Init() < 0) {
		fprintf(stderr, "zcrapegoat: TTF_Init failed: %s\n", TTF_GetError());
		SDL_Quit();
		return AP_ERROR;
	}
	IMG_Init(IMG_INIT_PNG | IMG_INIT_JPG);

	const char *title = (cfg && cfg->window_title) ? cfg->window_title : "ZcrapeGoat";
	g_win = SDL_CreateWindow(title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
	                         SCREEN_W, SCREEN_H, SDL_WINDOW_SHOWN);
	if (!g_win) {
		fprintf(stderr, "zcrapegoat: SDL_CreateWindow failed: %s\n", SDL_GetError());
		ap_quit();
		return AP_ERROR;
	}
	g_ren = SDL_CreateRenderer(g_win, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
	if (!g_ren)
		g_ren = SDL_CreateRenderer(g_win, -1, SDL_RENDERER_SOFTWARE);
	if (!g_ren) {
		fprintf(stderr, "zcrapegoat: SDL_CreateRenderer failed: %s\n", SDL_GetError());
		ap_quit();
		return AP_ERROR;
	}
	SDL_RenderSetLogicalSize(g_ren, SCREEN_W, SCREEN_H);
	SDL_SetRenderDrawBlendMode(g_ren, SDL_BLENDMODE_BLEND);

	const char *fp = resolve_font_path(cfg ? cfg->font_path : NULL);
	if (fp) {
		g_font_title = TTF_OpenFont(fp, 22);
		g_font_body = TTF_OpenFont(fp, 17);
		g_font_small = TTF_OpenFont(fp, 13);
	}
	if (!g_font_body) {
		fprintf(stderr, "zcrapegoat: no usable font found\n");
		ap_quit();
		return AP_ERROR;
	}

	g_pad_count = 0;
	int n = SDL_NumJoysticks();
	for (int i = 0; i < n && g_pad_count < MAX_PADS; i++)
		add_pad(i);
	return AP_OK;
}

void ap_quit(void)
{
	for (int i = 0; i < g_pad_count; i++) {
		if (g_pads[i])
			SDL_GameControllerClose(g_pads[i]);
		g_pads[i] = NULL;
	}
	g_pad_count = 0;
	if (g_font_title) { TTF_CloseFont(g_font_title); g_font_title = NULL; }
	if (g_font_body)  { TTF_CloseFont(g_font_body);  g_font_body = NULL; }
	if (g_font_small) { TTF_CloseFont(g_font_small); g_font_small = NULL; }
	if (g_ren)        { SDL_DestroyRenderer(g_ren);  g_ren = NULL; }
	if (g_win)        { SDL_DestroyWindow(g_win);    g_win = NULL; }
	IMG_Quit();
	if (TTF_WasInit()) TTF_Quit();
	SDL_Quit();
}

int ap_get_screen_width(void)  { return SCREEN_W; }
int ap_get_screen_height(void) { return SCREEN_H; }
int ap_scale(int px)           { return px; }

static void set_color(SDL_Color c)
{
	SDL_SetRenderDrawColor(g_ren, c.r, c.g, c.b, c.a);
}

static void fill_rect(int x, int y, int w, int h, SDL_Color c)
{
	if (w <= 0 || h <= 0)
		return;
	set_color(c);
	SDL_Rect r = {x, y, w, h};
	SDL_RenderFillRect(g_ren, &r);
}

static void stroke_rect(int x, int y, int w, int h, SDL_Color c)
{
	if (w <= 0 || h <= 0)
		return;
	set_color(c);
	SDL_Rect r = {x, y, w, h};
	SDL_RenderDrawRect(g_ren, &r);
}

static void draw_text_clipped(TTF_Font *font, const char *text, int x, int y, int max_w,
                              SDL_Color c, bool align_right)
{
	if (!font || !text || !text[0] || max_w <= 4)
		return;
	char buf[512];
	snprintf(buf, sizeof(buf), "%s", text);
	int w = 0, h = 0;
	TTF_SizeUTF8(font, buf, &w, &h);
	if (w > max_w) {
		size_t len = strlen(buf);
		while (len > 1) {
			len--;
			while (len > 0 && (((unsigned char)buf[len]) & 0xc0u) == 0x80u)
				len--;
			char tmp[512];
			if (len + 4 >= sizeof(tmp))
				continue;
			memcpy(tmp, buf, len);
			memcpy(tmp + len, "...", 4);
			TTF_SizeUTF8(font, tmp, &w, &h);
			if (w <= max_w) {
				snprintf(buf, sizeof(buf), "%s", tmp);
				break;
			}
		}
	}
	SDL_Surface *surf = TTF_RenderUTF8_Blended(font, buf, c);
	if (!surf)
		return;
	SDL_Texture *tex = SDL_CreateTextureFromSurface(g_ren, surf);
	if (tex) {
		int draw_x = align_right ? (x + max_w - surf->w) : x;
		if (draw_x < x)
			draw_x = x;
		SDL_Rect dst = {draw_x, y, surf->w, surf->h};
		SDL_RenderCopy(g_ren, tex, NULL, &dst);
		SDL_DestroyTexture(tex);
	}
	SDL_FreeSurface(surf);
}

static const char *button_name(ap_button b)
{
	switch (b) {
	case AP_BTN_A:      return "A";
	case AP_BTN_B:      return "B";
	case AP_BTN_X:      return "X";
	case AP_BTN_Y:      return "Y";
	case AP_BTN_L1:     return "L1";
	case AP_BTN_R1:     return "R1";
	case AP_BTN_START:  return "START";
	case AP_BTN_SELECT: return "SELECT";
	default:            return "";
	}
}

static bool ev_matches_button(zg_ev ev, ap_button b)
{
	switch (b) {
	case AP_BTN_A:      return ev == EV_A;
	case AP_BTN_B:      return ev == EV_B;
	case AP_BTN_X:      return ev == EV_X;
	case AP_BTN_Y:      return ev == EV_Y;
	case AP_BTN_L1:     return ev == EV_L1;
	case AP_BTN_R1:     return ev == EV_R1;
	case AP_BTN_START:  return ev == EV_START;
	case AP_BTN_SELECT: return ev == EV_SELECT;
	default:            return false;
	}
}

static void draw_header(const char *title, const ap_status_bar_opts *sb)
{
	fill_rect(0, 0, SCREEN_W, HEADER_H, COL_CARD);
	fill_rect(0, HEADER_H - 1, SCREEN_W, 1, COL_BORDER);

	int status_w = 0;
	if (sb && (sb->show_battery || sb->show_clock == AP_CLOCK_SHOW)) {
		char st[64] = {0};
		int bat = sb->show_battery ? read_battery() : -1;
		if (sb->show_clock == AP_CLOCK_SHOW) {
			time_t now = time(NULL);
			struct tm tm_now;
			localtime_r(&now, &tm_now);
			if (bat >= 0)
				snprintf(st, sizeof(st), "%02d:%02d  %d%%", tm_now.tm_hour, tm_now.tm_min, bat);
			else
				snprintf(st, sizeof(st), "%02d:%02d", tm_now.tm_hour, tm_now.tm_min);
		} else if (bat >= 0) {
			snprintf(st, sizeof(st), "%d%%", bat);
		}
		if (st[0]) {
			int w = 0, h = 0;
			TTF_SizeUTF8(g_font_small, st, &w, &h);
			status_w = w + 16;
			draw_text_clipped(g_font_small, st, SCREEN_W - PAD_X - w, (HEADER_H - h) / 2,
			                  w + 4, COL_MUTED, true);
		}
	}

	if (title && title[0]) {
		int h = TTF_FontHeight(g_font_title);
		draw_text_clipped(g_font_title, title, PAD_X, (HEADER_H - h) / 2,
		                  SCREEN_W - PAD_X * 2 - status_w, COL_TEXT, false);
	}
}

static void draw_footer(const ap_footer_item *footer, int count, const char *help_text)
{
	int y0 = SCREEN_H - FOOTER_H;
	fill_rect(0, y0, SCREEN_W, FOOTER_H, COL_CARD);
	fill_rect(0, y0, SCREEN_W, 1, COL_BORDER);

	if (help_text && help_text[0]) {
		int hh = TTF_FontHeight(g_font_small);
		draw_text_clipped(g_font_small, help_text, PAD_X, y0 + (FOOTER_H - hh) / 2,
		                  250, COL_MUTED, false);
	}

	if (!footer || count <= 0)
		return;

	int x = SCREEN_W - PAD_X;
	for (int i = count - 1; i >= 0; i--) {
		const char *bn = button_name(footer[i].button);
		const char *lb = footer[i].label ? footer[i].label : "";
		int bw = 0, bh = 0, lw = 0, lh = 0;
		TTF_SizeUTF8(g_font_small, bn, &bw, &bh);
		TTF_SizeUTF8(g_font_small, lb, &lw, &lh);
		int pill_w = bw + 14;
		if (pill_w < 24)
			pill_w = 24;
		int pill_h = 22;
		int item_w = pill_w + 6 + lw;
		x -= item_w;
		if (x < PAD_X)
			break;
		SDL_Color bg = footer[i].is_confirm ? COL_ACCENT : COL_SURFACE;
		SDL_Color fg = footer[i].is_confirm ? COL_TEXT_DARK : COL_TEXT;
		fill_rect(x, y0 + (FOOTER_H - pill_h) / 2, pill_w, pill_h, bg);
		draw_text_clipped(g_font_small, bn, x + (pill_w - bw) / 2,
		                  y0 + (FOOTER_H - bh) / 2, pill_w, fg, false);
		draw_text_clipped(g_font_small, lb, x + pill_w + 6,
		                  y0 + (FOOTER_H - lh) / 2, lw + 4, COL_MUTED, false);
		x -= 14;
	}
}

static zg_ev translate_sdl_event(const SDL_Event *e)
{
	switch (e->type) {
	case SDL_QUIT:
		return EV_QUIT;
	case SDL_USEREVENT:
		return EV_REDRAW;
	case SDL_KEYDOWN:
		switch (e->key.keysym.sym) {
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
		case SDLK_q:         return EV_L1;
		case SDLK_e:         return EV_R1;
		case SDLK_SPACE:     return EV_START;
		case SDLK_TAB:       return EV_SELECT;
		default:             return EV_NONE;
		}
	case SDL_CONTROLLERBUTTONDOWN:
		switch (e->cbutton.button) {
		case SDL_CONTROLLER_BUTTON_DPAD_UP:       return EV_UP;
		case SDL_CONTROLLER_BUTTON_DPAD_DOWN:     return EV_DOWN;
		case SDL_CONTROLLER_BUTTON_DPAD_LEFT:     return EV_LEFT;
		case SDL_CONTROLLER_BUTTON_DPAD_RIGHT:    return EV_RIGHT;
		case SDL_CONTROLLER_BUTTON_A:             return EV_A;
		case SDL_CONTROLLER_BUTTON_B:             return EV_B;
		case SDL_CONTROLLER_BUTTON_X:             return EV_X;
		case SDL_CONTROLLER_BUTTON_Y:             return EV_Y;
		case SDL_CONTROLLER_BUTTON_LEFTSHOULDER:  return EV_L1;
		case SDL_CONTROLLER_BUTTON_RIGHTSHOULDER: return EV_R1;
		case SDL_CONTROLLER_BUTTON_START:         return EV_START;
		case SDL_CONTROLLER_BUTTON_BACK:          return EV_SELECT;
		default:                                  return EV_NONE;
		}
	case SDL_CONTROLLERDEVICEADDED:
		add_pad(e->cdevice.which);
		return EV_NONE;
	case SDL_CONTROLLERDEVICEREMOVED:
		remove_pad(e->cdevice.which);
		return EV_NONE;
	default:
		return EV_NONE;
	}
}

static zg_ev wait_event(int timeout_ms)
{
	if (g_sig_quit)
		return EV_QUIT;
	SDL_Event e;
	if (SDL_WaitEventTimeout(&e, timeout_ms)) {
		if (g_sig_quit)
			return EV_QUIT;
		return translate_sdl_event(&e);
	}
	return g_sig_quit ? EV_QUIT : EV_NONE;
}

static int draw_wrapped_lines(TTF_Font *font, const char *text, int x, int y,
                              int max_w, int max_h, SDL_Color c, bool centered)
{
	if (!font || !text || !text[0])
		return y;
	int line_h = TTF_FontLineSkip(font) + 2;
	int cur_y = y;
	const char *p = text;

	while (*p && cur_y + line_h <= y + max_h) {
		const char *nl = strchr(p, '\n');
		size_t seg_len = nl ? (size_t)(nl - p) : strlen(p);
		if (seg_len == 0) {
			cur_y += line_h / 2;
			p = nl ? nl + 1 : p;
			continue;
		}
		char line[512];
		size_t copy_len = seg_len < sizeof(line) - 1 ? seg_len : sizeof(line) - 1;
		memcpy(line, p, copy_len);
		line[copy_len] = '\0';

		char *pos = line;
		while (*pos && cur_y + line_h <= y + max_h) {
			int w = 0, h = 0;
			TTF_SizeUTF8(font, pos, &w, &h);
			if (w <= max_w) {
				int dx = centered ? x + (max_w - w) / 2 : x;
				draw_text_clipped(font, pos, dx, cur_y, max_w, c, false);
				cur_y += line_h;
				break;
			}
			size_t n = strlen(pos);
			size_t split = n;
			while (split > 1) {
				split--;
				while (split > 0 && (((unsigned char)pos[split]) & 0xc0u) == 0x80u)
					split--;
				char saved = pos[split];
				pos[split] = '\0';
				TTF_SizeUTF8(font, pos, &w, &h);
				pos[split] = saved;
				if (w <= max_w) {
					size_t sp = split;
					while (sp > 0 && pos[sp] != ' ')
						sp--;
					if (sp > 0)
						split = sp;
					break;
				}
			}
			char saved = pos[split];
			pos[split] = '\0';
			TTF_SizeUTF8(font, pos, &w, &h);
			int dx = centered ? x + (max_w - w) / 2 : x;
			draw_text_clipped(font, pos, dx, cur_y, max_w, c, false);
			pos[split] = saved;
			pos += split;
			while (*pos == ' ')
				pos++;
			cur_y += line_h;
		}
		p = nl ? nl + 1 : p + seg_len;
	}
	return cur_y;
}

ap_list_opts ap_list_default_opts(const char *title, ap_list_item *items, int count)
{
	ap_list_opts o;
	memset(&o, 0, sizeof(o));
	o.title = title;
	o.items = items;
	o.item_count = count;
	return o;
}

ap_file_picker_opts ap_file_picker_default_opts(const char *title)
{
	ap_file_picker_opts o;
	memset(&o, 0, sizeof(o));
	o.title = title ? title : "Select Directory";
	o.mode = AP_FILE_PICKER_DIRS;
	return o;
}

int ap_confirmation(const ap_message_opts *opts, ap_confirm_result *result)
{
	if (result)
		result->confirmed = false;
	if (!opts)
		return AP_CANCELLED;

	bool has_a = false;
	for (int i = 0; i < opts->footer_count; i++) {
		if (opts->footer[i].button == AP_BTN_A)
			has_a = true;
	}

	for (;;) {
		set_color(COL_BG);
		SDL_RenderClear(g_ren);

		int box_w = 540, box_h = 260;
		int bx = (SCREEN_W - box_w) / 2;
		int by = (SCREEN_H - FOOTER_H - box_h) / 2;
		fill_rect(bx, by, box_w, box_h, COL_CARD);
		stroke_rect(bx, by, box_w, box_h, COL_BORDER);
		draw_wrapped_lines(g_font_body, opts->message ? opts->message : "",
		                   bx + 24, by + 24, box_w - 48, box_h - 48, COL_TEXT, true);
		draw_footer(opts->footer, opts->footer_count, NULL);
		SDL_RenderPresent(g_ren);

		zg_ev ev = wait_event(200);
		if (ev == EV_QUIT || ev == EV_B) {
			if (result) result->confirmed = false;
			return AP_CANCELLED;
		}
		if (ev == EV_A && (has_a || opts->footer_count == 0)) {
			if (result) result->confirmed = true;
			return AP_OK;
		}
	}
}

int ap_list(const ap_list_opts *opts, ap_list_result *result)
{
	memset(result, 0, sizeof(*result));
	result->selected_index = -1;
	if (!opts)
		return AP_CANCELLED;

	int count = opts->item_count;
	int sel = (count > 0) ? opts->initial_index : -1;
	if (sel >= count) sel = count - 1;
	if (sel < 0 && count > 0) sel = 0;

	int visible_rows = (SCREEN_H - HEADER_H - FOOTER_H - 16) / ROW_H;
	if (visible_rows < 1) visible_rows = 1;
	int top = opts->visible_start_index;
	if (top < 0) top = 0;
	if (sel >= 0 && sel < top) top = sel;
	if (sel >= top + visible_rows) top = sel - visible_rows + 1;
	bool reordering = false;

	for (;;) {
		set_color(COL_BG);
		SDL_RenderClear(g_ren);
		draw_header(opts->title, opts->status_bar);

		int y = HEADER_H + 8;
		if (count <= 0) {
			draw_text_clipped(g_font_body, "(empty)", PAD_X, y + 12,
			                  SCREEN_W - PAD_X * 2, COL_MUTED, false);
		} else {
			for (int i = 0; i < visible_rows && top + i < count; i++) {
				int idx = top + i;
				bool is_sel = (idx == sel);
				SDL_Color row_bg = is_sel ? (reordering ? COL_WARN : COL_ACCENT)
				                          : ((i & 1) ? COL_CARD : COL_BG);
				SDL_Color fg = is_sel ? COL_TEXT_DARK : COL_TEXT;
				SDL_Color sub_fg = is_sel ? COL_TEXT_DARK : COL_MUTED;
				fill_rect(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4, row_bg);

				int trail_w = 0;
				if (opts->items[idx].trailing_text && opts->items[idx].trailing_text[0]) {
					int th = 0;
					TTF_SizeUTF8(g_font_small, opts->items[idx].trailing_text, &trail_w, &th);
					if (trail_w > 180) trail_w = 180;
					draw_text_clipped(g_font_small, opts->items[idx].trailing_text,
					                  SCREEN_W - PAD_X - 12 - trail_w,
					                  y + (ROW_H - 4 - th) / 2, trail_w, sub_fg, true);
					trail_w += 18;
				}
				int lh = TTF_FontHeight(g_font_body);
				draw_text_clipped(g_font_body,
				                  opts->items[idx].label ? opts->items[idx].label : "",
				                  PAD_X + 12, y + (ROW_H - 4 - lh) / 2,
				                  SCREEN_W - PAD_X * 2 - 24 - trail_w, fg, false);
				y += ROW_H;
			}
		}

		const char *help = (sel >= 0 && sel < count && opts->items[sel].help_text)
			? opts->items[sel].help_text : opts->help_text;
		if (reordering)
			help = "Move with Up/Down; press X to place";
		draw_footer(opts->footer, opts->footer_count, help);
		SDL_RenderPresent(g_ren);

		zg_ev ev = wait_event(250);
		if (ev == EV_NONE || ev == EV_REDRAW)
			continue;
		if (ev == EV_QUIT)
			return AP_CANCELLED;
		if (ev == EV_B) {
			if (reordering) {
				reordering = false;
				continue;
			}
			result->selected_index = sel;
			result->visible_start_index = top;
			result->items = opts->items;
			result->item_count = count;
			return AP_CANCELLED;
		}
		if (count > 0 && ev == EV_UP) {
			if (reordering && sel > 0) {
				ap_list_item tmp = opts->items[sel - 1];
				opts->items[sel - 1] = opts->items[sel];
				opts->items[sel] = tmp;
				sel--;
			} else if (!reordering) {
				sel = (sel > 0) ? sel - 1 : count - 1;
			}
		} else if (count > 0 && ev == EV_DOWN) {
			if (reordering && sel + 1 < count) {
				ap_list_item tmp = opts->items[sel + 1];
				opts->items[sel + 1] = opts->items[sel];
				opts->items[sel] = tmp;
				sel++;
			} else if (!reordering) {
				sel = (sel + 1 < count) ? sel + 1 : 0;
			}
		} else if (count > 0 && ev == EV_L1 && !reordering) {
			sel -= visible_rows;
			if (sel < 0) sel = 0;
		} else if (count > 0 && ev == EV_R1 && !reordering) {
			sel += visible_rows;
			if (sel >= count) sel = count - 1;
		} else if (opts->reorder_button != AP_BTN_NONE && ev_matches_button(ev, opts->reorder_button)) {
			if (count > 1)
				reordering = !reordering;
		} else if (opts->action_button != AP_BTN_NONE && ev_matches_button(ev, opts->action_button)) {
			result->selected_index = sel;
			result->visible_start_index = top;
			result->action = AP_ACTION_TRIGGERED;
			result->items = opts->items;
			result->item_count = count;
			return AP_OK;
		} else if (opts->secondary_action_button != AP_BTN_NONE &&
		           ev_matches_button(ev, opts->secondary_action_button)) {
			result->selected_index = sel;
			result->visible_start_index = top;
			result->action = AP_ACTION_SECONDARY_TRIGGERED;
			result->items = opts->items;
			result->item_count = count;
			return AP_OK;
		} else if (opts->tertiary_action_button != AP_BTN_NONE &&
		           ev_matches_button(ev, opts->tertiary_action_button)) {
			result->selected_index = sel;
			result->visible_start_index = top;
			result->action = AP_ACTION_TERTIARY_TRIGGERED;
			result->items = opts->items;
			result->item_count = count;
			return AP_OK;
		} else if (ev == EV_A && !reordering && count > 0) {
			result->selected_index = sel;
			result->visible_start_index = top;
			result->action = AP_ACTION_SELECTED;
			result->items = opts->items;
			result->item_count = count;
			return AP_OK;
		}

		if (sel >= 0) {
			if (sel < top) top = sel;
			if (sel >= top + visible_rows) top = sel - visible_rows + 1;
		}
	}
}

int ap_options_list(const ap_options_list_opts *opts, ap_options_list_result *result)
{
	memset(result, 0, sizeof(*result));
	if (!opts || opts->item_count <= 0)
		return AP_CANCELLED;

	int count = opts->item_count;
	int sel = 0;
	int visible_rows = (SCREEN_H - HEADER_H - FOOTER_H - 16) / ROW_H;
	int top = 0;

	for (;;) {
		set_color(COL_BG);
		SDL_RenderClear(g_ren);
		draw_header(opts->title, opts->status_bar);

		int y = HEADER_H + 8;
		for (int i = 0; i < visible_rows && top + i < count; i++) {
			int idx = top + i;
			ap_options_item *it = &opts->items[idx];
			bool is_sel = (idx == sel);
			SDL_Color bg = is_sel ? COL_ACCENT : ((i & 1) ? COL_CARD : COL_BG);
			SDL_Color fg = is_sel ? COL_TEXT_DARK : COL_TEXT;
			SDL_Color val_fg = is_sel ? COL_TEXT_DARK : COL_MUTED;
			fill_rect(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4, bg);

			const char *val = "";
			if (it->options && it->option_count > 0) {
				int oi = it->selected_option;
				if (oi < 0 || oi >= it->option_count) oi = 0;
				val = it->options[oi].label ? it->options[oi].label : "";
			}
			char val_buf[160];
			if (it->type == AP_OPT_STANDARD && it->option_count > 1)
				snprintf(val_buf, sizeof(val_buf), "< %s >", val);
			else
				snprintf(val_buf, sizeof(val_buf), "%s", val);

			int lh = TTF_FontHeight(g_font_body);
			draw_text_clipped(g_font_body, it->label ? it->label : "",
			                  PAD_X + 12, y + (ROW_H - 4 - lh) / 2, 330, fg, false);
			draw_text_clipped(g_font_small, val_buf,
			                  SCREEN_W - PAD_X - 240, y + (ROW_H - 4 - TTF_FontHeight(g_font_small)) / 2,
			                  228, val_fg, true);
			y += ROW_H;
		}

		draw_footer(opts->footer, opts->footer_count, NULL);
		SDL_RenderPresent(g_ren);

		zg_ev ev = wait_event(250);
		if (ev == EV_NONE || ev == EV_REDRAW)
			continue;
		if (ev == EV_QUIT || ev == EV_B)
			return AP_CANCELLED;
		if (ev == EV_UP) {
			sel = (sel > 0) ? sel - 1 : count - 1;
		} else if (ev == EV_DOWN) {
			sel = (sel + 1 < count) ? sel + 1 : 0;
		} else if (ev == EV_LEFT || ev == EV_RIGHT) {
			ap_options_item *it = &opts->items[sel];
			if (it->type == AP_OPT_STANDARD && it->option_count > 1) {
				if (ev == EV_LEFT)
					it->selected_option = (it->selected_option > 0) ? it->selected_option - 1 : it->option_count - 1;
				else
					it->selected_option = (it->selected_option + 1) % it->option_count;
			}
		} else if (opts->confirm_button != AP_BTN_NONE && ev_matches_button(ev, opts->confirm_button)) {
			result->action = AP_ACTION_CONFIRMED;
			result->focused_index = sel;
			result->items = opts->items;
			result->item_count = count;
			return AP_OK;
		} else if (ev == EV_A) {
			ap_options_item *it = &opts->items[sel];
			if (it->type == AP_OPT_CLICKABLE) {
				result->action = AP_ACTION_SELECTED;
				result->focused_index = sel;
				result->items = opts->items;
				result->item_count = count;
				return AP_OK;
			} else if (it->option_count > 1) {
				it->selected_option = (it->selected_option + 1) % it->option_count;
			}
		}

		if (sel < top) top = sel;
		if (sel >= top + visible_rows) top = sel - visible_rows + 1;
	}
}

int ap_detail_screen(const ap_detail_opts *opts, ap_detail_result *result)
{
	if (result)
		result->action = AP_DETAIL_NONE;
	if (!opts)
		return AP_CANCELLED;

	SDL_Texture *img_tex = NULL;
	int img_w = 0, img_h = 0;
	for (int i = 0; i < opts->section_count; i++) {
		if (opts->sections[i].type == AP_SECTION_IMAGE && opts->sections[i].image_path && !img_tex) {
			SDL_Surface *s = IMG_Load(opts->sections[i].image_path);
			if (s) {
				img_w = s->w;
				img_h = s->h;
				img_tex = SDL_CreateTextureFromSurface(g_ren, s);
				SDL_FreeSurface(s);
			}
		}
	}

	int scroll_y = 0;
	bool has_action = false;
	for (int i = 0; i < opts->footer_count; i++) {
		if (opts->footer[i].button == AP_BTN_A)
			has_action = true;
	}

	for (;;) {
		set_color(COL_BG);
		SDL_RenderClear(g_ren);
		draw_header(opts->title, opts->status_bar);

		SDL_Rect clip = {0, HEADER_H, SCREEN_W, SCREEN_H - HEADER_H - FOOTER_H};
		SDL_RenderSetClipRect(g_ren, &clip);

		int y = HEADER_H + 12 - scroll_y;
		for (int i = 0; i < opts->section_count; i++) {
			const ap_detail_section *sec = &opts->sections[i];
			if (sec->title && sec->title[0]) {
				draw_text_clipped(g_font_body, sec->title, PAD_X, y, SCREEN_W - PAD_X * 2, COL_ACCENT, false);
				y += 26;
			}
			if (sec->type == AP_SECTION_IMAGE && img_tex && img_w > 0 && img_h > 0) {
				int max_w = sec->image_w > 0 ? sec->image_w : 260;
				int max_h = sec->image_h > 0 ? sec->image_h : 200;
				if (max_w > SCREEN_W - PAD_X * 2) max_w = SCREEN_W - PAD_X * 2;
				if (max_h > 210) max_h = 210;
				float scale = (float)max_w / (float)img_w;
				if ((float)img_h * scale > (float)max_h)
					scale = (float)max_h / (float)img_h;
				int dw = (int)(img_w * scale);
				int dh = (int)(img_h * scale);
				SDL_Rect dst = {(SCREEN_W - dw) / 2, y, dw, dh};
				SDL_RenderCopy(g_ren, img_tex, NULL, &dst);
				y += dh + 14;
			} else if (sec->type == AP_SECTION_INFO && sec->info_pairs) {
				for (int j = 0; j < sec->info_count; j++) {
					fill_rect(PAD_X, y, SCREEN_W - PAD_X * 2, 30, COL_CARD);
					draw_text_clipped(g_font_small,
					                  sec->info_pairs[j].label ? sec->info_pairs[j].label : "",
					                  PAD_X + 10, y + 6, 180, COL_MUTED, false);
					draw_text_clipped(g_font_small,
					                  sec->info_pairs[j].value ? sec->info_pairs[j].value : "",
					                  PAD_X + 195, y + 6, SCREEN_W - PAD_X * 2 - 205, COL_TEXT, false);
					y += 34;
				}
				y += 6;
			} else if (sec->type == AP_SECTION_DESCRIPTION && sec->description) {
				y = draw_wrapped_lines(g_font_small, sec->description,
				                       PAD_X + 4, y, SCREEN_W - PAD_X * 2 - 8, 200, COL_TEXT, false) + 8;
			}
		}

		SDL_RenderSetClipRect(g_ren, NULL);
		draw_footer(opts->footer, opts->footer_count, NULL);
		SDL_RenderPresent(g_ren);

		zg_ev ev = wait_event(250);
		if (ev == EV_QUIT || ev == EV_B) {
			if (img_tex) SDL_DestroyTexture(img_tex);
			return AP_CANCELLED;
		}
		if (ev == EV_UP) {
			scroll_y -= 40;
			if (scroll_y < 0) scroll_y = 0;
		} else if (ev == EV_DOWN) {
			scroll_y += 40;
		} else if (ev == EV_A && has_action) {
			if (result) result->action = AP_DETAIL_ACTION;
			if (img_tex) SDL_DestroyTexture(img_tex);
			return AP_OK;
		}
	}
}

static bool queue_matches_filter(ap_queue_status st, int filter)
{
	switch (filter) {
	case 1: return st == AP_QUEUE_PENDING || st == AP_QUEUE_RUNNING;
	case 2: return st == AP_QUEUE_DONE || st == AP_QUEUE_SKIPPED;
	case 3: return st == AP_QUEUE_FAILED;
	default: return true;
	}
}

static SDL_Color queue_status_color(ap_queue_status st)
{
	switch (st) {
	case AP_QUEUE_RUNNING: return COL_WARN;
	case AP_QUEUE_DONE:    return COL_OK;
	case AP_QUEUE_FAILED:  return COL_ERR;
	default:               return COL_MUTED;
	}
}

int ap_queue_viewer(const ap_queue_opts *opts)
{
	if (!opts || !opts->snapshot || opts->max_items <= 0)
		return AP_CANCELLED;

	ap_queue_item *all = calloc((size_t)opts->max_items, sizeof(*all));
	int *filtered = calloc((size_t)opts->max_items, sizeof(int));
	if (!all || !filtered) {
		free(all);
		free(filtered);
		return AP_ERROR;
	}

	int filter = 0;
	int sel = 0;
	int top = 0;
	int visible_rows = (SCREEN_H - HEADER_H - FOOTER_H - 44) / ROW_H;
	if (visible_rows < 1) visible_rows = 1;

	ap_footer_item footer[] = {
		{AP_BTN_B, "BACK",   false},
		{AP_BTN_X, "CLEAR",  false},
		{AP_BTN_Y, "CANCEL", false},
		{AP_BTN_A, "DETAIL", true},
	};

	for (;;) {
		int total = opts->snapshot(all, opts->max_items, opts->userdata);
		int fcount = 0;
		for (int i = 0; i < total; i++) {
			if (queue_matches_filter(all[i].status, filter))
				filtered[fcount++] = i;
		}
		if (sel >= fcount) sel = fcount > 0 ? fcount - 1 : 0;
		if (sel < top) top = sel;
		if (sel >= top + visible_rows) top = sel - visible_rows + 1;
		if (top < 0) top = 0;

		set_color(COL_BG);
		SDL_RenderClear(g_ren);
		draw_header(opts->title ? opts->title : "Progress", opts->status_bar);

		/* Filter tab bar */
		int tx = PAD_X;
		int ty = HEADER_H + 6;
		for (int f = 0; f < 4; f++) {
			const char *lbl = opts->filter_labels[f] ? opts->filter_labels[f] : "";
			int tw = 74;
			SDL_Color bg = (f == filter) ? COL_ACCENT : COL_SURFACE;
			SDL_Color fg = (f == filter) ? COL_TEXT_DARK : COL_MUTED;
			fill_rect(tx, ty, tw, 24, bg);
			draw_text_clipped(g_font_small, lbl, tx + 8, ty + 4, tw - 16, fg, false);
			tx += tw + 8;
		}

		int y = HEADER_H + 38;
		if (fcount == 0) {
			draw_text_clipped(g_font_body, "No items in this view.", PAD_X, y + 12,
			                  SCREEN_W - PAD_X * 2, COL_MUTED, false);
		} else {
			for (int i = 0; i < visible_rows && top + i < fcount; i++) {
				int idx = filtered[top + i];
				const ap_queue_item *it = &all[idx];
				bool is_sel = (top + i == sel);
				SDL_Color bg = is_sel ? COL_ACCENT : ((i & 1) ? COL_CARD : COL_BG);
				SDL_Color fg = is_sel ? COL_TEXT_DARK : COL_TEXT;
				SDL_Color sub = is_sel ? COL_TEXT_DARK : COL_MUTED;
				SDL_Color stc = is_sel ? COL_TEXT_DARK : queue_status_color(it->status);
				fill_rect(PAD_X, y, SCREEN_W - PAD_X * 2, ROW_H - 4, bg);
				draw_text_clipped(g_font_body, it->title, PAD_X + 10, y + 2, 380, fg, false);
				draw_text_clipped(g_font_small, it->subtitle, PAD_X + 10, y + 22, 380, sub, false);
				draw_text_clipped(g_font_small, it->status_text, SCREEN_W - PAD_X - 180,
				                  y + 12, 168, stc, true);
				y += ROW_H;
			}
		}

		draw_footer(footer, 4, "L1/R1: Filter");
		SDL_RenderPresent(g_ren);

		zg_ev ev = wait_event(250);
		if (ev == EV_QUIT || ev == EV_B)
			break;
		if (ev == EV_UP && fcount > 0) {
			sel = (sel > 0) ? sel - 1 : fcount - 1;
		} else if (ev == EV_DOWN && fcount > 0) {
			sel = (sel + 1 < fcount) ? sel + 1 : 0;
		} else if (ev == EV_LEFT || ev == EV_L1) {
			filter = (filter + 3) % 4;
			sel = 0; top = 0;
		} else if (ev == EV_RIGHT || ev == EV_R1) {
			filter = (filter + 1) % 4;
			sel = 0; top = 0;
		} else if (ev == EV_A && fcount > 0 && opts->on_detail) {
			opts->on_detail(&all[filtered[sel]], opts->userdata);
		} else if (ev == EV_X && opts->on_clear) {
			opts->on_clear(opts->userdata);
		} else if (ev == EV_Y && opts->on_cancel) {
			opts->on_cancel(opts->userdata);
		}
	}

	free(all);
	free(filtered);
	return AP_OK;
}

typedef struct {
	int (*worker)(void *);
	void *userdata;
	SDL_atomic_t done;
	int rc;
} proc_ctx;

static int proc_thread_entry(void *arg)
{
	proc_ctx *ctx = (proc_ctx *)arg;
	ctx->rc = ctx->worker(ctx->userdata);
	SDL_AtomicSet(&ctx->done, 1);
	return ctx->rc;
}

int ap_process_message(const ap_process_opts *opts, int (*worker)(void *), void *userdata)
{
	if (!worker)
		return -1;

	proc_ctx ctx;
	memset(&ctx, 0, sizeof(ctx));
	ctx.worker = worker;
	ctx.userdata = userdata;
	SDL_AtomicSet(&ctx.done, 0);

	SDL_Thread *th = SDL_CreateThread(proc_thread_entry, "zg-worker", &ctx);
	if (!th)
		return worker(userdata);

	while (!SDL_AtomicGet(&ctx.done)) {
		set_color(COL_BG);
		SDL_RenderClear(g_ren);

		int bw = 460, bh = 150;
		int bx = (SCREEN_W - bw) / 2;
		int by = (SCREEN_H - bh) / 2;
		fill_rect(bx, by, bw, bh, COL_CARD);
		stroke_rect(bx, by, bw, bh, COL_BORDER);
		draw_wrapped_lines(g_font_body, (opts && opts->message) ? opts->message : "Working...",
		                   bx + 20, by + 28, bw - 40, 60, COL_TEXT, true);

		if (opts && opts->show_progress) {
			float pct = opts->progress ? *opts->progress : 0.0f;
			if (pct < 0.0f) pct = 0.0f;
			if (pct > 1.0f) pct = 1.0f;
			int bar_x = bx + 32, bar_y = by + 98, bar_w = bw - 64, bar_h = 16;
			fill_rect(bar_x, bar_y, bar_w, bar_h, COL_SURFACE);
			fill_rect(bar_x, bar_y, (int)(bar_w * pct), bar_h, COL_ACCENT);
		}
		SDL_RenderPresent(g_ren);
		(void)wait_event(50);
	}

	int status = 0;
	SDL_WaitThread(th, &status);
	return ctx.rc;
}

int ap_keyboard(const char *initial_text, const char *hint, ap_keyboard_mode mode,
                ap_keyboard_result *result)
{
	(void)mode;
	if (!result)
		return AP_CANCELLED;
	memset(result, 0, sizeof(*result));

	static const char *rows_lower[4] = {
		"1234567890",
		"qwertyuiop",
		"asdfghjkl-",
		"zxcvbnm._/"
	};
	static const char *rows_upper[4] = {
		"!@#$%^&*()",
		"QWERTYUIOP",
		"ASDFGHJKL_",
		"ZXCVBNM:+?"
	};

	char buf[sizeof(result->text)];
	snprintf(buf, sizeof(buf), "%s", initial_text ? initial_text : "");
	bool upper = false;
	int row = 1, col = 0;

	ap_footer_item footer[] = {
		{AP_BTN_B, "CANCEL", false},
		{AP_BTN_X, "BKSP",   false},
		{AP_BTN_Y, "SHIFT",  false},
		{AP_BTN_A, "TYPE",   false},
		{AP_BTN_START, "DONE", true},
	};

	for (;;) {
		const char **grid = upper ? rows_upper : rows_lower;
		set_color(COL_BG);
		SDL_RenderClear(g_ren);
		draw_header(upper ? "Keyboard (SHIFT)" : "Keyboard", NULL);

		/* Input field */
		fill_rect(PAD_X, HEADER_H + 14, SCREEN_W - PAD_X * 2, 42, COL_CARD);
		stroke_rect(PAD_X, HEADER_H + 14, SCREEN_W - PAD_X * 2, 42, COL_ACCENT);
		char shown[sizeof(buf) + 2];
		snprintf(shown, sizeof(shown), "%s_", buf);
		draw_text_clipped(g_font_body, shown, PAD_X + 12, HEADER_H + 24,
		                  SCREEN_W - PAD_X * 2 - 24, COL_TEXT, false);

		int kw = 54, kh = 46, gap = 6;
		int start_x = (SCREEN_W - (10 * kw + 9 * gap)) / 2;
		int start_y = HEADER_H + 80;
		for (int r = 0; r < 4; r++) {
			for (int c = 0; c < 10; c++) {
				int kx = start_x + c * (kw + gap);
				int ky = start_y + r * (kh + gap);
				bool is_sel = (r == row && c == col);
				fill_rect(kx, ky, kw, kh, is_sel ? COL_ACCENT : COL_SURFACE);
				char ch[2] = { grid[r][c], '\0' };
				int cw = 0, chh = 0;
				TTF_SizeUTF8(g_font_body, ch, &cw, &chh);
				draw_text_clipped(g_font_body, ch, kx + (kw - cw) / 2,
				                  ky + (kh - chh) / 2, kw,
				                  is_sel ? COL_TEXT_DARK : COL_TEXT, false);
			}
		}

		/* Space bar row (row == 4) */
		int sy = start_y + 4 * (kh + gap);
		fill_rect(start_x, sy, 10 * kw + 9 * gap, 38, (row == 4) ? COL_ACCENT : COL_SURFACE);
		draw_text_clipped(g_font_body, "SPACE", SCREEN_W / 2 - 30, sy + 8, 80,
		                  (row == 4) ? COL_TEXT_DARK : COL_TEXT, false);

		draw_footer(footer, 5, hint);
		SDL_RenderPresent(g_ren);

		zg_ev ev = wait_event(250);
		if (ev == EV_QUIT || ev == EV_B)
			return AP_CANCELLED;
		if (ev == EV_START) {
			snprintf(result->text, sizeof(result->text), "%s", buf);
			return AP_OK;
		}
		if (ev == EV_UP)    row = (row + 4) % 5;
		if (ev == EV_DOWN)  row = (row + 1) % 5;
		if (ev == EV_LEFT)  col = (col + 9) % 10;
		if (ev == EV_RIGHT) col = (col + 1) % 10;
		if (ev == EV_Y)     upper = !upper;
		if (ev == EV_X) {
			size_t n = strlen(buf);
			if (n > 0) buf[n - 1] = '\0';
		}
		if (ev == EV_A) {
			size_t n = strlen(buf);
			if (n + 1 < sizeof(buf)) {
				buf[n] = (row == 4) ? ' ' : grid[row][col];
				buf[n + 1] = '\0';
			}
		}
	}
}

static int cmp_str(const void *a, const void *b)
{
	return strcmp(*(const char *const *)a, *(const char *const *)b);
}

int ap_file_picker(const ap_file_picker_opts *opts, ap_file_picker_result *result)
{
	if (!result)
		return AP_CANCELLED;
	memset(result, 0, sizeof(*result));

	char cwd[sizeof(result->path)];
	const char *init = (opts && opts->initial_path && opts->initial_path[0])
		? opts->initial_path : "/storage";
	struct stat st;
	if (stat(init, &st) != 0 || !S_ISDIR(st.st_mode))
		init = "/storage";
	snprintf(cwd, sizeof(cwd), "%s", init);

	for (;;) {
		char *entries[256];
		int count = 0;
		entries[count++] = strdup("..");

		DIR *d = opendir(cwd);
		if (d) {
			struct dirent *de;
			while ((de = readdir(d)) != NULL && count < 256) {
				if (de->d_name[0] == '.')
					continue;
				char full[PATH_MAX];
				snprintf(full, sizeof(full), "%s/%s", cwd, de->d_name);
				if (stat(full, &st) == 0 && S_ISDIR(st.st_mode))
					entries[count++] = strdup(de->d_name);
			}
			closedir(d);
		}
		if (count > 2)
			qsort(&entries[1], (size_t)(count - 1), sizeof(char *), cmp_str);

		ap_list_item *items = calloc((size_t)count, sizeof(*items));
		for (int i = 0; i < count; i++) {
			items[i].label = entries[i];
			items[i].trailing_text = (i == 0) ? "UP" : "DIR";
		}

		ap_footer_item footer[4];
		int fc = 0;
		footer[fc++] = (ap_footer_item){AP_BTN_B, "CANCEL", false};
		if (opts && opts->allow_create)
			footer[fc++] = (ap_footer_item){AP_BTN_X, "NEW DIR", false};
		footer[fc++] = (ap_footer_item){AP_BTN_A, "OPEN", false};
		footer[fc++] = (ap_footer_item){AP_BTN_START, "USE THIS", true};

		ap_list_opts lo = ap_list_default_opts(cwd, items, count);
		lo.action_button = AP_BTN_START;
		lo.secondary_action_button = (opts && opts->allow_create) ? AP_BTN_X : AP_BTN_NONE;
		lo.footer = footer;
		lo.footer_count = fc;
		lo.status_bar = opts ? opts->status_bar : NULL;

		ap_list_result lr;
		int ret = ap_list(&lo, &lr);

		char chosen[256] = {0};
		if (lr.selected_index >= 0 && lr.selected_index < count)
			snprintf(chosen, sizeof(chosen), "%s", entries[lr.selected_index]);

		for (int i = 0; i < count; i++)
			free(entries[i]);
		free(items);

		if (ret == AP_CANCELLED)
			return AP_CANCELLED;
		if (lr.action == AP_ACTION_TRIGGERED) {
			snprintf(result->path, sizeof(result->path), "%s", cwd);
			return AP_OK;
		}
		if (lr.action == AP_ACTION_SECONDARY_TRIGGERED) {
			ap_keyboard_result kb;
			if (ap_keyboard("", "New directory name", AP_KB_GENERAL, &kb) == AP_OK && kb.text[0]) {
				if (!strchr(kb.text, '/') && strcmp(kb.text, "..") != 0 && strcmp(kb.text, ".") != 0) {
					char np[sizeof(cwd)];
					if (snprintf(np, sizeof(np), "%s/%s", cwd, kb.text) < (int)sizeof(np) &&
					    (mkdir(np, 0755) == 0 || errno == EEXIST))
						memcpy(cwd, np, sizeof(cwd));
				}
			}
			continue;
		}
		if (lr.action == AP_ACTION_SELECTED) {
			if (strcmp(chosen, "..") == 0) {
				char *slash = strrchr(cwd, '/');
				if (slash && slash != cwd)
					*slash = '\0';
				else
					snprintf(cwd, sizeof(cwd), "/");
			} else if (chosen[0]) {
				char next[sizeof(cwd)];
				int n;
				if (strcmp(cwd, "/") == 0)
					n = snprintf(next, sizeof(next), "/%s", chosen);
				else
					n = snprintf(next, sizeof(next), "%s/%s", cwd, chosen);
				if (n > 0 && n < (int)sizeof(next))
					memcpy(cwd, next, sizeof(cwd));
			}
		}
	}
}
