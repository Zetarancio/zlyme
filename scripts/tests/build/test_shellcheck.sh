#!/bin/sh
# ShellCheck. The scripts that write a bootloader have no finding at all. The
# suites have no error.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
command -v shellcheck >/dev/null 2>&1 || missing "shellcheck"
cd "$ROOT"

shellcheck -s sh -x package/system/zlyme-preloader/zlyme-preloader ||
	fail "shellcheck reported a problem in zlyme-preloader"
installer=package/boot/my355-fw-installer/zlyme
shellcheck -s sh -x "$installer/install-maskrom.sh" "$installer/install-restore.sh" \
	"$installer/apply-boot-order.sh" "$installer/check-image.sh" "$installer/common.sh" ||
	fail "shellcheck reported a problem in an installer helper"
shellcheck -x -S warning scripts/tests/lib/*.sh || fail "shellcheck reported a problem in the shared test files"
shellcheck -x -S error scripts/tests/*/test_*.sh || fail "a suite has a shell error"
echo "$suite ok"
