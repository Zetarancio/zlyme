/* SPDX-License-Identifier: MIT
 *
 * Narrow playback helper around the existing Music Player engine.
 * The helper lives only while the native Music page is open.
 * Volume stays with the OS. This process does not call SetVolume.
 *
 * Commands arrive as <dir>/cmd, published by rename from cmd.tmp.
 * Status is written to <dir>/status.tmp and renamed to <dir>/status.
 * An incomplete status file is never published.
 */
#include "player.h"
#include "playlist.h"
#include "album_art.h"
#include "settings.h"

#include <SDL2/SDL_image.h>

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static PlaylistContext playlist;
static char status_path[512];
static char status_tmp[512];
static char cmd_path[512];
static char list_path[512];
static char list_tmp[512];
static char ack_path[512];
static char ack_tmp[512];
static char scan_root[512];
static char session_id[64];
static int generation;
static PlayerState last_state = PLAYER_STATE_STOPPED;
static int want_advance;
static volatile sig_atomic_t stop_requested;

static void request_stop(int sig)
{
	(void)sig;
	stop_requested = 1;
}

static int write_all(int fd, const char *text, size_t len)
{
	while (len > 0) {
		ssize_t n = write(fd, text, len);
		if (n < 0) {
			if (errno == EINTR)
				continue;
			return -1;
		}
		text += n;
		len -= (size_t)n;
	}
	return 0;
}

static int publish_file(const char *tmp, const char *dest, const char *body)
{
	int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0600);
	size_t len;
	if (fd < 0)
		return -1;
	len = strlen(body);
	if (write_all(fd, body, len) != 0 || fsync(fd) != 0) {
		close(fd);
		unlink(tmp);
		return -1;
	}
	if (close(fd) != 0) {
		unlink(tmp);
		return -1;
	}
	if (rename(tmp, dest) != 0) {
		unlink(tmp);
		return -1;
	}
	return 0;
}

static char art_dir[512];
static char art_tmp[512];
static char art_file[512];
static char art_track[512];
static SDL_Surface *art_surface;
static int art_gen;
static int art_present;

static void clear_art_files(void)
{
	DIR *dir = opendir(art_dir);
	if (!dir)
		return;
	while (1) {
		struct dirent *ent = readdir(dir);
		char path[768];
		if (!ent)
			break;
		if (strncmp(ent->d_name, "art-", 4) != 0 &&
		    strcmp(ent->d_name, "art.bmp") != 0 &&
		    strcmp(ent->d_name, "art.tmp.bmp") != 0 &&
		    strcmp(ent->d_name, "art.tmp.png") != 0)
			continue;
		if (snprintf(path, sizeof(path), "%s/%s", art_dir, ent->d_name) >= (int)sizeof(path))
			continue;
		unlink(path);
	}
	closedir(dir);
	art_file[0] = '\0';
	art_present = 0;
}

static int art_identity_changed(void)
{
	const char *file = Player_getCurrentFile();
	SDL_Surface *art = Player_getAlbumArt();
	int present = art && art->w > 0 && art->h > 0 && art->w <= 1024 && art->h <= 1024;
	if (!file)
		file = "";
	if (strcmp(file, art_track) != 0)
		return 1;
	if (present != art_present)
		return 1;
	if (present && art != art_surface)
		return 1;
	return 0;
}

static void write_art(void)
{
	SDL_Surface *art;
	char next[512];
	const char *file;

	if (!art_identity_changed())
		return;
	file = Player_getCurrentFile();
	snprintf(art_track, sizeof(art_track), "%s", file ? file : "");
	art = Player_getAlbumArt();
	art_surface = art;
	if (!art || art->w <= 0 || art->h <= 0 || art->w > 1024 || art->h > 1024) {
		clear_art_files();
		art_gen++;
		return;
	}
	if (IMG_SavePNG(art, art_tmp) != 0) {
		unlink(art_tmp);
		clear_art_files();
		art_gen++;
		return;
	}
	art_gen++;
	if (snprintf(next, sizeof(next), "%s/art-%d.png", art_dir, art_gen) >= (int)sizeof(next)) {
		unlink(art_tmp);
		clear_art_files();
		return;
	}
	if (rename(art_tmp, next) != 0) {
		unlink(art_tmp);
		clear_art_files();
		return;
	}
	if (art_file[0] && strcmp(art_file, next) != 0)
		unlink(art_file);
	snprintf(art_file, sizeof(art_file), "%s", next);
	art_present = 1;
}

static void write_status(void)
{
	char body[2048];
	const TrackInfo *info;
	const char *file;
	PlayerState state;
	int n;

	write_art();
	state = Player_getState();
	info = Player_getTrackInfo();
	file = Player_getCurrentFile();
	n = snprintf(body, sizeof(body),
		     "session=%s\ngen=%d\nstate=%s\nposition=%d\nduration=%d\ntitle=%s\nartist=%s\nfile=%s\nindex=%d\ncount=%d\nroot=%s\nart=%s\nartgen=%d\nend\n",
		     session_id, generation,
		     state == PLAYER_STATE_PLAYING ? "playing" :
		     state == PLAYER_STATE_PAUSED ? "paused" : "stopped",
		     Player_getPosition(), Player_getDuration(),
		     info && info->title[0] ? info->title : "",
		     info && info->artist[0] ? info->artist : "",
		     file ? file : "",
		     playlist.current_index, playlist.track_count,
		     scan_root, art_present ? "present" : "absent", art_gen);
	if (n < 0 || (size_t)n >= sizeof(body))
		return;
	publish_file(status_tmp, status_path, body);
}

static void write_list(void)
{
	FILE *f = fopen(list_tmp, "w");
	int i;
	if (!f)
		return;
	fprintf(f, "session=%s\ngen=%d\ncount=%d\n", session_id, generation, playlist.track_count);
	for (i = 0; i < playlist.track_count; i++)
		fprintf(f, "%d\t%s\t%s\n", i, playlist.tracks[i].name, playlist.tracks[i].path);
	fprintf(f, "end\n");
	if (fflush(f) != 0 || fsync(fileno(f)) != 0) {
		fclose(f);
		unlink(list_tmp);
		return;
	}
	fclose(f);
	if (rename(list_tmp, list_path) != 0)
		unlink(list_tmp);
}

static int play_index(int index)
{
	if (Playlist_setCurrentIndex(&playlist, index) != 0)
		return -1;
	if (Player_load(playlist.tracks[index].path) != 0)
		return -1;
	want_advance = 1;
	return Player_play();
}

static int scan_dir(const char *path)
{
	struct stat st;
	if (!path || !path[0] || path[0] != '/')
		return -1;
	if (lstat(path, &st) != 0 || !S_ISDIR(st.st_mode) || S_ISLNK(st.st_mode)) {
		Playlist_clear(&playlist);
		scan_root[0] = '\0';
		write_list();
		return -1;
	}
	snprintf(scan_root, sizeof(scan_root), "%s", path);
	Playlist_clear(&playlist);
	if (Playlist_buildFromDirectory(&playlist, path, NULL) < 0) {
		Playlist_clear(&playlist);
		write_list();
		return -1;
	}
	generation++;
	write_list();
	return playlist.track_count;
}

static void write_ack(const char *seq, const char *result)
{
	char body[128];
	snprintf(body, sizeof(body), "session=%s\nseq=%s\nresult=%s\nend\n", session_id, seq, result);
	publish_file(ack_tmp, ack_path, body);
}

static void publish_ack(const char *seq, const char *result)
{
	/* The page reads status after the acknowledgement. Publish the loaded
	 * track and artwork first so that read cannot restore the previous cover. */
	write_status();
	write_ack(seq, result);
}

static int find_track(const char *path)
{
	int i;
	for (i = 0; i < playlist.track_count; i++) {
		if (strcmp(playlist.tracks[i].path, path) == 0)
			return i;
	}
	return -1;
}

static void handle_cmd(char *line)
{
	char *nl = strchr(line, '\n');
	char seq[32] = "0";
	char *cmd = line;
	if (nl)
		*nl = '\0';
	if (strncmp(line, "seq=", 4) == 0) {
		char *sp = strchr(line, ' ');
		if (!sp)
			return;
		*sp = '\0';
		snprintf(seq, sizeof(seq), "%.31s", line + 4);
		cmd = sp + 1;
	}
	line = cmd;
	if (strncmp(line, "scan ", 5) == 0) {
		if (scan_dir(line + 5) < 0)
			publish_ack(seq, "failed");
		else
			publish_ack(seq, "ok");
		return;
	} else if (strncmp(line, "play ", 5) == 0) {
		const char *path = line + 5;
		int idx = find_track(path);
		if (idx >= 0) {
			publish_ack(seq, play_index(idx) == 0 ? "ok" : "failed");
		} else if (Player_load(path) == 0) {
			want_advance = 0;
			publish_ack(seq, Player_play() == 0 ? "ok" : "failed");
		} else {
			publish_ack(seq, "failed");
		}
		return;
	} else if (strncmp(line, "play-index ", 11) == 0) {
		int idx = atoi(line + 11);
		if (idx < 0 || idx >= playlist.track_count) {
			publish_ack(seq, "failed");
			return;
		}
		publish_ack(seq, play_index(idx) == 0 ? "ok" : "failed");
		return;
	} else if (strcmp(line, "pause") == 0) {
		Player_pause();
	} else if (strcmp(line, "resume") == 0) {
		Player_play();
	} else if (strcmp(line, "stop") == 0) {
		want_advance = 0;
		Player_stop();
	} else if (strcmp(line, "next") == 0) {
		int idx = Playlist_next(&playlist);
		if (idx < 0) {
			publish_ack(seq, "failed");
			return;
		}
		publish_ack(seq, play_index(idx) == 0 ? "ok" : "failed");
		return;
	} else if (strcmp(line, "prev") == 0) {
		int idx = Playlist_prev(&playlist);
		if (idx < 0) {
			publish_ack(seq, "failed");
			return;
		}
		publish_ack(seq, play_index(idx) == 0 ? "ok" : "failed");
		return;
	} else if (strcmp(line, "quit") == 0) {
		Player_stop();
		write_status();
		write_ack(seq, "ok");
		clear_art_files();
		exit(0);
	} else {
		publish_ack(seq, "rejected");
		return;
	}
	publish_ack(seq, "ok");
}

int main(int argc, char **argv)
{
	const char *dir;
	const char *root;
	if (argc < 3 || strcmp(argv[1], "--serve") != 0)
		return 2;
	dir = argv[2];
	root = argc > 3 ? argv[3] : NULL;
	snprintf(session_id, sizeof(session_id), "%s", argc > 4 ? argv[4] : "0");
	snprintf(status_path, sizeof(status_path), "%s/status", dir);
	snprintf(status_tmp, sizeof(status_tmp), "%s/status.tmp", dir);
	snprintf(cmd_path, sizeof(cmd_path), "%s/cmd", dir);
	snprintf(list_path, sizeof(list_path), "%s/list", dir);
	snprintf(list_tmp, sizeof(list_tmp), "%s/list.tmp", dir);
	snprintf(ack_path, sizeof(ack_path), "%s/ack", dir);
	snprintf(ack_tmp, sizeof(ack_tmp), "%s/ack.tmp", dir);
	snprintf(art_dir, sizeof(art_dir), "%s", dir);
	snprintf(art_tmp, sizeof(art_tmp), "%s/art.tmp.png", dir);
	clear_art_files();
	mkdir(dir, 0700);
	signal(SIGTERM, request_stop);
	signal(SIGINT, request_stop);
	if (SDL_Init(SDL_INIT_AUDIO) < 0)
		return 1;
	IMG_Init(IMG_INIT_PNG | IMG_INIT_JPG);
	Settings_init();
	album_art_init();
	if (Player_init() != 0)
		return 1;
	Playlist_init(&playlist);
	Player_setVolume(1.0f);
	if (root && root[0])
		scan_dir(root);
	else
		write_list();
	write_status();
	while (!stop_requested) {
		FILE *f = fopen(cmd_path, "r");
		if (f) {
			char line[1024];
			if (fgets(line, sizeof(line), f))
				handle_cmd(line);
			fclose(f);
			unlink(cmd_path);
		}
		Player_update();
		if (want_advance && last_state == PLAYER_STATE_PLAYING &&
		    Player_getState() == PLAYER_STATE_STOPPED) {
			int idx = Playlist_next(&playlist);
			if (idx >= 0)
				play_index(idx);
			else
				want_advance = 0;
		}
		last_state = Player_getState();
		write_status();
		usleep(100000);
	}
	Player_stop();
	Player_quit();
	album_art_cleanup();
	clear_art_files();
	IMG_Quit();
	SDL_Quit();
	return 0;
}
