/* ScrapeGoat — A ScreenScraper.fr artwork scraper and Libretro cheat
 * downloader for handhelds.
 *
 * This file provides the program entry point and standalone SDL2 UI setup.
 */

#include "zg_ui.h"

#include "daemon.h"
#include "device.h"
#include "queue.h"
#include "screenscraper.h"
#include "systems.h"
#include "ui.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef PLATFORM_MAC
#include <limits.h>
#include <unistd.h>
#endif

#ifdef PLATFORM_MAC
static void configure_desktop_nextui_preview(void) {
    const char *cache_root = ".cache/nextui-preview";
    const char *cache_assets_dir = ".cache/nextui-preview/assets";
    const char *env_assets = getenv("AP_STATUS_ASSETS_DIR");
    const char *env_nextval = getenv("AP_NEXTVAL_PATH");
    const char *env_settings = getenv("AP_MINUI_SETTINGS_PATH");
    char path[PATH_MAX];
    bool have_cache_assets;
    bool have_cache_nextval;
    bool have_cache_settings;

    have_cache_assets = access(cache_assets_dir, R_OK) == 0;

    snprintf(path, sizeof(path), "%s/nextval.json", cache_root);
    have_cache_nextval = access(path, R_OK) == 0;
    if ((!env_nextval || !env_nextval[0]) && have_cache_nextval)
        setenv("AP_NEXTVAL_PATH", path, 0);

    snprintf(path, sizeof(path), "%s/minuisettings.txt", cache_root);
    have_cache_settings = access(path, R_OK) == 0;
    if ((!env_settings || !env_settings[0]) && have_cache_settings)
        setenv("AP_MINUI_SETTINGS_PATH", path, 0);

    if ((!env_assets || !env_assets[0]) && have_cache_assets)
        setenv("AP_STATUS_ASSETS_DIR", cache_assets_dir, 0);

    if ((!env_assets || !env_assets[0] || !env_nextval || !env_nextval[0]
         || !env_settings || !env_settings[0])
        && (!have_cache_assets || !have_cache_nextval || !have_cache_settings)) {
        fprintf(stderr,
                "scrapegoat: desktop NextUI preview cache missing; run `make setup-nextui-preview-cache`\n");
    }

    setenv("AP_PREVIEW_WIFI_STRENGTH", "3", 0);
    setenv("AP_PREVIEW_BATTERY_PERCENT", "100", 0);
    setenv("AP_PREVIEW_CHARGING", "0", 0);
}
#endif

int main(int argc, char *argv[]) {
    if (argc > 1 && strcmp(argv[1], "zlyme-paths") == 0)
        return zlyme_dump_paths();
    if (argc > 1 && strcmp(argv[1], "--queue-status") == 0) {
        queue_item *items = calloc(QUEUE_MAX_ITEMS, sizeof(*items));
        queue_stats stats;
        int count;
        if (items == NULL)
            return 1;
        count = daemon_read_queue(items, QUEUE_MAX_ITEMS, &stats);
        free(items);
        printf("running=%d\n", daemon_is_running() ? 1 : 0);
        printf("total=%d\n", count);
        printf("done=%d\n", stats.done);
        printf("failed=%d\n", stats.failed);
        printf("pending=%d\n", stats.pending);
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--queue-stop") == 0) {
        if (!daemon_is_running()) {
            puts("running=0");
            return 0;
        }
        if (!daemon_request_stop()) {
            fputs("queue stop failed\n", stderr);
            return 1;
        }
        puts("running=1");
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--credential-status") == 0) {
        if (ss_check_dev_credentials() == 0) {
            puts("developer_credentials=present");
            return 0;
        }
        puts("developer_credentials=absent");
        return 2;
    }

    /* Background daemon mode: headless, no UI */
    if (argc > 1 && strcmp(argv[1], "--daemon") == 0) {
        int ready_fd = -1;
        if (argc > 2 && strncmp(argv[2], "--ready-fd=", 11) == 0) {
            char *end;
            long val = strtol(argv[2] + 11, &end, 10);
            if (*end == '\0' && val >= 0)
                ready_fd = (int)val;
        }
        return daemon_main(ready_fd);
    }

    fprintf(stderr, "scrapegoat: starting (platform=%s)\n", AP_PLATFORM_NAME);

    /* Verify developer credentials */
    if (ss_check_dev_credentials() != 0) {
        fprintf(stderr, "scrapegoat: warning: dev credentials not set\n");
    }

    /* Initialize standalone ZcrapeGoat SDL2 UI */
    ap_config cfg = {0};
    cfg.window_title = "ZcrapeGoat";
    cfg.log_path = NULL;
    cfg.is_nextui = false;
    cfg.cpu_speed = AP_CPU_SPEED_DEFAULT;

#ifndef PLATFORM_MAC
    /* On device: use system font (Apostrophe resolves from NextUI theme) */
#else
    configure_desktop_nextui_preview();
    /* On macOS: use bundled font for development */
    cfg.font_path = "third_party/apostrophe/res/font.ttf";
#endif

    if (ap_init(&cfg) != AP_OK) {
        fprintf(stderr, "scrapegoat: failed to initialize UI\n");
        return 1;
    }

    /* The platform catalog decides what every folder scrapes, so a missing or
     * invalid one is fatal rather than a silent zero-support state. */
    if (systems_init() != 0) {
        const char *reason = systems_last_error();
        fprintf(stderr, "scrapegoat: %s\n", reason ? reason : "no platform catalog");
        char message[640];
        snprintf(message, sizeof(message),
                 "The platform catalog could not be loaded.\n\n%s",
                 reason ? reason : "No further detail is available.");
        ap_footer_item footer[] = {{AP_BTN_B, "QUIT", false}};
        ap_message_opts opts = {.message = message, .footer = footer,
                                .footer_count = 1};
        ap_confirm_result result;
        ap_confirmation(&opts, &result);
        ap_quit();
        return 1;
    }

    queue_init();
    run_app();
    queue_shutdown();
    systems_shutdown();

    ap_quit();
    return 0;
}
