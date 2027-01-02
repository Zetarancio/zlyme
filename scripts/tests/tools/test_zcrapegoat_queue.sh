#!/bin/sh
# Execute the actual ZcrapeGoat CLI against isolated fixtures.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

trap 'rm -rf "$suite_work"; [ -n "${server_pid:-}" ] && kill "$server_pid" 2>/dev/null || true' EXIT
python3 "$ROOT/package/system/zcrapegoat/gen-credentials-header.py" \
	"$work/zlyme_credentials.h" /dev/null

cat > "$work/ui_stub.c" << 'EOF'
#include "zg_ui.h"
#include "ui.h"
int ap_init(const ap_config *cfg) { (void)cfg; return AP_ERROR; }
void ap_quit(void) {}
int ap_confirmation(const ap_message_opts *opts, ap_confirm_result *out) {
	(void)opts;
	if (out) out->confirmed = false;
	return AP_ERROR;
}
void run_app(void) {}
EOF

# The daemon signs its requests to the local provider with these.
SCREENSCRAPER_DEV_ID=fixture SCREENSCRAPER_DEV_PASSWORD=fixture \
python3 "$ROOT/package/system/zcrapegoat/gen-credentials-header.py" \
	"$work/zlyme_credentials.h" /dev/null
zg="$ROOT/package/system/zcrapegoat/src"
zg_cc() {
	gcc -O1 -std=gnu11 -w -DPLATFORM_MY355 -DAP_ENABLE_CURL -DSCRAPEGOAT_HEADLESS -DZLYME_SCRAPEGOAT_FIXTURE \
		-DZCRAPEGOAT_CREDENTIALS_HEADER=\"zlyme_credentials.h\" \
		-I"$work" -I"$zg/src" -I"$zg/third_party/cJSON" -I"$zg/third_party/md5" \
		-I"$zg/third_party/miniz" -I"$zg/third_party/stb" $(pkg-config --cflags sdl2 libcurl) "$@"
}
pkg-config --exists sdl2 libcurl libcrypto || missing "the SDL2, libcurl and libcrypto headers"
mkdir -p "$work/bin"
bin="$work/bin/zcrapegoat"
zg_cc -o "$bin" "$ROOT/scripts/tests/tools/zcrapegoat_queue.c" "$zg/src/daemon.c" "$zg/src/device.c" \
	"$zg/src/screenscraper.c" "$zg/src/systems.c" "$zg/src/cheats.c" "$zg/src/zlyme_paths.c" \
	"$zg/third_party/cJSON/cJSON.c" "$zg/third_party/md5/md5.c" "$zg"/third_party/miniz/miniz*.c \
	$(pkg-config --libs sdl2 libcurl) -lcrypto -lm -lpthread || fail "queue driver did not build"

lib="$work/lib"
mkdir -p "$lib/Roms/Game Boy (GB)" "$work/state" "$work/cheats"
printf 'rom\n' > "$lib/Roms/Game Boy (GB)/game.gb"
printf '%s\n' "$lib" > "$work/libraries"
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"
: > "$work/generation.lock"
export ZLYME_LIBRARIES_FILE="$work/libraries"
export ZLYME_LIBRARY_VOLUMES="$work/volumes"
export ZLYME_ZCRAPEGOAT_STATE="$work/state"
export ZLYME_CHEATS_PATH="$work/cheats"
export SCRAPEGOAT_SYSTEMS_JSON="$ROOT/package/system/zcrapegoat/src/resources/systems.json"
qdir="$work/state/daemon"
mkdir -p "$qdir"
dest="$lib/Roms/Game Boy (GB)/.media/game.png"

console="$lib/Roms/Game Boy (GB)"
pending() { "$bin" status | sed -n 's/^pending=//p'; }
"$bin" status | grep -q '^queue=absent$' || fail "absent queue"
for text in '[]' 'not-json'; do
	printf '%s\n' "$text" > "$qdir/queue.json"
	"$bin" status | grep -q '^total=0$' || fail "$text was read as work"
done
printf '%s\n' '[{"rom_path":"/x","type":"cheat","status":"idle","cheat_dir":"../bad"}]' > "$qdir/queue.json"
"$bin" status | grep -q '^failed=1$' || fail "an invalid cheat_dir was not rejected"
rm -f "$qdir/queue.json"

# Two cards with one id cannot be told apart, so nothing is queued.
printf '%s\tuuid-a\n%s\tuuid-a\n' "$lib" "$work/other" > "$work/volumes"
"$bin" prepare "$console" artwork >/dev/null 2>&1 && fail "duplicate UUID accepted" || true
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"

"$bin" prepare "$console" artwork | grep -q '^prepared=1$' || fail "prepare failed"
[ "$(pending)" = 1 ] || fail "prepare did not leave the item pending"
[ ! -e "$dest" ] || fail "prepare wrote destination content"
grep -q '"volume":	"uuid-a"' "$qdir/queue.json" || fail "the queue does not name the card of its ROM"

printf '%s\n' '{"ss_username":"fixture","ss_password":"fixture"}' > "$work/state/settings.json"

python3 - "$work" << 'PY' &
import http.server, os, sys, time
root = sys.argv[1]
png = bytes.fromhex(
    "89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c489"
    "0000000a49444154789c63000100000500010d0a2db40000000049454e44ae426082"
)
class H(http.server.BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def do_GET(self):
        delay = os.path.join(root, "delay")
        hold = os.path.join(root, "hold")
        if self.path.startswith("/media.png"):
            open(os.path.join(root, "media-seen"), "w").write("1")
            while os.path.exists(hold) and not os.path.exists(os.path.join(root, "release")):
                time.sleep(0.05)
        elif os.path.exists(delay):
            time.sleep(2)
        if self.path.startswith("/jeuInfos.php"):
            body = (
                '{"response":{"jeu":{"id":"1","noms":[{"region":"us","text":"Game"}],'
                '"medias":[{"type":"box-2D","region":"us","url":"http://127.0.0.1:%s/media.png","format":"png"}]},'
                '"ssuser":{"requeststoday":"1","maxrequestsperday":"100","maxthreads":"1"}}}'
                % self.server.server_port
            ).encode()
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith("/media.png"):
            self.send_response(200)
            self.send_header("Content-Type", "image/png")
            self.send_header("Content-Length", str(len(png)))
            self.end_headers()
            self.wfile.write(png)
            return
        self.send_error(404)
httpd = http.server.HTTPServer(("127.0.0.1", 0), H)
open(os.path.join(root, "port"), "w").write(str(httpd.server_port))
httpd.serve_forever()
PY
server_pid=$!
i=0
while [ "$i" -lt 40 ] && [ ! -s "$work/port" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -s "$work/port" ] || fail "synthetic provider did not start"
export SCRAPEGOAT_API_BASE="http://127.0.0.1:$(cat "$work/port")"

# The queue is empty before the daemon has left, and a start is refused until then.
wait_idle() {
	n=0
	until "$bin" status | grep -q '^owner=idle$'; do
		[ "$n" -lt 100 ] || return 1
		n=$((n + 1))
		sleep 0.1
	done
}
"$bin" start || fail "start failed"
i=0
while [ "$i" -lt 40 ]; do
	"$bin" status > "$work/run.out" || true
	grep -q '^pending=0$' "$work/run.out" && break
	i=$((i + 1))
	sleep 0.1
done
grep -q '^done=1$' "$work/run.out" || fail "synthetic provider did not complete"
[ -s "$dest" ] || fail "published artwork missing"
wait_idle || fail "the daemon did not leave after its queue"

# Stop lifecycle on a delayed provider.
rm -f "$dest" "$qdir/queue.json"
: > "$work/delay"
"$bin" prepare "$console" artwork >/dev/null || fail "stop prepare failed"
"$bin" start || fail "stop start failed"
"$bin" stop || fail "stop was not acknowledged"
wait_idle || fail "stop did not complete"
rm -f "$work/delay"

# One rename publishes a queue. A write that fails before it leaves the
# previous queue, and a leftover temporary file is not a queue.
rm -f "$qdir/queue.json"
"$bin" prepare "$console" artwork >/dev/null || fail "first prepare failed"
cp "$qdir/queue.json" "$work/queue.first"
mkdir "$qdir/queue.json.tmp"
if "$bin" prepare "$console" artwork >/dev/null 2>&1; then
	fail "a queue that could not be written was reported as prepared"
fi
rmdir "$qdir/queue.json.tmp"
cmp -s "$work/queue.first" "$qdir/queue.json" || fail "a failed write changed the previous queue"
printf '[{"rom' > "$qdir/queue.json.tmp"
[ "$(pending)" = 1 ] || fail "a leftover temporary file changed the queue"

# Both cards may have the same system. It queues the games of both, each with
# its own card.
lib2="$work/lib2"
mkdir -p "$lib2/Roms/Game Boy (GB)"
printf 'rom\n' > "$lib2/Roms/Game Boy (GB)/fourth.gb"
printf '%s\n%s\n' "$lib" "$lib2" > "$work/libraries"
printf '%s\tuuid-a\n%s\tuuid-c\n' "$lib" "$lib2" > "$work/volumes"
"$bin" prepare "$console" artwork | grep -q '^prepared=2$' || fail "a system on two cards did not queue both"
grep -q '"volume":	"uuid-c"' "$qdir/queue.json" || fail "the second card's game does not name its card"
grep -q 'fourth.gb' "$qdir/queue.json" || fail "the second card's game was not queued"
printf '%s\n' "$lib" > "$work/libraries"
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"

# A queue saved by an older release does not say which card it meant.
printf '[{"id":1,"type":"artwork","rom_path":"%s/game.gb","status":"idle"}]' "$console" > "$qdir/queue.json"
"$bin" status | grep -q '^failed=1$' || fail "an item without a card stayed pending"

# Shutdown stops a running queue without cancelling it.
# Preserve the executed commands in the runner's failure output.
set -x
rm -f "$dest" "$qdir/queue.json"
: > "$work/delay"
"$bin" prepare "$console" artwork >/dev/null || fail "shutdown prepare failed"
"$bin" start || fail "shutdown start failed"
# A git child that inherited the lock would keep the queue "running".
closes=
for fd in /proc/"$(cat "$qdir/daemon.pid")"/fd/*; do
	[ "$(readlink "$fd")" = "$qdir/daemon.lock" ] || continue
	flags=$(sed -n 's/^flags:[[:space:]]*//p' "${fd%/fd/*}/fdinfo/${fd##*/}")
	[ $((flags & 02000000)) -eq 0 ] || closes=1
done
[ -n "$closes" ] || fail "the queue lock is inherited by child processes"
sed -n '/^if pidof zcrapegoat/,/^fi/p' "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-halt" > "$work/halt-step"
[ -s "$work/halt-step" ] || fail "zlyme-halt does not stop a scrape queue"
# Execute the actual shutdown fragment against only this fixture's daemon.
# A host test must never signal every process with the product's name.
daemon_pid=$(cat "$qdir/daemon.pid")
(
	pidof() {
		[ "$#" = 1 ] && [ "$1" = zcrapegoat ] || return 1
		[ "$(readlink "/proc/$daemon_pid/exe" 2>/dev/null || true)" = "$bin" ] || return 1
		printf '%s\n' "$daemon_pid"
	}
	killall() {
		sig=TERM
		if [ "$1" = -9 ]; then
			sig=KILL
			shift
		fi
		pidof "$@" >/dev/null || return 1
		printf '%s\n' "$sig" >> "$work/halt-signals"
		kill -s "$sig" "$daemon_pid"
	}
	# The product halt script does not use errexit. Its final best-effort
	# killall returns nonzero when TERM has already stopped the daemon.
	# Run the fragment with the same shell semantics, then assert outcomes.
	set +e
	. "$work/halt-step"
	set -e
	if pidof zcrapegoat >/dev/null; then
		fail "the fixture scrape queue outlived shutdown"
	fi
)
[ "$(cat "$work/halt-signals")" = TERM ] || fail "shutdown did not stop the fixture gracefully"
wait_idle || fail "shutdown did not release queue ownership"
"$bin" status | grep -q '^pending=1$' || fail "shutdown cancelled the unfinished item"
rm -f "$work/delay"

# The standalone program takes the saved queue over. What it finished or
# cancelled must not start again on the next launch.
cat > "$work/takeover.c" << 'EOF'
#include "ui.c"
#include <errno.h>
#include <pthread.h>
/* This case checks ownership of an unfinished saved queue on foreground
 * exit, not the speed of a provider. The daemon cases run real workers. */
int __wrap_pthread_create(pthread_t *thread, const pthread_attr_t *attr,
                          void *(*start)(void *), void *arg) {
    (void)thread; (void)attr; (void)start; (void)arg;
    return EAGAIN;
}
int ap_queue_viewer(const ap_queue_opts *opts) { (void)opts; return AP_OK; }
int main(int argc, char **argv) {
    app_settings settings = load_settings();
    if (argc != 2 || systems_init() != 0) {
        fprintf(stderr, "takeover: platform catalog: %s\n", systems_last_error() ? systems_last_error() : "unavailable");
        return 2;
    }
    queue_init();
    queue_set_settings(&settings);
    free_settings(&settings);
    if (!restore_daemon_queue(true, "done")) {
        fprintf(stderr, "takeover: no restorable queue\n");
        return 3;
    }
    if (queue_get_stats().pending != 1 || !queue_has_unfinished_work()) {
        fprintf(stderr, "takeover: expected one unfinished item\n");
        return 4;
    }
    if (strcmp(argv[1], "cancel") == 0)
        queue_cancel_all();
    drop_loaded_queue();
    queue_shutdown();
    systems_shutdown();
    return 0;
}
EOF
zg_cc -c -o "$work/takeover.o" "$work/takeover.c" || fail "takeover harness did not compile"
# The harness reaches no drawing code. A call into it stops the test.
{
	echo 'void abort(void);'
	nm -u "$work/takeover.o" | sed -n 's/^ *U \(ap_[a-z0-9_]*\)$/void \1(void) { abort(); }/p'
} > "$work/drawing.c"
zg_cc -Wl,--wrap=pthread_create -o "$work/takeover" "$work/takeover.o" "$work/drawing.c" "$zg/src/daemon.c" "$zg/src/queue.c" \
	"$zg/src/device.c" "$zg/src/screenscraper.c" "$zg/src/systems.c" "$zg/src/cheats.c" "$zg/src/zlyme_paths.c" \
	"$zg/third_party/cJSON/cJSON.c" "$zg/third_party/md5/md5.c" "$zg"/third_party/miniz/miniz*.c \
	$(pkg-config --libs sdl2 libcurl) -lcrypto -lm -lpthread || fail "takeover harness did not build"
printf '%s\n%s\n' "$lib" "$lib2" > "$work/libraries"
printf '%s\tuuid-a\n%s\tuuid-c\n' "$lib" "$lib2" > "$work/volumes"
"$work/takeover" keep || fail "the saved queue was not taken over"
"$bin" status | grep -q '^pending=1$' || fail "leaving with work left dropped the saved queue"
"$work/takeover" cancel || fail "the saved queue could not be cancelled"
set +x
"$bin" status | grep -q '^queue=absent$' || fail "cancelled work would start again"
rm -f "$qdir/queue.json"

# The lock is the last thing an exiting daemon gives up.
cat > "$work/release.c" << 'EOF'
#include <unistd.h>
static int close_lock(int fd);
#define close close_lock
#include "daemon.c"
#undef close
static int early;
static int close_lock(int fd) {
    char path[PATH_MAX];
    daemon_pid_path(path, sizeof(path));
    early |= access(path, F_OK) == 0;
    daemon_control_path(path, sizeof(path));
    early |= access(path, F_OK) == 0;
    return close(fd);
}
int main(void) {
    char path[PATH_MAX];
    int fd;
    daemon_lock_path(path, sizeof(path));
    fd = open(path, O_WRONLY | O_CREAT, 0644);
    if (fd < 0 || flock(fd, LOCK_EX) != 0)
        return 2;
    daemon_pid_path(path, sizeof(path));
    fclose(fopen(path, "w"));
    daemon_control_path(path, sizeof(path));
    fclose(fopen(path, "w"));
    daemon_release(fd);
    return early;
}
EOF
zg_cc -o "$work/release" "$work/release.c" "$zg/src/queue.c" "$zg/src/device.c" \
	"$zg/src/screenscraper.c" "$zg/src/systems.c" "$zg/src/cheats.c" "$zg/src/zlyme_paths.c" \
	"$zg/third_party/cJSON/cJSON.c" "$zg/third_party/md5/md5.c" "$zg"/third_party/miniz/miniz*.c \
	$(pkg-config --libs sdl2 libcurl) -lcrypto -lm -lpthread || fail "release harness did not build"
"$work/release" || fail "the daemon freed its lock while its files were still there"
printf '%s\n' "$lib" > "$work/libraries"
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"

# Replacement after the media request must not publish onto the new volume.
rm -f "$dest" "$qdir/queue.json"
rm -f "$work/media-seen" "$work/release" "$work/hold"
printf 'keep-me\n' > "$lib/Roms/Game Boy (GB)/unrelated.txt"
: > "$work/hold"
"$bin" prepare "$console" artwork >/dev/null || fail "replace prepare failed"
"$bin" start || fail "replace start failed"
i=0
while [ "$i" -lt 80 ] && [ ! -f "$work/media-seen" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -f "$work/media-seen" ] || fail "synthetic provider never received the media request"
printf '%s\tuuid-b\n' "$lib" > "$work/volumes"
: > "$work/release"
i=0
while [ "$i" -lt 50 ]; do
	"$bin" status > "$work/swap.out" || true
	grep -q '^pending=0$' "$work/swap.out" && break
	i=$((i + 1))
	sleep 0.1
done
[ ! -e "$dest" ] || fail "replacement card received artwork"
grep -q 'Library volume changed' "$qdir/queue.json" || fail "publication was not refused for the volume change"
grep -qx 'keep-me' "$lib/Roms/Game Boy (GB)/unrelated.txt" || fail "unrelated destination file changed"
"$bin" stop || true
wait_idle || fail "replacement-card daemon did not release ownership"
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"
rm -f "$work/hold" "$work/release" "$work/media-seen"

# Production compile must ignore a fixture provider override.
gcc -O2 -std=gnu11 -Wall -Wextra -Wno-unused-parameter \
	-DPLATFORM_MY355 -DAP_ENABLE_CURL -DSCRAPEGOAT_HEADLESS \
	-DZCRAPEGOAT_CREDENTIALS_HEADER=\"zlyme_credentials.h\" \
	-I"$work" \
	-I"$ROOT/package/system/zcrapegoat/src/src" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/cJSON" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/md5" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/miniz" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/stb" \
	$(pkg-config --cflags sdl2 libcurl) \
	-o "$work/zcrapegoat-prod" \
	"$work/ui_stub.c" \
	"$ROOT/package/system/zcrapegoat/src/src/main.c" \
	"$ROOT/package/system/zcrapegoat/src/src/daemon.c" \
	"$ROOT/package/system/zcrapegoat/src/src/queue.c" \
	"$ROOT/package/system/zcrapegoat/src/src/device.c" \
	"$ROOT/package/system/zcrapegoat/src/src/screenscraper.c" \
	"$ROOT/package/system/zcrapegoat/src/src/systems.c" \
	"$ROOT/package/system/zcrapegoat/src/src/cheats.c" \
	"$ROOT/package/system/zcrapegoat/src/src/zlyme_paths.c" \
	"$ROOT/package/system/zcrapegoat/src/third_party/cJSON/cJSON.c" \
	"$ROOT/package/system/zcrapegoat/src/third_party/md5/md5.c" \
	"$ROOT/package/system/zcrapegoat/src/third_party/miniz/miniz.c" \
	"$ROOT/package/system/zcrapegoat/src/third_party/miniz/miniz_tdef.c" \
	"$ROOT/package/system/zcrapegoat/src/third_party/miniz/miniz_tinfl.c" \
	"$ROOT/package/system/zcrapegoat/src/third_party/miniz/miniz_zip.c" \
	$(pkg-config --libs sdl2 libcurl) -lcrypto -lm -lpthread \
	|| fail "production compile failed"
if strings "$work/zcrapegoat-prod" | grep -q 'SCRAPEGOAT_API_BASE'; then
	fail "production binary still reads SCRAPEGOAT_API_BASE"
fi

chmod 555 "$qdir"
"$bin" prepare "$console" artwork >/dev/null 2>&1 \
	&& fail "unwritable publication succeeded" || true
chmod 755 "$qdir"

mkdir -p "$work/manuals"
cat > "$work/state/settings.json" << EOF
{"manual_download_dir":"$work/manuals"}
EOF
"$bin" prepare "$console" manual > "$work/manual.out" || fail "manual prepare failed after settings were loaded"
grep -q '^prepared=1$' "$work/manual.out" || fail "manual prepare queued nothing"

echo "zcrapegoat-backend ok"
