#!/bin/sh
# Execute the actual ZcrapeGoat CLI against isolated fixtures.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "zcrapegoat-backend: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
python3 "$ROOT/package/system/zcrapegoat/gen-credentials-header.py" \
	"$work/zlyme_credentials.h" "$ROOT/package/system/zcrapegoat/credentials.local"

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
	-DPLATFORM_MY355 -DAP_ENABLE_CURL -DSCRAPEGOAT_HEADLESS \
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
export ZLYME_LIBRARIES_FILE="$work/libraries"
export ZLYME_LIBRARY_VOLUMES="$work/volumes"
: > "$work/generation.lock"
export ZLYME_ZCRAPEGOAT_STATE="$work/state"
export ZLYME_CHEATS_PATH="$work/cheats"
export SCRAPEGOAT_SYSTEMS_JSON="$ROOT/package/system/zcrapegoat/src/resources/systems.json"
bin="$work/zcrapegoat"
qdir="$work/state/daemon"
mkdir -p "$qdir"

"$bin" --queue-status | grep -q '^state=absent$' || fail "absent queue"
printf '%s\n' '[]' > "$qdir/queue.json"
"$bin" --queue-status | grep -q '^state=empty$' || fail "empty queue"
printf '%s\n' 'not-json' > "$qdir/queue.json"
"$bin" --queue-status >/dev/null && fail "malformed queue accepted" || true
"$bin" --queue-status | grep -q '^state=malformed$' || fail "malformed state"
printf '%s\n' '[{"rom_path":"/x","type":"cheat","status":"idle","cheat_dir":"../bad"}]' > "$qdir/queue.json"
"$bin" --queue-items | grep -q 'error' || fail "invalid cheat_dir was not rejected as error"
rm -f "$qdir/queue.json"

"$bin" --libraries | grep -q "$lib	uuid-a" || fail "library volume missing"
console=$("$bin" --consoles "$lib" | awk -F '\t' 'NR==1 { print $2 }')
[ -n "$console" ] || fail "console scan failed"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - > "$work/prepare.out" \
	|| fail "prepare failed"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-b 0 - >/dev/null 2>&1 \
	&& fail "replaced volume was accepted" || true
cat > "$qdir/queue.json" << EOF
[{"id":1,"type":"artwork","rom_display":"game","rom_path":"$lib/Roms/Game Boy (GB)/game.gb","system_tag":"GB","system_display":"Game Boy","console_path":"$console","system_id":9,"cheat_dir":"","status":"idle","error_msg":"","force":false}]
EOF
printf '%s\tuuid-a\n' "$lib" > "$qdir/queue.volume"
identity=$("$bin" --queue-status | sed -n 's/^identity=//p')
[ -n "$identity" ] || fail "pending identity missing"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 0 - >/dev/null 2>&1 \
	&& fail "unfinished queue replaced without confirmation" || true
"$bin" --queue-start deadbeef uuid-a >/dev/null 2>&1 && fail "digest mismatch accepted" || true
printf '%s\tuuid-b\n' "$lib" > "$work/volumes"
"$bin" --queue-start "$identity" uuid-a >/dev/null 2>&1 && fail "replaced library started" || true
printf '%s\tuuid-a\n' "$lib" > "$work/volumes"
"$bin" --queue-stop >/dev/null 2>&1 || true

chmod 555 "$qdir"
"$bin" --queue-prepare "$lib" "$console" artwork 0 uuid-a 1 "$identity" >/dev/null 2>&1 \
	&& fail "unwritable publication succeeded" || true
chmod 755 "$qdir"

echo "zcrapegoat-backend ok"
