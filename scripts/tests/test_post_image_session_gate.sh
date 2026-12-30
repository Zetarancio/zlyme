#!/bin/sh
# The post-image session gate reads the resolved Buildroot config.
# This test stops at that gate. It does not run genimage or OTA packaging.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
post=$ROOT/board/my355/post-image.sh
fail() { echo "post-image-session-gate: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bin=$work/binaries
target=$work/target
mkdir -p "$bin"
# shellcheck source=scripts/tests/input_rootfs_fixture.sh
. "$ROOT/scripts/tests/input_rootfs_fixture.sh"
fixture_tree "$target"
pack "$target" "$bin/rootfs.squashfs"

printf '%s\n' 'BR2_PACKAGE_ZLYME_SESSION=y' > "$work/selected.config"
printf '%s\n' '# BR2_PACKAGE_ZLYME_SESSION is not set' > "$work/minimal.config"

run_gate() {
	BR2_CONFIG=$1 TARGET_DIR=$2 HOST_DIR=$host BINARIES_DIR=$bin \
		ZLYME_POST_IMAGE_TEST=session-gate "$post" "$bin"
}

run_gate "$work/selected.config" "$target" >"$work/ok.out" 2>"$work/ok.err" \
	|| fail "a selected session package with its executable was rejected"
grep -q 'packed application input path verified' "$work/ok.out" \
	|| fail "the selected session gate did not run the packed-rootfs check"

# A selected package must reach the packed check. An image the checker
# rejects has to fail here, not pass because the gate returned early.
rm -f "$target/usr/sbin/zlyme-suspend"
pack "$target" "$bin/rootfs.squashfs"
if run_gate "$work/selected.config" "$target" >"$work/bad.out" 2>"$work/bad.err"; then
	fail "a selected session package accepted an image the packed check rejects"
fi
grep -q 'suspend' "$work/bad.err" || fail "the packed-rootfs rejection was not reported"
cp "$ROOT/package/system/zlyme-session/suspend" "$target/usr/sbin/zlyme-suspend"
pack "$target" "$bin/rootfs.squashfs"

rm -f "$target/usr/sbin/zlyme-session"
if run_gate "$work/selected.config" "$target" >"$work/missing.out" 2>"$work/missing.err"; then
	fail "a selected session package with no executable skipped validation"
fi
grep -q 'executable is missing' "$work/missing.err" \
	|| fail "the missing session executable was not named"

# Pack an image the checker rejects. The session executable stays
# present, so a skip can only come from the unselected configuration.
printf '%s\n' 'session-lock' > "$target/usr/sbin/zlyme-session"
chmod 0755 "$target/usr/sbin/zlyme-session"
rm -f "$target/usr/sbin/zlyme-suspend"
pack "$target" "$bin/rootfs.squashfs"
if run_gate "$work/minimal.config" "$target" >"$work/min.out" 2>"$work/min.err"; then
	:
else
	fail "the minimal configuration did not skip the session gate"
fi
if grep -q 'packed application input path verified' "$work/min.out"; then
	fail "the minimal configuration ran the packed-rootfs check"
fi

if BR2_CONFIG= TARGET_DIR=$target HOST_DIR=$host \
	ZLYME_POST_IMAGE_TEST=session-gate "$post" "$bin" \
	>"$work/nocfg.out" 2>"$work/nocfg.err"
then
	fail "a missing BR2_CONFIG skipped the session gate"
fi
grep -q 'BR2_CONFIG is missing' "$work/nocfg.err" \
	|| fail "the missing Buildroot config was not named"

echo "post-image session gate ok"
