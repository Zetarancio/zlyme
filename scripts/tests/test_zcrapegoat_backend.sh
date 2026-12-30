#!/bin/sh
# Execute the actual ZcrapeGoat CLI against isolated fixtures.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zcrapegoat-backend: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"; [ -n "${server_pid:-}" ] && kill "$server_pid" 2>/dev/null || true' EXIT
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

gcc -O2 -std=gnu11 -Wall -Wextra -Wno-unused-parameter \
	-DPLATFORM_MY355 -DAP_ENABLE_CURL -DSCRAPEGOAT_HEADLESS -DZLYME_SCRAPEGOAT_FIXTURE \
	-DZCRAPEGOAT_CREDENTIALS_HEADER=\"zlyme_credentials.h\" \
	-I"$work" \
	-I"$ROOT/package/system/zcrapegoat/src/src" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/cJSON" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/md5" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/miniz" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/stb" \
	$(pkg-config --cflags sdl2 libcurl) \
	-o "$work/zcrapegoat" \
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
	|| fail "host CLI compile failed"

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
bin="$work/zcrapegoat"
qdir="$work/state/daemon"
mkdir -p "$qdir"
dest="$lib/Roms/Game Boy (GB)/.media/game.png"

"$bin" --queue-status | grep -q '^state=absent$' || fail "absent queue"
printf '%s\n' '[]' > "$qdir/queue.json"
"$bin" --queue-status | grep -q '^state=empty$' || fail "empty queue"
printf '%s\n' 'not-json' > "$qdir/queue.json"
"$bin" --queue-status >/dev/null && fail "malformed queue accepted" || true
"$bin" --queue-status | grep -q '^state=malformed$' || fail "malformed state"
printf '%s\n' '[{"rom_path":"/x","type":"cheat","status":"idle","cheat_dir":"../bad"}]' > "$qdir/queue.json"
"$bin" --queue-items | grep -q 'error' || fail "invalid cheat_dir was not rejected as error"
rm -f "$qdir/queue.json" "$qdir/queue.commit" "$qdir/queue.volume"

"$bin" --libraries | grep -q "$lib	uuid-a" || fail "library volume missing"
printf '%s\tuuid-a\n%s\tuuid-a\n' "$lib" "$work/other" > "$work/volumes"
"$bin" --libraries >/dev/null 2>&1 && fail "duplicate UUID accepted" || true
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"
console=$("$bin" --consoles "$lib" | awk -F '\t' 'NR==1 { print $2 }')
[ -n "$console" ] || fail "console scan failed"

"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - > "$work/prepare.out" \
	|| fail "prepare failed"
grep -q '^prepared=1$' "$work/prepare.out" || fail "prepare count"
"$bin" --queue-status > "$work/status.out" || fail "status after prepare"
grep -q '^pending=1$' "$work/status.out" || fail "prepare did not leave the item pending"
"$bin" --queue-restore > "$work/restore.out" || fail "restore lost committed ownership"
grep -q '^restored=1$' "$work/restore.out" || fail "restore did not report success"
grep -q '^volume=uuid-a$' "$work/restore.out" || fail "restore did not keep the session volume"
[ -f "$qdir/queue.volume" ] || fail "restore deleted queue.volume"
[ -f "$qdir/queue.commit" ] || fail "restore deleted queue.commit"
"$bin" --queue-handoff-recover | grep -q '^recovered=1$' || fail "failed handoff lost committed ownership"
[ -f "$qdir/queue.volume" ] || fail "failed handoff deleted queue.volume"
grep -q '^failed=0$' "$work/status.out" || fail "prepare executed the queue"
"$bin" --queue-items | grep -q 'pending' || fail "prepared item is not pending"
[ ! -e "$dest" ] || fail "prepare wrote destination content"
identity=$(sed -n 's/^identity=//p' "$work/prepare.out")
[ -n "$identity" ] || fail "prepare identity missing"
cp "$qdir/queue.commit" "$work/queue.commit.bak"
rm -f "$qdir/queue.commit"
"$bin" --queue-start "$identity" uuid-a >/dev/null 2>&1 && fail "start accepted a missing commit" || true
"$bin" --queue-restore >/dev/null 2>&1 && fail "restore accepted a missing commit" || true
mv "$work/queue.commit.bak" "$qdir/queue.commit"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-b 0 - >/dev/null 2>&1 \
	&& fail "replaced volume was accepted" || true
"$bin" --queue-prepare "$lib" "$console" artwork 1 uuid-a 0 - >/dev/null 2>&1 \
	&& fail "unfinished queue replaced without confirmation" || true
"$bin" --queue-start deadbeef uuid-a >/dev/null 2>&1 && fail "digest mismatch accepted" || true
printf '%s\tuuid-b\n' "$lib" > "$work/volumes"
"$bin" --queue-start "$identity" uuid-a >/dev/null 2>&1 && fail "replaced library started" || true
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"

# Rebuild with synthetic developer credentials for the local provider only.
SCREENSCRAPER_DEV_ID=fixture SCREENSCRAPER_DEV_PASSWORD=fixture \
python3 "$ROOT/package/system/zcrapegoat/gen-credentials-header.py" \
	"$work/zlyme_credentials.h" /dev/null
gcc -O2 -std=gnu11 -Wall -Wextra -Wno-unused-parameter \
	-DPLATFORM_MY355 -DAP_ENABLE_CURL -DSCRAPEGOAT_HEADLESS -DZLYME_SCRAPEGOAT_FIXTURE \
	-DZCRAPEGOAT_CREDENTIALS_HEADER=\"zlyme_credentials.h\" \
	-I"$work" \
	-I"$ROOT/package/system/zcrapegoat/src/src" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/cJSON" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/md5" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/miniz" \
	-I"$ROOT/package/system/zcrapegoat/src/third_party/stb" \
	$(pkg-config --cflags sdl2 libcurl) \
	-o "$work/zcrapegoat" \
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
	|| fail "synthetic-credential compile failed"
bin="$work/zcrapegoat"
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

"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 1 "$identity" > "$work/prepare2.out" \
	|| fail "confirmed prepare failed"
"$bin" --queue-status | grep -q '^pending=1$' || fail "second prepare executed"
identity=$(sed -n 's/^identity=//p' "$work/prepare2.out")
"$bin" --queue-start "$identity" uuid-a | grep -q '^started=1$' || fail "start failed"
i=0
while [ "$i" -lt 40 ]; do
	"$bin" --queue-status > "$work/run.out" || true
	grep -q '^pending=0$' "$work/run.out" && break
	i=$((i + 1))
	sleep 0.1
done
grep -q '^done=1$' "$work/run.out" || fail "synthetic provider did not complete"
[ -s "$dest" ] || fail "published artwork missing"

# Stop lifecycle on a delayed provider.
rm -f "$dest" "$qdir/queue.json" "$qdir/queue.commit" "$qdir/queue.volume"
: > "$work/delay"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - > "$work/prepare3.out" || fail "stop prepare failed"
identity=$(sed -n 's/^identity=//p' "$work/prepare3.out")
"$bin" --queue-start "$identity" uuid-a | grep -q '^started=1$' || fail "stop start failed"
"$bin" --queue-stop | grep -q '^requested=1$' || fail "stop was not acknowledged"
i=0
while [ "$i" -lt 40 ]; do
	owner=$("$bin" --queue-status | sed -n 's/^owner=//p')
	[ "$owner" = idle ] && break
	i=$((i + 1))
	sleep 0.1
done
[ "$owner" = idle ] || fail "stop did not complete"
rm -f "$work/delay"
# The stopped daemon rewrote the queue. Its commit has to follow, or the
# saved progress is refused as another queue.
"$bin" --queue-restore | grep -q '^restored=1$' || fail "a queue with progress could not be restored"

# A stop between the two renames leaves the earlier queue beside the new
# commit. That queue is accepted and any other content is refused.
rm -f "$qdir/queue.json" "$qdir/queue.commit" "$qdir/queue.volume"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - > "$work/first.out" || fail "first prepare failed"
cp "$qdir/queue.json" "$work/queue.first"
identity=$(sed -n 's/^identity=//p' "$work/first.out")
"$bin" --queue-prepare "$lib" "$console" artwork 1 uuid-a 1 "$identity" > "$work/second.out" || fail "replacement failed"
cp "$qdir/queue.json" "$work/queue.second"
if cmp -s "$work/queue.first" "$work/queue.second"; then
	fail "the two queues do not differ"
fi
cp "$work/queue.first" "$qdir/queue.json"
"$bin" --queue-restore | grep -q '^restored=1$' || fail "a stop before the rename lost the earlier queue"
sed 's/Game/Gone/' "$work/queue.second" > "$qdir/queue.json"
if "$bin" --queue-restore 2>/dev/null | grep -q '^restored=1$'; then
	fail "a queue that was never committed was restored"
fi
# Replacing that content must not accept it afterwards.
cp "$qdir/queue.json" "$work/queue.foreign"
identity=$("$bin" --queue-status | sed -n 's/^identity=//p')
"$bin" --queue-prepare "$lib" "$console" artwork 1 uuid-a 1 "$identity" >/dev/null || fail "replacing a foreign queue failed"
cp "$work/queue.foreign" "$qdir/queue.json"
if "$bin" --queue-restore 2>/dev/null | grep -q '^restored=1$'; then
	fail "a save accepted the foreign queue it replaced"
fi
cp "$work/queue.second" "$qdir/queue.json"

# A confirmed replacement may name another library.
lib2="$work/lib2"
color="$lib2/Roms/Game Boy Color (GBC)"
advance="$lib2/Roms/Game Boy Advance (GBA)"
mkdir -p "$color" "$advance/.media"
printf 'rom\n' > "$color/second.gbc"
printf 'rom\n' > "$advance/third.gba"
printf 'png\n' > "$advance/.media/third.png"
printf '%s\n%s\n' "$lib" "$lib2" > "$work/libraries"
printf '%s\tuuid-a\n%s\tuuid-c\n' "$lib" "$lib2" > "$work/volumes"
identity=$("$bin" --queue-status | sed -n 's/^identity=//p')
if "$bin" --queue-prepare "$lib2" "$advance" artwork 0 uuid-c 1 "$identity" > /dev/null 2> "$work/none.err"; then
	fail "a complete system replaced an unfinished queue"
fi
grep -q "^nothing to add" "$work/none.err" || fail "the empty replacement was refused for another reason"
cmp -s "$work/queue.second" "$qdir/queue.json" || fail "a refused replacement changed the queue"
"$bin" --queue-restore | grep -q '^volume=uuid-a$' || fail "a refused replacement moved the queue"
"$bin" --queue-prepare "$lib2" "$color" artwork 0 uuid-c 1 "$identity" > "$work/lib2.out" \
	|| fail "replacement from another library failed"
grep -q '^total=1$' "$work/lib2.out" || fail "replacement from another library is empty"
"$bin" --queue-restore | grep -q '^volume=uuid-c$' || fail "the replacement is not bound to its library"
printf '%s\n' "$lib" > "$work/libraries"
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"

# Shutdown stops a running queue without cancelling it.
rm -f "$dest" "$qdir/queue.json" "$qdir/queue.commit" "$qdir/queue.volume"
: > "$work/delay"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - > "$work/halt.out" || fail "shutdown prepare failed"
identity=$(sed -n 's/^identity=//p' "$work/halt.out")
"$bin" --queue-start "$identity" uuid-a | grep -q '^started=1$' || fail "shutdown start failed"
# Restore must not take the files a running daemon is stopped through.
if "$bin" --queue-restore >/dev/null 2>&1; then
	fail "a running queue was restored"
fi
"$bin" --queue-status | grep -q '^owner=running$' || fail "restore hid the running queue"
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
# Its last command finds nothing left to kill.
sh "$work/halt-step" || true
if pidof zcrapegoat >/dev/null 2>&1; then
	fail "the scrape queue outlived shutdown"
fi
"$bin" --queue-status | grep -q '^pending=1$' || fail "shutdown cancelled the unfinished item"
"$bin" --queue-restore | grep -q '^restored=1$' || fail "the queue saved at shutdown was refused"
rm -f "$work/delay"

# The standalone program takes the saved queue over. What it finished or
# cancelled must not start again on the next launch.
cat > "$work/takeover.c" << 'EOF'
#include "ui.c"
int ap_queue_viewer(const ap_queue_opts *opts) { (void)opts; return AP_OK; }
int main(int argc, char **argv) {
    app_settings settings = load_settings();
    if (argc != 3 || systems_init() != 0)
        return 2;
    queue_init();
    queue_set_settings(&settings);
    queue_hold_workers(true);
    if (!restore_daemon_queue(true, "done"))
        return 3;
    if (strcmp(argv[1], "cancel") == 0)
        queue_cancel_all();
    if (strcmp(argv[1], "other") == 0)
        return daemon_bind_path_volume(argv[2]) == 0 ? 0 : 4;
    drop_loaded_queue();
    return 0;
}
EOF
zg="$ROOT/package/system/zcrapegoat/src"
takeover_cc() {
	gcc -O1 -std=gnu11 -w -DPLATFORM_MY355 -DAP_ENABLE_CURL -DSCRAPEGOAT_HEADLESS -DZLYME_SCRAPEGOAT_FIXTURE \
		-DZCRAPEGOAT_CREDENTIALS_HEADER=\"zlyme_credentials.h\" \
		-I"$work" -I"$zg/src" -I"$zg/third_party/cJSON" -I"$zg/third_party/md5" \
		-I"$zg/third_party/miniz" -I"$zg/third_party/stb" $(pkg-config --cflags sdl2 libcurl) "$@"
}
takeover_cc -c -o "$work/takeover.o" "$work/takeover.c" || fail "takeover harness did not compile"
# The harness reaches no drawing code. A call into it stops the test.
{
	echo 'void abort(void);'
	nm -u "$work/takeover.o" | sed -n 's/^ *U \(ap_[a-z0-9_]*\)$/void \1(void) { abort(); }/p'
} > "$work/drawing.c"
takeover_cc -o "$work/takeover" "$work/takeover.o" "$work/drawing.c" "$zg/src/daemon.c" "$zg/src/queue.c" \
	"$zg/src/device.c" "$zg/src/screenscraper.c" "$zg/src/systems.c" "$zg/src/cheats.c" "$zg/src/zlyme_paths.c" \
	"$zg/third_party/cJSON/cJSON.c" "$zg/third_party/md5/md5.c" "$zg"/third_party/miniz/miniz*.c \
	$(pkg-config --libs sdl2 libcurl) -lcrypto -lm -lpthread || fail "takeover harness did not build"
printf '%s\n%s\n' "$lib" "$lib2" > "$work/libraries"
printf '%s\tuuid-a\n%s\tuuid-c\n' "$lib" "$lib2" > "$work/volumes"
"$work/takeover" keep - 2>/dev/null || fail "the saved queue was not taken over"
"$bin" --queue-status | grep -q '^pending=1$' || fail "leaving with work left dropped the saved queue"
"$work/takeover" cancel - 2>/dev/null || fail "the saved queue could not be cancelled"
"$bin" --queue-status | grep -q '^state=absent$' || fail "cancelled work would start again"
printf '[{"id":1,"type":"artwork","rom_path":"%s/Roms/Game Boy (GB)/game.gb","status":"done"}]' "$lib" > "$qdir/queue.json"
printf '%s\tuuid-a\n' "$lib" > "$qdir/queue.volume"
printf '%s\tuuid-a\n' "$(sha256sum "$qdir/queue.json" | cut -d' ' -f1)" > "$qdir/queue.commit"
"$work/takeover" other "$color/second.gbc" 2>/dev/null || fail "a finished queue blocked the other library"
printf '%s\n' "$lib" > "$work/libraries"
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"

# Replacement after the media request must not publish onto the new volume.
rm -f "$dest" "$qdir/queue.json" "$qdir/queue.commit" "$qdir/queue.volume"
rm -f "$work/media-seen" "$work/release" "$work/hold"
printf 'keep-me\n' > "$lib/Roms/Game Boy (GB)/unrelated.txt"
: > "$work/hold"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - > "$work/prepare4.out" || fail "replace prepare failed"
identity=$(sed -n 's/^identity=//p' "$work/prepare4.out")
"$bin" --queue-start "$identity" uuid-a | grep -q '^started=1$' || fail "replace start failed"
i=0
while [ "$i" -lt 80 ] && [ ! -f "$work/media-seen" ]; do
	i=$((i + 1))
	sleep 0.05
done
[ -f "$work/media-seen" ] || fail "synthetic provider never received the media request"
printf '%s\tuuid-b\n' "$lib" > "$work/volumes"
printf '%s\tuuid-b\n' "$lib" > "$qdir/queue.volume"
: > "$work/release"
i=0
while [ "$i" -lt 50 ]; do
	"$bin" --queue-status > "$work/swap.out" || true
	grep -q '^pending=0$' "$work/swap.out" && break
	i=$((i + 1))
	sleep 0.1
done
[ ! -e "$dest" ] || fail "replacement card received artwork"
grep -q 'Library volume changed' "$qdir/queue.json" || fail "publication was not refused for the volume change"
grep -qx 'keep-me' "$lib/Roms/Game Boy (GB)/unrelated.txt" || fail "unrelated destination file changed"
"$bin" --queue-stop >/dev/null 2>&1 || true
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
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 1 "$identity" >/dev/null 2>&1 \
	&& fail "unwritable publication succeeded" || true
chmod 755 "$qdir"

"$bin" --settings-status > "$work/settings.out" || fail "settings status failed"
grep -q '^account=' "$work/settings.out" || fail "settings status missed the account field"
mkdir -p "$work/manuals"
cat > "$work/state/settings.json" << EOF
{"manual_download_dir":"$work/manuals"}
EOF
"$bin" --queue-prepare "$lib" "$console" manual 0 uuid-a 1 "$identity" > "$work/manual.out" \
	|| fail "manual prepare failed after settings were loaded"
grep -q '^prepared=1$' "$work/manual.out" || fail "manual prepare queued nothing"

echo "zcrapegoat-backend ok"
