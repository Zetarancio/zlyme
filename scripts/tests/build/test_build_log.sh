#!/bin/sh
# The build log of the hosted build: all of it in the file, progress on screen.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# Live log: full file kept, console filtered, producer status preserved.
log=$work/build.log
set +e
console=$(bash "$ROOT/scripts/ci/stream-build-log.sh" "$log" sh -c 'echo ">>> pkg 1 Building"; echo noise; echo "make: *** [all] Error 2"; exit 9')
rc=$?
set -e
[ "$rc" = 9 ] || fail "build status became $rc"
printf '%s\n' "$console" | grep -q '>>> pkg 1 Building' || fail "progress line missing"
printf '%s\n' "$console" | grep -q noise && fail "noise reached the console"
grep -q noise "$log" || fail "full log dropped a line"
set +e
bash "$ROOT/scripts/ci/stream-build-log.sh" "$log" sh -c 'echo quiet; exit 0' >/dev/null
rc=$?
set -e
[ "$rc" = 0 ] || fail "successful build became $rc"
set +e
bash "$ROOT/scripts/ci/stream-build-log.sh" "$log" sh -c 'echo quiet; exit 4' >/dev/null
rc=$?
set -e
[ "$rc" = 4 ] || fail "failed build became $rc"

stage=$ROOT/.github/workflows/build-stage.yml
grep -q 'scripts/ci/stream-build-log.sh' "$stage" || fail "workflow does not stream"
grep -q 'output/zlyme-build.log' "$stage" || fail "full log artifact removed"
grep -q '124|137|143' "$stage" || fail "timeout continue removed"

echo "$suite ok"
