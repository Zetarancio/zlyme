/* SPDX-License-Identifier: MIT */
#ifndef ZLYME_MP_MSETTINGS_H
#define ZLYME_MP_MSETTINGS_H

enum {
	AUDIO_SINK_DEFAULT = 0,
	AUDIO_SINK_BLUETOOTH = 1,
	AUDIO_SINK_USBDAC = 2
};

void InitSettings(void);
void QuitSettings(void);
int GetVolume(void);
void SetVolume(int volume);
void SetRawVolume(int volume);
int GetAudioSink(void);

#endif /* ZLYME_MP_MSETTINGS_H */
