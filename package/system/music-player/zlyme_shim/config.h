/* SPDX-License-Identifier: MIT */
#ifndef ZLYME_MP_CONFIG_H
#define ZLYME_MP_CONFIG_H

#include <stdint.h>

typedef enum {
	COLOR_MAIN = 0,
	COLOR_ACCENT,
	COLOR_ACCENT2,
	COLOR_BACKGROUND,
	COLOR_LIST_TEXT,
	COLOR_LIST_TEXT_SELECTED,
	COLOR_HINT
} ZlymeThemeColorId;

uint32_t CFG_getColor(int id);
const char *CFG_getFontFile(void);
int CFG_getFontStyle(void);

#endif /* ZLYME_MP_CONFIG_H */
