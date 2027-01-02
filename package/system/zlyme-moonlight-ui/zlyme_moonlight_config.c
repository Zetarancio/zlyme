/* SPDX-License-Identifier: MIT */
#include "zlyme_moonlight_config.h"

#include <ctype.h>
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

void zml_config_defaults(zml_config *cfg)
{
	if (!cfg)
		return;
	memset(cfg, 0, sizeof(*cfg));
	cfg->width = 640;
	cfg->height = 480;
	cfg->fps = 60;
	cfg->bitrate = 15000;
	cfg->active_server = -1;
}

const char *zml_config_path(char *buf, size_t sz)
{
	const char *env = getenv("ZLYME_MOONLIGHT_UI_CONF");
	if (env && env[0]) {
		snprintf(buf, sz, "%s", env);
		return buf;
	}
	const char *root = getenv("ZLYME_STATE_ROOT");
	if (!root || !root[0])
		root = "/storage";
	snprintf(buf, sz, "%s/.config/moonlight/ui.conf", root);
	return buf;
}

bool zml_host_valid(const char *host)
{
	if (!host || !host[0] || strlen(host) >= ZML_HOST_MAX)
		return false;
	if (host[0] == '-')
		return false;
	for (const unsigned char *p = (const unsigned char *)host; *p; p++) {
		if (!(isalnum(*p) || *p == '.' || *p == '-' || *p == ':'))
			return false;
	}
	return true;
}

static void trim_crlf(char *s)
{
	size_t n = strlen(s);
	while (n > 0 && (s[n - 1] == '\n' || s[n - 1] == '\r'))
		s[--n] = '\0';
}

int zml_config_load(const char *path, zml_config *cfg)
{
	zml_config_defaults(cfg);
	if (!path || !cfg)
		return -1;
	FILE *f = fopen(path, "r");
	if (!f)
		return (errno == ENOENT) ? 0 : -1;

	char line[512];
	int max_idx = -1;
	while (fgets(line, sizeof(line), f)) {
		trim_crlf(line);
		if (!line[0] || line[0] == '#')
			continue;
		char *eq = strchr(line, '=');
		if (!eq)
			continue;
		*eq = '\0';
		const char *k = line;
		const char *v = eq + 1;

		if (strcmp(k, "width") == 0) {
			int x = atoi(v);
			if (x == 640 || x == 1280 || x == 1920) cfg->width = x;
		} else if (strcmp(k, "height") == 0) {
			int x = atoi(v);
			if (x == 480 || x == 720 || x == 1080) cfg->height = x;
		} else if (strcmp(k, "fps") == 0) {
			int x = atoi(v);
			if (x == 30 || x == 60) cfg->fps = x;
		} else if (strcmp(k, "bitrate") == 0) {
			int x = atoi(v);
			if (x >= 1000 && x <= 50000) cfg->bitrate = x;
		} else if (strcmp(k, "active_server") == 0) {
			cfg->active_server = atoi(v);
		} else if (strncmp(k, "server.", 7) == 0) {
			int idx = -1;
			char field[32] = {0};
			if (sscanf(k + 7, "%d.%31s", &idx, field) == 2 &&
			    idx >= 0 && idx < ZML_MAX_SERVERS) {
				if (strcmp(field, "name") == 0) {
					snprintf(cfg->servers[idx].name, ZML_NAME_MAX, "%s", v);
					if (idx > max_idx) max_idx = idx;
				} else if (strcmp(field, "host") == 0 && zml_host_valid(v)) {
					snprintf(cfg->servers[idx].host, ZML_HOST_MAX, "%s", v);
					if (idx > max_idx) max_idx = idx;
				}
			}
		}
	}
	fclose(f);

	int packed = 0;
	for (int i = 0; i <= max_idx && i < ZML_MAX_SERVERS; i++) {
		if (!cfg->servers[i].host[0])
			continue;
		if (!cfg->servers[i].name[0]) {
			size_t hlen = strnlen(cfg->servers[i].host, ZML_NAME_MAX - 1);
			memcpy(cfg->servers[i].name, cfg->servers[i].host, hlen);
			cfg->servers[i].name[hlen] = '\0';
		}
		if (packed != i)
			cfg->servers[packed] = cfg->servers[i];
		packed++;
	}
	cfg->server_count = packed;
	if (cfg->server_count == 0)
		cfg->active_server = -1;
	else if (cfg->active_server < 0 || cfg->active_server >= cfg->server_count)
		cfg->active_server = 0;
	return 0;
}

static int ensure_parent_dir(const char *path)
{
	char dir[512];
	if (snprintf(dir, sizeof(dir), "%s", path) >= (int)sizeof(dir))
		return -1;
	char *slash = strrchr(dir, '/');
	if (!slash || slash == dir)
		return 0;
	*slash = '\0';
	for (char *p = dir + 1; *p; p++) {
		if (*p == '/') {
			*p = '\0';
			if (mkdir(dir, 0755) != 0 && errno != EEXIST)
				return -1;
			*p = '/';
		}
	}
	if (mkdir(dir, 0755) != 0 && errno != EEXIST)
		return -1;
	return 0;
}

int zml_config_save(const char *path, const zml_config *cfg)
{
	if (!path || !cfg)
		return -1;
	if (ensure_parent_dir(path) != 0)
		return -1;

	char tmp[544];
	if (snprintf(tmp, sizeof(tmp), "%s.XXXXXX", path) >= (int)sizeof(tmp))
		return -1;
	int fd = mkstemp(tmp);
	if (fd < 0)
		return -1;
	FILE *f = fdopen(fd, "w");
	if (!f) {
		close(fd);
		unlink(tmp);
		return -1;
	}
	fprintf(f, "width=%d\nheight=%d\nfps=%d\nbitrate=%d\nactive_server=%d\n",
	        cfg->width, cfg->height, cfg->fps, cfg->bitrate, cfg->active_server);
	for (int i = 0; i < cfg->server_count && i < ZML_MAX_SERVERS; i++) {
		if (!zml_host_valid(cfg->servers[i].host))
			continue;
		fprintf(f, "server.%d.name=%s\nserver.%d.host=%s\n",
		        i, cfg->servers[i].name, i, cfg->servers[i].host);
	}
	if (fflush(f) != 0) {
		fclose(f);
		unlink(tmp);
		return -1;
	}
	int sync_rc = fsync(fileno(f));
	int sync_err = (sync_rc != 0) ? errno : 0;
	int close_rc = fclose(f);
	if ((sync_rc != 0 && sync_err != EINVAL && sync_err != EROFS) || close_rc != 0) {
		unlink(tmp);
		return -1;
	}
	if (rename(tmp, path) != 0) {
		unlink(tmp);
		return -1;
	}
	return 0;
}

bool zml_parse_pin_line(const char *line, char *pin_out, size_t pin_sz)
{
	if (!line || !pin_out || pin_sz < 5)
		return false;
	const char *p = strstr(line, "PIN");
	if (!p)
		return false;
	const char *colon = strchr(p, ':');
	if (!colon)
		return false;
	colon++;
	while (*colon == ' ' || *colon == '\t')
		colon++;
	if (isdigit((unsigned char)colon[0]) && isdigit((unsigned char)colon[1]) &&
	    isdigit((unsigned char)colon[2]) && isdigit((unsigned char)colon[3])) {
		memcpy(pin_out, colon, 4);
		pin_out[4] = '\0';
		return true;
	}
	return false;
}

int zml_parse_applist(const char *text, char apps[][ZML_APP_MAX], int max_apps)
{
	if (!text || !apps || max_apps <= 0)
		return 0;
	int count = 0;
	const char *p = text;
	while (*p && count < max_apps) {
		const char *nl = strchr(p, '\n');
		size_t len = nl ? (size_t)(nl - p) : strlen(p);
		if (len > 0) {
			const char *q = p;
			size_t digits = 0;
			while (digits < len && isdigit((unsigned char)q[digits]))
				digits++;
			if (digits > 0 && digits + 2 < len && q[digits] == '.' && q[digits + 1] == ' ') {
				const char *name = q + digits + 2;
				size_t nlen = len - (digits + 2);
				while (nlen > 0 && (name[nlen - 1] == '\r' || name[nlen - 1] == ' '))
					nlen--;
				if (nlen > 0) {
					if (nlen >= ZML_APP_MAX)
						nlen = ZML_APP_MAX - 1;
					memcpy(apps[count], name, nlen);
					apps[count][nlen] = '\0';
					count++;
				}
			}
		}
		p = nl ? nl + 1 : p + len;
	}
	return count;
}

int zml_reap_child(pid_t pid, int timeout_ms, int *status)
{
	struct timespec start;
	int signaled = 0;
	if (pid <= 0 || timeout_ms < 1)
		return -1;
	if (clock_gettime(CLOCK_MONOTONIC, &start) != 0)
		return -1;
	for (;;) {
		int st = 0;
		pid_t wr = waitpid(pid, &st, WNOHANG);
		if (wr == pid) {
			if (status)
				*status = st;
			return signaled ? -1 : 0;
		}
		if (wr < 0 && errno != EINTR)
			return -1;
		struct timespec now;
		if (clock_gettime(CLOCK_MONOTONIC, &now) != 0)
			return -1;
		long elapsed = (long)(now.tv_sec - start.tv_sec) * 1000L +
		               (long)(now.tv_nsec - start.tv_nsec) / 1000000L;
		long limit = (long)timeout_ms + (signaled ? 300L : 0L);
		if (elapsed >= limit) {
			if (!signaled) {
				kill(-pid, SIGTERM);
				kill(pid, SIGTERM);
				signaled = 1;
			} else {
				kill(-pid, SIGKILL);
				kill(pid, SIGKILL);
				for (int i = 0; i < 30; i++) {
					if (waitpid(pid, &st, WNOHANG) == pid)
						break;
					struct timespec pause = {0, 10 * 1000 * 1000};
					nanosleep(&pause, NULL);
				}
				if (status)
					*status = st;
				return -1;
			}
		}
		struct timespec pause = {0, 20 * 1000 * 1000};
		nanosleep(&pause, NULL);
	}
}
