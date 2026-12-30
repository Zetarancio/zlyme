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
#include "zlyme_paths.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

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
        int skipped = 0;
        queue_snap_state snap;
        daemon_owner owner;
        const char *state = "malformed";
        if (items == NULL)
            return 1;
        snap = daemon_inspect_queue(items, QUEUE_MAX_ITEMS, &stats, &skipped);
        owner = daemon_probe_owner();
        free(items);
        if (snap == QUEUE_SNAP_OK)
            state = "ok";
        else if (snap == QUEUE_SNAP_EMPTY)
            state = "empty";
        else if (snap == QUEUE_SNAP_ABSENT)
            state = "absent";
        else if (snap == QUEUE_SNAP_UNREADABLE)
            state = "unreadable";
        else if (snap == QUEUE_SNAP_OVERSIZED)
            state = "oversized";
        printf("state=%s\n", state);
        printf("owner=%s\n", owner == DAEMON_OWNER_RUNNING ? "running" :
                              owner == DAEMON_OWNER_STALE ? "stale" : "idle");
        if (snap == QUEUE_SNAP_OK || snap == QUEUE_SNAP_EMPTY)
            printf("identity=%s\n", daemon_inspect_identity());
        printf("running=%d\n", owner == DAEMON_OWNER_RUNNING ? 1 : 0);
        printf("total=%d\n", stats.total);
        printf("done=%d\n", stats.done);
        printf("failed=%d\n", stats.failed);
        printf("pending=%d\n", stats.pending);
        printf("skipped=%d\n", skipped);
        return (snap == QUEUE_SNAP_OK || snap == QUEUE_SNAP_EMPTY) ? 0 : 2;
    }
    if (argc > 1 && strcmp(argv[1], "--queue-stop") == 0) {
        int op = daemon_op_lock();
        daemon_owner owner;
        if (op < 0)
            return 1;
        owner = daemon_probe_owner();
        if (owner != DAEMON_OWNER_RUNNING) {
            daemon_op_unlock(op);
            printf("owner=%s\n", owner == DAEMON_OWNER_STALE ? "stale" : "idle");
            puts("requested=0");
            return 2;
        }
        if (!daemon_request_stop()) {
            daemon_op_unlock(op);
            fputs("queue stop failed\n", stderr);
            return 1;
        }
        daemon_op_unlock(op);
        puts("owner=running");
        puts("requested=1");
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--libraries") == 0) {
        zlyme_strlist roots = {0};
        zlyme_strlist volumes = {0};
        if (zlyme_library_snapshot(&roots, &volumes) != 0)
            return 1;
        for (int i = 0; i < roots.count; i++)
            printf("%s\t%s\n", roots.item[i], volumes.item[i]);
        zlyme_strlist_free(&roots);
        zlyme_strlist_free(&volumes);
        return 0;
    }
    if (argc > 2 && strcmp(argv[1], "--consoles") == 0) {
        console_dir *dirs = NULL;
        int count;
        if (systems_init() != 0)
            return 1;
        count = scan_console_dirs(false, &dirs);
        if (count < 0) {
            systems_shutdown();
            return 1;
        }
        for (int i = 0; i < count; i++) {
            const char *owner = zlyme_library_of(dirs[i].path);
            if (owner && strcmp(owner, argv[2]) == 0)
                printf("%s\t%s\n", dirs[i].tag, dirs[i].path);
        }
        free(dirs);
        systems_shutdown();
        return 0;
    }
    if (argc > 8 && strcmp(argv[1], "--queue-prepare") == 0) {
        console_dir *dirs = NULL;
        console_dir *chosen = NULL;
        queue_item *items;
        int count;
        int added = 0;
        int force = strcmp(argv[5], "1") == 0;
        int replaces = 0;
        int op = daemon_op_lock();
        if (op < 0)
            return 1;
        if (daemon_probe_owner() != DAEMON_OWNER_IDLE) {
            daemon_op_unlock(op);
            fputs("queue owner is not idle\n", stderr);
            return 2;
        }
        {
            char live[128];
            if (zlyme_library_volume(argv[2], live, sizeof(live)) != 0 || strcmp(live, argv[6]) != 0) {
                daemon_op_unlock(op);
                fputs("library volume is not the selected identity\n", stderr);
                return 2;
            }
        }
        {
            queue_item *existing = calloc(QUEUE_MAX_ITEMS, sizeof(*existing));
            queue_stats existing_stats;
            queue_snap_state existing_snap;
            if (!existing) {
                daemon_op_unlock(op);
                return 1;
            }
            existing_snap = daemon_inspect_queue(existing, QUEUE_MAX_ITEMS, &existing_stats, NULL);
            free(existing);
            if (existing_snap != QUEUE_SNAP_ABSENT && existing_snap != QUEUE_SNAP_EMPTY &&
                existing_snap != QUEUE_SNAP_OK) {
                daemon_op_unlock(op);
                fputs("existing queue is damaged\n", stderr);
                return 2;
            }
            if (existing_snap == QUEUE_SNAP_OK && existing_stats.pending > 0) {
                if (strcmp(argv[7], "1") != 0 || strcmp(argv[8], daemon_inspect_identity()) != 0) {
                    daemon_op_unlock(op);
                    fputs("unfinished queue requires confirmation\n", stderr);
                    return 2;
                }
                replaces = 1;
            }
        }
        if (systems_init() != 0) {
            daemon_op_unlock(op);
            return 1;
        }
        queue_init();
        {
            app_settings settings = load_settings();
            queue_set_settings(&settings);
            free_settings(&settings);
        }
        queue_hold_workers(true);
        count = scan_console_dirs(false, &dirs);
        if (count < 0) {
            queue_shutdown();
            systems_shutdown();
            daemon_op_unlock(op);
            fputs("console scan failed\n", stderr);
            return 1;
        }
        for (int i = 0; i < count; i++) {
            const char *owner = zlyme_library_of(dirs[i].path);
            if (owner && strcmp(owner, argv[2]) == 0 && strcmp(dirs[i].path, argv[3]) == 0)
                chosen = &dirs[i];
        }
        if (!chosen) {
            free(dirs);
            queue_shutdown();
            systems_shutdown();
            daemon_op_unlock(op);
            fputs("console is not in the selected library\n", stderr);
            return 2;
        }
        /* The queue on disk may belong to another library. */
        daemon_use_volume(argv[2], argv[6]);
        if (strcmp(argv[4], "artwork") == 0)
            added = force ? queue_add_all_artwork_forced(chosen, false)
                          : queue_add_all_artwork(chosen, false);
        else if (strcmp(argv[4], "cheat") == 0)
            added = force ? queue_add_all_cheats_forced(chosen, false)
                          : queue_add_all_cheats(chosen, false);
        else if (strcmp(argv[4], "manual") == 0)
            added = force ? queue_add_all_manuals_forced(chosen, false)
                          : queue_add_all_manuals(chosen, false);
        else {
            free(dirs);
            queue_shutdown();
            systems_shutdown();
            daemon_op_unlock(op);
            return 2;
        }
        items = calloc(QUEUE_MAX_ITEMS, sizeof(*items));
        if (!items) {
            free(dirs);
            queue_shutdown();
            systems_shutdown();
            daemon_op_unlock(op);
            return 1;
        }
        count = queue_snapshot(items, QUEUE_MAX_ITEMS);
        if (count <= 0 && replaces) {
            free(items);
            free(dirs);
            queue_shutdown();
            systems_shutdown();
            daemon_op_unlock(op);
            fputs("nothing to add; the unfinished queue was kept\n", stderr);
            return 2;
        }
        {
            char qpath[PATH_MAX];
            char vpath[PATH_MAX];
            FILE *prev;
            long prev_size = -1;
            char *prev_queue = NULL;
            char prev_volume[PATH_MAX + 128];
            char prev_commit[512];
            int had_volume = 0;
            int had_commit = 0;
            prev_volume[0] = '\0';
            prev_commit[0] = '\0';
            zlyme_daemon_dir(qpath, sizeof(qpath));
            snprintf(vpath, sizeof(vpath), "%s/queue.volume", qpath);
            snprintf(qpath + strlen(qpath), sizeof(qpath) - strlen(qpath), "/queue.json");
            prev = fopen(qpath, "rb");
            if (prev) {
                if (fseek(prev, 0, SEEK_END) == 0)
                    prev_size = ftell(prev);
                if (prev_size >= 0 && fseek(prev, 0, SEEK_SET) == 0) {
                    prev_queue = malloc((size_t)prev_size + 1);
                    if (prev_queue && fread(prev_queue, 1, (size_t)prev_size, prev) != (size_t)prev_size) {
                        free(prev_queue);
                        prev_queue = NULL;
                    }
                }
                fclose(prev);
            }
            prev = fopen(vpath, "r");
            if (prev && fgets(prev_volume, sizeof(prev_volume), prev))
                had_volume = 1;
            if (prev)
                fclose(prev);
            {
                char cpath[PATH_MAX];
                char dir[PATH_MAX];
                zlyme_daemon_dir(dir, sizeof(dir));
                snprintf(cpath, sizeof(cpath), "%s/queue.commit", dir);
                prev = fopen(cpath, "r");
                if (prev) {
                    size_t got = fread(prev_commit, 1, sizeof(prev_commit) - 1, prev);
                    prev_commit[got] = '\0';
                    had_commit = got > 0;
                }
                if (prev)
                    fclose(prev);
            }
            if (daemon_publish_prepared(items, count, argv[2], argv[6]) != 0) {
                if (prev_queue) {
                    FILE *restore = fopen(qpath, "wb");
                    if (restore) {
                        fwrite(prev_queue, 1, (size_t)prev_size, restore);
                        fclose(restore);
                    }
                } else {
                    unlink(qpath);
                }
                if (had_volume) {
                    FILE *restore = fopen(vpath, "w");
                    if (restore) {
                        fputs(prev_volume, restore);
                        fclose(restore);
                    }
                } else {
                    unlink(vpath);
                }
                {
                    char cpath[PATH_MAX];
                    char dir[PATH_MAX];
                    zlyme_daemon_dir(dir, sizeof(dir));
                    snprintf(cpath, sizeof(cpath), "%s/queue.commit", dir);
                    if (had_commit) {
                        FILE *restore = fopen(cpath, "w");
                        if (restore) {
                            fputs(prev_commit, restore);
                            fclose(restore);
                        }
                    } else {
                        unlink(cpath);
                    }
                }
                free(prev_queue);
                free(items);
                free(dirs);
                queue_shutdown();
                systems_shutdown();
                daemon_op_unlock(op);
                return 1;
            }
            free(prev_queue);
        }
        printf("prepared=%d\n", added);
        printf("total=%d\n", count);
        {
            char identity[65];
            if (daemon_queue_identity(identity, sizeof(identity)) == 0)
                printf("identity=%s\n", identity);
        }
        free(items);
        free(dirs);
        queue_shutdown();
        systems_shutdown();
        daemon_op_unlock(op);
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--queue-start") == 0) {
        queue_item *items = calloc(QUEUE_MAX_ITEMS, sizeof(*items));
        queue_stats stats;
        queue_snap_state snap;
        if (!items)
            return 1;
        int op = daemon_op_lock();
        if (op < 0) {
            free(items);
            return 1;
        }
        if (daemon_probe_owner() != DAEMON_OWNER_IDLE) {
            free(items);
            daemon_op_unlock(op);
            fputs("queue owner is not idle\n", stderr);
            return 2;
        }
        snap = daemon_inspect_queue(items, QUEUE_MAX_ITEMS, &stats, NULL);
        if (snap != QUEUE_SNAP_OK || stats.pending <= 0 || argc < 4 ||
            strcmp(argv[2], daemon_inspect_identity()) != 0 ||
            !daemon_commit_matches(argv[2], argv[3])) {
            free(items);
            daemon_op_unlock(op);
            fputs("queue is not the approved snapshot\n", stderr);
            return 2;
        }
        {
            char library[PATH_MAX];
            char volume[128];
            char live[128];
            if (argc < 4 || daemon_read_volume(library, sizeof(library), volume, sizeof(volume)) != 0 ||
                strcmp(volume, argv[3]) != 0 ||
                zlyme_library_volume(library, live, sizeof(live)) != 0 || strcmp(live, volume) != 0) {
                free(items);
                daemon_op_unlock(op);
                fputs("library volume changed\n", stderr);
                return 2;
            }
        }
        if (daemon_launch(items, stats.total) != 0) {
            free(items);
            daemon_op_unlock(op);
            return 1;
        }
        daemon_op_unlock(op);
        free(items);
        puts("started=1");
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--queue-restore") == 0) {
        int op = daemon_op_lock();
        if (op < 0)
            return 1;
        /* A running daemon still needs its pid and control files. */
        if (daemon_probe_owner() != DAEMON_OWNER_IDLE) {
            daemon_op_unlock(op);
            fputs("queue owner is not idle\n", stderr);
            return 2;
        }
        if (daemon_bind_session_volume() != 0 || !daemon_committed_state_ok()) {
            daemon_op_unlock(op);
            fputs("saved queue ownership is not valid\n", stderr);
            return 2;
        }
        daemon_cleanup_ipc();
        daemon_op_unlock(op);
        {
            char volume[128];
            if (daemon_session_volume(volume, sizeof(volume)) == 0)
                printf("volume=%s\n", volume);
        }
        puts("restored=1");
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--queue-handoff-recover") == 0) {
        daemon_cleanup_ipc();
        if (daemon_bind_session_volume() != 0 || !daemon_committed_state_ok()) {
            fputs("saved queue ownership is not valid\n", stderr);
            return 2;
        }
        puts("recovered=1");
        return 0;
    }
    if (argc > 1 && strcmp(argv[1], "--queue-items") == 0) {
        queue_item *items = calloc(QUEUE_MAX_ITEMS, sizeof(*items));
        queue_stats stats;
        queue_snap_state snap;
        if (!items)
            return 1;
        snap = daemon_inspect_queue(items, QUEUE_MAX_ITEMS, &stats, NULL);
        if (snap != QUEUE_SNAP_OK && snap != QUEUE_SNAP_EMPTY) {
            free(items);
            return 2;
        }
        for (int i = 0; i < stats.total; i++)
            printf("%u\t%s\t%s\n", items[i].id, items[i].rom_display,
                   items[i].status == QUEUE_DONE ? "done" :
                   items[i].status == QUEUE_ERROR ? "error" :
                   items[i].status == QUEUE_NOT_FOUND ? "not_found" :
                   items[i].status == QUEUE_SKIPPED ? "skipped" : "pending");
        free(items);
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
    if (argc > 1 && strcmp(argv[1], "--settings-status") == 0) {
        app_settings settings = load_settings();
        printf("account=%s\n", settings.ss_username[0] ? "present" : "absent");
        printf("manual_dir=%s\n", settings.manual_download_dir[0] ? "present" : "absent");
        printf("show_hidden=%s\n", settings.show_hidden ? "yes" : "no");
        printf("artwork=%s\n", settings.artwork_prio_count > 0 && settings.artwork_prio[0]
                                   ? settings.artwork_prio[0] : "default");
        printf("region=%s\n", settings.region_prio_count > 0 && settings.region_prio[0]
                                  ? settings.region_prio[0] : "default");
        free_settings(&settings);
        return 0;
    }
    if (argc > 2 && strcmp(argv[1], "--roms") == 0) {
        rom_file *roms = NULL;
        int count;
        if (systems_init() != 0)
            return 1;
        count = scan_roms(argv[2], false, &roms);
        if (count < 0) {
            systems_shutdown();
            return 1;
        }
        for (int i = 0; i < count; i++)
            printf("%s\t%s\n", roms[i].display, roms[i].path);
        free(roms);
        systems_shutdown();
        return 0;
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
