#ifndef ZLYME_HOST_SDL_TTF_STUB_H
#define ZLYME_HOST_SDL_TTF_STUB_H
#include <SDL2/SDL.h>
typedef struct TTF_Font TTF_Font;
static inline int TTF_Init(void) { return 0; }
static inline int TTF_WasInit(void) { return 0; }
static inline void TTF_Quit(void) {}
static inline int TTF_FontHeight(TTF_Font *font) { (void)font; return 16; }
static inline TTF_Font *TTF_OpenFont(const char *file, int size) { (void)file; (void)size; return NULL; }
static inline void TTF_CloseFont(TTF_Font *font) { (void)font; }
static inline const char *TTF_GetError(void) { return "stub"; }
static inline SDL_Surface *TTF_RenderUTF8_Blended(TTF_Font *font, const char *text, SDL_Color fg) {
	(void)font; (void)text; (void)fg; return NULL;
}
static inline int TTF_SizeUTF8(TTF_Font *font, const char *text, int *w, int *h) {
	(void)font; (void)text; if (w) *w = 0; if (h) *h = 0; return 0;
}
#endif
