#!/bin/sh
# The error that the session leaves for the shell.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# Session error modal: consume the record, block navigation, dismiss, then Details, Quick Menu, and return.
mkdir -p "$work/err-card/Roms/Game Boy (GB)"
printf 'game\n' > "$work/err-card/Roms/Game Boy (GB)/alpha.gb"
printf '%s\n' "$work/err-card" > "$work/err-libs"
printf '%s\n' 1 > "$work/err-gen"
printf '%s\t%s\n' "$work/err-card" uuid-err > "$work/err-vol"
printf 'zlyme-ui-error 1\nkind=launch-rejected\nend\n' > "$work/ui-error"
err_boxes=$visual_dir/err_boxes
mkdir -p "$err_boxes"
cat > "$work/session-error.txt" << EOF
wait screen=library ready=1 err=1 errmsg=Launch rejected
boxes $err_boxes/session-error.boxes
key down
wait screen=library row=0 err=1
key menu
wait screen=library err=1
key confirm
wait screen=library err=0
key confirm
wait screen=games ready=1 row=0
key search
wait screen=details held=0
key menu
wait screen=quick
key menu
wait screen=details
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_ERROR="$work/ui-error" ZLYME_UI_RETURN="$work/no-ui-return" \
	run_script session-error "$work/err-card" "$work/err-libs" "$work/err-gen" "$work/err-vol" \
	"$work/session-error.txt" key
[ ! -e "$work/ui-error" ] || fail "the session error record was left in place"
python3 - "$err_boxes/session-error.boxes" << 'PY' || fail "the session error panel was not rendered"
import sys
boxes = {}
for line in open(sys.argv[1], encoding="utf-8"):
    parts = line.split()
    if len(parts) == 5:
        boxes[parts[0]] = tuple(int(part) for part in parts[1:])
panel = boxes.get("session-error-panel")
overlay = boxes.get("session-error")
if overlay is None or panel is None:
    raise SystemExit("session error boxes missing")
if overlay[2] < 640 or overlay[3] < 480:
    raise SystemExit("session error overlay is not the 640x480 frame")
if panel[2] != 480 or panel[3] <= 0:
    raise SystemExit("session error panel geometry is wrong")
PY

printf 'zlyme-ui-error 1\nkind=pak-failed\nend\n' > "$work/ui-error"
printf 'library=%s\nrelative=%s\nvolume=%s\ntag=%s\ngeneration=%s\n' \
	"$work/err-card" 'Roms/Game Boy (GB)/alpha.gb' uuid-err GB 1 > "$work/ui-return"
cat > "$work/session-error-return.txt" << 'EOF'
wait err=1 errmsg=Game could not start
wait screen=games held=0 err=1
key confirm
wait screen=games held=0 err=0
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_ERROR="$work/ui-error" ZLYME_UI_RETURN="$work/ui-return" \
	run_script session-error-return "$work/err-card" "$work/err-libs" "$work/err-gen" "$work/err-vol" \
	"$work/session-error-return.txt" key
[ ! -e "$work/ui-error" ] || fail "the pak-failed record was left in place"
assert_no_launch "session error dismiss on Games"

printf '#!/bin/sh\nexit 0\n' > "$work/musicplayer.elf"
chmod 0755 "$work/musicplayer.elf"
printf 'zlyme-ui-error 1\nkind=pak-failed\nend\n' > "$work/ui-error"
printf 'kind=tool\nexe=%s\n' "$work/parity-tools/Music Player.pak/launch.sh" > "$work/ui-return"
mkdir -p "$work/parity-tools/Music Player.pak"
printf '#!/bin/sh\nexit 0\n' > "$work/parity-tools/Music Player.pak/launch.sh"
chmod 0755 "$work/parity-tools/Music Player.pak/launch.sh"
cat > "$work/session-tool-error.txt" << 'EOF'
wait ready=1 err=1
wait errmsg=Music Player could not start
key confirm
wait screen=tools row=6 err=0
quit
EOF
ZLYME_UI_SESSION=1 ZLYME_UI_ERROR="$work/ui-error" ZLYME_UI_RETURN="$work/ui-return" \
	ZLYME_TOOLS_ROOT="$work/parity-tools" \
	run_script session-tool-error "$work/err-card" "$work/err-libs" "$work/err-gen" "$work/err-vol" \
	"$work/session-tool-error.txt" key
[ ! -e "$work/ui-return" ] || fail "the tool return record was left in place"
[ ! -e "$work/ui-error" ] || fail "the tool pak-failed record was left in place"

echo "$suite ok"
