/* ScrapeGoat — Background daemon for continuing downloads after app exit.
 *
 * The daemon is a headless child process that reuses the existing queue
 * machinery to process pending items.  Communication with the foreground
 * app uses file-based IPC: a PID file, a flock-held lock file, a control
 * file, and a periodically-updated JSON queue state file.
 */

#include "daemon.h"
#include "zlyme_paths.h"
#include "screenscraper.h"
#include "systems.h"
#include "cJSON.h"

#include <openssl/sha.h>

#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

#ifdef PLATFORM_MAC
#include <mach-o/dyld.h>
#endif

/* Suppress GCC warnings about snprintf truncation when combining
   PATH_MAX-sized strings — truncation is safe by design. */
#if defined(__GNUC__) && !defined(__clang__)
#pragma GCC diagnostic ignored "-Wformat-truncation"
#endif

/* ── Path helpers ────────────────────────────────────────── */

static void daemon_dir(char *buf, size_t len) {
    zlyme_daemon_dir(buf, len);
}

static void daemon_pid_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/daemon.pid", dir);
}

static void daemon_lock_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/daemon.lock", dir);
}

static void daemon_queue_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/queue.json", dir);
}

static void daemon_settings_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/settings.json", dir);
}

static void daemon_control_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/daemon.control", dir);
}

static void daemon_log_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/daemon.log", dir);
}

/* ── Directory creation ──────────────────────────────────── */

static void mkdirs(const char *path) {
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof(tmp), "%s", path);
    for (char *p = tmp + 1; *p; p++) {
        if (*p == '/') {
            *p = '\0';
            mkdir(tmp, 0755);
            *p = '/';
        }
    }
    mkdir(tmp, 0755);
}

/* ── Queue serialization ─────────────────────────────────── */

static const char *status_to_str(queue_item_status s) {
    switch (s) {
        case QUEUE_IDLE:        return "idle";
        case QUEUE_SEARCHING:   return "searching";
        case QUEUE_DOWNLOADING: return "downloading";
        case QUEUE_CLONING:     return "cloning";
        case QUEUE_MATCHING:    return "matching";
        case QUEUE_DONE:        return "done";
        case QUEUE_NOT_FOUND:   return "not_found";
        case QUEUE_ERROR:       return "error";
        case QUEUE_SKIPPED:     return "skipped";
        default:                return "unknown";
    }
}

static queue_item_status str_to_status(const char *s) {
    if (!s) return QUEUE_IDLE;
    if (strcmp(s, "idle") == 0)        return QUEUE_IDLE;
    if (strcmp(s, "searching") == 0)   return QUEUE_SEARCHING;
    if (strcmp(s, "downloading") == 0) return QUEUE_DOWNLOADING;
    if (strcmp(s, "cloning") == 0)     return QUEUE_CLONING;
    if (strcmp(s, "matching") == 0)    return QUEUE_MATCHING;
    if (strcmp(s, "done") == 0)        return QUEUE_DONE;
    if (strcmp(s, "not_found") == 0)   return QUEUE_NOT_FOUND;
    if (strcmp(s, "error") == 0)       return QUEUE_ERROR;
    if (strcmp(s, "skipped") == 0)     return QUEUE_SKIPPED;
    return QUEUE_IDLE;
}

static const char *type_to_str(queue_item_type t) {
    switch (t) {
        case QUEUE_TYPE_ARTWORK: return "artwork";
        case QUEUE_TYPE_CHEAT:   return "cheat";
        case QUEUE_TYPE_MANUAL:  return "manual";
        default:                 return "artwork";
    }
}

static queue_item_type str_to_type(const char *s) {
    if (!s) return QUEUE_TYPE_ARTWORK;
    if (strcmp(s, "cheat") == 0)  return QUEUE_TYPE_CHEAT;
    if (strcmp(s, "manual") == 0) return QUEUE_TYPE_MANUAL;
    return QUEUE_TYPE_ARTWORK;
}

static int daemon_write_commit(const char *identity, const char *volume);

static void identity_hex(const unsigned char *digest, char *out) {
    for (int i = 0; i < SHA256_DIGEST_LENGTH; i++)
        snprintf(out + i * 2, 3, "%02x", digest[i]);
}

/* With a volume, the commit for the new content is written before the rename.
 * It also names the content it replaces, so a stop between the two leaves a
 * queue that is still accepted. */
static int serialize_queue(const char *path, const queue_item *items, int count, const char *volume) {
    cJSON *arr = cJSON_CreateArray();
    if (!arr) return -1;

    for (int i = 0; i < count; i++) {
        const queue_item *it = &items[i];
        cJSON *obj = cJSON_CreateObject();
        if (!obj) { cJSON_Delete(arr); return -1; }

        cJSON_AddNumberToObject(obj, "id", it->id);
        cJSON_AddStringToObject(obj, "type", type_to_str(it->type));
        cJSON_AddStringToObject(obj, "rom_display", it->rom_display);
        cJSON_AddStringToObject(obj, "rom_path", it->rom_path);
        cJSON_AddStringToObject(obj, "system_tag", it->system_tag);
        cJSON_AddStringToObject(obj, "system_display", it->system_display);
        cJSON_AddStringToObject(obj, "console_path", it->console_path);
        cJSON_AddNumberToObject(obj, "system_id", it->system_id);
        cJSON_AddStringToObject(obj, "cheat_dir", it->cheat_dir);
        cJSON_AddStringToObject(obj, "status", status_to_str(it->status));
        cJSON_AddStringToObject(obj, "error_msg", it->error_msg);
        cJSON_AddBoolToObject(obj, "force", it->force);

        cJSON_AddItemToArray(arr, obj);
    }

    char *str = cJSON_Print(arr);
    cJSON_Delete(arr);
    if (!str) return -1;

    /* Atomic write: tmp + rename */
    char tmp[PATH_MAX];
    snprintf(tmp, sizeof(tmp), "%s.tmp", path);

    FILE *f = fopen(tmp, "w");
    if (!f) { free(str); return -1; }
    char identity[SHA256_DIGEST_LENGTH * 2 + 1];
    unsigned char digest[SHA256_DIGEST_LENGTH];
    SHA256((const unsigned char *)str, strlen(str), digest);
    identity_hex(digest, identity);
    bool written = fputs(str, f) >= 0 && fflush(f) == 0 && fsync(fileno(f)) == 0;
    if (fclose(f) != 0)
        written = false;
    free(str);

    if (!written || (volume && daemon_write_commit(identity, volume) != 0) || rename(tmp, path) != 0) {
        unlink(tmp);
        return -1;
    }
    return 0;
}

static int copy_bounded(char *dst, size_t dst_len, const char *src) {
    size_t n;
    if (!dst || dst_len == 0)
        return -1;
    if (!src) {
        dst[0] = '\0';
        return 0;
    }
    n = strlen(src);
    if (n >= dst_len)
        return -1;
    memcpy(dst, src, n + 1);
    return 0;
}

static int known_status(const char *text) {
    return text &&
           (strcmp(text, "idle") == 0 || strcmp(text, "searching") == 0 ||
            strcmp(text, "downloading") == 0 || strcmp(text, "cloning") == 0 ||
            strcmp(text, "matching") == 0 || strcmp(text, "done") == 0 ||
            strcmp(text, "not_found") == 0 || strcmp(text, "error") == 0 ||
            strcmp(text, "skipped") == 0);
}

static int decode_queue_item(cJSON *obj, queue_item *it) {
    cJSON *v;
    const char *type_text;
    const char *status_text;
    bool invalid_cheat_dir = false;

    if (!cJSON_IsObject(obj) || !it)
        return -1;
    memset(it, 0, sizeof(*it));
    v = cJSON_GetObjectItem(obj, "type");
    type_text = (v && cJSON_IsString(v)) ? v->valuestring : NULL;
    v = cJSON_GetObjectItem(obj, "status");
    status_text = (v && cJSON_IsString(v)) ? v->valuestring : NULL;
    v = cJSON_GetObjectItem(obj, "rom_path");
    if (!type_text || !status_text || !known_status(status_text) ||
        (strcmp(type_text, "artwork") != 0 && strcmp(type_text, "cheat") != 0 &&
         strcmp(type_text, "manual") != 0) ||
        !v || !cJSON_IsString(v) || !v->valuestring[0] ||
        copy_bounded(it->rom_path, sizeof(it->rom_path), v->valuestring) != 0)
        return -1;
    it->type = str_to_type(type_text);
    it->status = str_to_status(status_text);
    if ((v = cJSON_GetObjectItem(obj, "id")) && cJSON_IsNumber(v) &&
        v->valuedouble >= 0 && v->valuedouble <= 4294967295.0)
        it->id = (uint32_t)v->valuedouble;
    if ((v = cJSON_GetObjectItem(obj, "rom_display"))) {
        if (!cJSON_IsString(v) || copy_bounded(it->rom_display, sizeof(it->rom_display), v->valuestring) != 0)
            return -1;
    }
    if ((v = cJSON_GetObjectItem(obj, "system_tag"))) {
        if (!cJSON_IsString(v) || copy_bounded(it->system_tag, sizeof(it->system_tag), v->valuestring) != 0)
            return -1;
    }
    if ((v = cJSON_GetObjectItem(obj, "system_display"))) {
        if (!cJSON_IsString(v) ||
            copy_bounded(it->system_display, sizeof(it->system_display), v->valuestring) != 0)
            return -1;
    }
    if ((v = cJSON_GetObjectItem(obj, "console_path"))) {
        if (!cJSON_IsString(v) || copy_bounded(it->console_path, sizeof(it->console_path), v->valuestring) != 0)
            return -1;
    }
    if ((v = cJSON_GetObjectItem(obj, "system_id"))) {
        if (!cJSON_IsNumber(v) || v->valuedouble < -1 || v->valuedouble > 100000)
            return -1;
        it->system_id = (int)v->valuedouble;
    }
    if ((v = cJSON_GetObjectItem(obj, "cheat_dir"))) {
        invalid_cheat_dir = !cJSON_IsString(v) ||
                            (v->valuestring[0] && !systems_valid_provider_dir(v->valuestring));
        if (!invalid_cheat_dir &&
            copy_bounded(it->cheat_dir, sizeof(it->cheat_dir), v->valuestring) != 0)
            return -1;
    }
    if ((v = cJSON_GetObjectItem(obj, "error_msg"))) {
        if (!cJSON_IsString(v) || copy_bounded(it->error_msg, sizeof(it->error_msg), v->valuestring) != 0)
            return -1;
    }
    if ((v = cJSON_GetObjectItem(obj, "force")) && cJSON_IsBool(v))
        it->force = cJSON_IsTrue(v);
    if (it->type == QUEUE_TYPE_CHEAT && invalid_cheat_dir) {
        it->status = QUEUE_ERROR;
        snprintf(it->error_msg, sizeof(it->error_msg), "Saved cheat database name is invalid");
    }
    return 0;
}

static int decode_queue_array(cJSON *arr, queue_item *out, int max_items) {
    int n;
    if (!arr || !cJSON_IsArray(arr) || !out || max_items <= 0)
        return -1;
    n = cJSON_GetArraySize(arr);
    if (n > max_items)
        return -1;
    for (int i = 0; i < n; i++) {
        if (decode_queue_item(cJSON_GetArrayItem(arr, i), &out[i]) != 0)
            return -1;
    }
    return n;
}

static int deserialize_queue(const char *path, queue_item *out, int max_items) {
    FILE *f = fopen(path, "rb");
    long fsize;
    char *data;
    size_t bytes_read;
    cJSON *arr;
    int n;

    if (!f)
        return 0;
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return 0;
    }
    fsize = ftell(f);
    if (fsize <= 0 || fsize > 8 * 1024 * 1024 || fseek(f, 0, SEEK_SET) != 0) {
        fclose(f);
        return 0;
    }
    data = malloc((size_t)fsize + 1);
    if (!data) {
        fclose(f);
        return 0;
    }
    bytes_read = fread(data, 1, (size_t)fsize, f);
    fclose(f);
    if (bytes_read != (size_t)fsize) {
        free(data);
        return 0;
    }
    data[bytes_read] = '\0';
    arr = cJSON_Parse(data);
    free(data);
    n = decode_queue_array(arr, out, max_items);
    cJSON_Delete(arr);
    return n < 0 ? 0 : n;
}

/* ── Settings serialization (daemon-specific path) ───────── */

/* ── Detection ───────────────────────────────────────────── */

static bool daemon_pid_is_daemon(pid_t pid) {
    char path[64];
    char buf[256];
    int fd;
    ssize_t n;

    snprintf(path, sizeof(path), "/proc/%d/cmdline", (int)pid);
    fd = open(path, O_RDONLY);
    if (fd < 0)
        return false;
    n = read(fd, buf, sizeof(buf) - 1);
    close(fd);
    if (n <= 0)
        return false;
    buf[n] = '\0';
    for (ssize_t i = 0; i < n; i++) {
        if (buf[i] == '\0')
            buf[i] = ' ';
    }
    return strstr(buf, "--daemon") != NULL;
}

daemon_owner daemon_probe_owner(void) {
    char lock_path[PATH_MAX];
    char pid_path[PATH_MAX];
    int lock_fd;
    FILE *f;
    pid_t pid = 0;

    daemon_lock_path(lock_path, sizeof(lock_path));
    lock_fd = open(lock_path, O_RDWR);
    if (lock_fd >= 0) {
        if (flock(lock_fd, LOCK_SH | LOCK_NB) == 0) {
            flock(lock_fd, LOCK_UN);
            close(lock_fd);
            return DAEMON_OWNER_IDLE;
        }
        close(lock_fd);
    }

    daemon_pid_path(pid_path, sizeof(pid_path));
    f = fopen(pid_path, "r");
    if (!f)
        return lock_fd < 0 ? DAEMON_OWNER_IDLE : DAEMON_OWNER_STALE;
    if (fscanf(f, "%d", &pid) != 1 || pid <= 0) {
        fclose(f);
        return DAEMON_OWNER_STALE;
    }
    fclose(f);
    if (kill(pid, 0) != 0 && errno != EPERM)
        return DAEMON_OWNER_STALE;
    if (!daemon_pid_is_daemon(pid))
        return DAEMON_OWNER_STALE;
    return DAEMON_OWNER_RUNNING;
}

int daemon_op_lock(void) {
    char dir[PATH_MAX];
    char path[PATH_MAX];
    int fd;

    daemon_dir(dir, sizeof(dir));
    mkdirs(dir);
    snprintf(path, sizeof(path), "%s/daemon.op", dir);
    fd = open(path, O_RDWR | O_CREAT | O_CLOEXEC, 0644);
    if (fd < 0)
        return -1;
    if (flock(fd, LOCK_EX) != 0) {
        close(fd);
        return -1;
    }
    return fd;
}

void daemon_op_unlock(int fd) {
    if (fd < 0)
        return;
    flock(fd, LOCK_UN);
    close(fd);
}

static char g_inspect_identity[65];

const char *daemon_inspect_identity(void) {
    return g_inspect_identity;
}

int daemon_queue_identity(char *out, size_t out_len) {
    char path[PATH_MAX];
    unsigned char digest[SHA256_DIGEST_LENGTH];
    FILE *f;
    unsigned char buf[4096];
    size_t n;
    SHA256_CTX ctx;

    if (!out || out_len < SHA256_DIGEST_LENGTH * 2 + 1)
        return -1;
    daemon_queue_path(path, sizeof(path));
    f = fopen(path, "rb");
    if (!f)
        return -1;
    SHA256_Init(&ctx);
    while ((n = fread(buf, 1, sizeof(buf), f)) > 0)
        SHA256_Update(&ctx, buf, n);
    fclose(f);
    SHA256_Final(digest, &ctx);
    identity_hex(digest, out);
    return 0;
}

bool daemon_is_running(void) {
    char pid_path[PATH_MAX];
    daemon_pid_path(pid_path, sizeof(pid_path));

    FILE *f = fopen(pid_path, "r");
    if (!f) return false;

    pid_t pid = 0;
    if (fscanf(f, "%d", &pid) != 1 || pid <= 0) {
        fclose(f);
        daemon_cleanup();
        return false;
    }
    fclose(f);

    /* Treat any live PID as running; startup readiness is handled by
     * daemon_launch(), so lock-file visibility is no longer authoritative. */
    if (kill(pid, 0) != 0 && errno != EPERM) {
        daemon_cleanup();
        return false;
    }
    return true;
}

/* ── State I/O ───────────────────────────────────────────── */

static void daemon_volume_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/queue.volume", dir);
}

int daemon_store_volume(const char *library, const char *volume) {
    char path[PATH_MAX];
    char tmp[PATH_MAX];
    FILE *f;
    int fd;
    if (!library || !volume || !zlyme_volume_durable(volume))
        return -1;
    daemon_volume_path(path, sizeof(path));
    snprintf(tmp, sizeof(tmp), "%s.tmp", path);
    f = fopen(tmp, "w");
    if (!f)
        return -1;
    if (fprintf(f, "%s\t%s\n", library, volume) < 0) {
        fclose(f);
        unlink(tmp);
        return -1;
    }
    fflush(f);
    fd = fileno(f);
    if (fsync(fd) != 0 || fclose(f) != 0) {
        unlink(tmp);
        return -1;
    }
    if (rename(tmp, path) != 0) {
        unlink(tmp);
        return -1;
    }
    return 0;
}

static char g_session_library[PATH_MAX];
static char g_session_volume[128];
static int g_session_bound;

int daemon_bind_path_volume(const char *rom_path) {
    const char *library = zlyme_library_of(rom_path);
    char live[128];
    char stored_lib[PATH_MAX];
    char stored[128];
    if (!library || !library[0] || zlyme_library_volume(library, live, sizeof(live)) != 0)
        return -1;
    if (g_session_bound)
        return strcmp(g_session_library, library) == 0 && strcmp(g_session_volume, live) == 0 ? 0 : -1;
    if (daemon_read_volume(stored_lib, sizeof(stored_lib), stored, sizeof(stored)) == 0) {
        if (strcmp(stored_lib, library) == 0 && strcmp(stored, live) == 0)
            return 0;
        {
            queue_item *items = calloc(QUEUE_MAX_ITEMS, sizeof(*items));
            queue_stats stats;
            queue_snap_state snap;
            if (!items)
                return -1;
            snap = daemon_inspect_queue(items, QUEUE_MAX_ITEMS, &stats, NULL);
            free(items);
            if (snap == QUEUE_SNAP_OK && stats.pending > 0)
                return -1;
        }
    }
    return daemon_store_volume(library, live);
}

int daemon_bind_session_volume(void) {
    if (g_session_bound)
        return 0;
    if (daemon_read_volume(g_session_library, sizeof(g_session_library),
                           g_session_volume, sizeof(g_session_volume)) != 0)
        return -1;
    g_session_bound = 1;
    return 0;
}

void daemon_use_volume(const char *library, const char *volume) {
    snprintf(g_session_library, sizeof(g_session_library), "%s", library);
    snprintf(g_session_volume, sizeof(g_session_volume), "%s", volume);
    g_session_bound = 1;
}

int daemon_session_volume(char *volume, size_t volume_len) {
    if (!g_session_bound || !volume || volume_len == 0)
        return -1;
    snprintf(volume, volume_len, "%s", g_session_volume);
    return 0;
}

int daemon_committed_state_ok(void) {
    char library[PATH_MAX];
    char volume[128];
    char identity[65];
    if (daemon_read_volume(library, sizeof(library), volume, sizeof(volume)) != 0)
        return 0;
    if (daemon_queue_identity(identity, sizeof(identity)) != 0)
        return 0;
    return daemon_commit_matches(identity, volume);
}

int daemon_path_volume_ok(const char *rom_path) {
    if (!g_session_bound && daemon_bind_session_volume() != 0)
        return 0;
    return zlyme_path_volume_matches(rom_path, g_session_volume);
}

int daemon_read_volume(char *library, size_t library_len, char *volume, size_t volume_len) {
    char path[PATH_MAX];
    char line[PATH_MAX + 128];
    char *tab;
    FILE *f;
    daemon_volume_path(path, sizeof(path));
    f = fopen(path, "r");
    if (!f || !fgets(line, sizeof(line), f)) {
        if (f)
            fclose(f);
        return -1;
    }
    fclose(f);
    tab = strchr(line, '\t');
    if (!tab)
        return -1;
    *tab = '\0';
    snprintf(library, library_len, "%s", line);
    snprintf(volume, volume_len, "%s", tab + 1);
    {
        size_t n = strlen(volume);
        while (n > 0 && (volume[n - 1] == '\n' || volume[n - 1] == '\r'))
            volume[--n] = '\0';
    }
    return zlyme_volume_durable(volume) ? 0 : -1;
}

static void daemon_commit_path(char *buf, size_t len) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    snprintf(buf, len, "%s/queue.commit", dir);
}

/* Accepts that queue as this volume's queue. The one now on disk stays
 * accepted with its own volume, but only if it was accepted before. */
static int daemon_write_commit(const char *identity, const char *volume) {
    char commit[PATH_MAX];
    char tmp[PATH_MAX + 8];
    char current[65];
    char library[PATH_MAX];
    char owner[128];
    int keep = daemon_queue_identity(current, sizeof(current)) == 0 &&
               daemon_read_volume(library, sizeof(library), owner, sizeof(owner)) == 0 &&
               daemon_commit_matches(current, owner);
    FILE *f;
    daemon_commit_path(commit, sizeof(commit));
    snprintf(tmp, sizeof(tmp), "%s.tmp", commit);
    f = fopen(tmp, "w");
    if (!f)
        return -1;
    if (fprintf(f, "%s\t%s\n", identity, volume) < 0 ||
        (keep && fprintf(f, "%s\t%s\n", current, owner) < 0) ||
        fflush(f) != 0 || fsync(fileno(f)) != 0) {
        fclose(f);
        unlink(tmp);
        return -1;
    }
    if (fclose(f) != 0 || rename(tmp, commit) != 0) {
        unlink(tmp);
        return -1;
    }
    return 0;
}

int daemon_publish_prepared(const queue_item *items, int count, const char *library, const char *volume) {
    char dir[PATH_MAX];
    char path[PATH_MAX];

    daemon_dir(dir, sizeof(dir));
    mkdirs(dir);
    daemon_queue_path(path, sizeof(path));
    if (serialize_queue(path, items, count, volume) != 0)
        return -1;
    return daemon_store_volume(library, volume);
}

/* The running daemon owns the queue and its commit. */
static void daemon_save_progress(const char *qpath, const queue_item *items, int count) {
    if (serialize_queue(qpath, items, count, g_session_bound ? g_session_volume : NULL) != 0)
        fprintf(stderr, "scrapegoat-daemon: queue progress was not saved\n");
}

int daemon_commit_matches(const char *identity, const char *volume) {
    char path[PATH_MAX];
    char line[192];
    int match = 0;
    FILE *f;
    if (!identity || !volume)
        return 0;
    daemon_commit_path(path, sizeof(path));
    f = fopen(path, "r");
    if (!f)
        return 0;
    while (!match && fgets(line, sizeof(line), f)) {
        char *stored = strchr(line, '\t');
        if (!stored)
            break;
        *stored++ = '\0';
        stored[strcspn(stored, "\r\n")] = '\0';
        match = strcmp(line, identity) == 0 && strcmp(stored, volume) == 0;
    }
    fclose(f);
    return match;
}

queue_snap_state daemon_inspect_queue(queue_item *out, int max_items, queue_stats *stats_out,
                                      int *skipped_out) {
    char path[PATH_MAX];
    FILE *f;
    long fsize;
    char *data;
    size_t bytes_read;
    cJSON *arr;
    int n;
    int skipped = 0;

    if (stats_out)
        memset(stats_out, 0, sizeof(*stats_out));
    if (skipped_out)
        *skipped_out = 0;
    daemon_queue_path(path, sizeof(path));
    f = fopen(path, "rb");
    if (!f)
        return errno == ENOENT ? QUEUE_SNAP_ABSENT : QUEUE_SNAP_UNREADABLE;
    if (fseek(f, 0, SEEK_END) != 0) {
        fclose(f);
        return QUEUE_SNAP_UNREADABLE;
    }
    fsize = ftell(f);
    if (fsize < 0) {
        fclose(f);
        return QUEUE_SNAP_UNREADABLE;
    }
    if (fsize == 0) {
        fclose(f);
        return QUEUE_SNAP_MALFORMED;
    }
    if (fsize > 8 * 1024 * 1024) {
        fclose(f);
        return QUEUE_SNAP_OVERSIZED;
    }
    if (fseek(f, 0, SEEK_SET) != 0) {
        fclose(f);
        return QUEUE_SNAP_UNREADABLE;
    }
    data = malloc((size_t)fsize + 1);
    if (!data) {
        fclose(f);
        return QUEUE_SNAP_UNREADABLE;
    }
    bytes_read = fread(data, 1, (size_t)fsize, f);
    fclose(f);
    if (bytes_read != (size_t)fsize) {
        free(data);
        return QUEUE_SNAP_UNREADABLE;
    }
    data[bytes_read] = '\0';
    {
        unsigned char digest[SHA256_DIGEST_LENGTH];
        SHA256((const unsigned char *)data, bytes_read, digest);
        for (int i = 0; i < SHA256_DIGEST_LENGTH; i++)
            snprintf(g_inspect_identity + i * 2, 3, "%02x", digest[i]);
    }
    arr = cJSON_Parse(data);
    free(data);
    if (!arr || !cJSON_IsArray(arr)) {
        cJSON_Delete(arr);
        return QUEUE_SNAP_MALFORMED;
    }
    n = cJSON_GetArraySize(arr);
    if (n > max_items) {
        cJSON_Delete(arr);
        return QUEUE_SNAP_OVERSIZED;
    }
    n = decode_queue_array(arr, out, max_items);
    cJSON_Delete(arr);
    if (n < 0)
        return QUEUE_SNAP_MALFORMED;
    if (stats_out) {
        stats_out->total = n;
        for (int i = 0; i < n; i++) {
            switch (out[i].status) {
            case QUEUE_DONE:
                stats_out->done++;
                break;
            case QUEUE_NOT_FOUND:
            case QUEUE_ERROR:
                stats_out->failed++;
                break;
            case QUEUE_SKIPPED:
                skipped++;
                break;
            default:
                stats_out->pending++;
                break;
            }
        }
    }
    if (skipped_out)
        *skipped_out = skipped;
    return n == 0 ? QUEUE_SNAP_EMPTY : QUEUE_SNAP_OK;
}

int daemon_read_queue(queue_item *out, int max_items, queue_stats *stats_out) {
    char path[PATH_MAX];
    daemon_queue_path(path, sizeof(path));

    int count = deserialize_queue(path, out, max_items);

    if (stats_out) {
        memset(stats_out, 0, sizeof(*stats_out));
        stats_out->total = count;
        for (int i = 0; i < count; i++) {
            switch (out[i].status) {
                case QUEUE_DONE:
                    stats_out->done++;
                    break;
                case QUEUE_NOT_FOUND:
                case QUEUE_ERROR:
                    stats_out->failed++;
                    break;
                case QUEUE_SKIPPED:
                    break;
                default:
                    stats_out->pending++;
                    break;
            }
        }
    }
    return count;
}

/* ── Lifecycle ───────────────────────────────────────────── */

static bool daemon_write_command(const char *command) {
    char path[PATH_MAX];
    char dir[PATH_MAX];
    char tmp[PATH_MAX];
    int fd;
    size_t len;
    ssize_t wrote;

    daemon_control_path(path, sizeof(path));
    daemon_dir(dir, sizeof(dir));
    mkdirs(dir);
    snprintf(tmp, sizeof(tmp), "%s/daemon.control.XXXXXX", dir);
    fd = mkstemp(tmp);
    if (fd < 0)
        return false;
    len = strlen(command);
    wrote = write(fd, command, len);
    if (wrote != (ssize_t)len || fsync(fd) != 0) {
        close(fd);
        unlink(tmp);
        return false;
    }
    if (close(fd) != 0) {
        unlink(tmp);
        return false;
    }
    if (rename(tmp, path) != 0) {
        unlink(tmp);
        return false;
    }
    return true;
}

bool daemon_request_stop(void) {
    return daemon_write_command("stop\n");
}

bool daemon_request_handoff(void) {
    return daemon_write_command("handoff\n");
}

void daemon_cleanup(void) {
    char path[PATH_MAX];

    daemon_pid_path(path, sizeof(path));
    unlink(path);

    /* Keep daemon.lock. Unlinking it can split flock ownership across inodes. */

    daemon_queue_path(path, sizeof(path));
    /* Keep queue.json — the app reads final results from it */

    daemon_control_path(path, sizeof(path));
    unlink(path);

    daemon_settings_path(path, sizeof(path));
    unlink(path);
}

void daemon_cleanup_ipc(void) {
    char path[PATH_MAX];

    daemon_pid_path(path, sizeof(path));
    unlink(path);
    daemon_control_path(path, sizeof(path));
    unlink(path);
    daemon_settings_path(path, sizeof(path));
    unlink(path);
}

void daemon_cleanup_all(void) {
    char path[PATH_MAX];

    daemon_pid_path(path, sizeof(path));
    unlink(path);
    daemon_queue_path(path, sizeof(path));
    unlink(path);
    daemon_volume_path(path, sizeof(path));
    unlink(path);
    daemon_commit_path(path, sizeof(path));
    unlink(path);
    daemon_control_path(path, sizeof(path));
    unlink(path);
    daemon_settings_path(path, sizeof(path));
    unlink(path);
}

int daemon_launch(const queue_item *items, int count) {
    char dir[PATH_MAX];
    daemon_dir(dir, sizeof(dir));
    mkdirs(dir);

    /* Serialize queue */
    char qpath[PATH_MAX];
    daemon_queue_path(qpath, sizeof(qpath));
    if (daemon_probe_owner() != DAEMON_OWNER_IDLE)
        return -1;
    {
        char library[PATH_MAX];
        char volume[128];
        if (daemon_read_volume(library, sizeof(library), volume, sizeof(volume)) != 0 ||
            serialize_queue(qpath, items, count, volume) != 0)
            return -1;
    }

    /* Remove a stale control command only while no daemon owns the queue. */
    char control_path[PATH_MAX];
    daemon_control_path(control_path, sizeof(control_path));
    unlink(control_path);

    /* Build path to our own executable for re-exec */
    char self[PATH_MAX];
#if defined(PLATFORM_MAC)
    {
        uint32_t size = sizeof(self);
        if (_NSGetExecutablePath(self, &size) != 0)
            return -1;
        /* Resolve symlinks so execl gets the real path */
        char resolved[PATH_MAX];
        if (realpath(self, resolved))
            snprintf(self, sizeof(self), "%s", resolved);
    }
#else
    {
        ssize_t len = readlink("/proc/self/exe", self, sizeof(self) - 1);
        if (len < 0) return -1;
        self[len] = '\0';
    }
#endif

    int ready_pipe[2];
    if (pipe(ready_pipe) != 0)
        return -1;

    pid_t pid = fork();
    if (pid < 0) {
        close(ready_pipe[0]);
        close(ready_pipe[1]);
        return -1;
    }

    if (pid > 0) {
        close(ready_pipe[1]);

        char ready = '\0';
        ssize_t nread;
        do {
            nread = read(ready_pipe[0], &ready, 1);
        } while (nread < 0 && errno == EINTR);
        close(ready_pipe[0]);

        return (nread == 1 && ready == '1') ? 0 : -1;
    }

    /* ── Child process ─────────────────────────────────────── */
    close(ready_pipe[0]);

    /* Detach from controlling terminal */
    setsid();

    /* Redirect stdio to log file */
    char logpath[PATH_MAX];
    daemon_log_path(logpath, sizeof(logpath));
    int logfd = open(logpath, O_WRONLY | O_CREAT | O_TRUNC, 0600);
    if (logfd >= 0) {
        dup2(logfd, STDOUT_FILENO);
        dup2(logfd, STDERR_FILENO);
        close(logfd);
    }
    close(STDIN_FILENO);

    char ready_arg[64];
    snprintf(ready_arg, sizeof(ready_arg), "--ready-fd=%d", ready_pipe[1]);

    /* Re-exec as daemon to get a clean process state.
       execl inherits the environment, including the launcher's
       GIT_EXEC_PATH, so cheat Git helpers stay the PAK copies. */
    execl(self, self, "--daemon", ready_arg, (char *)NULL);

    /* If execl fails, exit */
    {
        char ready = '0';
        write(ready_pipe[1], &ready, 1);
        close(ready_pipe[1]);
    }
    _exit(1);
}

/* ── Daemon signal handling ──────────────────────────────── */

static volatile sig_atomic_t g_daemon_stop = 0;

static void daemon_signal_handler(int sig) {
    (void)sig;
    g_daemon_stop = 1;
}

/* ── Daemon main loop ────────────────────────────────────── */

typedef enum {
    DAEMON_CMD_NONE = 0,
    DAEMON_CMD_STOP,
    DAEMON_CMD_HANDOFF,
} daemon_command;

static void daemon_report_ready(int ready_fd, bool success) {
    if (ready_fd < 0)
        return;

    char ready = success ? '1' : '0';
    ssize_t written;
    do {
        written = write(ready_fd, &ready, 1);
    } while (written < 0 && errno == EINTR);
    close(ready_fd);
}

static daemon_command daemon_read_command(void) {
    /* Only shutdown sends a signal. The queue is saved, not cancelled. */
    if (g_daemon_stop)
        return DAEMON_CMD_HANDOFF;

    char path[PATH_MAX];
    daemon_control_path(path, sizeof(path));

    FILE *f = fopen(path, "r");
    if (!f)
        return DAEMON_CMD_NONE;

    char buf[32] = {0};
    if (!fgets(buf, sizeof(buf), f)) {
        fclose(f);
        return DAEMON_CMD_NONE;
    }
    fclose(f);

    if (strncmp(buf, "handoff", 7) == 0)
        return DAEMON_CMD_HANDOFF;
    if (strncmp(buf, "stop", 4) == 0)
        return DAEMON_CMD_STOP;
    return DAEMON_CMD_NONE;
}

int daemon_main(int ready_fd) {
    fprintf(stderr, "scrapegoat-daemon: starting (pid=%d)\n", getpid());

    /* Acquire lock file */
    char lock_path[PATH_MAX];
    daemon_lock_path(lock_path, sizeof(lock_path));

    /* The lock says the queue is running, so a git child must not hold it. */
    int lock_fd = open(lock_path, O_WRONLY | O_CREAT | O_CLOEXEC, 0644);
    if (lock_fd < 0) {
        fprintf(stderr, "scrapegoat-daemon: failed to open lock file\n");
        daemon_report_ready(ready_fd, false);
        return 1;
    }
    if (flock(lock_fd, LOCK_EX | LOCK_NB) != 0) {
        fprintf(stderr, "scrapegoat-daemon: another daemon is already running\n");
        close(lock_fd);
        daemon_report_ready(ready_fd, false);
        return 1;
    }

    /* Write our actual PID (the fork parent wrote the child PID, but we
     * may have re-exec'd so update it) */
    char pid_path[PATH_MAX];
    daemon_pid_path(pid_path, sizeof(pid_path));
    FILE *pf = fopen(pid_path, "w");
    if (pf) {
        fprintf(pf, "%d\n", getpid());
        fclose(pf);
    }

    /* Install signal handlers */
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = daemon_signal_handler;
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGINT, &sa, NULL);

    /* Enable headless mode for JPEG conversion */
    ss_set_headless(true);

    /* Mappings decide every job's provider target, so load them before the
     * queue is restored or any worker starts. */
    if (systems_init() != 0) {
        const char *reason = systems_last_error();
        fprintf(stderr, "scrapegoat-daemon: %s\n",
                reason ? reason : "no platform catalog");
        flock(lock_fd, LOCK_UN);
        close(lock_fd);
        daemon_report_ready(ready_fd, false);
        return 1;
    }

    /* Load queue from disk */
    queue_item *items = calloc(QUEUE_MAX_ITEMS, sizeof(queue_item));
    if (!items) {
        fprintf(stderr, "scrapegoat-daemon: out of memory\n");
        systems_shutdown();
        flock(lock_fd, LOCK_UN);
        close(lock_fd);
        daemon_report_ready(ready_fd, false);
        return 1;
    }

    char qpath[PATH_MAX];
    daemon_queue_path(qpath, sizeof(qpath));
    int item_count = deserialize_queue(qpath, items, QUEUE_MAX_ITEMS);

    if (daemon_bind_session_volume() != 0 || !daemon_committed_state_ok()) {
        fprintf(stderr, "scrapegoat-daemon: committed queue state is not valid\n");
        free(items);
        systems_shutdown();
        flock(lock_fd, LOCK_UN);
        close(lock_fd);
        daemon_report_ready(ready_fd, false);
        return 1;
    }

    if (item_count <= 0) {
        fprintf(stderr, "scrapegoat-daemon: no items to process\n");
        free(items);
        systems_shutdown();
        flock(lock_fd, LOCK_UN);
        close(lock_fd);
        daemon_report_ready(ready_fd, false);
        return 0;
    }

    fprintf(stderr, "scrapegoat-daemon: loaded %d items\n", item_count);

    /* Load the shared app settings. */
    app_settings settings = load_settings();

    /* Initialize queue and load items */
    queue_init();
    queue_set_settings(&settings);
    queue_load_items(items, item_count);
    free(items);
    free_settings(&settings);
    daemon_report_ready(ready_fd, true);
    ready_fd = -1;

    fprintf(stderr, "scrapegoat-daemon: processing started\n");

    /* Poll loop: update state file + check for stop signal */
    daemon_command command = DAEMON_CMD_NONE;
    queue_item *snap = calloc(QUEUE_MAX_ITEMS, sizeof(queue_item));
    while ((command = daemon_read_command()) == DAEMON_CMD_NONE) {
        queue_stats stats = queue_get_stats();

        if (stats.pending <= 0)
            break;

        /* Snapshot and write queue state to disk when changed */
        if (snap && queue_check_dirty()) {
            int n = queue_snapshot(snap, QUEUE_MAX_ITEMS);
            daemon_save_progress(qpath, snap, n);
        }

        /* Sleep 2 seconds between updates */
        for (int i = 0; i < 20; i++) {
            if ((command = daemon_read_command()) != DAEMON_CMD_NONE)
                break;
            usleep(100000); /* 100ms */
        }
        if (command != DAEMON_CMD_NONE)
            break;
    }

    /* Write final state */
    fprintf(stderr, "scrapegoat-daemon: shutting down\n");

    if (command == DAEMON_CMD_STOP) {
        queue_cancel_all();
    }

    if (snap) {
        int n;
        if (command == DAEMON_CMD_HANDOFF)
            n = queue_handoff_snapshot(snap, QUEUE_MAX_ITEMS);
        else
            n = queue_snapshot(snap, QUEUE_MAX_ITEMS);
        daemon_save_progress(qpath, snap, n);
    }
    free(snap);

    queue_shutdown();
    systems_shutdown();

    /* Clean up daemon files (keep queue.json for the app to read) */
    {
        char tmp_path[PATH_MAX];
        daemon_control_path(tmp_path, sizeof(tmp_path));
        unlink(tmp_path); /* remove control command */
    }

    /* Release lock before removing PID file so daemon_is_running() cannot
       return false while we still hold the lock. */
    flock(lock_fd, LOCK_UN);
    close(lock_fd);

    {
        char tmp_path[PATH_MAX];
        daemon_pid_path(tmp_path, sizeof(tmp_path));
        unlink(tmp_path); /* remove PID file */
    }

    fprintf(stderr, "scrapegoat-daemon: exited cleanly\n");
    return 0;
}
