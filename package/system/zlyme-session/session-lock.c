/*
 * Hold the session lock until the session script exits.
 * The script does not inherit the lock descriptor, so a child cannot
 * keep the lock after that process is gone.
 */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

static int latch_set(const char *path)
{
	struct stat st;

	if (lstat(path, &st) == 0)
		return 1;
	return 0;
}

/* The lock holder is our parent. When it dies, this process group has
 * to go with it, including a frontend the shell is waiting on. A shell
 * trap does not run during that wait.
 */
static void kill_group(int sig)
{
	(void)sig;
	signal(SIGTERM, SIG_IGN);
	kill(0, SIGKILL);
	_exit(143);
}

int main(int argc, char **argv)
{
	const char *script = getenv("ZLYME_SESSION_SCRIPT");
	const char *lock = getenv("ZLYME_SESSION_LOCK");
	const char *latch = getenv("ZLYME_PAK_CLEANUP_FAILED");
	const char *before = getenv("ZLYME_SESSION_BEFORE_LOCK");
	int fd;
	pid_t pid;
	int status;

	(void)argc;
	(void)argv;
	if (!script || !script[0])
		script = "/usr/share/zlyme/zlyme-session.sh";
	if (!lock || !lock[0])
		lock = "/run/zlyme/session.lock";
	if (!latch || !latch[0])
		latch = "/run/zlyme/pak-cleanup-failed";
	if (latch_set(latch)) {
		fprintf(stderr, "zlyme-session: pak cleanup unresolved; frontend not started\n");
		return 0;
	}
	if (before && before[0]) {
		if (system(before) != 0)
			return 1;
	}
	{
		char parent[256];
		char *slash;

		if (snprintf(parent, sizeof parent, "%s", lock) >= (int)sizeof parent) {
			fprintf(stderr, "zlyme-session: session lock failed: name too long\n");
			return 1;
		}
		slash = strrchr(parent, '/');
		if (slash && slash != parent) {
			*slash = '\0';
			if (mkdir(parent, 0755) != 0 && errno != EEXIST) {
				fprintf(stderr, "zlyme-session: session lock failed: %s\n",
					strerror(errno));
				return 1;
			}
		}
	}
	fd = open(lock, O_RDWR | O_CREAT | O_CLOEXEC | O_NOCTTY, 0644);
	if (fd < 0) {
		fprintf(stderr, "zlyme-session: session lock failed: %s\n", strerror(errno));
		return 1;
	}
	if (flock(fd, LOCK_EX | LOCK_NB) != 0) {
		if (errno == EWOULDBLOCK || errno == EAGAIN) {
			fprintf(stderr, "zlyme-session: session already running\n");
			return 0;
		}
		fprintf(stderr, "zlyme-session: session lock failed: %s\n", strerror(errno));
		return 1;
	}
	if (latch_set(latch)) {
		fprintf(stderr, "zlyme-session: pak cleanup unresolved; frontend not started\n");
		return 0;
	}
	pid = fork();
	if (pid < 0) {
		fprintf(stderr, "zlyme-session: session lock failed: %s\n", strerror(errno));
		return 1;
	}
	if (pid == 0) {
		pid_t script_pid;

		if (setpgid(0, 0) != 0)
			_exit(127);
		if (prctl(PR_SET_PDEATHSIG, SIGTERM) != 0)
			_exit(127);
		if (getppid() == 1)
			_exit(127);
		if (signal(SIGTERM, kill_group) == SIG_ERR)
			_exit(127);
		close(fd);
		script_pid = fork();
		if (script_pid < 0)
			_exit(127);
		if (script_pid == 0) {
			signal(SIGTERM, SIG_DFL);
			execl("/bin/sh", "sh", script, (char *)NULL);
			fprintf(stderr, "zlyme-session: cannot start the session script: %s\n",
				strerror(errno));
			_exit(127);
		}
		for (;;) {
			if (waitpid(script_pid, &status, 0) < 0) {
				if (errno == EINTR)
					continue;
				_exit(1);
			}
			break;
		}
		if (WIFEXITED(status))
			_exit(WEXITSTATUS(status));
		_exit(1);
	}
	if (waitpid(pid, &status, 0) < 0)
		return 1;
	if (WIFEXITED(status))
		return WEXITSTATUS(status);
	return 1;
}
