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

/* Serialize start and cleanup. Returns a held fd, or -1. */
int daemon_op_lock(void);
void daemon_op_unlock(int fd);

void daemon_cleanup_ipc(void);

/* Replace the saved queue. Does not start the daemon. On failure the previous
 * queue is unchanged. */
int daemon_store_queue(const queue_item *items, int count);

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

/* Remove all daemon IPC files including queue.json. */
void daemon_cleanup_all(void);

/* Entry point for the daemon child process (called via --daemon). */
int daemon_main(int ready_fd);

#endif /* DAEMON_H */
