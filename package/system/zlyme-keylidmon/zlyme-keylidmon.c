/*
 * Volume, MENU+vol brightness, and lid suspend while a pak owns the screen.
 * NextUI applies volume, brightness, and lid itself. Do not steal those
 * devices while nextui.elf, minui.elf, or settings.elf is visible. zlyme-ui
 * does not read them, so this daemon keeps volume, brightness, lid, and
 * power while that shell is visible and does not mark it as a pak. The
 * legacy build stays the SharedSettings host, including the one-time
 * brightness seed inside InitSettings. That path retires when the product
 * image no longer selects NextUI. The native build uses zlyme-audio and
 * zlyme-brightness and does not create the mapping or the NextUI
 * configuration directory.
 */
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/inotify.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "keylid_owner.h"
#include "lid_policy.h"
#ifdef ZLYME_KEYLIDMON_LEGACY
#include "msettings.h"
#endif
#include "virtpad.h"
#include "osd_notify.h"
#include "bounded_cmd.h"

#ifndef ZLYME_KEYLID_AUDIO
#define ZLYME_KEYLID_AUDIO "/usr/sbin/zlyme-audio"
#endif
#ifndef ZLYME_KEYLID_BRIGHTNESS
#define ZLYME_KEYLID_BRIGHTNESS "/usr/sbin/zlyme-brightness"
#endif
#ifndef ZLYME_KEYLID_IDLE_REQ
#define ZLYME_KEYLID_IDLE_REQ "/run/zlyme/idle-suspend"
#endif
#ifndef ZLYME_KEYLID_CHARGER
#define ZLYME_KEYLID_CHARGER "/sys/class/power_supply/charger/online"
#endif
#ifndef ZLYME_KEYLID_SHELL_CONF
#define ZLYME_KEYLID_SHELL_CONF "/storage/.config/zlyme-ui/shell.conf"
#endif
#ifndef ZLYME_KEYLID_UDC
#define ZLYME_KEYLID_UDC "/sys/class/udc"
#endif
#ifndef ZLYME_KEYLID_NEXTUI_CONF
#define ZLYME_KEYLID_NEXTUI_CONF "/storage/.config/nextui/shared/minuisettings.txt"
#endif
#ifndef ZLYME_KEYLID_FF
#define ZLYME_KEYLID_FF "/usr/sbin/zlyme-gamepad-ff"
#endif

#ifdef ZLYME_KEYLIDMON_LEGACY
#define ZLYME_KEYLID_LEGACY 1
#else
#define ZLYME_KEYLID_LEGACY 0
#endif

#define VOL_NAME "gpio-keys-volume"
#define HALL_NAME "gpio-keys-hall"
#define PWR_NAME "rk805 pwrkey"
#define MAX_PADS 8
#define VOLUME_MAX 20
#define BRIGHTNESS_MAX 10
/* Same window NextUI uses after resume (pwr.resume_tick). */
#define POWER_RESUME_GUARD_MS 1000

/* 0 means no guard. Armed only after radios resume returns. */
static unsigned long long power_ignore_until_ms;
static struct zlyme_lid_policy lid_policy;

static unsigned long long monotonic_ms(void)
{
	struct timespec ts;

	if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0)
		return 0;
	return (unsigned long long)ts.tv_sec * 1000ULL +
	       (unsigned long long)ts.tv_nsec / 1000000ULL;
}

static volatile sig_atomic_t quit;

static void on_term(int sig)
{
	(void)sig;
	quit = 1;
}

/* The frontend seen last. While a game runs, neither is alive. */
static int legacy_last;

/* One scan. A legacy frontend wins if both it and zlyme-ui are alive. */
static int screen_event(void)
{
	DIR *dir;
	struct dirent *ent;
	int shell = 0;
	int legacy = 0;

	dir = opendir("/proc");
	if (!dir)
		return ZLYME_LID_EV_PAK;
	while ((ent = readdir(dir))) {
		char path[320];
		char comm[64];
		FILE *f;

		if (ent->d_name[0] < '1' || ent->d_name[0] > '9')
			continue;
		snprintf(path, sizeof(path), "/proc/%s/comm", ent->d_name);
		f = fopen(path, "r");
		if (!f)
			continue;
		if (fgets(comm, sizeof(comm), f)) {
			if (zlyme_keylid_legacy_frontend(comm, ZLYME_KEYLID_LEGACY))
				legacy = 1;
			else if (zlyme_keylid_shell_comm(comm))
				shell = 1;
		}
		fclose(f);
		if (legacy)
			break;
	}
	closedir(dir);
	if (legacy || shell)
		legacy_last = legacy;
	if (legacy)
		return ZLYME_LID_EV_MENU;
	if (shell)
		return ZLYME_LID_EV_SHELL;
	return ZLYME_LID_EV_PAK;
}

static int open_by_name(const char *want)
{
	DIR *dir;
	struct dirent *ent;
	int found = -1;

	dir = opendir("/dev/input");
	if (!dir)
		return -1;
	while ((ent = readdir(dir))) {
		char path[320];
		char name[256];
		int fd;

		if (strncmp(ent->d_name, "event", 5) != 0)
			continue;
		snprintf(path, sizeof(path), "/dev/input/%s", ent->d_name);
		fd = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
		if (fd < 0)
			continue;
		memset(name, 0, sizeof(name));
		if (ioctl(fd, EVIOCGNAME(sizeof(name) - 1), name) < 0) {
			close(fd);
			continue;
		}
		if (strcmp(name, want) != 0) {
			close(fd);
			continue;
		}
		found = fd;
		break;
	}
	closedir(dir);
	return found;
}

static void run_command(const char *command)
{
	int status = system(command);

	if (status != 0)
		fprintf(stderr, "zlyme-keylidmon: command failed (%d): %s\n",
			status, command);
}

/* SW_LID 1 is closed. -1 means the switch could not be read. */
static int hall_switch_closed(int fd)
{
	unsigned char sw[(SW_MAX / 8) + 1];

	if (fd < 0)
		return -1;
	memset(sw, 0, sizeof sw);
	if (ioctl(fd, EVIOCGSW(sizeof sw), sw) < 0)
		return -1;
	return (sw[SW_LID / 8] & (1u << (SW_LID % 8))) ? 1 : 0;
}

static int guard_active(void)
{
	unsigned long long now = monotonic_ms();

	if (!power_ignore_until_ms || !now)
		return 0;
	return now < power_ignore_until_ms;
}

static void clear_idle_request(void)
{
	unlink(ZLYME_KEYLID_IDLE_REQ);
}

/* One 0 or 1 of a key=value settings file. */
static int conf_flag(const char *path, const char *key, int fallback)
{
	FILE *f = fopen(path, "r");
	size_t len = strlen(key);
	char line[128];

	if (!f)
		return fallback;
	while (fgets(line, sizeof line, f)) {
		if (strncmp(line, key, len) == 0)
			fallback = line[len] != '0';
	}
	fclose(f);
	return fallback;
}

static int shell_flag(const char *key, int fallback)
{
	return conf_flag(ZLYME_KEYLID_SHELL_CONF, key, fallback);
}

/* The shell runs the pulse in the background, so resume does not wait for
 * it. There is no pulse on the way in: the upload and the erase wait for
 * InputPlumber where the freezer cannot interrupt them, and suspend would
 * fail or have to wait for the motor. */
static void wake_pulse(void)
{
	int on = shell_flag("haptics=", 1);

#ifdef ZLYME_KEYLIDMON_LEGACY
	/* NextUI keeps the same setting in its own file. */
	if (legacy_last)
		on = conf_flag(ZLYME_KEYLID_NEXTUI_CONF, "haptics=", 1);
#endif
	if (on)
		run_command(ZLYME_KEYLID_FF " pulse >/dev/null 2>&1 &");
}

/* Lid and power both use this. Radios run once on the way in and out. */
static void do_mem_sleep(void)
{
	int st = -1;
	int ok = 0;

	/* A lid, power or idle mem is a wake boundary. A leftover idle
	 * request must not suspend again as soon as this sleep returns. */
	clear_idle_request();

#ifdef ZLYME_KEYLIDMON_IDLE_TEST
	{
		const char *mark = getenv("ZLYME_IDLE_SLEEP_MARK");
		FILE *f;

		if (mark && mark[0]) {
			f = fopen(mark, "w");
			if (f) {
				fputs("sleep\n", f);
				fclose(f);
			}
		}
		st = 0;
		ok = 1;
		wake_pulse();
		zlyme_lid_suspend_done(&lid_policy, ok);
		clear_idle_request();
		return;
	}
#endif
	run_command("/usr/sbin/zlyme-governor idle >/dev/null 2>&1");
	run_command("/usr/sbin/zlyme-radios pre >/dev/null 2>&1");
	if (access("/usr/sbin/zlyme-suspend", X_OK) == 0)
		st = system("/usr/sbin/zlyme-suspend");
	else
		st = system("echo mem > /sys/power/state");
	wake_pulse();
	run_command("/usr/sbin/zlyme-governor resume >/dev/null 2>&1");
	run_command("/usr/sbin/zlyme-radios resume >/dev/null 2>&1");
	/*
	 * The wake press is delivered as KEY_POWER=1 after mem returns.
	 * Arm the ignore window only once radio recovery has finished,
	 * so a resume that takes longer than the window cannot expire
	 * before that queued press is read. A lid edge in that window
	 * is dropped the same way.
	 */
	{
		unsigned long long now = monotonic_ms();

		power_ignore_until_ms = now ? now + POWER_RESUME_GUARD_MS : 0;
	}
	if (st >= 0 && WIFEXITED(st) && WEXITSTATUS(st) == 0)
		ok = 1;
	zlyme_lid_suspend_done(&lid_policy, ok);
	clear_idle_request();
}

static int read_flag_file(const char *path, const char *want)
{
	char buf[32];
	FILE *f = fopen(path, "r");
	size_t n;

	if (!f)
		return 0;
	if (!fgets(buf, sizeof buf, f)) {
		fclose(f);
		return 0;
	}
	fclose(f);
	n = strcspn(buf, "\r\n");
	buf[n] = '\0';
	return strcmp(buf, want) == 0;
}

static int charger_online(void)
{
	return read_flag_file(ZLYME_KEYLID_CHARGER, "1");
}

static int usb_attached(void)
{
	DIR *dir = opendir(ZLYME_KEYLID_UDC);
	struct dirent *ent;
	int attached = 0;

	if (!dir)
		return 0;
	while ((ent = readdir(dir))) {
		char path[320];
		char state[32];
		FILE *f;
		size_t n;

		if (ent->d_name[0] == '.')
			continue;
		snprintf(path, sizeof path, "%s/%s/state", ZLYME_KEYLID_UDC, ent->d_name);
		f = fopen(path, "r");
		if (!f)
			continue;
		if (fgets(state, sizeof state, f)) {
			n = strcspn(state, "\r\n");
			state[n] = '\0';
			if (strcmp(state, "not attached") != 0)
				attached = 1;
		}
		fclose(f);
		if (attached)
			break;
	}
	closedir(dir);
	return attached;
}

static void maybe_idle_suspend(int screen)
{
	const char *req = ZLYME_KEYLID_IDLE_REQ;

	if (screen != ZLYME_LID_EV_SHELL)
		return;
	if (access(req, F_OK) != 0)
		return;
	if (guard_active())
		return;
	if (charger_online())
		return;
	if (shell_flag("keep_awake_usb=", 1) && usb_attached())
		return;
	/* Unlink is the consume. A wake that already removed the request
	 * makes this fail, and idle suspend does not start. */
	if (unlink(req) != 0)
		return;
	do_mem_sleep();
}

static void maybe_lid(int ev)
{
	if (zlyme_lid_apply(&lid_policy, ev, guard_active()))
		do_mem_sleep();
}

static void sync_owner(int hall_fd, int ev)
{
	zlyme_lid_observe(&lid_policy, hall_switch_closed(hall_fd));
	maybe_lid(ev);
}

#ifdef ZLYME_KEYLIDMON_LEGACY
static int route_is_codec(void)
{
	const char *root = getenv("ZLYME_PW_RUNTIME");
	char path[160];
	char role[16];
	FILE *f;

	if (!root || !root[0])
		root = "/run/zlyme/pipewire";
	snprintf(path, sizeof path, "%s/active", root);
	f = fopen(path, "r");
	if (!f)
		return 1;
	if (!fgets(role, sizeof role, f)) {
		fclose(f);
		return 1;
	}
	fclose(f);
	role[strcspn(role, "\r\n")] = '\0';
	return strcmp(role, "codec") == 0;
}

static void present_os_volume(void)
{
	char *args[] = { (char *)ZLYME_KEYLID_AUDIO, "getSystemVolume", NULL };
	char buf[32];
	int pct;

	if (zlyme_run_bounded(args, ZLYME_CMD_TIMEOUT_MS, buf, sizeof buf, NULL) != 0)
		return;
	if (sscanf(buf, "%d", &pct) == 1)
		PresentVolume(pct);
}

/* The menu and this daemon share the settings jack. Refresh it from
 * the jack file before a volume event is applied, so a plug does not
 * leave the previous output's step on the output that is playing.
 */
static void sync_jack(void)
{
	const char *path = getenv("ZLYME_JACK_STATE");
	FILE *f;
	char buf[32];
	int want;

	if (!path || !path[0])
		path = "/run/zlyme/jack";
	f = fopen(path, "r");
	if (!f)
		return;
	if (!fgets(buf, sizeof buf, f)) {
		fclose(f);
		return;
	}
	fclose(f);
	if (strncmp(buf, "headphones", 10) == 0)
		want = 1;
	else if (strncmp(buf, "speaker", 7) == 0)
		want = 0;
	else
		return;
	/* SetJack only records the switch. The OS level is not written back. */
	if (route_is_codec() && GetJack() != want) {
		SetJack(want);
		present_os_volume();
	}
}

/* Returning to the codec must put the stored step back into the shared
 * settings. The first sample is not a transition.
 */
static void sync_route(void)
{
	const char *root = getenv("ZLYME_PW_RUNTIME");
	char path[160];
	char role[16];
	static char last[16];
	FILE *f;
	int changed;

	if (!root || !root[0])
		root = "/run/zlyme/pipewire";
	snprintf(path, sizeof path, "%s/active", root);
	f = fopen(path, "r");
	if (!f)
		return;
	if (!fgets(role, sizeof role, f)) {
		fclose(f);
		return;
	}
	fclose(f);
	role[strcspn(role, "\r\n")] = '\0';
	if (strcmp(role, last) == 0)
		return;
	changed = last[0] != '\0';
	snprintf(last, sizeof last, "%s", role);
	if (!changed || strcmp(role, "codec") != 0)
		return;
	sync_jack();
	present_os_volume();
}

#endif

static int read_int_command(char *const argv[], int timeout_ms, int *out)
{
	char buf[32];
	char *end = NULL;
	long value;

	if (timeout_ms < 1)
		return -1;
	if (zlyme_run_bounded(argv, timeout_ms, buf, sizeof buf, NULL) != 0)
		return -1;
	value = strtol(buf, &end, 10);
	if (end == buf)
		return -1;
	*out = (int)value;
	return 0;
}

static void apply_vol(int up, int notify)
{
	int saved = -1;
	int status;
	char value[16];
	long started = zlyme_mono_ms();
	int remain = ZLYME_CMD_TIMEOUT_MS;

#ifdef ZLYME_KEYLIDMON_LEGACY
	sync_jack();
	status = ZLYME_adjustVolume(up ? 1 : -1);
#else
	{
		char *args[] = { (char *)ZLYME_KEYLID_AUDIO, "setSystemVolume",
				 up ? "+5" : "-5", NULL };

		status = zlyme_run_bounded(args, remain, NULL, 0, NULL);
	}
#endif
	if (!notify)
		return;
	if (started != 0) {
		long elapsed = zlyme_mono_ms() - started;

		remain = ZLYME_CMD_TIMEOUT_MS - (int)elapsed;
	}
	{
		char *args[] = { (char *)ZLYME_KEYLID_AUDIO, "getSystemVolume", NULL };

		if (read_int_command(args, remain, &saved) != 0)
			saved = -1;
	}
	if (status != 0 || saved < 0) {
		zlyme_osd_publish("volume", "failed", saved, "failed");
		return;
	}
	snprintf(value, sizeof value, "%d", saved);
	zlyme_osd_publish("volume", value, saved, "ok");
}

static void apply_bri(int up, int notify)
{
	int saved = -1;
	int status;
	char value[16];
	long started = zlyme_mono_ms();
	int remain = ZLYME_CMD_TIMEOUT_MS;

#ifdef ZLYME_KEYLIDMON_LEGACY
	status = ZLYME_adjustBrightness(up ? 1 : -1);
#else
	{
		char *args[] = { (char *)ZLYME_KEYLID_BRIGHTNESS, "adjust",
				 up ? "+1" : "-1", NULL };

		status = zlyme_run_bounded(args, remain, NULL, 0, NULL);
	}
#endif
	if (!notify)
		return;
	if (started != 0) {
		long elapsed = zlyme_mono_ms() - started;

		remain = ZLYME_CMD_TIMEOUT_MS - (int)elapsed;
	}
	{
		char *args[] = { (char *)ZLYME_KEYLID_BRIGHTNESS, "get", NULL };

		if (read_int_command(args, remain, &saved) != 0)
			saved = -1;
	}
	if (status != 0 || saved < 0) {
		zlyme_osd_publish("brightness", "failed", saved, "failed");
		return;
	}
	snprintf(value, sizeof value, "%d", saved * 10);
	zlyme_osd_publish("brightness", value, saved, "ok");
}

struct menu_pad {
	int fd;
	int down;
	char node[32];
};

static int pad_find(struct menu_pad *pads, int n, const char *node)
{
	int i;

	for (i = 0; i < n; i++)
		if (strcmp(pads[i].node, node) == 0)
			return i;
	return -1;
}

static int any_menu(struct menu_pad *pads, int n)
{
	int i;

	for (i = 0; i < n; i++)
		if (pads[i].down)
			return 1;
	return 0;
}

static void drop_menu_fd(struct menu_pad *pads, int *n, int fd)
{
	int i;

	for (i = 0; i < *n; i++) {
		if (pads[i].fd != fd)
			continue;
		close(pads[i].fd);
		pads[i] = pads[*n - 1];
		(*n)--;
		return;
	}
}

/* MENU for brightness comes from each virtual xb360 target. Volume,
 * power, and the lid stay on their own devices. */
static void scan_menu_pads(struct menu_pad *pads, int *n)
{
	DIR *dir;
	struct dirent *ent;

	dir = opendir("/dev/input");
	if (!dir)
		return;
	while ((ent = readdir(dir))) {
		char path[320];
		int fd;

		size_t len;

		if (strncmp(ent->d_name, "event", 5) != 0)
			continue;
		len = strlen(ent->d_name);
		if (len == 0 || len >= sizeof pads[0].node)
			continue;
		if (pad_find(pads, *n, ent->d_name) >= 0)
			continue;
		if (*n >= MAX_PADS)
			break;
		snprintf(path, sizeof path, "/dev/input/%s", ent->d_name);
		fd = open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK);
		if (fd < 0)
			continue;
		if (!zlyme_is_virtpad(fd, ent->d_name)) {
			close(fd);
			continue;
		}
		pads[*n].fd = fd;
		pads[*n].down = 0;
		memcpy(pads[*n].node, ent->d_name, len + 1);
		(*n)++;
	}
	closedir(dir);
}

static void drain_inotify(int fd)
{
	char buf[4096];

	while (read(fd, buf, sizeof buf) > 0)
		;
}

#ifdef ZLYME_KEYLIDMON_LEGACY
/* Platform directory is ZLYME_NEXTUI_PLATFORM. my355 remains the
 * fallback when device.conf is missing. InitSettings reads
 * msettings.bin from this directory and seeds zlyme-brightness when
 * the native preference is absent. */
static void zlyme_set_userdata_path(void)
{
	FILE *f;
	char line[160];
	char plat[64];
	char path[160];
	char *p;
	size_t n;

	if (getenv("USERDATA_PATH"))
		return;
	plat[0] = '\0';
	f = fopen("/usr/share/zlyme/device.conf", "r");
	if (f) {
		while (fgets(line, sizeof(line), f)) {
			if (strncmp(line, "ZLYME_NEXTUI_PLATFORM=", 22) != 0)
				continue;
			p = line + 22;
			while (*p == ' ' || *p == '\t' || *p == '\'' || *p == '"')
				p++;
			n = strcspn(p, "\r\n'\"");
			if (n > 0 && n < sizeof(plat)) {
				memcpy(plat, p, n);
				plat[n] = '\0';
			}
			break;
		}
		fclose(f);
	}
	if (plat[0] == '\0')
		snprintf(plat, sizeof(plat), "my355");
	snprintf(path, sizeof(path), "/storage/.config/nextui/%s", plat);
	setenv("USERDATA_PATH", path, 0);
}
#endif

#ifdef ZLYME_KEYLIDMON_IDLE_TEST
int main(int argc, char **argv)
{
	int screen = ZLYME_LID_EV_SHELL;

	if (argc > 1 && strcmp(argv[1], "pak") == 0)
		screen = ZLYME_LID_EV_PAK;
	if (argc > 1 && strcmp(argv[1], "lid") == 0) {
		legacy_last = argc > 2 && strcmp(argv[2], "nextui") == 0;
		do_mem_sleep();
		return 0;
	}
	maybe_idle_suspend(screen);
	return 0;
}
#else
int main(void)
{
	struct menu_pad pads[MAX_PADS];
	int npads = 0;
	int vol_fd, hall_fd, pwr_fd, ino;
	int grabbed = 0;
	int menu = 0;
	struct sigaction sa = {0};

	sa.sa_handler = on_term;
	sigaction(SIGTERM, &sa, NULL);
	sigaction(SIGINT, &sa, NULL);

#ifdef ZLYME_KEYLIDMON_LEGACY
	zlyme_set_userdata_path();
	InitSettings();
#endif

	vol_fd = open_by_name(VOL_NAME);
	hall_fd = open_by_name(HALL_NAME);
	pwr_fd = open_by_name(PWR_NAME);
	ino = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
	scan_menu_pads(pads, &npads);
	if (ino >= 0) {
		if (inotify_add_watch(ino, "/dev/input",
				      IN_CREATE | IN_DELETE | IN_MOVED_FROM | IN_MOVED_TO) < 0) {
			close(ino);
			ino = -1;
		} else {
			scan_menu_pads(pads, &npads);
		}
	}
	if (vol_fd < 0 && hall_fd < 0 && pwr_fd < 0)
		return 1;

	while (!quit) {
		struct pollfd pf[MAX_PADS + 4];
		int nfd = 0;
		int screen = screen_event();
		int in_game = screen != ZLYME_LID_EV_MENU;
		int i;

		sync_owner(hall_fd, screen);
		maybe_idle_suspend(screen);

		if (vol_fd >= 0 && grabbed != in_game) {
			int g = in_game ? 1 : 0;
			ioctl(vol_fd, EVIOCGRAB, g);
			grabbed = in_game;
		}

		for (i = 0; i < npads; i++) {
			pf[nfd].fd = pads[i].fd;
			pf[nfd].events = POLLIN;
			nfd++;
		}
		if (vol_fd >= 0) {
			pf[nfd].fd = vol_fd;
			pf[nfd].events = POLLIN;
			nfd++;
		}
		if (hall_fd >= 0) {
			pf[nfd].fd = hall_fd;
			pf[nfd].events = POLLIN;
			nfd++;
		}
		if (pwr_fd >= 0) {
			pf[nfd].fd = pwr_fd;
			pf[nfd].events = POLLIN;
			nfd++;
		}
		if (ino >= 0) {
			pf[nfd].fd = ino;
			pf[nfd].events = POLLIN;
			nfd++;
		}
		if (nfd == 0)
			break;

		if (poll(pf, (nfds_t)nfd, 300) < 0) {
			if (errno == EINTR)
				continue;
			break;
		}
#ifdef ZLYME_KEYLIDMON_LEGACY
		sync_jack();
		sync_route();
#endif

		for (i = 0; i < nfd; i++) {
			struct input_event ev;
			int j;

			if (ino >= 0 && pf[i].fd == ino && (pf[i].revents & POLLIN)) {
				drain_inotify(ino);
				scan_menu_pads(pads, &npads);
			}
			for (j = 0; j < npads; j++) {
				if (pads[j].fd != pf[i].fd)
					continue;
				if (pf[i].revents & POLLIN) {
					while (read(pads[j].fd, &ev, sizeof ev) == (ssize_t)sizeof ev) {
						if (ev.type == EV_KEY && ev.code == BTN_MODE)
							pads[j].down = ev.value != 0;
					}
					menu = any_menu(pads, npads);
				}
				if (pf[i].revents & (POLLHUP | POLLERR | POLLNVAL)) {
					drop_menu_fd(pads, &npads, pf[i].fd);
					menu = any_menu(pads, npads);
				}
				break;
			}
			if (!(pf[i].revents & POLLIN))
				continue;
			if (pf[i].fd != hall_fd && pf[i].fd != pwr_fd && pf[i].fd != vol_fd)
				continue;
			while (read(pf[i].fd, &ev, sizeof(ev)) == (ssize_t)sizeof(ev)) {
				if (pf[i].fd == hall_fd && ev.type == EV_SW &&
				    ev.code == SW_LID && (ev.value == 0 || ev.value == 1))
					maybe_lid(ev.value ? ZLYME_LID_EV_CLOSE
							    : ZLYME_LID_EV_OPEN);
				if (pf[i].fd == pwr_fd && ev.type == EV_KEY &&
				    ev.code == KEY_POWER && ev.value == 1)
					maybe_lid(ZLYME_LID_EV_POWER);
				if (pf[i].fd == vol_fd && ev.type == EV_KEY &&
				    (ev.value == 1 || ev.value == 2) &&
				    (ev.code == KEY_VOLUMEUP || ev.code == KEY_VOLUMEDOWN)) {
					if (!in_game)
						continue;
					if (menu)
						apply_bri(ev.code == KEY_VOLUMEUP,
							  screen == ZLYME_LID_EV_SHELL);
					else
						apply_vol(ev.code == KEY_VOLUMEUP,
							  screen == ZLYME_LID_EV_SHELL);
				}
			}
		}
	}

	if (vol_fd >= 0) {
		ioctl(vol_fd, EVIOCGRAB, 0);
		close(vol_fd);
	}
	if (hall_fd >= 0)
		close(hall_fd);
	if (pwr_fd >= 0)
		close(pwr_fd);
	while (npads > 0)
		drop_menu_fd(pads, &npads, pads[0].fd);
	if (ino >= 0)
		close(ino);
	return 0;
}
#endif
