/* SPDX-License-Identifier: MIT */
#include "album_art.h"
#include "radio.h"
#include "settings.h"

#include <SDL2/SDL.h>
#include <stdbool.h>
#include <stdio.h>

void album_art_init(void) {}
void album_art_cleanup(void) {}
void album_art_fetch(const char *artist, const char *title)
{
	(void)artist;
	(void)title;
}
struct SDL_Surface *album_art_get(void) { return NULL; }
bool album_art_is_fetching(void) { return false; }
void album_art_clear(void) {}

bool Radio_isActive(void) { return false; }
RadioState Radio_getState(void) { return RADIO_STATE_STOPPED; }
int Radio_getAudioSamples(int16_t *buffer, int max_samples)
{
	(void)buffer;
	(void)max_samples;
	return 0;
}

void LOG_note(int level, const char *fmt, ...)
{
	(void)level;
	(void)fmt;
}

void PLAT_audioDeviceWatchRegister(void (*cb)(void)) { (void)cb; }
void PLAT_audioDeviceWatchUnregister(void) {}

static int sink = 0;
void InitSettings(void) {}
void QuitSettings(void) {}
int GetVolume(void) { return 20; }
void SetVolume(int volume) { (void)volume; }
void SetRawVolume(int volume) { (void)volume; }
int GetAudioSink(void) { return sink; }
