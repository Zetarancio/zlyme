/* SPDX-License-Identifier: MIT
 *
 * Narrow playback helper around the existing Music Player engine.
 * The helper lives only while the native Music page is open.
 * Volume stays with the OS. This process does not call SetVolume.
 */
#include "player.h"
#include "playlist.h"
#include "album_art.h"
#include "settings.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static PlaylistContext playlist;
static char status_path[512];
static char cmd_path[512];

static void write_status(void)
{
	FILE *f = fopen(status_path, "w");
	const TrackInfo *info;
	const char *file;
	PlayerState state;
	if (!f)
		return;
	state = Player_getState();
	info = Player_getTrackInfo();
	file = Player_getCurrentFile();
	fprintf(f, "state=%s\n",
		state == PLAYER_STATE_PLAYING ? "playing" :
		state == PLAYER_STATE_PAUSED ? "paused" : "stopped");
	fprintf(f, "position=%d\n", Player_getPosition());
	fprintf(f, "duration=%d\n", Player_getDuration());
	fprintf(f, "title=%s\n", info && info->title[0] ? info->title : "");
	fprintf(f, "artist=%s\n", info && info->artist[0] ? info->artist : "");
	fprintf(f, "file=%s\n", file ? file : "");
	fprintf(f, "index=%d\n", playlist.current_index);
	fprintf(f, "count=%d\n", playlist.track_count);
	fclose(f);
}

static int play_index(int index)
{
	if (Playlist_setCurrentIndex(&playlist, index) != 0)
		return -1;
	if (Player_load(playlist.tracks[index].path) != 0)
		return -1;
	return Player_play();
}

static void handle_cmd(char *line)
{
	char *nl = strchr(line, '\n');
	if (nl)
		*nl = '\0';
	if (strncmp(line, "play ", 5) == 0) {
		const char *path = line + 5;
		if (Player_load(path) == 0)
			Player_play();
	} else if (strcmp(line, "pause") == 0) {
		Player_pause();
	} else if (strcmp(line, "resume") == 0) {
		Player_play();
	} else if (strcmp(line, "stop") == 0) {
		Player_stop();
	} else if (strcmp(line, "next") == 0) {
		int idx = Playlist_next(&playlist);
		if (idx >= 0)
			play_index(idx);
	} else if (strcmp(line, "prev") == 0) {
		int idx = Playlist_prev(&playlist);
		if (idx >= 0)
			play_index(idx);
	} else if (strcmp(line, "quit") == 0) {
		Player_stop();
		write_status();
		exit(0);
	}
}

int main(int argc, char **argv)
{
	const char *dir;
	if (argc < 3 || strcmp(argv[1], "--serve") != 0)
		return 2;
	dir = argv[2];
	snprintf(status_path, sizeof(status_path), "%s/status", dir);
	snprintf(cmd_path, sizeof(cmd_path), "%s/cmd", dir);
	mkdir(dir, 0700);
	if (SDL_Init(SDL_INIT_AUDIO) < 0)
		return 1;
	Settings_init();
	album_art_init();
	if (Player_init() != 0)
		return 1;
	Playlist_init(&playlist);
	Player_setVolume(1.0f);
	write_status();
	for (;;) {
		FILE *f = fopen(cmd_path, "r");
		if (f) {
			char line[1024];
			if (fgets(line, sizeof(line), f))
				handle_cmd(line);
			fclose(f);
			unlink(cmd_path);
		}
		Player_update();
		write_status();
		usleep(100000);
	}
}
