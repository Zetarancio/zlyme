/* Drives the ZcrapeGoat queue and its daemon without the window. */
#include "queue.c"
#include "daemon.h"
#include "systems.h"

static queue_item items[QUEUE_MAX_ITEMS];

static int status(void) {
    const char *state = getenv("ZLYME_ZCRAPEGOAT_STATE");
    char path[PATH_MAX];
    queue_stats stats;
    daemon_owner owner = daemon_probe_owner();
    snprintf(path, sizeof(path), "%s/daemon/queue.json", state);
    daemon_read_queue(items, QUEUE_MAX_ITEMS, &stats);
    printf("queue=%s\n", access(path, F_OK) == 0 ? "present" : "absent");
    printf("owner=%s\n", owner == DAEMON_OWNER_RUNNING ? "running" : owner == DAEMON_OWNER_STALE ? "stale" : "idle");
    printf("total=%d\ndone=%d\nfailed=%d\npending=%d\n", stats.total, stats.done, stats.failed, stats.pending);
    return 0;
}

/* Saves the games of one system folder, as the program does before it hands
 * its queue to the daemon. */
static int prepare(const char *folder, bool manuals) {
    app_settings settings = load_settings();
    console_dir console = {0};
    int count;
    if (systems_init() != 0)
        return 1;
    queue_init();
    queue_set_settings(&settings);
    g_manager_started = true; /* no worker starts */
    snprintf(console.path, sizeof(console.path), "%s", folder);
    snprintf(console.tag, sizeof(console.tag), "GB");
    (void)(manuals ? queue_add_all_manuals(&console, false) : queue_add_all_artwork(&console, false));
    count = queue_snapshot(items, QUEUE_MAX_ITEMS);
    printf("prepared=%d\n", count);
    return count > 0 && daemon_store_queue(items, count) == 0 ? 0 : 1;
}

int main(int argc, char **argv) {
    const char *verb = argc > 1 ? argv[1] : "";
    if (strcmp(verb, "--daemon") == 0)
        return daemon_main(argc > 2 ? atoi(argv[2] + strlen("--ready-fd=")) : -1);
    if (strcmp(verb, "status") == 0)
        return status();
    if (strcmp(verb, "prepare") == 0 && argc == 4)
        return prepare(argv[2], strcmp(argv[3], "manual") == 0);
    if (strcmp(verb, "start") == 0)
        return daemon_launch(items, daemon_read_queue(items, QUEUE_MAX_ITEMS, NULL)) == 0 ? 0 : 1;
    if (strcmp(verb, "stop") == 0)
        return daemon_request_stop() ? 0 : 1;
    return 2;
}
