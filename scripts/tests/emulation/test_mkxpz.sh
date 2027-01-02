#!/bin/sh
# MKXP-Z: the pin, one wrapper directory in an archive, and a build that
# does not fetch.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
MKXP_MK=$ROOT/package/emulators/libretro-mkxp-z/libretro-mkxp-z.mk
MKXP_PATCH=$ROOT/package/emulators/libretro-mkxp-z/0001-one-wrapper-archive-root.patch
ROM_EXTS=$ROOT/package/system/zlyme-systems/rom-exts.txt

grep -q 'LIBRETRO_MKXP_Z_VERSION = 650cb0888a07d0b5044e131160ddfa53feaf595b' "$MKXP_MK" || fail "mkxp pin"
grep -q 'PHYSFS_setRoot' "$MKXP_PATCH" || fail "setRoot"
grep -q 'Game.ini' "$MKXP_PATCH" || fail "Game.ini marker"
grep -q 'Data/Scripts.rxdata' "$MKXP_PATCH" || fail "rxdata marker"
grep -q 'counted.dirs == 1' "$MKXP_PATCH" || fail "one directory"
grep -q 'save_path_subdir.append("/Saves/")' "$MKXP_PATCH" || fail "save subdir"
if grep -E '^\+.*append\("/mkxp-z/Saves/"\)' "$MKXP_PATCH" >/dev/null; then
	fail "duplicated mkxp-z save component remains"
fi
# The enumerator counts one level. It does not walk again.
awk '
	/static PHYSFS_EnumerateCallbackResult count_game_root/ { in_fn = 1 }
	in_fn { print }
	in_fn && /static bool archive_game_path/ { exit }
' "$MKXP_PATCH" | grep -q 'PHYSFS_enumerate' && fail "wrapper walk is recursive"
grep -q 'MKXPZ: ini json rxproj rvproj rvproj2 mkxpz zip 7z' "$ROM_EXTS" || fail "rom-exts"
if grep '^MKXPZ:' "$ROM_EXTS" | grep -E '(^| )mkxp( |$)' >/dev/null; then
	fail "rom-exts still lists .mkxp"
fi
GUIDE=$ROOT/docs/USER_GUIDE.md
if grep 'RPG Maker XP / VX / Ace' "$GUIDE" | grep -E '\.mkxp([^z]|$)' >/dev/null; then
	fail "user guide still lists .mkxp"
fi
for ext in '.ini' '.json' '.rxproj' '.rvproj' '.rvproj2' '.mkxpz' '.zip' '.7z'; do
	grep 'RPG Maker XP / VX / Ace' "$GUIDE" | grep -q "$ext" || fail "user guide missing $ext"
done
if grep -E 'migrate|legacy' "$MKXP_PATCH" >/dev/null; then
	fail "mkxp patch has migration"
fi

python3 - "$ROOT" << 'PY'
import io, sys, zipfile
from pathlib import Path

def classify(names):
    norm = []
    for raw in names:
        name = raw.replace("\\", "/").lstrip("/")
        if not name or name.endswith("/"):
            name = name.rstrip("/")
            if name:
                norm.append((name, True))
            continue
        norm.append((name, False))
    def marker(prefix):
        ini = f"{prefix}Game.ini" if prefix else "Game.ini"
        data = f"{prefix}Data/Scripts.rxdata" if prefix else "Data/Scripts.rxdata"
        files = {n for n, _ in norm}
        return ini in files or data in files
    if marker(""):
        return "root", None
    dirs = []
    for name, is_dir in norm:
        top = name.split("/", 1)[0]
        if top.startswith(".") or not top:
            continue
        if is_dir or "/" in name:
            if top not in dirs:
                dirs.append(top)
    if len(dirs) != 1:
        return "fail", None
    only = dirs[0]
    if marker(only + "/"):
        return "unwrap", only
    return "fail", None

cases = {
    "root": ["Game.ini", "Data/Scripts.rxdata"],
    "unwrap": ["My Game/Game.ini", "My Game/Data/Scripts.rxdata"],
    "two": ["A/Game.ini", "B/Game.ini"],
    "nested": ["A/B/Game.ini"],
    "readme": ["readme.txt", "Only/Game.ini"],
    "dot": [".secret/Game.ini"],
    "empty": [],
    "plain": ["Only/readme.txt"],
}
expect = {
    "root": ("root", None),
    "unwrap": ("unwrap", "My Game"),
    "two": ("fail", None),
    "nested": ("fail", None),
    "readme": ("unwrap", "Only"),
    "dot": ("fail", None),
    "empty": ("fail", None),
    "plain": ("fail", None),
}
work = Path(sys.argv[1])
# The second argv is the repo; fixtures stay in memory.
for key, names in cases.items():
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, "w") as zf:
        for name in names:
            zf.writestr(name, b"x")
    with zipfile.ZipFile(io.BytesIO(buf.getvalue())) as zf:
        got = classify(zf.namelist())
    if got != expect[key]:
        raise SystemExit(f"layout {key}: {got} != {expect[key]}")
print("mkxp layouts ok")
PY

MKXP_LIST=$ROOT/package/emulators/libretro-mkxp-z/mkxp-offline.list
MKXP_HASH=$ROOT/package/emulators/libretro-mkxp-z/libretro-mkxp-z.hash
MKXP_STAGE1=$ROOT/package/emulators/libretro-mkxp-z/0002-offline-deterministic-stage1.patch
for f in "$MKXP_LIST" "$MKXP_HASH" "$MKXP_STAGE1"; do
	[ -f "$f" ] || fail "missing $f"
done
if grep -n wget "$MKXP_MK" >/dev/null; then
	fail "mkxp recipe still runs wget"
fi
# Configure and build commands must not fetch. Download URLs stay in
# EXTRA_DOWNLOADS, which Buildroot fetches before the build.
awk '
	/^define / { grab = ($2 ~ /CONFIGURE_CMDS|BUILD_CMDS|INSTALL_TARGET_CMDS|STAGE_WRAP/) }
	grab { print }
	/^endef$/ { grab = 0 }
' "$MKXP_MK" | grep -E 'wget|curl |git clone' && fail "mkxp build commands fetch"
grep -q -- '--wrap-mode=nodownload' "$MKXP_MK" || fail "meson can still download wraps"
if grep -E '^\+' "$MKXP_STAGE1" | grep -q '/dev/urandom'; then
	fail "stage1 patch still reads /dev/urandom"
fi
grep -q sha256sum "$MKXP_STAGE1" || fail "stage1 markers are not a digest"
grep -q 'touch -d @0' "$MKXP_STAGE1" || fail "embedded zip timestamps are not fixed"
grep -q 'ZIP) -X' "$MKXP_STAGE1" || fail "zip still stores host extra fields"
grep -q 'LC_ALL=C sort' "$MKXP_STAGE1" || fail "zip member order is not sorted"
# Every staged archive is hash-checked. A missing line fails the build.
while read -r role name archive; do
	case "$role" in
		\#*|"") continue ;;
	esac
	grep -q "  $archive\$" "$MKXP_HASH" || fail "no hash for $archive"
done < "$MKXP_LIST"
grep -q '  wasi-sdk-30.0-x86_64-linux.tar.gz$' "$MKXP_HASH" || fail "no wasi hash"
grep -q '  wasi-sdk-30.0-arm64-linux.tar.gz$' "$MKXP_HASH" || fail "no arm64 wasi hash"
grep -q '  binaryen-version_123-x86_64-linux.tar.gz$' "$MKXP_HASH" || fail "no binaryen hash"
grep -q '  binaryen-version_123-aarch64-linux.tar.gz$' "$MKXP_HASH" || fail "no aarch64 binaryen hash"
# libiconv is the GNU release, once for the target list and once for the host list.
iconv_urls=$(grep -c 'https://ftp.gnu.org/gnu/libiconv/libiconv-1.18.tar.gz' "$MKXP_MK" || true)
[ "$iconv_urls" -eq 2 ] || fail "libiconv URL is not declared for host and target"
if grep -q 'mirrors.kernel.org/gnu/libiconv' "$MKXP_MK"; then
	fail "libiconv still uses the kernel.org mirror"
fi
grep -q '  3b08f5f4f9b4eb82f151a7040bfd6fe6c6fb922efe4b1659c66ea933276965e8  libiconv-1.18.tar.gz$' "$MKXP_HASH" || fail "libiconv hash changed"
# libidn is the GNU release, once for the target list and once for the host list.
idn_urls=$(grep -c 'https://ftp.gnu.org/gnu/libidn/libidn-1.43.tar.gz' "$MKXP_MK" || true)
[ "$idn_urls" -eq 2 ] || fail "libidn URL is not declared for host and target"
if grep -q 'mirrors.kernel.org/gnu/libidn' "$MKXP_MK"; then
	fail "libidn still uses the kernel.org mirror"
fi
grep -q '  bdc662c12d041b2539d0e638f3a6e741130cdb33a644ef3496963a443482d164  libidn-1.43.tar.gz$' "$MKXP_HASH" || fail "libidn hash changed"
# mkxp reads RUBY_REVISION as 40 hex digits: uint8_t ruby_revision[20].
rev=$(sed -n 's/^RUBY_TAG_COMMIT = "\([0-9a-f]*\)"$/\1/p' \
	"$ROOT/package/emulators/libretro-mkxp-z/stage-offline.py")
[ "$rev" = "343ea050023cfc0374fdea6fdf625b2f57b716a4" ] || fail "ruby tag commit"
# shellcheck disable=SC2016
[ "$(printf '%s' "$rev" | wc -c)" -eq 40 ] || fail "ruby revision length"
printf '%s\n' "$rev" | grep -Eq '^[0-9a-f]{40}$' || fail "ruby revision hex"
grep -q 'RUBY_FULL_REVISION "{RUBY_TAG_COMMIT}"' \
	"$ROOT/package/emulators/libretro-mkxp-z/stage-offline.py" || fail "full revision not staged"

echo "$suite ok"
