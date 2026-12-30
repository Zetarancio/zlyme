#!/bin/sh
# Host tests for package/system/zlyme-migrate-45 (Phase 21H isolated migrator).
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
TOOL="$ROOT/package/system/zlyme-migrate-45/zlyme-migrate-45"
fail() { echo "zlyme-migrate-45 test: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 0. Dormancy check: no init script or auto-invocation in coexistence/product.
if grep -q 'init\.d' "$ROOT/package/system/zlyme-migrate-45/zlyme-migrate-45.mk"; then
	fail "zlyme-migrate-45.mk must not install an auto-boot init script"
fi
if grep -q 'zlyme_migrate_tree' "$TOOL"; then
	fail "zlyme-migrate-45 must not use recursive zlyme_migrate_tree"
fi

# 1. Clean card migration + idempotency.
c1="$work/clean"
mkdir -p "$c1/cfg" "$c1/run"
ZLYME_CONFIG_ROOT="$c1/cfg" ZLYME_RUN_DIR="$c1/run" sh "$TOOL"
grep -qx 'source_version=clean' "$c1/cfg/zlyme-ui/migration" || fail "clean card missing source_version=clean"
[ "$(ZLYME_CONFIG_ROOT="$c1/cfg" ZLYME_RUN_DIR="$c1/run" sh "$TOOL" --status)" = "committed" ] || fail "clean status not committed"
ZLYME_CONFIG_ROOT="$c1/cfg" ZLYME_RUN_DIR="$c1/run" sh "$TOOL" --verify >/dev/null
ZLYME_CONFIG_ROOT="$c1/cfg" ZLYME_RUN_DIR="$c1/run" sh "$TOOL" # idempotent repeat

# 2. Existing 44.6 card migration: split RA, drop retired, preserve unknown, keep legacy read-only.
c2="$work/existing"
mkdir -p "$c2/cfg/nextui/shared/.minui" "$c2/cfg/nextui/shared/vtree" "$c2/run"
cat > "$c2/cfg/nextui/shared/minuisettings.txt" << 'EOF'
clock=1
clock_24h=1
show_recents=1
font_size=20
show_battery_percent=1
fn1=brightness
raUsername=player1
raPassword=supersecret
raToken=tok123
screentimeout=60
showclock=1
clock24h=1
custom_future_key=keep_me
EOF
printf '/storage/Roms/GBA/Game.gba\n' > "$c2/cfg/nextui/shared/.minui/recent.txt"
printf 'GBA\tGame.gba\tmgba\n' > "$c2/cfg/nextui/shared/zlyme-prefs.txt"
printf 'TZif2\000\000\000\000\000\000\000\000\000\000\000' > "$c2/cfg/nextui/shared/localtime"
printf 'theme=dark\n' > "$c2/cfg/nextui/shared/vtree/config.ini"

legacy_sha_before=$(sha256sum "$c2/cfg/nextui/shared/minuisettings.txt" | awk '{print $1}')

ZLYME_CONFIG_ROOT="$c2/cfg" ZLYME_RUN_DIR="$c2/run" sh "$TOOL"
ZLYME_CONFIG_ROOT="$c2/cfg" ZLYME_RUN_DIR="$c2/run" sh "$TOOL" --verify >/dev/null

# Verify legacy file untouched.
legacy_sha_after=$(sha256sum "$c2/cfg/nextui/shared/minuisettings.txt" | awk '{print $1}')
[ "$legacy_sha_before" = "$legacy_sha_after" ] || fail "legacy minuisettings.txt was modified"

# Permanent readers consume shell.conf and appearance.tsv. settings.conf is not a live store.
[ ! -e "$c2/cfg/zlyme-ui/settings.conf" ] || fail "unused settings.conf was published"
grep -qx 'zlyme-appearance 1' "$c2/cfg/zlyme-ui/appearance.tsv" || fail "appearance.tsv missing"
grep -qx 'end' "$c2/cfg/zlyme-ui/appearance.tsv" || fail "appearance.tsv missing end"
grep -qx 'raPassword=supersecret' "$c2/cfg/zlyme-ui/ra-account.conf" || fail "RA account missing password"
[ "$(stat -c '%a' "$c2/cfg/zlyme-ui/ra-account.conf")" = "600" ] || fail "ra-account.conf not mode 0600"
grep -qx 'clock_24h=1' "$c2/cfg/zlyme-ui/shell.conf" || fail "shell.conf missing migrated clock"
grep -qx 'screen_timeout=60' "$c2/cfg/zlyme-ui/shell.conf" || fail "shell.conf missing live screentimeout"
# The legacy frontend filled a missing suspend timeout with 600.
grep -qx 'suspend_timeout=600' "$c2/cfg/zlyme-ui/shell.conf" || fail "an absent legacy suspend timeout did not keep its effective value"
grep -qx 'end' "$c2/cfg/zlyme-ui/shell.conf" || fail "shell.conf missing end"
grep -qx 'raUsername=player1' "$c2/cfg/zlyme/ra-policy" || fail "ra-policy missing username"
grep -qx 'raPassword=supersecret' "$c2/cfg/zlyme/ra-policy" || fail "ra-policy missing password"
if grep -q 'clock=' "$c2/cfg/zlyme/ra-policy"; then
	fail "ra-policy copied unrelated settings"
fi
grep -qx '/storage/Roms/GBA/Game.gba' "$c2/cfg/zlyme-ui/recents-legacy.txt" || fail "recents not migrated"
grep -q 'mgba' "$c2/cfg/zlyme/zlyme-prefs.txt" || fail "zlyme-prefs not migrated"
[ -f "$c2/cfg/zlyme/localtime" ] || fail "localtime not migrated"
grep -qx 'theme=dark' "$c2/cfg/vtree/config.ini" || fail "vtree config.ini not migrated"
[ ! -d "$c2/cfg/zlyme-ui/.staging" ] || fail ".staging left behind"

# Repeated run is idempotent. A later user edit is not migration corruption.
printf 'zlyme-shell 1\nclock=0\nclock_24h=1\nhaptics=1\nshow_empty=0\nscreen_timeout=60\nsuspend_timeout=0\nnotify_save=1\nnotify_load=1\nnotify_shot=1\nend\n' > "$c2/cfg/zlyme-ui/shell.conf"
ZLYME_CONFIG_ROOT="$c2/cfg" ZLYME_RUN_DIR="$c2/run" sh "$TOOL" --verify >/dev/null
ZLYME_CONFIG_ROOT="$c2/cfg" ZLYME_RUN_DIR="$c2/run" sh "$TOOL"
grep -qx 'clock=0' "$c2/cfg/zlyme-ui/shell.conf" || fail "repeated migration overwrote a later user edit"

# 2b. An explicit legacy Never stays Never.
c2b="$work/never"
mkdir -p "$c2b/cfg/nextui/shared" "$c2b/run"
printf 'screentimeout=0\nsuspendTimeout=0\n' > "$c2b/cfg/nextui/shared/minuisettings.txt"
ZLYME_CONFIG_ROOT="$c2b/cfg" ZLYME_RUN_DIR="$c2b/run" sh "$TOOL"
grep -qx 'screen_timeout=0' "$c2b/cfg/zlyme-ui/shell.conf" || fail "a legacy screen timeout of Never was changed"
grep -qx 'suspend_timeout=0' "$c2b/cfg/zlyme-ui/shell.conf" || fail "a legacy suspend timeout of Never was changed"

# 3. Pre-switch quarantine copy + interrupted staging cleanup + do not clobber existing neutral files.
c3="$work/interrupted"
mkdir -p "$c3/cfg/nextui/shared/vtree" "$c3/cfg/zlyme-ui/.staging" "$c3/cfg/vtree" "$c3/run"
printf 'clock=1\n' > "$c3/cfg/nextui/shared/minuisettings.txt"
printf 'theme=legacy\n' > "$c3/cfg/nextui/shared/vtree/config.ini"
printf 'theme=neutral_keep\n' > "$c3/cfg/vtree/config.ini"
printf 'old-live-settings\n' > "$c3/cfg/zlyme-ui/ra-account.conf"
# Existing ra-account is kept. Quarantine is only for a destination this run replaces.
printf 'partial-crash\n' > "$c3/cfg/zlyme-ui/.staging/junk"
printf 'partial-ready\n' > "$c3/cfg/zlyme-ui/ra-account.conf.ready"

ZLYME_CONFIG_ROOT="$c3/cfg" ZLYME_RUN_DIR="$c3/run" sh "$TOOL"
grep -qx 'theme=neutral_keep' "$c3/cfg/vtree/config.ini" || fail "existing neutral vtree config was clobbered"
grep -qx 'old-live-settings' "$c3/cfg/zlyme-ui/ra-account.conf" || fail "existing ra-account.conf was overwritten"
[ ! -e "$c3/cfg/zlyme-ui/ra-account.conf.ready" ] || fail "stale .ready left behind"

# 4. Higher target schema version refused read-only (exit 3), preserving existing .staging.
c4="$work/higher"
mkdir -p "$c4/cfg/nextui/shared" "$c4/cfg/zlyme-ui/.staging" "$c4/run"
printf 'clock=1\n' > "$c4/cfg/nextui/shared/minuisettings.txt"
printf 'schema_version=99\nstatus=committed\n' > "$c4/cfg/zlyme-ui/migration"
printf 'keep-staging\n' > "$c4/cfg/zlyme-ui/.staging/marker"
rc=0
ZLYME_CONFIG_ROOT="$c4/cfg" ZLYME_RUN_DIR="$c4/run" sh "$TOOL" 2>/dev/null || rc=$?
[ "$rc" -eq 3 ] || fail "higher schema returned $rc instead of 3"
[ ! -e "$c4/cfg/zlyme-ui/settings.conf" ] || fail "higher schema wrote live files"
[ -f "$c4/cfg/zlyme-ui/.staging/marker" ] || fail "higher schema deleted pre-existing .staging"
# --status must also be strictly read-only and never delete .staging.
rc=0
ZLYME_CONFIG_ROOT="$c4/cfg" ZLYME_RUN_DIR="$c4/run" sh "$TOOL" --status >/dev/null 2>&1 || rc=$?
[ "$rc" -eq 3 ] || fail "higher schema --status returned $rc instead of 3"
[ -f "$c4/cfg/zlyme-ui/.staging/marker" ] || fail "--status deleted .staging"

# 5. Corrupted inputs fail closed before touching live files.
c5="$work/corrupt-dup"
mkdir -p "$c5/cfg/nextui/shared" "$c5/run"
printf 'clock=1\nclock=0\n' > "$c5/cfg/nextui/shared/minuisettings.txt"
if ZLYME_CONFIG_ROOT="$c5/cfg" ZLYME_RUN_DIR="$c5/run" sh "$TOOL" 2>/dev/null; then
	fail "duplicate key in minuisettings.txt should fail"
fi
[ ! -e "$c5/cfg/zlyme-ui/migration" ] || fail "corrupt input wrote migration manifest"
[ ! -e "$c5/cfg/zlyme-ui/settings.conf" ] || fail "corrupt input promoted live file"

c5b="$work/corrupt-tz"
mkdir -p "$c5b/cfg/nextui/shared" "$c5b/run"
printf 'NOT_A_TZIF' > "$c5b/cfg/nextui/shared/localtime"
if ZLYME_CONFIG_ROOT="$c5b/cfg" ZLYME_RUN_DIR="$c5b/run" sh "$TOOL" 2>/dev/null; then
	fail "invalid TZif should fail"
fi
[ ! -e "$c5b/cfg/zlyme-ui/migration" ] || fail "bad TZif wrote migration manifest"

# Unsupported source version rejected.
if ZLYME_CONFIG_ROOT="$c1/cfg" ZLYME_RUN_DIR="$c1/run" sh "$TOOL" --source-version zlyme43 2>/dev/null; then
	fail "unsupported source version zlyme43 should fail"
fi

# 6. Symlink rejection on source and target.
c6="$work/symlink"
mkdir -p "$c6/cfg/nextui/shared" "$c6/run"
printf 'clock=1\n' > "$c6/outside.txt"
ln -s "$c6/outside.txt" "$c6/cfg/nextui/shared/minuisettings.txt"
if ZLYME_CONFIG_ROOT="$c6/cfg" ZLYME_RUN_DIR="$c6/run" sh "$TOOL" 2>/dev/null; then
	fail "symlinked source minuisettings.txt should be rejected"
fi
[ ! -e "$c6/cfg/zlyme-ui/migration" ] || fail "symlink source wrote manifest"

# 7. Stale lock reaping vs live lock contention.
c7="$work/lock"
mkdir -p "$c7/cfg" "$c7/run/migrate-45.lock"
printf '999999 12345\n' > "$c7/run/migrate-45.lock/pid"
ZLYME_CONFIG_ROOT="$c7/cfg" ZLYME_RUN_DIR="$c7/run" sh "$TOOL"
[ -f "$c7/cfg/zlyme-ui/migration" ] || fail "stale lock was not reaped"

# 8. Publication fixtures: primary library, /Roms history, repeated UUID, missing publication.
c8="$work/identity"
mkdir -p "$c8/cfg/nextui/shared/.minui" "$c8/run" "$c8/lib/Roms/Game Boy Advance (GBA)"
printf 'clock=1\n' > "$c8/cfg/nextui/shared/minuisettings.txt"
printf '%s\n' "$c8/lib/Roms/Game Boy Advance (GBA)/Game.gba" > "$c8/cfg/nextui/shared/.minui/recent.txt"
printf 'rom\tGBA\tGame.gba\t\tmgba\n' > "$c8/cfg/nextui/shared/zlyme-prefs.txt"
printf 'rom\n' > "$c8/lib/Roms/Game Boy Advance (GBA)/Game.gba"
printf '/storage\n' > "$c8/run/libraries"
printf '/storage\tuuid-os\n' > "$c8/run/library-volumes"
# The fixture library root is the temporary tree, not the live card.
printf '%s\n' "$c8/lib" > "$c8/run/libraries"
printf '%s\tuuid-os\n' "$c8/lib" > "$c8/run/library-volumes"
ZLYME_CONFIG_ROOT="$c8/cfg" ZLYME_RUN_DIR="$c8/run" \
	ZLYME_LIBRARIES_FILE="$c8/run/libraries" ZLYME_LIBRARY_VOLUMES="$c8/run/library-volumes" \
	sh "$TOOL"
grep -q 'uuid-os	Roms/Game Boy Advance (GBA)/Game.gba	mgba' "$c8/cfg/zlyme-ui/prefs.tsv" || fail "primary library prefs identity missing"
grep -q 'uuid-os	Roms/Game Boy Advance (GBA)/Game.gba	legacy' "$c8/cfg/zlyme-ui/recents.tsv" || fail "primary library recents identity missing"

# Repeated UUID refuses native identity publication.
c9="$work/dup-uuid"
mkdir -p "$c9/cfg/nextui/shared/.minui" "$c9/run" "$c9/a" "$c9/b"
printf 'clock=1\n' > "$c9/cfg/nextui/shared/minuisettings.txt"
printf 'rom\tGBA\tGame.gba\t\tmgba\n' > "$c9/cfg/nextui/shared/zlyme-prefs.txt"
printf '%s\n%s\n' "$c9/a" "$c9/b" > "$c9/run/libraries"
printf '%s\tuuid-same\n%s\tuuid-same\n' "$c9/a" "$c9/b" > "$c9/run/library-volumes"
ZLYME_CONFIG_ROOT="$c9/cfg" ZLYME_RUN_DIR="$c9/run" \
	ZLYME_LIBRARIES_FILE="$c9/run/libraries" ZLYME_LIBRARY_VOLUMES="$c9/run/library-volumes" \
	sh "$TOOL"
[ ! -e "$c9/cfg/zlyme-ui/prefs.tsv" ] || fail "repeated UUID published native prefs"

# Compile the owner merger used by resume.
src=$ROOT/package/system/zlyme-ui/src
c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/zlyme-config-check" \
	"$src/config_check.cpp" "$src/shell_prefs.cpp" "$src/prefs.cpp" "$src/recents.cpp" \
	"$src/text_store.cpp" "$src/shell_appearance.cpp" "$src/theme_ids.cpp"
export ZLYME_CONFIG_CHECK="$work/zlyme-config-check"
"$work/zlyme-config-check" appearance "$c2/cfg/zlyme-ui/appearance.tsv" || fail "migrated appearance.tsv was rejected"

# Missing publication leaves native tables unpublished and recoverable.
c10="$work/missing-pub"
mkdir -p "$c10/cfg/nextui/shared/.minui" "$c10/run" "$c10/lib/Roms/GBA"
printf 'clock=1\n' > "$c10/cfg/nextui/shared/minuisettings.txt"
printf 'rom\n' > "$c10/lib/Roms/GBA/Game.gba"
printf '%s\n' "$c10/lib/Roms/GBA/Game.gba" > "$c10/cfg/nextui/shared/.minui/recent.txt"
ZLYME_CONFIG_ROOT="$c10/cfg" ZLYME_RUN_DIR="$c10/run" sh "$TOOL"
[ ! -e "$c10/cfg/zlyme-ui/recents.tsv" ] || fail "missing publication wrote recents.tsv"
[ -f "$c10/cfg/zlyme-ui/recents-legacy.txt" ] || fail "unresolved recents were not kept"
mkdir -p "$c10/lib/Roms/GBA"
printf 'rom\n' > "$c10/lib/Roms/GBA/Game.gba"
printf '%s\n' "$c10/lib" > "$c10/run/libraries"
printf '%s\tuuid-later\n' "$c10/lib" > "$c10/run/library-volumes"
ZLYME_CONFIG_ROOT="$c10/cfg" ZLYME_RUN_DIR="$c10/run" \
	ZLYME_LIBRARIES_FILE="$c10/run/libraries" ZLYME_LIBRARY_VOLUMES="$c10/run/library-volumes" \
	sh "$TOOL" --resume-identity
grep -q 'uuid-later	Roms/GBA/Game.gba	legacy' "$c10/cfg/zlyme-ui/recents.tsv" || fail "resume-identity did not recover the exact recents row"
ZLYME_CONFIG_ROOT="$c10/cfg" ZLYME_RUN_DIR="$c10/run" \
	ZLYME_LIBRARIES_FILE="$c10/run/libraries" ZLYME_LIBRARY_VOLUMES="$c10/run/library-volumes" \
	sh "$TOOL" --resume-identity
[ "$(grep -c 'uuid-later	Roms/GBA/Game.gba	legacy' "$c10/cfg/zlyme-ui/recents.tsv")" = 1 ] || fail "repeated resume duplicated recents"

# Actual native readers accept a migrated table.
cat > "$work/read-prefs.cpp" << 'EOF'
#include "prefs.h"
#include <cstdio>
int main(int argc, char** argv) {
    const auto file = zlyme::load_prefs(argv[1]);
    if (file.status != zlyme::PrefsStatus::Ready && file.status != zlyme::PrefsStatus::Absent)
        return 1;
    std::printf("prefs-reader %d\n", static_cast<int>(file.rows.size()));
    return 0;
}
EOF
c++ -std=c++17 -I"$src" -o "$work/read-prefs" "$work/read-prefs.cpp" "$src/prefs.cpp" "$src/text_store.cpp"
if [ -f "$c8/cfg/zlyme-ui/prefs.tsv" ]; then
	"$work/read-prefs" "$c8/cfg/zlyme-ui/prefs.tsv" >/dev/null || fail "native prefs reader rejected migrated prefs.tsv"
fi
cat > "$work/read-recents.cpp" << 'EOF'
#include "recents.h"
#include <cstdio>
int main(int argc, char** argv) {
    const auto file = zlyme::load_recents(argv[1]);
    if (file.status != zlyme::RecentsStatus::Ready)
        return 1;
    if (file.rows.empty())
        return 1;
    std::printf("%s\t%s\t%s\n", file.rows[0].volume.c_str(), file.rows[0].relative.c_str(),
                file.rows[0].attempt.c_str());
    return 0;
}
EOF
c++ -std=c++17 -I"$src" -o "$work/read-recents" "$work/read-recents.cpp" "$src/recents.cpp" "$src/prefs.cpp" "$src/text_store.cpp"
"$work/read-recents" "$c10/cfg/zlyme-ui/recents.tsv" | grep -qx 'uuid-later	Roms/GBA/Game.gba	legacy' ||
	fail "native recents reader did not return the recovered row"

# Existing native preferences win over older legacy values on resume.
c11="$work/native-wins"
mkdir -p "$c11/cfg/nextui/shared" "$c11/cfg/zlyme-ui" "$c11/run" "$c11/lib/Roms/GBA"
printf 'clock=1\n' > "$c11/cfg/nextui/shared/minuisettings.txt"
printf 'rom\tGBA\tGame.gba\t\tmgba\n' > "$c11/cfg/nextui/shared/zlyme-prefs.txt"
printf 'rom\n' > "$c11/lib/Roms/GBA/Game.gba"
printf '%s\n' "$c11/lib" > "$c11/run/libraries"
printf '%s\tuuid-win\n' "$c11/lib" > "$c11/run/library-volumes"
ZLYME_CONFIG_ROOT="$c11/cfg" ZLYME_RUN_DIR="$c11/run" \
	ZLYME_LIBRARIES_FILE="$c11/run/libraries" ZLYME_LIBRARY_VOLUMES="$c11/run/library-volumes" \
	sh "$TOOL"
printf 'zlyme-prefs 1\nuuid-win\tRoms/GBA/Game.gba\tgpsba\nend\n' > "$c11/cfg/zlyme-ui/prefs.tsv"
ZLYME_CONFIG_ROOT="$c11/cfg" ZLYME_RUN_DIR="$c11/run" \
	ZLYME_LIBRARIES_FILE="$c11/run/libraries" ZLYME_LIBRARY_VOLUMES="$c11/run/library-volumes" \
	sh "$TOOL" --resume-identity
grep -q 'uuid-win	Roms/GBA/Game.gba	gpsba' "$c11/cfg/zlyme-ui/prefs.tsv" || fail "resume overwrote a newer native preference"

# Native recents identity wins even when the launch attempt differs.
c12="$work/recents-key"
mkdir -p "$c12/cfg/nextui/shared/.minui" "$c12/cfg/zlyme-ui" "$c12/run" "$c12/lib/Roms/GBA"
printf 'clock=1\n' > "$c12/cfg/nextui/shared/minuisettings.txt"
printf '%s\n' "$c12/lib/Roms/GBA/Game.gba" > "$c12/cfg/nextui/shared/.minui/recent.txt"
printf 'rom\n' > "$c12/lib/Roms/GBA/Game.gba"
printf '%s\n' "$c12/lib" > "$c12/run/libraries"
printf '%s\tuuid-key\n' "$c12/lib" > "$c12/run/library-volumes"
printf '1\n' > "$c12/run/bios-generation"
ZLYME_CONFIG_ROOT="$c12/cfg" ZLYME_RUN_DIR="$c12/run" \
	ZLYME_LIBRARIES_FILE="$c12/run/libraries" ZLYME_LIBRARY_VOLUMES="$c12/run/library-volumes" \
	ZLYME_BIOS_GENERATION="$c12/run/bios-generation" \
	sh "$TOOL"
printf 'zlyme-recents 1\nuuid-key\tRoms/GBA/Game.gba\tabcdef0123456789abcdef0123456789\nend\n' > "$c12/cfg/zlyme-ui/recents.tsv"
ZLYME_CONFIG_ROOT="$c12/cfg" ZLYME_RUN_DIR="$c12/run" \
	ZLYME_LIBRARIES_FILE="$c12/run/libraries" ZLYME_LIBRARY_VOLUMES="$c12/run/library-volumes" \
	ZLYME_BIOS_GENERATION="$c12/run/bios-generation" \
	sh "$TOOL" --resume-identity
[ "$(grep -c 'uuid-key	Roms/GBA/Game.gba' "$c12/cfg/zlyme-ui/recents.tsv")" = 1 ] || fail "resume duplicated a native recents identity"
grep -q 'abcdef0123456789abcdef0123456789' "$c12/cfg/zlyme-ui/recents.tsv" || fail "resume replaced a native launch attempt"

# A newer live schema is not rewritten as schema 1.
printf 'zlyme-recents 2\nend\n' > "$c12/cfg/zlyme-ui/recents.tsv"
if ZLYME_CONFIG_ROOT="$c12/cfg" ZLYME_RUN_DIR="$c12/run" \
	ZLYME_LIBRARIES_FILE="$c12/run/libraries" ZLYME_LIBRARY_VOLUMES="$c12/run/library-volumes" \
	ZLYME_BIOS_GENERATION="$c12/run/bios-generation" \
	sh "$TOOL" --resume-identity >/dev/null 2>&1; then
	fail "newer recents schema was downgraded"
fi
grep -qx 'zlyme-recents 2' "$c12/cfg/zlyme-ui/recents.tsv" || fail "newer recents schema was rewritten"

echo "zlyme-migrate-45 ok"
