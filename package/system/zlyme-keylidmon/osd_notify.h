/* Latest hardware volume/brightness notice for the native shell.
 * One file, replaced in place. No queue.
 */
#ifndef ZLYME_OSD_NOTIFY_H
#define ZLYME_OSD_NOTIFY_H

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static inline const char *zlyme_osd_path(void)
{
	const char *path = getenv("ZLYME_OSD_FILE");

	if (path != NULL && path[0] != '\0')
		return path;
	return "/run/zlyme/osd";
}

static inline int zlyme_osd_publish(const char *kind, const char *value,
				    int saved, const char *status)
{
	const char *path = zlyme_osd_path();
	char tmp[160];
	FILE *f;
	static unsigned seq;
	int n;

	if (kind == NULL || value == NULL || status == NULL)
		return -1;
	if (seq == 0) {
		FILE *prev = fopen(path, "r");
		if (prev != NULL) {
			char line[32];
			while (fgets(line, sizeof line, prev) != NULL) {
				if (strncmp(line, "seq=", 4) == 0) {
					char *end = NULL;
					unsigned long seen = strtoul(line + 4, &end, 10);
					if (end != line + 4 && seen > seq && seen < 1000000UL)
						seq = (unsigned)seen;
					break;
				}
			}
			fclose(prev);
		}
	}
	n = snprintf(tmp, sizeof tmp, "%s.XXXXXX", path);
	if (n < 0 || (size_t)n >= sizeof tmp)
		return -1;
	{
		int fd = mkstemp(tmp);
		if (fd < 0)
			return -1;
		f = fdopen(fd, "w");
		if (f == NULL) {
			close(fd);
			unlink(tmp);
			return -1;
		}
	}
	seq += 1;
	if (fprintf(f, "seq=%u\nkind=%s\nvalue=%s\nsaved=%d\neffective=unknown\nstatus=%s\n",
		    seq, kind, value, saved, status) < 0 ||
	    fflush(f) != 0) {
		fclose(f);
		unlink(tmp);
		return -1;
	}
	if (fclose(f) != 0) {
		unlink(tmp);
		return -1;
	}
	if (rename(tmp, path) != 0) {
		unlink(tmp);
		return -1;
	}
	return 0;
}

#endif
