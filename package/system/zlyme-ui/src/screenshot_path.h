#pragma once

#include <SDL3/SDL.h>

#include <string>

// Write a PNG to a new file. An existing path is left untouched.
// The encoder writes the file description opened for this call. It does
// not reopen the path. A failed encode removes only that file, and only
// while the directory entry still names it.
bool save_png_exclusive(SDL_Surface* surface, const std::string& path, std::string* err);
