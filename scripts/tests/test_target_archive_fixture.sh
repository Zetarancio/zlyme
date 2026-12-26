#!/bin/sh
# Isolated archive fixture for a later authorized Flip run.
# Uses synthetic files and credentials under explicit test roots.
# Does not touch /storage/.config.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "target-archive-fixture: $*" >&2; exit 1; }

if [ -n "${ZLYME_ARCHIVE_FIXTURE_ROOT:-}" ]; then
	work=$ZLYME_ARCHIVE_FIXTURE_ROOT
	case "$work" in
	/storage|/storage/*) fail "the fixture root must not be the live configuration tree" ;;
	esac
else
	work=$(mktemp -d)
fi
if [ -z "${ZLYME_ARCHIVE_FIXTURE_ROOT:-}" ]; then
	trap 'rm -rf "$work"' EXIT
fi

mkdir -p "$work/cfg/zlyme-ui" "$work/cfg/zlyme" "$work/run" "$work/cfg/zlyme/backup"
printf 'zlyme-shell 1\nclock=1\nend\n' > "$work/cfg/zlyme-ui/shell.conf"
printf 'raUsername=fixture\nraPassword=synthetic\n' > "$work/cfg/zlyme/ra-policy"

if [ -n "${ZLYME_TAR_INSPECT:-}" ]; then
	inspect=$ZLYME_TAR_INSPECT
elif [ -x /usr/sbin/zlyme-tar-inspect ]; then
	inspect=/usr/sbin/zlyme-tar-inspect
else
	inspect=$ROOT/package/system/zlyme-config/zlyme-tar-inspect.c
	cc -Wall -Wextra -Werror -std=c11 -o "$work/zlyme-tar-inspect" "$inspect"
	inspect=$work/zlyme-tar-inspect
fi
[ -x "$inspect" ] || fail "tar inspector is missing"

export ZLYME_CONFIG_ROOT="$work/cfg"
export ZLYME_BACKUP_ROOT="$work/cfg/zlyme/backup"
export ZLYME_RESTORE_STAGE="$work/cfg/zlyme/restore-stage"
export ZLYME_RESTORE_META="$work/cfg/zlyme/restore-meta"
export ZLYME_BACKUP_ARCHIVE="$work/cfg/zlyme/backup/config.tar"
export ZLYME_RUN_DIR="$work/run"
export ZLYME_TAR_INSPECT="$inspect"
if [ -n "${ZLYME_CONFIG_CHECK:-}" ]; then
	:
elif [ -x /usr/sbin/zlyme-config-check ]; then
	export ZLYME_CONFIG_CHECK=/usr/sbin/zlyme-config-check
else
	src=$ROOT/package/system/zlyme-ui/src
	c++ -std=c++17 -Wall -Wextra -Werror -I"$src" -o "$work/zlyme-config-check" \
		"$src/config_check.cpp" "$src/shell_prefs.cpp" "$src/prefs.cpp" "$src/recents.cpp" \
		"$src/text_store.cpp" "$src/shell_appearance.cpp" "$src/theme_ids.cpp"
	export ZLYME_CONFIG_CHECK="$work/zlyme-config-check"
fi
if [ -n "${ZLYME_CONFIG_BACKUP:-}" ]; then
	tool=$ZLYME_CONFIG_BACKUP
elif [ -x /usr/sbin/zlyme-config-backup ]; then
	tool=/usr/sbin/zlyme-config-backup
else
	tool=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-config-backup
fi
sh "$tool" backup >/dev/null
"$inspect" "$ZLYME_BACKUP_ARCHIVE" | grep -q ' zlyme/ra-policy$' || fail "synthetic credential was not archived"
sh "$tool" stage-restore >/dev/null
echo "target-archive-fixture ok"
echo "config_root=$ZLYME_CONFIG_ROOT"
echo "archive=$ZLYME_BACKUP_ARCHIVE"
