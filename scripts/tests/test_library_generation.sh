#!/bin/sh
# Library generation is one locked identity. The NextUI signal stays.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
storage=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-storage
fail() { echo "library-generation: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/run"

publish() {
	ZLYME_STORAGE_RUN=$work/run ZLYME_STORAGE_PUBLISH_ONLY=1 "$storage"
}

publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "first generation was not 1"
[ "$(readlink "$work/run/library-generation")" = bios-generation ] || fail "library generation is a second file"
[ "$(cat "$work/run/library-generation")" = 1 ] || fail "library generation does not follow the BIOS generation"

printf '%s\n' 'nope' > "$work/run/bios-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "a non-numeric generation was incremented"
[ "$(cat "$work/run/library-generation")" = 1 ] || fail "the compatibility name diverged"

rm -f "$work/run/library-generation"
printf '%s\n' 4 > "$work/run/bios-generation"
printf '%s\n' 9 > "$work/run/library-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 5 ] || fail "a valid generation was not incremented"
[ -L "$work/run/library-generation" ] || fail "a regular library-generation file was kept"
[ "$(cat "$work/run/library-generation")" = 5 ] || fail "the two names disagree"

# Publication cannot create the directory.
rm -rf "$work/blocked"
printf '%s\n' x > "$work/blocked"
if ZLYME_STORAGE_RUN=$work/blocked ZLYME_STORAGE_PUBLISH_ONLY=1 "$storage"; then
	fail "publication succeeded when the run directory was a file"
fi

# Two publishers serialize. The result is two increments, not a lost update.
rm -rf "$work/run"
mkdir -p "$work/run"
publish &
publish &
wait
[ "$(cat "$work/run/bios-generation")" = 2 ] || fail "concurrent publication lost an increment ($(cat "$work/run/bios-generation"))"

grep -q 'kill -USR1' "$storage" || fail "NextUI SIGUSR1 adapter was removed"
if grep -q 'rm -rf /run/zlyme/bios-cache' "$storage"; then
	fail "storage deletes the BIOS cache"
fi
echo "library generation ok"
