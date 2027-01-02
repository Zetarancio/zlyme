#include "ff_gain.h"
#include "virtpad.h"

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>

#define PAD_NAME "Miyoo Flip Gamepad"
#define MAX_VIRTPADS 8
#define GAIN_FILE_DEFAULT "/storage/.config/zlyme/miyoo-flip-gamepad/rumble.config"

static const char *gain_file(void)
{
	const char *path = getenv("ZLYME_RUMBLE_FILE");
	return (path && path[0]) ? path : GAIN_FILE_DEFAULT;
}

static int has_ff(int fd, int code)
{
	unsigned long bits[(FF_MAX / (sizeof(unsigned long) * 8)) + 1];
	unsigned shift = sizeof(unsigned long) * 8;

	memset(bits, 0, sizeof(bits));
	if (ioctl(fd, EVIOCGBIT(EV_FF, sizeof(bits)), bits) < 0)
		return 0;
	return (bits[code / shift] >> (code % shift)) & 1UL;
}

static int open_pad(void)
{
	DIR *dir = opendir("/dev/input");
	struct dirent *de;

	if (!dir)
		return -1;
	while ((de = readdir(dir))) {
		char path[64];
		char name[128];
		int fd;

		if (strncmp(de->d_name, "event", 5) != 0)
			continue;
		snprintf(path, sizeof(path), "/dev/input/%s", de->d_name);
		fd = open(path, O_RDWR | O_CLOEXEC);
		if (fd < 0)
			continue;
		memset(name, 0, sizeof(name));
		if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) >= 0 &&
		    strcmp(name, PAD_NAME) == 0 &&
		    has_ff(fd, FF_RUMBLE) && has_ff(fd, FF_GAIN)) {
			closedir(dir);
			return fd;
		}
		close(fd);
	}
	closedir(dir);
	return -1;
}

/*
 * InputPlumber grabs the built-in pad and publishes virtual pads. The kernel
 * then drops an EV_FF write from every other handle of the built-in pad, and
 * write() still succeeds. A virtual pad forwards the effect through the handle
 * that holds the grab.
 */
static int open_virtpads(int *fds, int max)
{
	DIR *dir = opendir("/dev/input");
	struct dirent *de;
	int n = 0;

	if (!dir)
		return 0;
	while (n < max && (de = readdir(dir))) {
		char path[64];
		int fd;

		if (strncmp(de->d_name, "event", 5) != 0)
			continue;
		snprintf(path, sizeof(path), "/dev/input/%s", de->d_name);
		fd = open(path, O_RDWR | O_CLOEXEC);
		if (fd < 0)
			continue;
		if (zlyme_is_virtpad(fd, de->d_name) && has_ff(fd, FF_RUMBLE))
			fds[n++] = fd;
		else
			close(fd);
	}
	closedir(dir);
	return n;
}

static int pad_is_held(void)
{
	int fd;

	if (open_virtpads(&fd, 1) == 0)
		return 0;
	close(fd);
	return 1;
}

static int set_gain(int fd, int pct)
{
	struct input_event ev;
	int value = ff_gain_value(pct);

	if (value < 0)
		return -1;
	memset(&ev, 0, sizeof(ev));
	ev.type = EV_FF;
	ev.code = FF_GAIN;
	ev.value = value;
	return write(fd, &ev, sizeof(ev)) == (ssize_t)sizeof(ev) ? 0 : -1;
}

static int do_restore(int fd)
{
	FILE *f = fopen(gain_file(), "r");
	char body[128];
	int pct = FF_DEFAULT_GAIN_PERCENT;
	size_t n;

	if (!f)
		return set_gain(fd, FF_DEFAULT_GAIN_PERCENT);
	n = fread(body, 1, sizeof(body) - 1, f);
	body[n] = 0;
	fclose(f);
	if (ff_parse_gain(body, &pct)) {
		fprintf(stderr, "rumble.config invalid; using %d\n",
			FF_DEFAULT_GAIN_PERCENT);
		pct = FF_DEFAULT_GAIN_PERCENT;
	}
	return set_gain(fd, pct);
}

/* One bounded rumble. The kernel stops it after length_ms if this process dies. */
static int do_rumble(int fd, unsigned magnitude, unsigned length_ms)
{
	struct ff_effect e;
	struct input_event ev;

	memset(&e, 0, sizeof(e));
	e.type = FF_RUMBLE;
	e.id = -1;
	e.u.rumble.strong_magnitude = magnitude;
	e.replay.length = length_ms;
	if (ioctl(fd, EVIOCSFF, &e) < 0)
		return -1;
	memset(&ev, 0, sizeof(ev));
	ev.type = EV_FF;
	ev.code = e.id;
	ev.value = 1;
	if (write(fd, &ev, sizeof(ev)) != (ssize_t)sizeof(ev)) {
		ioctl(fd, EVIOCRMFF, e.id);
		return -1;
	}
	usleep((length_ms + 50) * 1000);
	ev.value = 0;
	if (write(fd, &ev, sizeof(ev)) != (ssize_t)sizeof(ev)) {
		ioctl(fd, EVIOCRMFF, e.id);
		return -1;
	}
	ioctl(fd, EVIOCRMFF, e.id);
	return 0;
}

/*
 * An external controller has a virtual pad too, and nothing here tells them
 * apart, so every virtual pad gets the pulse. An upload waits for
 * InputPlumber inside the kernel, where a signal cannot end it. A child makes
 * it, so a stuck InputPlumber costs the caller a bounded wait.
 */
static int do_virtual_rumble(unsigned magnitude, unsigned length_ms)
{
	unsigned waited;
	pid_t pid = fork();

	if (pid < 0)
		return -1;
	if (pid == 0) {
		int fds[MAX_VIRTPADS];
		int n, i, played = 0;
		pid_t kids[MAX_VIRTPADS];
		int st;

		/* The caller reads this process's output until it closes. */
		if (!freopen("/dev/null", "w", stdout) || !freopen("/dev/null", "w", stderr))
			_exit(1);
		n = open_virtpads(fds, MAX_VIRTPADS);
		for (i = 0; i < n; i++) {
			kids[i] = fork();
			if (kids[i] == 0)
				_exit(do_rumble(fds[i], magnitude, length_ms) == 0 ? 0 : 1);
		}
		for (i = 0; i < n; i++) {
			if (kids[i] > 0 && waitpid(kids[i], &st, 0) == kids[i] &&
			    WIFEXITED(st) && WEXITSTATUS(st) == 0)
				played = 1;
		}
		_exit(played ? 0 : 1);
	}
	for (waited = 0; waited < length_ms + 350; waited += 10) {
		int st;
		pid_t got = waitpid(pid, &st, WNOHANG);

		if (got == pid)
			return WIFEXITED(st) && WEXITSTATUS(st) == 0 ? 0 : -1;
		if (got < 0 && errno != EINTR)
			return -1;
		usleep(10000);
	}
	return -1;
}

static int rumble(unsigned magnitude, unsigned length_ms)
{
	int fd, rc;

	if (pad_is_held())
		return do_virtual_rumble(magnitude, length_ms);
	fd = open_pad();
	if (fd < 0) {
		fprintf(stderr, "Miyoo Flip Gamepad FF is unavailable\n");
		return -1;
	}
	rc = do_rumble(fd, magnitude, length_ms);
	close(fd);
	return rc;
}

static int ensure_parent_dir(const char *path)
{
	char dir[512];
	char *slash;
	char *p;

	if (snprintf(dir, sizeof(dir), "%s", path) >= (int)sizeof(dir))
		return -1;
	slash = strrchr(dir, '/');
	if (!slash || slash == dir)
		return 0;
	*slash = '\0';
	for (p = dir + 1; *p; p++) {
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

int main(int argc, char **argv)
{
	int fd, pct, rc;

	if (argc < 2) {
		fprintf(stderr, "usage: %s gain PCT | save PCT | show | restore | test | pulse\n", argv[0]);
		return 2;
	}
	if (strcmp(argv[1], "show") == 0) {
		FILE *in = fopen(gain_file(), "r");
		char body[128];
		int shown = FF_DEFAULT_GAIN_PERCENT;
		size_t n = 0;
		if (!in && errno != ENOENT) {
			fprintf(stderr, "rumble.config unreadable\n");
			return 1;
		}
		if (in) {
			n = fread(body, 1, sizeof(body) - 1, in);
			if (ferror(in)) {
				fclose(in);
				fprintf(stderr, "rumble.config unreadable\n");
				return 1;
			}
			body[n] = 0;
			fclose(in);
			if (n == 0 || ff_parse_gain(body, &shown)) {
				fprintf(stderr, "rumble.config invalid\n");
				return 1;
			}
		}
		printf("gain=%d\n", shown);
		return 0;
	}
	if (strcmp(argv[1], "save") == 0 && argc == 3) {
		char tmp[512];
		int tmp_fd;
		FILE *out;
		int sync_rc;
		if (ff_parse_percent_token(argv[2], &pct)) {
			fprintf(stderr, "gain must be an integer 0..100\n");
			return 1;
		}
		if (ensure_parent_dir(gain_file()) != 0 ||
		    snprintf(tmp, sizeof(tmp), "%s.XXXXXX", gain_file()) >= (int)sizeof(tmp)) {
			fprintf(stderr, "rumble.config was not written\n");
			return 1;
		}
		tmp_fd = mkstemp(tmp);
		if (tmp_fd < 0) {
			fprintf(stderr, "rumble.config was not written\n");
			return 1;
		}
		out = fdopen(tmp_fd, "w");
		if (!out) {
			close(tmp_fd);
			unlink(tmp);
			fprintf(stderr, "rumble.config was not written\n");
			return 1;
		}
		if (fprintf(out, "gain=%d\n", pct) < 0 || fflush(out) != 0) {
			fclose(out);
			unlink(tmp);
			fprintf(stderr, "rumble.config was not written\n");
			return 1;
		}
		sync_rc = fsync(fileno(out));
		if ((sync_rc != 0 && errno != EINVAL && errno != EROFS) || fclose(out) != 0) {
			unlink(tmp);
			fprintf(stderr, "rumble.config was not written\n");
			return 1;
		}
		if (rename(tmp, gain_file()) != 0) {
			fprintf(stderr, "rumble.config was not written\n");
			unlink(tmp);
			return 1;
		}
		fd = open_pad();
		if (fd < 0) {
			fprintf(stderr, "rumble saved; Miyoo Flip Gamepad FF is unavailable\n");
			return 2;
		}
		rc = set_gain(fd, pct);
		close(fd);
		if (pad_is_held()) {
			fprintf(stderr, "rumble saved; InputPlumber holds the pad, so the gain applies at the next boot\n");
			return 3;
		}
		if (rc != 0) {
			fprintf(stderr, "rumble saved; hardware gain was not applied\n");
			return 2;
		}
		return 0;
	}
	if (strcmp(argv[1], "test") == 0)
		return rumble(0xffff, 250) == 0 ? 0 : 1;
	/* The frontend notice: half strength for 100 ms. */
	if (strcmp(argv[1], "pulse") == 0)
		return rumble(0x7fff, 100) == 0 ? 0 : 1;
	fd = open_pad();
	if (fd < 0) {
		fprintf(stderr, "Miyoo Flip Gamepad FF is unavailable\n");
		return 1;
	}
	if (strcmp(argv[1], "gain") == 0 && argc == 3) {
		if (ff_parse_percent_token(argv[2], &pct)) {
			fprintf(stderr, "gain must be an integer 0..100\n");
			close(fd);
			return 1;
		}
		rc = set_gain(fd, pct);
	} else if (strcmp(argv[1], "restore") == 0) {
		rc = do_restore(fd);
	} else {
		rc = 2;
	}
	close(fd);
	return rc == 0 ? 0 : 1;
}
