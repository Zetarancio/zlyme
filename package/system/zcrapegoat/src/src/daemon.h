#ifndef DAEMON_H
#define DAEMON_H

#include "queue.h"
#include "device.h"
#include <stdbool.h>

/* ── Detection ───────────────────────────────────────────── */

/* Returns true if a background daemon is currently running. */
bool daemon_is_running(void);

typedef enum {
    DAEMON_OWNER_IDLE = 0,
    DAEMON_OWNER_RUNNING,
    DAEMON_OWNER_STALE
} daemon_owner;

/* Non-destructive owner check. Does not unlink pid, lock, or queue files. */
daemon_owner daemon_probe_owner(void);

/* Serialize prepare, start, and stop. Returns a held fd, or -1. */
int daemon_op_lock(void);
void daemon_op_unlock(int fd);

/* Hex SHA-256 of the current queue file. Returns 0 on success. */
int daemon_queue_identity(char *out, size_t out_len);
const char *daemon_inspect_identity(void);
int daemon_store_volume(const char *library, const char *volume);
int daemon_read_volume(char *library, size_t library_len, char *volume, size_t volume_len);
int daemon_bind_path_volume(const char *rom_path);
int daemon_path_volume_ok(const char *rom_path);
int daemon_bind_session_volume(void);
int daemon_session_volume(char *volume, size_t volume_len);
int daemon_committed_state_ok(void);
void daemon_cleanup_ipc(void);

typedef enum {
    QUEUE_SNAP_OK = 0,
    QUEUE_SNAP_EMPTY,
    QUEUE_SNAP_ABSENT,
    QUEUE_SNAP_UNREADABLE,
    QUEUE_SNAP_MALFORMED,
    QUEUE_SNAP_OVERSIZED
} queue_snap_state;

/* Read queue.json without rewriting it. skipped_out may be NULL. */
queue_snap_state daemon_inspect_queue(queue_item *out, int max_items, queue_stats *stats_out,
                                      int *skipped_out);

/* Write the current queue snapshot. Does not start the daemon. */
/* Binds this process to a library before its queue is on disk. */
void daemon_use_volume(const char *library, const char *volume);
int daemon_publish_prepared(const queue_item *items, int count, const char *library, const char *volume);
int daemon_commit_matches(const char *identity, const char *volume);

/* ── State I/O ───────────────────────────────────────────── */

/* Read the daemon's current queue state from disk.
 * Returns item count (0 on error). Fills stats_out if non-NULL. */
int daemon_read_queue(queue_item *out, int max_items, queue_stats *stats_out);

/* ── Lifecycle ───────────────────────────────────────────── */

/* Serialize queue state to disk and fork a background daemon.
 * Parent returns 0 on success, -1 on error. Child never returns. */
int daemon_launch(const queue_item *items, int count);

/* Ask the running daemon to shut down and cancel unfinished items. */
bool daemon_request_stop(void);

/* Request that the running daemon persist state and return ownership to the
 * foreground app without cancelling unfinished items. */
bool daemon_request_handoff(void);

/* Remove all daemon IPC files except queue.json (for result import). */
void daemon_cleanup(void);

/* Remove all daemon IPC files including queue.json. */
void daemon_cleanup_all(void);

/* Entry point for the daemon child process (called via --daemon). */
int daemon_main(int ready_fd);

#endif /* DAEMON_H */
