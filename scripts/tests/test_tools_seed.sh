#!/bin/sh
# zlyme-session owns the Tools seed. A tool that cannot start says why and
# leaves a non-zero status, which the session shows in Tools.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "tools-seed: $*" >&2; exit 1; }
tools=$ROOT/package/system/zlyme-session/paks/Tools

grep -F 'cp -a $(@D)/paks/Tools' "$ROOT/package/system/zlyme-session/zlyme-session.mk" >/dev/null ||
	fail "zlyme-session does not install the Tools seed"
got=$(cd "$tools" && printf '%s\n' *.pak)
[ "$got" = "Files.pak
Moonlight.pak
Music Player.pak
PortMaster.pak
RetroArch.pak
USB Transfer.pak
ZcrapeGoat.pak" ] || fail "the seed holds other tools: $got"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
for pak in Moonlight PortMaster ZcrapeGoat "Music Player"; do
	[ ! -d /usr/lib/zlyme ] || break
	rc=0
	ZLYME_STATE_ROOT=$work/state "$tools/$pak.pak/launch.sh" > "$work/out" 2>&1 || rc=$?
	[ "$rc" -ne 0 ] || fail "$pak continued without its program"
	[ -s "$work/out" ] || fail "$pak did not say what is missing"
done
echo "tools seed ok"
