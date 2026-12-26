/* Replace this process with the emulator and name that image.
 *
 * The write end is inherited from zlyme-pak-spawn. This program writes
 * the absolute path it is about to exec, marks the descriptor
 * close-on-exec, and execs. The kernel closes the descriptor when that
 * exec replaces this image. Exec failure writes F after the path.
 * The waiter confirms only when the still-live process image is that
 * path. A close by itself is not confirmation.
 */
#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

static int write_all(int fd, const char *buf, size_t len)
{
	size_t at = 0;

	while (at < len) {
		ssize_t n = write(fd, buf + at, len - at);

		if (n < 0 && errno == EINTR)
			continue;
		if (n <= 0)
			return -1;
		at += (size_t)n;
	}
	return 0;
}

static int resolve_target(const char *file, char *out, size_t outlen)
{
	char found[PATH_MAX];

	if (file == NULL || file[0] == '\0' || outlen < 2)
		return -1;
	if (strchr(file, '/') != NULL) {
		if (access(file, X_OK) != 0 || realpath(file, found) == NULL)
			return -1;
	} else {
		const char *path = getenv("PATH");
		char spec[PATH_MAX];
		size_t i = 0;

		if (path == NULL || path[0] == '\0')
			path = "/usr/bin:/bin";
		found[0] = '\0';
		while (path[i] != '\0') {
			size_t start = i;
			size_t len;
			int end;

			while (path[i] != '\0' && path[i] != ':')
				i++;
			len = i - start;
			end = path[i] == ':';
			if (end)
				i++;
			if (len == 0 || len + 1 + strlen(file) + 1 >= sizeof spec)
				continue;
			memcpy(spec, path + start, len);
			spec[len] = '/';
			memcpy(spec + len + 1, file, strlen(file) + 1);
			if (access(spec, X_OK) == 0 && realpath(spec, found) != NULL)
				break;
			found[0] = '\0';
		}
		if (found[0] == '\0')
			return -1;
	}
	if (strlen(found) + 1 > outlen)
		return -1;
	memcpy(out, found, strlen(found) + 1);
	return 0;
}

int main(int argc, char **argv)
{
	const char *spec = getenv("ZLYME_EXEC_ACK_FD");
	char *end = NULL;
	char path[PATH_MAX];
	long value;
	int fd = -1;

	if (argc < 2 || argv[1] == NULL || argv[1][0] == '\0')
		return 127;
	struct sigaction saved_pipe;
	struct sigaction ignore_pipe;

	sigaction(SIGPIPE, NULL, &saved_pipe);
	ignore_pipe = saved_pipe;
	ignore_pipe.sa_handler = SIG_IGN;
	sigaction(SIGPIPE, &ignore_pipe, NULL);
	if (spec != NULL && spec[0] != '\0') {
		value = strtol(spec, &end, 10);
		if (end != spec && end != NULL && *end == '\0' && value >= 0 && value < 1024)
			fd = (int)value;
	}
	if (fd >= 0) {
		int flags = fcntl(fd, F_GETFD);
		int mode = fcntl(fd, F_GETFL);
		struct stat st;
		char line[PATH_MAX + 2];
		int accounted = 0;

		if (flags < 0 || mode < 0 || fstat(fd, &st) != 0 || !S_ISFIFO(st.st_mode) ||
		    (mode & O_ACCMODE) == O_RDONLY) {
			close(fd);
			fd = -1;
		} else if (resolve_target(argv[1], path, sizeof path) == 0) {
			memcpy(line, path, strlen(path));
			line[strlen(path)] = '\n';
			if (write_all(fd, line, strlen(path) + 1) == 0 &&
			    fcntl(fd, F_SETFD, flags | FD_CLOEXEC) == 0)
				accounted = 1;
		}
		if (!accounted) {
			close(fd);
			fd = -1;
		}
	}
	sigaction(SIGPIPE, &saved_pipe, NULL);
	execvp(argv[1], &argv[1]);
	sigaction(SIGPIPE, &ignore_pipe, NULL);
	if (fd >= 0)
		write_all(fd, "F\n", 2);
	return 127;
}
