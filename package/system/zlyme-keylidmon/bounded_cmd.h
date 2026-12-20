/* Bounded helper execution for volume and brightness.
 * One process group, one timeout, no shell. Suspend stays unbounded.
 */
#ifndef ZLYME_BOUNDED_CMD_H
#define ZLYME_BOUNDED_CMD_H

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#define ZLYME_CMD_TIMEOUT_MS 1500

static inline long zlyme_mono_ms(void)
{
	struct timespec ts;

	if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
		return 0;
	return ts.tv_sec * 1000L + ts.tv_nsec / 1000000L;
}

static inline int zlyme_run_bounded(char *const argv[], int timeout_ms,
				    char *out, size_t out_sz, int *status_out)
{
	int pipefd[2] = { -1, -1 };
	pid_t pid;
	int status = 0;
	long start;
	size_t used = 0;
	int timed_out = 0;
	int poll_failed = 0;

	if (argv == NULL || argv[0] == NULL || timeout_ms < 1)
		return -1;
	if (out != NULL && out_sz > 0)
		out[0] = '\0';
	if (pipe(pipefd) != 0)
		return -1;
	pid = fork();
	if (pid < 0) {
		close(pipefd[0]);
		close(pipefd[1]);
		return -1;
	}
	if (pid == 0) {
		int nullfd;

		setpgid(0, 0);
		close(pipefd[0]);
		if (dup2(pipefd[1], STDOUT_FILENO) < 0)
			_exit(127);
		close(pipefd[1]);
		nullfd = open("/dev/null", O_RDWR);
		if (nullfd >= 0) {
			dup2(nullfd, STDIN_FILENO);
			dup2(nullfd, STDERR_FILENO);
			if (nullfd > STDERR_FILENO)
				close(nullfd);
		}
		execv(argv[0], argv);
		_exit(127);
	}
	close(pipefd[1]);
	setpgid(pid, pid);
	fcntl(pipefd[0], F_SETFL, O_NONBLOCK);
	start = zlyme_mono_ms();
	for (;;) {
		struct pollfd fd;
		long now = zlyme_mono_ms();
		int remain;
		char buf[64];
		ssize_t got;

		{
			siginfo_t info;

			memset(&info, 0, sizeof info);
			if (waitid(P_PID, pid, &info, WEXITED | WNOHANG | WNOWAIT) == 0 &&
			    info.si_pid == pid) {
				if (info.si_code == CLD_EXITED)
					status = info.si_status << 8;
				else
					status = info.si_status;
				break;
			}
		}
		if (now != 0 && start != 0 && now - start >= timeout_ms) {
			timed_out = 1;
			break;
		}
		remain = timeout_ms;
		if (now != 0 && start != 0)
			remain = timeout_ms - (int)(now - start);
		if (remain < 1)
			remain = 1;
		fd.fd = pipefd[0];
		fd.events = POLLIN;
		fd.revents = 0;
		if (poll(&fd, 1, remain) < 0) {
			if (errno == EINTR)
				continue;
			poll_failed = 1;
			break;
		}
		if (fd.revents & POLLIN) {
			got = read(pipefd[0], buf, sizeof buf);
			if (got > 0 && out != NULL && used + 1 < out_sz) {
				size_t room = out_sz - 1 - used;
				size_t take = (size_t)got < room ? (size_t)got : room;

				memcpy(out + used, buf, take);
				used += take;
				out[used] = '\0';
			}
		}
		/* poll reports HUP immediately if a helper closes stdout but
		 * keeps running. Do not spin at full CPU until its deadline.
		 */
		if ((fd.revents & (POLLHUP | POLLERR | POLLNVAL)) &&
		    !(fd.revents & POLLIN)) {
			const struct timespec pause = { 0, 10 * 1000 * 1000 };

			nanosleep(&pause, NULL);
		}
	}
	/* Kill the group while the leader pid is still reserved, then reap. */
	kill(-pid, SIGKILL);
	if (timed_out || poll_failed)
		kill(pid, SIGKILL);
	while (waitpid(pid, &status, 0) < 0 && errno == EINTR) {
	}
	for (;;) {
		char buf[64];
		ssize_t got = read(pipefd[0], buf, sizeof buf);

		if (got <= 0)
			break;
		if (out != NULL && used + 1 < out_sz) {
			size_t room = out_sz - 1 - used;
			size_t take = (size_t)got < room ? (size_t)got : room;

			memcpy(out + used, buf, take);
			used += take;
			out[used] = '\0';
		}
	}
	close(pipefd[0]);
	if (timed_out || poll_failed) {
		if (status_out != NULL)
			*status_out = -1;
		return -1;
	}
	if (status_out != NULL)
		*status_out = status;
	if (!WIFEXITED(status) || WEXITSTATUS(status) != 0)
		return -1;
	return 0;
}

#endif
