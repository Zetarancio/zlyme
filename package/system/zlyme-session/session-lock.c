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

static volatile sig_atomic_t parent_died;

/* The lock descriptor stays open here. The kernel must not drop it
 * before this process has killed the script group and recorded a pak
 * it cannot prove is gone.
 */
static void note_parent_death(int sig)
{
	(void)sig;
	parent_died = 1;
}

static void write_latch(const char *latch)
{
	int fd;

	fd = open(latch, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOCTTY, 0644);
	if (fd < 0)
		return;
	if (write(fd, "125\n", 4) != 4) {
		close(fd);
		unlink(latch);
		return;
	}
	close(fd);
}

static void trim_line(char *s)
{
	size_t n;

	n = strlen(s);
	while (n > 0 && (s[n - 1] == '\n' || s[n - 1] == '\r' || s[n - 1] == ' '))
		s[--n] = '\0';
}

/* A setsid pak is not in the script group. Ask the existing spawn
 * helper to stop that recorded session. Any other result is unresolved.
 */
static void reap_detached(const char *latch)
{
	const char *link = getenv("ZLYME_PAK_LEADER");
	const char *spawn = getenv("ZLYME_PAK_SPAWN");
	char path[512];
	int fd, n;
	pid_t pid;
	int status;

	if (!link || !link[0])
		link = "/run/zlyme/pak-leader";
	fd = open(link, O_RDONLY | O_CLOEXEC | O_NOCTTY);
	if (fd < 0)
		return;
	n = (int)read(fd, path, sizeof path - 1);
	close(fd);
	if (n <= 0)
		return;
	path[n] = '\0';
	trim_line(path);
	if (path[0] == '\0')
		return;
	if (!spawn || !spawn[0])
		spawn = "/usr/sbin/zlyme-pak-spawn";
	pid = fork();
	if (pid < 0) {
		write_latch(latch);
		return;
	}
	if (pid == 0) {
		execl(spawn, spawn, "--reap", path, (char *)NULL);
		_exit(125);
	}
	if (waitpid(pid, &status, 0) < 0 || !WIFEXITED(status) ||
	    WEXITSTATUS(status) != 0)
		write_latch(latch);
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
	{
		const char *owner = getenv("ZLYME_SESSION_OWNER");
		char parent[256];
		char *slash;
		int ofd;

		if (!owner || !owner[0])
			owner = "/run/zlyme/session-owner";
		if (snprintf(parent, sizeof parent, "%s", owner) >= (int)sizeof parent) {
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
		ofd = open(owner, O_WRONLY | O_CREAT | O_EXCL | O_CLOEXEC | O_NOCTTY, 0644);
		if (ofd < 0) {
			fprintf(stderr, "zlyme-session: pak cleanup unresolved; frontend not started\n");
			return 0;
		}
		if (write(ofd, "open\n", 5) != 5) {
			close(ofd);
			unlink(owner);
			fprintf(stderr, "zlyme-session: session lock failed: owner record\n");
			return 1;
		}
		close(ofd);
	}
	pid = fork();
	if (pid < 0) {
		const char *owner = getenv("ZLYME_SESSION_OWNER");

		if (!owner || !owner[0])
			owner = "/run/zlyme/session-owner";
		unlink(owner);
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
		{
			struct sigaction sa;

			memset(&sa, 0, sizeof sa);
			sa.sa_handler = note_parent_death;
			sigemptyset(&sa.sa_mask);
			if (sigaction(SIGTERM, &sa, NULL) != 0)
				_exit(127);
		}
		script_pid = fork();
		if (script_pid < 0)
			_exit(127);
		if (script_pid == 0) {
			if (setpgid(0, 0) != 0)
				_exit(127);
			signal(SIGTERM, SIG_DFL);
			close(fd);
			execl("/bin/sh", "sh", script, (char *)NULL);
			fprintf(stderr, "zlyme-session: cannot start the session script: %s\n",
				strerror(errno));
			_exit(127);
		}
		if (setpgid(script_pid, script_pid) != 0 && errno != EACCES)
			_exit(127);
		for (;;) {
			if (parent_died) {
				signal(SIGTERM, SIG_IGN);
				kill(-script_pid, SIGKILL);
				while (waitpid(script_pid, &status, 0) < 0 && errno == EINTR)
					;
				reap_detached(latch);
				_exit(143);
			}
			if (waitpid(script_pid, &status, 0) == script_pid)
				break;
			if (errno == EINTR && parent_died) {
				signal(SIGTERM, SIG_IGN);
				kill(-script_pid, SIGKILL);
				while (waitpid(script_pid, &status, 0) < 0 && errno == EINTR)
					;
				reap_detached(latch);
				_exit(143);
			}
			if (errno == EINTR)
				continue;
			_exit(1);
		}
		if (parent_died) {
			reap_detached(latch);
			_exit(143);
		}
		close(fd);
		if (WIFEXITED(status))
			_exit(WEXITSTATUS(status));
		_exit(1);
	}
	if (waitpid(pid, &status, 0) < 0)
		return 1;
	/* Only a zero exit with no cleanup latch is an orderly session
	 * end. A signal, a failed start, status 125, status 143, or a
	 * latch that is already present leaves the owner record. Reboot
	 * clears /run. */
	if (WIFEXITED(status) && WEXITSTATUS(status) == 0 &&
	    !latch_set(latch)) {
		const char *owner = getenv("ZLYME_SESSION_OWNER");

		if (!owner || !owner[0])
			owner = "/run/zlyme/session-owner";
		unlink(owner);
		return 0;
	}
	return 1;
}
