#!/bin/sh
# OpenBOR gets its game as an argument and its directories from the launcher.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
OPENBOR_LAUNCH=$ROOT/package/system/zlyme-emu-paks/paks/Emus/OPENBOR.pak/launch.sh
OPENBOR_PATCH=$ROOT/package/emulators/openbor/0003-runtime-directories.patch
CLEANUP=$ROOT/package/system/zlyme-session/zlyme-game-cleanup.sh

grep -q 'cd "$state"' "$OPENBOR_LAUNCH" || fail "openbor cwd"
grep -q 'OpenBOR "$ROM"' "$OPENBOR_LAUNCH" || fail "openbor rom argument"
if grep -q 'dirname "$ROM"' "$OPENBOR_LAUNCH"; then
	fail "openbor still derives a ROM directory"
fi
for var in OPENBOR_PAKS_DIR OPENBOR_SAVES_DIR OPENBOR_LOGS_DIR OPENBOR_SCREENSHOTS_DIR; do
	grep -q "$var" "$OPENBOR_LAUNCH" || fail "launcher missing $var"
	grep -q "$var" "$OPENBOR_PATCH" || fail "patch missing $var"
done
grep -q 'OPENBOR_SAVES_DIR="$SAVES_PATH/$EMU_TAG"' "$OPENBOR_LAUNCH" || fail "saves tag"
grep -q '/tmp/zlyme-openbor/Logs' "$OPENBOR_LAUNCH" || fail "transient openbor logs"
grep -q 'LOGS_PATH' "$OPENBOR_LAUNCH" || fail "persistent openbor logs"
if grep -E '^-char (paksDir|savesDir|logsDir|screenShotsDir)' "$OPENBOR_PATCH" >/dev/null; then
	fail "patch changes upstream directory defaults"
fi
grep -q 'strcpy(buf, "./Paks/")' "$OPENBOR_PATCH" || fail "non-SDL paks default"
grep -q 'getenv(envname)' "$OPENBOR_PATCH" || fail "override getenv"
grep -F "val[0] == '\\0'" "$OPENBOR_PATCH" >/dev/null || fail "empty override"
grep -q 'MAX_LABEL_LEN - 1' "$OPENBOR_PATCH" || fail "override length cap"
grep -q 'copy_sdl_root_path' "$OPENBOR_PATCH" || fail "saves path helper"
grep -q 'bor_log_path' "$OPENBOR_PATCH" || fail "log path helper"
if grep -q '/storage' "$OPENBOR_PATCH"; then
	fail "openbor patch hardcodes a Zlyme path"
fi
if grep -E 'OPENBOR|OpenBOR' "$CLEANUP" | grep -q 'find '; then
	fail "cleanup still scans OpenBOR ROM trees"
fi
if grep -E 'migrate|cp |Roms/' "$OPENBOR_LAUNCH" | grep -q .; then
	fail "openbor launcher has migration or a ROM copy"
fi

# OpenBOR SDL helpers format into a bounded buffer. The non-SDL branch
# still has the upstream strcpy macros.
python3 - "$OPENBOR_PATCH" << 'PY'
import sys
from pathlib import Path
text = Path(sys.argv[1]).read_text()
start = text.find("static void sdl_format_path")
end = text.find("#endif", text.find("static void copy_sdl_paks_path"))
body = text[start:end]
if "snprintf" not in body or "strcpy" in body or "strcat" in body:
    raise SystemExit("openbor SDL path helpers are not bounded")
if "n + 1 > limit" not in text or "borExit(1)" not in text:
    raise SystemExit("openbor overflow does not fail closed")
print("openbor paths bounded")
PY

echo "$suite ok"
