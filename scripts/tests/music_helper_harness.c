#include "downloader.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static void wait_check(void) {
	int i;
	for (i = 0; i < 200; i++) {
		DownloaderUpdateStatus st = Downloader_getUpdateStatus();
		if (st.check_complete || (!st.checking && st.error_message[0]))
			return;
		usleep(50000);
	}
}

static void wait_update(void) {
	int i;
	for (i = 0; i < 400; i++) {
		DownloaderUpdateStatus st = Downloader_getUpdateStatus();
		if (!st.updating && (st.error_message[0] || st.progress_percent >= 100 ||
				     !st.update_available))
			return;
		if (!st.updating && i > 2)
			return;
		usleep(50000);
	}
}

static void wait_search(void) {
	int i;
	for (i = 0; i < 200; i++) {
		DownloaderSearchStatus st = Downloader_getSearchStatus();
		if (st.completed)
			return;
		usleep(50000);
	}
}

static void print_update(void) {
	DownloaderUpdateStatus st = Downloader_getUpdateStatus();
	printf("checking=%d\n", st.checking);
	printf("check_complete=%d\n", st.check_complete);
	printf("update_available=%d\n", st.update_available);
	printf("fresh_install=%d\n", st.fresh_install);
	printf("updating=%d\n", st.updating);
	printf("plan=%s\n", st.plan_summary);
	printf("current=%s\n", st.current_version);
	printf("latest=%s\n", st.latest_version);
	printf("error=%s\n", st.error_message);
	printf("available=%d\n", Downloader_isAvailable());
	printf("version=%s\n", Downloader_getVersion());
}

int main(int argc, char **argv) {
	const char *cmd = argc > 1 ? argv[1] : "";

	Downloader_init();
	Downloader_refreshVersion();

	if (strcmp(cmd, "status") == 0) {
		print_update();
		return 0;
	}
	if (strcmp(cmd, "check") == 0) {
		if (Downloader_startUpdateCheck() != 0)
			return 2;
		wait_check();
		print_update();
		return 0;
	}
	if (strcmp(cmd, "install") == 0) {
		if (Downloader_startUpdateCheck() != 0)
			return 2;
		wait_check();
		if (Downloader_startUpdate() != 0) {
			print_update();
			return 3;
		}
		wait_update();
		Downloader_refreshVersion();
		print_update();
		return 0;
	}
	if (strcmp(cmd, "cancel-check") == 0) {
		if (Downloader_startUpdateCheck() != 0)
			return 2;
		Downloader_cancelUpdate();
		wait_check();
		print_update();
		return 0;
	}
	if (strcmp(cmd, "search") == 0) {
		const char *query = argc > 2 ? argv[2] : "test";
		DownloaderSearchStatus st;
		if (Downloader_startSearch(query) != 0)
			return 2;
		wait_search();
		st = Downloader_getSearchStatus();
		printf("completed=%d\n", st.completed);
		printf("result_count=%d\n", st.result_count);
		printf("error=%s\n", st.error_message);
		return 0;
	}
	fprintf(stderr, "usage: harness {status|check|install|cancel-check|search}\n");
	return 1;
}
