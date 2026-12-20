#!/bin/sh
# Native and product images share one Tools seed install. NextUI does not own it.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "tools-seed: $*" >&2; exit 1; }

grep -F 'package/system/nextui/paks/Tools' "$ROOT/package/system/zlyme-session/zlyme-session.mk" >/dev/null ||
	fail "zlyme-session does not install the Tools seed"
if grep -F 'cp -a $(NEXTUI_PKGDIR)/paks/Tools' "$ROOT/package/system/nextui/nextui.mk" >/dev/null; then
	fail "NextUI still installs the Tools seed"
fi
grep -qx 'BR2_PACKAGE_ZLYME_SESSION=y' "$ROOT/configs/zlyme_my355_native_defconfig" ||
	fail "the native defconfig does not select zlyme-session"
if grep -q '^BR2_PACKAGE_NEXTUI=y' "$ROOT/configs/zlyme_my355_native_defconfig"; then
	fail "the native defconfig selects NextUI"
fi
[ -f "$ROOT/package/system/nextui/paks/Tools/RetroArch.pak/launch.sh" ] ||
	fail "RetroArch.pak is missing from the Tools seed"
[ -f "$ROOT/package/system/nextui/paks/Tools/Files.pak/launch.sh" ] ||
	fail "Files.pak is missing from the Tools seed"
echo "tools seed ok"
