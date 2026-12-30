#!/bin/sh
# The first frame: the system list, status, a game list, and a library of 2,000
# games. The About helpers stay idle until that page opens.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

cat > "$work/zlyme-audio" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF

# These answer the About page, which stays closed here.
: > "$work/about-helpers.log"
for tool in zlyme-wifi zlyme-ssh-auth zlyme-samba-auth zlyme-syncthing-gui busybox; do
	printf '#!/bin/sh\nprintf "%%s\\n" "%s $*" >> "%s"\n' "$tool" "$work/about-helpers.log" > "$work/$tool"
	chmod 0755 "$work/$tool"
done

PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/frame.png" >"$work/out" 2>"$work/err"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=pad \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/pad.png" >"$work/pad.out" 2>"$work/pad.err"
grep -q 'screen status volume=40 brightness=5' "$work/pad.err" || fail "pad input did not open status"
grep -q 'screen library' "$work/err" || fail "the system list was not shown"
grep -q 'screen status volume=40 brightness=5' "$work/err" || fail "status was not shown ($(cat "$work/err"))"
[ -s "$work/frame.png" ] || fail "screenshot was not written"
if grep -E '^(zlyme-wifi status|busybox |zlyme-ssh-auth |zlyme-samba-auth |zlyme-syncthing-gui )' \
	"$work/about-helpers.log" >/dev/null
then
	fail "About helpers ran before the About page opened ($(cat "$work/about-helpers.log"))"
fi
mkdir -p "$work/card/Roms/A}}{{ (GB)" "$work/other/Roms/A}}{{ (GB)"
printf 'fixture\n' > "$work/card/Roms/A}}{{ (GB)/a}}{{b.gb"
printf 'other\n' > "$work/other/Roms/A}}{{ (GB)/a}}{{b.gb"
printf 'no\n' > "$work/card/Roms/A}}{{ (GB)/note.txt"
printf 'no\n' > "$work/card/Roms/A}}{{ (GB)/.hidden.gb"
printf '%s\n' "$work/card" "$work/other" > "$work/libraries"
printf '%s\n' 1 > "$work/generation"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=library \
	ZLYME_LIBRARIES_FILE="$work/libraries" \
	ZLYME_BIOS_GENERATION="$work/generation" \
	timeout 20 "$work/zlyme-ui" --shell --demo --screenshot "$work/games.png" >"$work/lib.out" 2>"$work/lib.err"
grep -q 'screen library rows=1 row=0 window=0 painted=1' "$work/lib.err" || fail "library list was not painted ($(cat "$work/lib.err"))"
grep -q 'screen games rows=2 row=0 window=0 painted=2' "$work/lib.err" || fail "game list was not painted ($(cat "$work/lib.err"))"
mkdir -p "$work/wide/Roms/Game Boy (GB)"
i=0
while [ "$i" -lt 2000 ]; do
	printf 'x\n' > "$work/wide/Roms/Game Boy (GB)/g$(printf '%04d' "$i").gb"
	i=$((i + 1))
done
printf '%s\n' "$work/wide" > "$work/wide-libraries"
printf '%s\n' 2 > "$work/wide-gen"
PATH="$work:$PATH" \
	ZLYME_UI_TOOL_ROOT="$work" \
	ZLYME_SYSTEMS_DIR="$ROOT/package/system/zlyme-systems" \
		ZLYME_UI_THEME="$ROOT/package/system/zlyme-ui/theme" \
	ZLYME_UI_RENDER_DRIVER="${ZLYME_UI_RENDER_DRIVER:-software}" \
	ZLYME_UI_INPUT=scroll \
	ZLYME_LIBRARIES_FILE="$work/wide-libraries" \
	ZLYME_BIOS_GENERATION="$work/wide-gen" \
	timeout 20 "$work/zlyme-ui" --shell --demo >"$work/wide.out" 2>"$work/wide.err"
grep -q 'screen games rows=2000 row=30 window=24 painted=7' "$work/wide.err" || fail "large list was not bounded ($(tail -n 5 "$work/wide.err"))"
grep -q 'shell exit status 0' "$work/lib.err" || fail "library demo did not exit"
[ -s "$work/games.png" ] || fail "games screenshot was not written"
cp "$work/games.png" "$visual_dir/smoke-games.png"
cp "$work/frame.png" "$visual_dir/status.png"

echo "$suite ok"
