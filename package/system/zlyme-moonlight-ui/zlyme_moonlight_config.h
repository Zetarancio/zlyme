/* SPDX-License-Identifier: MIT */
#ifndef ZLYME_MOONLIGHT_CONFIG_H
#define ZLYME_MOONLIGHT_CONFIG_H

#include <stdbool.h>
#include <stddef.h>
#include <sys/types.h>

#define ZML_MAX_SERVERS 16
#define ZML_NAME_MAX    64
#define ZML_HOST_MAX    128
#define ZML_APP_MAX     128
#define ZML_MAX_APPS    128

typedef struct {
	char name[ZML_NAME_MAX];
	char host[ZML_HOST_MAX];
} zml_server;

typedef struct {
	int width;
	int height;
	int fps;
	int bitrate;
	int active_server;
	int server_count;
	zml_server servers[ZML_MAX_SERVERS];
} zml_config;

void zml_config_defaults(zml_config *cfg);
const char *zml_config_path(char *buf, size_t sz);
int zml_config_load(const char *path, zml_config *cfg);
int zml_config_save(const char *path, const zml_config *cfg);
bool zml_host_valid(const char *host);
bool zml_parse_pin_line(const char *line, char *pin_out, size_t pin_sz);
int zml_parse_applist(const char *text, char apps[][ZML_APP_MAX], int max_apps);
/* 0 when the child exits inside timeout_ms. -1 after SIGTERM and SIGKILL. */
int zml_reap_child(pid_t pid, int timeout_ms, int *status);

#endif /* ZLYME_MOONLIGHT_CONFIG_H */
