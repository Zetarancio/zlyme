/* SPDX-License-Identifier: MIT */
#ifndef ZLYME_MP_DEFINES_H
#define ZLYME_MP_DEFINES_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#include <SDL2/SDL.h>
#include <SDL2/SDL_image.h>
#include <SDL2/SDL_ttf.h>

#ifndef MIN
#define MIN(a, b) ((a) < (b) ? (a) : (b))
#endif
#ifndef MAX
#define MAX(a, b) ((a) > (b) ? (a) : (b))
#endif

#define FIXED_WIDTH  640
#define FIXED_HEIGHT 480
#define FIXED_SCALE  2
#define SCALE1(x)    ((x) * FIXED_SCALE)

#define PADDING        10
#define PILL_SIZE      30
#define BUTTON_SIZE    20
#define BUTTON_MARGIN  5
#define BUTTON_PADDING 12
#define MAIN_ROW_COUNT 6

#define FONT_LARGE  16
#define FONT_MEDIUM 14
#define FONT_SMALL  12
#define FONT_TINY   10

#define MAX_PATH 512

#ifndef SDCARD_PATH
#define SDCARD_PATH "/storage"
#endif

#ifndef RES_PATH
#define RES_PATH "/usr/share/zlyme/ui"
#endif

#ifndef SHARED_USERDATA_PATH
#define SHARED_USERDATA_PATH "/storage/.config"
#endif

#define MODE_MAIN 0

#define PAD_REPEAT_DELAY    300
#define PAD_REPEAT_INTERVAL 100

enum {
	BTN_ID_NONE = -1,
	BTN_ID_DPAD_UP = 0,
	BTN_ID_DPAD_DOWN,
	BTN_ID_DPAD_LEFT,
	BTN_ID_DPAD_RIGHT,
	BTN_ID_A,
	BTN_ID_B,
	BTN_ID_X,
	BTN_ID_Y,
	BTN_ID_START,
	BTN_ID_SELECT,
	BTN_ID_L1,
	BTN_ID_R1,
	BTN_ID_L2,
	BTN_ID_R2,
	BTN_ID_L3,
	BTN_ID_R3,
	BTN_ID_MENU,
	BTN_ID_PLUS,
	BTN_ID_MINUS,
	BTN_ID_POWER,
	BTN_ID_COUNT
};

#define BTN_NONE       0u
#define BTN_DPAD_UP    (1u << BTN_ID_DPAD_UP)
#define BTN_DPAD_DOWN  (1u << BTN_ID_DPAD_DOWN)
#define BTN_DPAD_LEFT  (1u << BTN_ID_DPAD_LEFT)
#define BTN_DPAD_RIGHT (1u << BTN_ID_DPAD_RIGHT)
#define BTN_UP         BTN_DPAD_UP
#define BTN_DOWN       BTN_DPAD_DOWN
#define BTN_LEFT       BTN_DPAD_LEFT
#define BTN_RIGHT      BTN_DPAD_RIGHT
#define BTN_A          (1u << BTN_ID_A)
#define BTN_B          (1u << BTN_ID_B)
#define BTN_X          (1u << BTN_ID_X)
#define BTN_Y          (1u << BTN_ID_Y)
#define BTN_START      (1u << BTN_ID_START)
#define BTN_SELECT     (1u << BTN_ID_SELECT)
#define BTN_L1         (1u << BTN_ID_L1)
#define BTN_R1         (1u << BTN_ID_R1)
#define BTN_L2         (1u << BTN_ID_L2)
#define BTN_R2         (1u << BTN_ID_R2)
#define BTN_L3         (1u << BTN_ID_L3)
#define BTN_R3         (1u << BTN_ID_R3)
#define BTN_MENU       (1u << BTN_ID_MENU)
#define BTN_PLUS       (1u << BTN_ID_PLUS)
#define BTN_MINUS      (1u << BTN_ID_MINUS)
#define BTN_POWER      (1u << BTN_ID_POWER)

enum {
	ASSET_WHITE_PILL = 1,
	ASSET_SCROLL_UP,
	ASSET_SCROLL_DOWN
};

enum {
	CPU_CORE_EFFICIENCY = 0,
	CPU_CORE_PERFORMANCE = 1
};

extern uint32_t RGB_WHITE;
extern uint32_t RGB_BLACK;

#define COLOR_WHITE ((SDL_Color){255, 255, 255, 255})
#define COLOR_BLACK ((SDL_Color){0, 0, 0, 255})

#endif /* ZLYME_MP_DEFINES_H */
