#!/bin/sh
# Wine: the pin, the prefix on exFAT and its cleanup.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
WINE_MK=$ROOT/package/emulators/wine-amd64/wine-amd64.mk
WINE_HASH=$ROOT/package/emulators/wine-amd64/wine-amd64.hash
WINE_PREFIX=$ROOT/package/emulators/wine-amd64/zlyme-wine-prefix
WINE_LAUNCH=$ROOT/package/system/zlyme-emu-paks/paks/Emus/WINE.pak/launch.sh
SESSION=$ROOT/package/system/zlyme-session/zlyme-session
POST=$ROOT/board/my355/post-update.sh
BOX64=$ROOT/package/system/box64/box64.mk

grep -q 'WINE_AMD64_VERSION = 11.6' "$WINE_MK" || fail "wine version"
grep -q 'rm -rf $(TARGET_DIR)/usr/lib/wine-amd64' "$WINE_MK" || fail "wine install merges"
grep -q 'wine-$(WINE_AMD64_VERSION)-amd64-wow64.tar.xz' "$WINE_MK" || fail "wine asset"
grep -q '045549657b513c2fb191734b0434c81000b36ba4d482d1688bf99f80a8ee07a5' "$WINE_HASH" || fail "wine hash"
grep -q 'wine-11.6-amd64-wow64.tar.xz' "$WINE_HASH" || fail "wine hash name"
if grep -q e2fsprogs "$WINE_MK"; then
	fail "wine still depends on e2fsprogs"
fi
grep -q 'BOX64_VERSION = 2f130fab1d6e1a4ee8a71dc60cfdfcc839ad192a' "$BOX64" || fail "box64 pin"
grep -q 'BOX32=OFF' "$BOX64" || fail "box32"
grep -q 'TMPFS_SIZE=1024k' "$WINE_PREFIX" || fail "tmpfs size"
grep -q '/dosdevices' "$WINE_PREFIX" || fail "dosdevices"
grep -q 'mkdir -p "$prefix/drive_c"' "$WINE_PREFIX" || fail "drive_c"
grep -q 'i386-windows' "$WINE_PREFIX" || fail "syswow64 seed"
grep -q 'x86_64-windows' "$WINE_PREFIX" || fail "system32 seed"
grep -q '.zlyme-pe-seed' "$WINE_PREFIX" || fail "pe seed stamp"
grep -q 'winsxs' "$WINE_PREFIX" || fail "winsxs seed"
grep -q 'ln -sfn ../drive_c' "$WINE_PREFIX" || fail "c: link"
grep -q 'ln -sfn / ' "$WINE_PREFIX" || fail "z: link"
grep -q 'prepare) prepare_cmd' "$WINE_PREFIX" || fail "prepare"
grep -q 'cleanup) cleanup_cmd' "$WINE_PREFIX" || fail "cleanup"
grep -q 'owned_tmpfs' "$WINE_PREFIX" || fail "ownership check"
grep -q 'WINEPREFIX=$prefix' "$WINE_PREFIX" || fail "wineserver prefix"
grep -q 'rm -rf "$STATE"' "$WINE_PREFIX" || fail "run state"
if grep -E 'losetup|mkfs\.ext4|e2fsck|SIZE_MIB|wine-prefix\.ext4' "$WINE_PREFIX" >/dev/null; then
	fail "prefix helper still has the ext4 image"
fi
if grep -E 'rm -rf "\$prefix"|rm -rf "\$(prefix_dir)"' "$WINE_PREFIX" >/dev/null; then
	fail "cleanup deletes the prefix"
fi
grep -q 'zlyme-wine-prefix prepare' "$WINE_LAUNCH" || fail "launcher prepare"
grep -q 'zlyme-weston-run wine' "$WINE_LAUNCH" || fail "weston"
LAUNCH=$ROOT/package/system/zlyme-session/pak-launch.sh
grep -q '/usr/sbin/zlyme-wine-prefix' "$LAUNCH" || fail "wine prefix helper"
awk '
	/wait "\$_pak_waiter"/ { seen = 1 }
	seen && /wine_prefix_cleanup/ { found = 1 }
	END { exit found ? 0 : 1 }
' "$LAUNCH" || fail "wine cleanup is not after the pak"
grep -q 'launch_with_reload' "$SESSION" || fail "session does not run the pak helper"
if grep -E 'losetup|mkfs\.ext4|e2fsck' "$WINE_LAUNCH" "$SESSION" "$LAUNCH" >/dev/null; then
	fail "launcher or session still loops an ext4 prefix"
fi
grep -q 'legacy="$root/.config/nextui/my355/wine-prefix.ext4"' "$POST" || fail "legacy path"
grep -q '\[ -f "$legacy" \]' "$POST" || fail "legacy file test"
grep -q 'rm -f "$legacy"' "$POST" || fail "legacy rm"
if grep -E 'wine-prefix\*|\*\.ext4|find .*wine' "$POST" >/dev/null; then
	fail "post-update wine cleanup is not exact"
fi
if grep -E -i 'gl4es|fluidsynth|soundfont|dxvk|vkd3d|gamepad-to-mouse' \
	"$WINE_MK" "$WINE_PREFIX" "$WINE_LAUNCH" "$ROOT/package/emulators/wine-amd64/wine.sh" >/dev/null; then
	fail "first Wine pass includes a compatibility layer"
fi
grep -q 'CONFIG_NTSYNC=y' "$ROOT/board/my355/linux/linux.config" || fail "ntsync audit"

echo "$suite ok"
