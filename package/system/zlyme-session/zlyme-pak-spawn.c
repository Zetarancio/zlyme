/*
 * Run one pak in a new session and do not exit while that session
 * still has a process.
 *
 * BusyBox setsid returns success from its parent without waiting when
 * setsid() fails, and the shell's wait then returns while the real
 * session keeps running. A leader can also exit while a member stays
 * in the session: Abombniball was reparented to init, still in the
 * dead leader's session, and still holding DRM after wait status 0.
 * This process is the one nextui-session waits on. It is not in the
 * pak session, so it can signal that session without signaling the
 * frontend.
 *
 * argv: <leader-file> <command> [args...]
 * The leader file is written only after the child has called setsid().
 * It records leader PID/start time and waiter PID/start time. The child
 * cannot exec until the parent publishes that identity.
 */
#define _GNU_SOURCE

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <dirent.h>
#include <poll.h>
#include <unistd.h>

#define TERM_POLLS 30
#define KILL_POLLS 10
#define POLL_US 50000
#define CLEANUP_FAILED 125

static volatile sig_atomic_t stop_requested;
static pid_t child_pid;

struct proc_info {
	pid_t pid;
	pid_t pgid;
	pid_t sid;
	char state;
	unsigned long long starttime;
};

struct member_list {
	struct proc_info *items;
	size_t count;
	size_t capacity;
};

struct leader_identity {
	char ok;
	unsigned long long starttime;
};

static void on_term(int sig)
{
	(void)sig;
	stop_requested = 1;
}

static const char *proc_root(void)
{
#ifdef ZLYME_TESTING
	const char *root = getenv("ZLYME_TEST_PROC_ROOT");

	if (root && root[0] != '\0')
		return root;
#endif
	return "/proc";
}

static int parse_number(const char *text, long *value)
{
	char *end;
	long parsed;

	errno = 0;
	parsed = strtol(text, &end, 10);
	if (errno != 0 || end == text || *end != '\0')
		return -1;
	*value = parsed;
	return 0;
}

static int parse_starttime(const char *text, unsigned long long *value)
{
	char *end;
	unsigned long long parsed;

	errno = 0;
	parsed = strtoull(text, &end, 10);
	if (errno != 0 || end == text || *end != '\0')
		return -1;
	*value = parsed;
	return 0;
}

static int parse_info(char *line, pid_t pid, struct proc_info *info)
{
	char *rest;
	char *save = NULL;
	char *token;
	long value;
	int field = 0;

	rest = strrchr(line, ')');
	if (!rest || rest[1] == '\0')
		return -1;
	memset(info, 0, sizeof *info);
	info->pid = pid;
	for (token = strtok_r(rest + 1, " \t\r\n", &save);
	     token;
	     token = strtok_r(NULL, " \t\r\n", &save), field++) {
		switch (field) {
		case 0:
			if (token[0] == '\0' || token[1] != '\0')
				return -1;
			info->state = token[0];
			break;
		case 2:
			if (parse_number(token, &value) != 0)
				return -1;
			info->pgid = (pid_t)value;
			break;
		case 3:
			if (parse_number(token, &value) != 0)
				return -1;
			info->sid = (pid_t)value;
			break;
		case 19:
			if (parse_starttime(token, &info->starttime) != 0)
				return -1;
			return 0;
		default:
			break;
		}
	}
	return -1;
}

/* 1 is a process, 0 means it disappeared, -1 is an inspection error. */
static int read_info_at(const char *root, pid_t pid, struct proc_info *info)
{
	char path[4096];
	char buf[4096];
	ssize_t n;
	int fd, saved;

	if (pid <= 0)
		return -1;
	if (snprintf(path, sizeof path, "%s/%d/stat", root, (int)pid) >=
	    (int)sizeof path)
		return -1;
	fd = open(path, O_RDONLY | O_CLOEXEC);
	if (fd < 0) {
		if (errno == ENOENT || errno == ESRCH)
			return 0;
		return -1;
	}
	n = read(fd, buf, sizeof buf - 1);
	saved = errno;
	close(fd);
	errno = saved;
	if (n < 0 && (errno == ENOENT || errno == ESRCH))
		return 0;
	if (n <= 0)
		return -1;
	buf[n] = '\0';
	return parse_info(buf, pid, info) == 0 ? 1 : -1;
}

static int read_info(pid_t pid, struct proc_info *info)
{
	return read_info_at(proc_root(), pid, info);
}

static int own_session(pid_t leader)
{
	pid_t ours;

	if (leader <= 1)
		return 1;
	ours = getsid(0);
	if (ours > 0 && (leader == ours || leader == getpgrp()))
		return 1;
	return 0;
}

static void free_members(struct member_list *list)
{
	free(list->items);
	memset(list, 0, sizeof *list);
}

static int append_member(struct member_list *list, const struct proc_info *info)
{
	struct proc_info *items;
	size_t capacity;

	if (list->count == list->capacity) {
		capacity = list->capacity ? list->capacity * 2 : 16;
		if (capacity < list->capacity ||
		    capacity > SIZE_MAX / sizeof *list->items)
			return -1;
		items = realloc(list->items, capacity * sizeof *items);
		if (!items)
			return -1;
		list->items = items;
		list->capacity = capacity;
	}
	list->items[list->count++] = *info;
	return 0;
}

/*
 * Classify the recorded session leader.
 *  1: live matching session leader
 *  0: absent, or a matching zombie — members may still use the old SID
 * -1: PID reuse, identity conflict, or /proc error
 */
static int leader_session_state(pid_t leader, unsigned long long starttime)
{
	struct proc_info info;
	int rc;

	rc = read_info(leader, &info);
	if (rc < 0)
		return rc;
	if (rc == 0)
		return 0;
	if (info.starttime != starttime)
		return -1;
	if (info.state == 'Z')
		return 0;
	if (info.pgid != leader || info.sid != leader)
		return -1;
	return 1;
}

static int collect_members(pid_t leader, unsigned long long starttime,
			   struct member_list *list)
{
	DIR *dir;
	struct dirent *ent;
	int scan_error = 0;
	int leader_state;

	memset(list, 0, sizeof *list);
	if (own_session(leader))
		return -1;
	leader_state = leader_session_state(leader, starttime);
	if (leader_state < 0)
		return -1;
	dir = opendir(proc_root());
	if (!dir)
		return -1;
	for (;;) {
		struct proc_info info;
		pid_t pid;
		char *end;
		int rc;

		errno = 0;
		ent = readdir(dir);
		if (!ent) {
			if (errno != 0)
				scan_error = 1;
			break;
		}
		if (ent->d_name[0] < '1' || ent->d_name[0] > '9')
			continue;
		pid = (pid_t)strtol(ent->d_name, &end, 10);
		if (*end != '\0' || pid <= 1 || pid == getpid() || pid == leader)
			continue;
		rc = read_info(pid, &info);
		if (rc == 0)
			continue;
		if (rc < 0) {
			scan_error = 1;
			break;
		}
		if (info.sid != leader || info.state == 'Z')
			continue;
		if (append_member(list, &info) != 0) {
			scan_error = 1;
			break;
		}
	}
	if (closedir(dir) != 0)
		scan_error = 1;
	/* Leader may exit or become a zombie during the scan. That is
	 * still the same session; only a reused PID is unsafe. */
	if (!scan_error && leader_session_state(leader, starttime) < 0)
		scan_error = 1;
	if (scan_error) {
		free_members(list);
		return -1;
	}
	return 0;
}

static int session_busy(pid_t leader, unsigned long long starttime)
{
	struct member_list list;
	int rc;

	rc = collect_members(leader, starttime, &list);
	if (rc != 0)
		return -1;
	rc = list.count > 0;
	free_members(&list);
	return rc;
}

static int same_process(const struct proc_info *a, const struct proc_info *b)
{
	return a->pid == b->pid && a->pgid == b->pgid &&
	       a->sid == b->sid && a->starttime == b->starttime &&
	       b->state != 'Z';
}

static int signal_verified(const struct proc_info *expected, int sig)
{
	struct proc_info current;
	int rc;

	rc = read_info(expected->pid, &current);
	if (rc == 0)
		return 0;
	if (rc < 0)
		return -1;
	if (!same_process(expected, &current))
		return 0;
#if defined(SYS_pidfd_open) && defined(SYS_pidfd_send_signal)
	{
		int pidfd = (int)syscall(SYS_pidfd_open, expected->pid, 0);

		if (pidfd >= 0) {
			rc = read_info(expected->pid, &current);
			if (rc <= 0 || !same_process(expected, &current)) {
				close(pidfd);
				return rc < 0 ? -1 : 0;
			}
			rc = (int)syscall(SYS_pidfd_send_signal, pidfd, sig, NULL, 0);
			if (rc < 0 && errno == ESRCH)
				rc = 0;
			else if (rc == 0)
				rc = 1;
			close(pidfd);
			return rc;
		}
		return errno == ESRCH ? 0 : -1;
	}
#else
	/*
	 * A read of starttime followed by kill(pid) has a PID-reuse race.
	 * This target provides pidfds; fail closed on a build whose headers
	 * cannot express the safe operation.
	 */
	(void)sig;
	return -1;
#endif
}

static int signal_session(pid_t leader, unsigned long long starttime, int sig)
{
	struct member_list list;
	struct proc_info leader_info;
	size_t i;
	int rc, failed = 0;
	int leader_state;

	if (own_session(leader))
		return -1;
	leader_state = leader_session_state(leader, starttime);
	if (leader_state < 0)
		return -1;
	if (leader_state > 0) {
		rc = read_info(leader, &leader_info);
		if (rc <= 0)
			return -1;
		rc = signal_verified(&leader_info, sig);
		if (rc < 0)
			failed = 1;
	}
	if (collect_members(leader, starttime, &list) != 0)
		return -1;
	for (i = 0; i < list.count; i++) {
		rc = signal_verified(&list.items[i], sig);
		if (rc < 0)
			failed = 1;
	}
	free_members(&list);
	return failed ? -1 : 0;
}

static int reap_session(pid_t leader, unsigned long long starttime)
{
	int i, busy;

	/* An empty session is not a target. kill(-pgid) on a reused id
	 * would hit a different group. */
	busy = session_busy(leader, starttime);
	if (busy < 0)
		return -1;
	if (!busy)
		return 0;
	if (signal_session(leader, starttime, SIGTERM) != 0)
		return -1;
	for (i = 0; i < TERM_POLLS; i++) {
		busy = session_busy(leader, starttime);
		if (busy < 0)
			return -1;
		if (!busy)
			return 0;
		usleep(POLL_US);
	}
	if (signal_session(leader, starttime, SIGKILL) != 0)
		return -1;
	for (i = 0; i < KILL_POLLS; i++) {
		busy = session_busy(leader, starttime);
		if (busy < 0)
			return -1;
		if (!busy)
			return 0;
		usleep(POLL_US);
	}
	return -1;
}

static int wait_child_bounded(pid_t pid, int *st, int polls)
{
	int i;

	for (i = 0; i < polls; i++) {
		pid_t got = waitpid(pid, st, WNOHANG);

		if (got == pid)
			return 1;
		if (got < 0 && errno == EINTR)
			continue;
		if (got < 0)
			return -1;
		usleep(POLL_US);
	}
	return 0;
}

static int stop_child_bounded(pid_t pid, int *st)
{
	int rc;

	if (kill(pid, SIGTERM) != 0 && errno != ESRCH)
		return -1;
	rc = wait_child_bounded(pid, st, TERM_POLLS);
	if (rc != 0)
		return rc > 0 ? 0 : -1;
	if (kill(pid, SIGKILL) != 0 && errno != ESRCH)
		return -1;
	rc = wait_child_bounded(pid, st, KILL_POLLS);
	return rc > 0 ? 0 : -1;
}

static int stop_session_bounded(pid_t leader, unsigned long long starttime,
				int *st)
{
	int rc;

	if (signal_session(leader, starttime, SIGTERM) != 0)
		fprintf(stderr, "pak spawn: initial TERM scan was incomplete\n");
	rc = wait_child_bounded(leader, st, TERM_POLLS);
	if (rc == 0) {
		if (signal_session(leader, starttime, SIGKILL) != 0)
			fprintf(stderr, "pak spawn: KILL scan was incomplete\n");
		if (kill(leader, SIGKILL) != 0 && errno != ESRCH)
			fprintf(stderr, "pak spawn: leader KILL failed\n");
		rc = wait_child_bounded(leader, st, KILL_POLLS);
	}
	if (rc < 1)
		return -1;
	if (reap_session(leader, starttime) != 0)
		return -1;
	return 0;
}

static int write_leader(const char *path, pid_t pid,
			unsigned long long starttime, pid_t waiter,
			unsigned long long waiter_starttime)
{
	char tmp[4096];
	char body[128];
	int fd, n, nw;

	n = snprintf(tmp, sizeof tmp, "%s.tmp", path);
	if (n < 0 || (size_t)n >= sizeof tmp)
		return -1;
	fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC | O_CLOEXEC, 0644);
	if (fd < 0)
		return -1;
	nw = snprintf(body, sizeof body, "%d %llu %d %llu\n", (int)pid,
		      starttime, (int)waiter, waiter_starttime);
	if (nw < 0 || (size_t)nw >= sizeof body ||
	    write(fd, body, (size_t)nw) != nw) {
		close(fd);
		unlink(tmp);
		return -1;
	}
	if (close(fd) != 0) {
		unlink(tmp);
		return -1;
	}
	if (rename(tmp, path) != 0) {
		unlink(tmp);
		return -1;
	}
	return 0;
}

static int child_status(int st)
{
	if (WIFEXITED(st)) {
		int rc = WEXITSTATUS(st);

		/*
		 * 125 is the ownership-failure contract with nextui-session.
		 * Do not let a pak's own exit code masquerade as unresolved
		 * cleanup and permanently suppress the frontend.
		 */
		return rc == CLEANUP_FAILED ? 126 : rc;
	}
	if (WIFSIGNALED(st))
		return 128 + WTERMSIG(st);
	return 1;
}

static int reap_recorded(const char *path)
{
	FILE *fp;
	int leader;
	int waiter;
	unsigned long long start;
	unsigned long long waiter_start;
	int busy;

	fp = fopen(path, "r");
	if (!fp)
		return 125;
	if (fscanf(fp, "%d %llu %d %llu", &leader, &start, &waiter,
		   &waiter_start) != 4) {
		fclose(fp);
		return 125;
	}
	fclose(fp);
	if (leader <= 1)
		return 125;
	if (signal_session((pid_t)leader, start, SIGTERM) != 0 &&
	    session_busy((pid_t)leader, start) < 0)
		return 125;
	if (signal_session((pid_t)leader, start, SIGKILL) != 0 &&
	    session_busy((pid_t)leader, start) < 0)
		return 125;
	busy = session_busy((pid_t)leader, start);
	if (busy != 0)
		return 125;
	return 0;
}

static int exec_ack_wanted(void)
{
	const char *flag = getenv("ZLYME_EXEC_ACK");

	return flag != NULL && strcmp(flag, "1") == 0;
}

static void note_exec_mark(char *marks, size_t *used, int *bad, char byte)
{
	if (*bad || *used + 1 >= 4096) {
		*bad = 1;
		return;
	}
	marks[*used] = byte;
	*used += 1;
	marks[*used] = '\0';
}

static int image_matches(pid_t pid, const char *announced)
{
	char link[64];
	char exe[4096];
	char real_exe[PATH_MAX];
	char real_announced[PATH_MAX];
	ssize_t n;
	size_t len;

	if (pid <= 1 || announced == NULL || announced[0] != '/')
		return 0;
	snprintf(link, sizeof link, "/proc/%d/exe", (int)pid);
	n = readlink(link, exe, sizeof exe - 1);
	if (n <= 0)
		return 0;
	exe[n] = '\0';
	len = strlen(" (deleted)");
	if ((size_t)n > len && strcmp(exe + n - (ssize_t)len, " (deleted)") == 0)
		exe[n - (ssize_t)len] = '\0';
	if (strcmp(exe, announced) == 0)
		return 1;
	if (realpath(exe, real_exe) == NULL || realpath(announced, real_announced) == NULL)
		return 0;
	return strcmp(real_exe, real_announced) == 0;
}

static int publish_receipt(void)
{
	const char *pending = getenv("ZLYME_EXEC_PENDING");
	const char *confirmed = getenv("ZLYME_EXEC_CONFIRMED");
	struct stat st;
	int fd;
	int confirmed_fd;
	struct stat after;

	if (pending == NULL || confirmed == NULL || pending[0] == '\0' || confirmed[0] == '\0')
		return 0;
	fd = open(pending, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
	if (fd < 0)
		return 0;
	if (fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
		close(fd);
		return 0;
	}
	if (rename(pending, confirmed) != 0) {
		close(fd);
		return 0;
	}
	confirmed_fd = open(confirmed, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
	if (confirmed_fd < 0 || fstat(confirmed_fd, &after) != 0 ||
	    !S_ISREG(after.st_mode) || after.st_dev != st.st_dev ||
	    after.st_ino != st.st_ino) {
		if (confirmed_fd >= 0)
			close(confirmed_fd);
		close(fd);
		unlink(confirmed);
		return 0;
	}
	close(confirmed_fd);
	close(fd);
	return 1;
}

static int read_exe(pid_t pid, char *exe, size_t exe_sz)
{
	char link[64];
	ssize_t n;
	size_t len;

	if (pid <= 1 || exe == NULL || exe_sz < 2)
		return 0;
	snprintf(link, sizeof link, "%s/%d/exe", proc_root(), (int)pid);
	n = readlink(link, exe, exe_sz - 1);
	if (n <= 0)
		return 0;
	exe[n] = '\0';
	len = strlen(" (deleted)");
	if ((size_t)n > len && strcmp(exe + n - (ssize_t)len, " (deleted)") == 0)
		exe[n - (ssize_t)len] = '\0';
	return exe[0] == '/';
}

static int read_cmdline(pid_t pid, char *buf, size_t buf_sz)
{
	char path[64];
	int fd;
	ssize_t n;

	if (pid <= 1 || buf == NULL || buf_sz < 2)
		return 0;
	snprintf(path, sizeof path, "%s/%d/cmdline", proc_root(), (int)pid);
	fd = open(path, O_RDONLY | O_CLOEXEC);
	if (fd < 0)
		return 0;
	n = read(fd, buf, buf_sz - 1);
	close(fd);
	if (n <= 0)
		return 0;
	buf[n] = '\0';
	return (int)n;
}

static int cmdline_names_wine_loader(const char *cmd, int n)
{
	int i = 0;

	if (cmd == NULL || n <= 0)
		return 0;
	while (i < n) {
		const char *arg = cmd + i;
		size_t len = strlen(arg);

		if (strcmp(arg, "/usr/lib/wine-amd64/bin/wineserver") == 0)
			return 0;
		if (strcmp(arg, "/usr/lib/wine-amd64/bin/wine") == 0)
			return 1;
		i += (int)len + 1;
	}
	return 0;
}

static int exe_is_elf(const char *exe)
{
	int fd;
	unsigned char magic[4];

	fd = open(exe, O_RDONLY | O_CLOEXEC);
	if (fd < 0)
		return 0;
	if (read(fd, magic, sizeof magic) != (ssize_t)sizeof magic) {
		close(fd);
		return 0;
	}
	close(fd);
	return magic[0] == 0x7f && magic[1] == 'E' && magic[2] == 'L' && magic[3] == 'F';
}

static const char *path_base(const char *path)
{
	const char *slash = strrchr(path, '/');

	return slash ? slash + 1 : path;
}

static int supervised_image(pid_t pid)
{
	const char *expect = getenv("ZLYME_EXEC_EXPECT");
	const char *rom = getenv("ZLYME_EXEC_ROM");
	char exe[PATH_MAX];
	const char *base;

	if (expect == NULL || expect[0] == '\0' || !read_exe(pid, exe, sizeof exe))
		return 0;
	if (!exe_is_elf(exe))
		return 0;
	base = path_base(exe);
	if (strcmp(expect, "flash") == 0)
		return strcmp(base, "ruffle-native.aarch64") == 0 ||
		       strcmp(base, "ruffle-native-multifile.aarch64") == 0;
	if (strcmp(expect, "wine") == 0) {
		char cmd[4096];
		int n;

		if (strcmp(base, "wine") == 0 || strcmp(base, "wine64") == 0 ||
		    strcmp(base, "wine-preloader") == 0 ||
		    strcmp(base, "wine64-preloader") == 0)
			return 1;
		/* Product /usr/bin/wine execs box64 on the amd64 loader.
		 * /proc/pid/exe is then box64. wineserver is also box64 and
		 * is not game execution. */
		if (strcmp(base, "box64") != 0)
			return 0;
		n = read_cmdline(pid, cmd, sizeof cmd);
		return cmdline_names_wine_loader(cmd, n);
	}
	if (strcmp(expect, "ports") == 0) {
		char real_exe[PATH_MAX];
		char real_rom[PATH_MAX];

		if (rom == NULL || rom[0] != '/')
			return 0;
		if (realpath(exe, real_exe) == NULL || realpath(rom, real_rom) == NULL)
			return 0;
		return strcmp(real_exe, real_rom) == 0;
	}
	return 0;
}

static void confirm_supervised(pid_t leader, unsigned long long starttime)
{
	struct member_list list;
	size_t i;
	const char *pending = getenv("ZLYME_EXEC_PENDING");

	if (pending == NULL || pending[0] == '\0' || access(pending, F_OK) != 0)
		return;
	if (supervised_image(leader)) {
		publish_receipt();
		return;
	}
	if (collect_members(leader, starttime, &list) != 0)
		return;
	for (i = 0; i < list.count; i++) {
		struct proc_info live;

		if (read_info(list.items[i].pid, &live) <= 0)
			continue;
		if (live.starttime != list.items[i].starttime)
			continue;
		if (supervised_image(list.items[i].pid)) {
			publish_receipt();
			break;
		}
	}
	free_members(&list);
}

static void confirm_exec(const char *marks, size_t used, int bad)
{
	const char *nl;

	if (bad || used < 2 || marks[used - 1] != '\n')
		return;
	if (memchr(marks, '\n', used) != marks + used - 1)
		return;
	if (marks[0] == 'F' || marks[0] == 'W' || marks[0] != '/')
		return;
	nl = marks + used - 1;
	if ((size_t)(nl - marks) >= PATH_MAX)
		return;
	{
		char announced[PATH_MAX];

		memcpy(announced, marks, (size_t)(nl - marks));
		announced[nl - marks] = '\0';
		if (!image_matches(child_pid, announced))
			return;
	}
	publish_receipt();
}

static void drain_exec(int *fd, char *marks, size_t *used, int *bad)
{
	if (*fd < 0)
		return;
	for (;;) {
		char buf[256];
		ssize_t n = read(*fd, buf, sizeof buf);
		size_t i;

		if (n > 0) {
			for (i = 0; i < (size_t)n; i++)
				note_exec_mark(marks, used, bad, buf[i]);
			continue;
		}
		if (n < 0 && errno == EINTR)
			continue;
		if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK))
			return;
		if (n < 0)
			*bad = 1;
		if (n == 0)
			confirm_exec(marks, *used, *bad);
		close(*fd);
		*fd = -1;
		return;
	}
}

int main(int argc, char **argv)
{
	int fds[2];
	int ack[2];
	int exec_pipe[2] = {-1, -1};
	char exec_marks[4096];
	size_t exec_used = 0;
	int exec_bad = 0;
	int st = 0;
	struct leader_identity identity;
	struct proc_info waiter;
	struct sigaction sa;

	if (argc == 3 && strcmp(argv[1], "--reap") == 0)
		return reap_recorded(argv[2]);
	if (argc < 3 || argv[1][0] == '\0')
		return 2;

	memset(&sa, 0, sizeof sa);
	sa.sa_handler = on_term;
	sigemptyset(&sa.sa_mask);
	sigaction(SIGTERM, &sa, NULL);

	if (pipe2(fds, O_CLOEXEC) != 0)
		return 127;
	if (pipe2(ack, O_CLOEXEC) != 0) {
		close(fds[0]);
		close(fds[1]);
		return 127;
	}
	exec_marks[0] = '\0';
#ifdef ZLYME_TESTING
	if (getenv("ZLYME_TEST_ACK_PIPE_FAIL") != NULL) {
		exec_pipe[0] = -1;
		exec_pipe[1] = -1;
	} else
#endif
	if (exec_ack_wanted() && pipe2(exec_pipe, O_CLOEXEC) != 0) {
		exec_pipe[0] = -1;
		exec_pipe[1] = -1;
	}
	child_pid = fork();
	if (child_pid < 0) {
		close(fds[0]);
		close(fds[1]);
		close(ack[0]);
		close(ack[1]);
		if (exec_pipe[0] >= 0)
			close(exec_pipe[0]);
		if (exec_pipe[1] >= 0)
			close(exec_pipe[1]);
		return 127;
	}
	if (child_pid == 0) {
		struct proc_info self;
		char release;

		close(fds[0]);
		close(ack[1]);
#ifdef ZLYME_TESTING
		if (getenv("ZLYME_TEST_HANDSHAKE_HANG")) {
			signal(SIGTERM, SIG_IGN);
			for (;;)
				pause();
		}
#endif
		if (setsid() < 0)
			_exit(127);
		memset(&identity, 0, sizeof identity);
		if (read_info_at("/proc", getpid(), &self) != 1)
			_exit(127);
		identity.ok = 1;
		identity.starttime = self.starttime;
		if (write(fds[1], &identity, sizeof identity) !=
		    (ssize_t)sizeof identity)
			_exit(127);
		close(fds[1]);
		if (read(ack[0], &release, 1) != 1)
			_exit(127);
		close(ack[0]);
		if (exec_pipe[0] >= 0)
			close(exec_pipe[0]);
		if (exec_pipe[1] >= 0) {
			char spec[16];
			int ack_fd = -1;
			int flags;

			/* Descriptors 0-9 are the ordinary shell redirection range.
			 * BIOS publish locks descriptor 9. Allocate a free descriptor
			 * above that range. Accounting failure must not block exec. */
			ack_fd = fcntl(exec_pipe[1], F_DUPFD, 10);
			close(exec_pipe[1]);
			exec_pipe[1] = -1;
			if (ack_fd >= 0) {
				flags = fcntl(ack_fd, F_GETFD);
				if (flags < 0 ||
				    fcntl(ack_fd, F_SETFD, flags & ~FD_CLOEXEC) != 0) {
					close(ack_fd);
					ack_fd = -1;
				}
			}
			if (ack_fd >= 0) {
				snprintf(spec, sizeof spec, "%d", ack_fd);
				if (setenv("ZLYME_EXEC_ACK_FD", spec, 1) != 0) {
					close(ack_fd);
					unsetenv("ZLYME_EXEC_ACK_FD");
				}
			} else {
				unsetenv("ZLYME_EXEC_ACK_FD");
			}
		}
		execvp(argv[2], &argv[2]);
		_exit(127);
	}
	close(fds[1]);
	close(ack[0]);
	if (exec_pipe[1] >= 0)
		close(exec_pipe[1]);
	if (exec_pipe[0] >= 0) {
		int flags = fcntl(exec_pipe[0], F_GETFL);

		if (flags < 0 || fcntl(exec_pipe[0], F_SETFL, flags | O_NONBLOCK) != 0) {
			close(exec_pipe[0]);
			exec_pipe[0] = -1;
		}
	}
	memset(&identity, 0, sizeof identity);
	if (read(fds[0], &identity, sizeof identity) !=
	    (ssize_t)sizeof identity || identity.ok != 1 ||
	    identity.starttime == 0) {
		int exited;

		close(fds[0]);
		close(ack[1]);
		if (exec_pipe[0] >= 0)
			close(exec_pipe[0]);
		exited = wait_child_bounded(child_pid, &st, 1);
		if (exited == 1)
			return 127;
		if (stop_child_bounded(child_pid, &st) != 0) {
			fprintf(stderr, "pak spawn: handshake child did not stop\n");
			return CLEANUP_FAILED;
		}
		return 127;
	}
	close(fds[0]);
	if (read_info_at("/proc", getpid(), &waiter) != 1 ||
	    write_leader(argv[1], child_pid, identity.starttime, getpid(),
			 waiter.starttime) != 0) {
		close(ack[1]);
		if (exec_pipe[0] >= 0)
			close(exec_pipe[0]);
		if (stop_session_bounded(child_pid, identity.starttime, &st) != 0) {
			fprintf(stderr, "pak spawn: unreported session cleanup failed\n");
			return CLEANUP_FAILED;
		}
		return 127;
	}
	if (write(ack[1], "x", 1) != 1) {
		close(ack[1]);
		if (exec_pipe[0] >= 0)
			close(exec_pipe[0]);
		unlink(argv[1]);
		if (stop_session_bounded(child_pid, identity.starttime, &st) != 0)
			return CLEANUP_FAILED;
		return 127;
	}
	close(ack[1]);

	for (;;) {
		pid_t got;

		if (stop_requested) {
			if (stop_session_bounded(child_pid, identity.starttime, &st) != 0) {
				fprintf(stderr, "pak spawn: failed to stop session\n");
				return CLEANUP_FAILED;
			}
			return 128 + SIGTERM;
		}
		if (exec_pipe[0] >= 0) {
			struct pollfd slot;

			slot.fd = exec_pipe[0];
			slot.events = POLLIN;
			if (poll(&slot, 1, 50) > 0)
				drain_exec(&exec_pipe[0], exec_marks, &exec_used, &exec_bad);
			confirm_supervised(child_pid, identity.starttime);
			got = waitpid(child_pid, &st, WNOHANG);
			if (got == 0)
				continue;
		} else {
			got = waitpid(child_pid, &st, 0);
		}
		if (got == child_pid) {
			drain_exec(&exec_pipe[0], exec_marks, &exec_used, &exec_bad);
			confirm_supervised(child_pid, identity.starttime);
			break;
		}
		if (got < 0 && errno == EINTR)
			continue;
		if (got < 0 && errno == ECHILD)
			break;
		if (got < 0)
			return 127;
	}
	if (reap_session(child_pid, identity.starttime) != 0) {
		fprintf(stderr, "pak spawn: session cleanup failed for %d\n",
			(int)child_pid);
		return CLEANUP_FAILED;
	}
	return child_status(st);
}
