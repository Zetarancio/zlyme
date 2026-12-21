/* SPDX-License-Identifier: MIT */
#ifndef ZLYME_MP_API_H
#define ZLYME_MP_API_H

#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

#include "defines.h"
#include "config.h"

#define LOG_LEVEL_ERROR 0
#define LOG_LEVEL_WARN  1
#define LOG_LEVEL_INFO  2

void LOG_note(int level, const char *fmt, ...);

#define LOG_error(fmt, ...) LOG_note(LOG_LEVEL_ERROR, fmt, ##__VA_ARGS__)
#define LOG_warn(fmt, ...)  LOG_note(LOG_LEVEL_WARN, fmt, ##__VA_ARGS__)
#define LOG_info(fmt, ...)  LOG_note(LOG_LEVEL_INFO, fmt, ##__VA_ARGS__)

typedef struct PAD_Context {
	uint32_t is_pressed;
	uint32_t just_pressed;
	uint32_t just_released;
	uint32_t just_repeated;
	uint32_t repeat_at[BTN_ID_COUNT];
	uint32_t select_pressed_at;
	bool select_tapped;
} PAD_Context;

extern PAD_Context pad;
extern int on_hdmi;

SDL_Color uintToColour(uint32_t colour);

SDL_Surface *GFX_init(int mode);
void GFX_quit(void);
void GFX_clear(SDL_Surface *surface);
void GFX_clearAll(void);
void GFX_setClearColor(uint32_t color);
void GFX_startFrame(void);
void GFX_flip(SDL_Surface *surface);
void GFX_sync(void);
int GFX_truncateText(TTF_Font *font, const char *in_name, char *out_name, int max_width, int padding);
void GFX_blitAsset(int asset, SDL_Rect *src_rect, SDL_Surface *dst, SDL_Rect *dst_rect);
void GFX_blitPillColor(int asset, SDL_Surface *dst, SDL_Rect *dst_rect, uint32_t fill_color, uint32_t border_color);
int GFX_blitButtonGroup(char **hints, int primary, SDL_Surface *dst, int align_right);
int GFX_blitHardwareGroup(SDL_Surface *dst, int show_setting);
void GFX_blitHardwareHints(SDL_Surface *dst, int show_setting);

void PAD_init(void);
void PAD_quit(void);
void PAD_poll(void);
void PAD_reset(void);
int PAD_anyPressed(void);
int PAD_isPressed(uint32_t btn);
int PAD_justPressed(uint32_t btn);
int PAD_justReleased(uint32_t btn);
int PAD_justRepeated(uint32_t btn);
int PAD_tappedSelect(uint32_t now);

void PWR_init(void);
void PWR_quit(void);
void PWR_update(int *dirty, int *show_setting, void (*before_sleep)(void), void (*after_sleep)(void));
void PWR_enableAutosleep(void);
void PWR_disableAutosleep(void);
void PWR_pinToCores(int core_type);

SDL_Surface *PLAT_initVideo(void);
void PLAT_quitVideo(void);
void PLAT_clearVideo(SDL_Surface *surface);
void PLAT_clearAll(void);
void PLAT_clearLayers(int layer);
void PLAT_drawOnLayer(SDL_Surface *inputSurface, int x, int y, int width, int height,
                      float brightness, bool maintainAspectRatio, int layer);
void PLAT_GPU_Flip(void);
void PLAT_setClearColor(uint32_t color);
void PLAT_enableBacklight(int enable);

void PLAT_initInput(void);
void PLAT_quitInput(void);

typedef void (*AudioDeviceWatchCallback)(int device_type, int event);
void PLAT_audioDeviceWatchRegister(AudioDeviceWatchCallback cb);
void PLAT_audioDeviceWatchUnregister(void);

void PLAT_wifiInit(void);
bool PLAT_wifiEnabled(void);
bool PLAT_wifiConnected(void);
void PLAT_wifiEnable(bool on);
void WIFI_init(void);

#endif /* ZLYME_MP_API_H */
