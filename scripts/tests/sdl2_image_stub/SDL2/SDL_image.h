#ifndef ZLYME_HOST_SDL_IMAGE_STUB_H
#define ZLYME_HOST_SDL_IMAGE_STUB_H
#include <SDL2/SDL.h>
static inline SDL_Surface *IMG_Load(const char *file) { (void)file; return NULL; }
static inline SDL_Surface *IMG_Load_RW(SDL_RWops *src, int freesrc) { (void)src; (void)freesrc; return NULL; }
static inline int IMG_Init(int flags) { return flags; }
static inline void IMG_Quit(void) {}
#endif
