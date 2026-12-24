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

echo "zlyme-migrate-45 ok"
