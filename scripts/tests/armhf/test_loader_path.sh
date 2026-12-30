#!/bin/sh
# The ARMHF loader's compiled search path is /usr/lib/zlyme-armhf/.
# The product libc stays AArch64. The loader may be installed beside it.
# CI: no. It needs the ARMHF userland in output-armhf.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
old=$(printf '%s%s' /tmp/zlyme-armhf- out)
if grep -q "$old" "$ROOT/scripts/tests/"*.sh "$ROOT/scripts/build-armhf-sysroot.sh"; then
	fail "a test still names the old temporary sysroot"
fi
loader=${1:-$ROOT/output-armhf/target/lib/ld-linux-armhf.so.3}
[ -f "$loader" ] || missing "ARMHF loader is not available at $loader"
if ! strings "$loader" | grep -qx '/usr/lib/zlyme-armhf/'; then
	fail "loader does not search /usr/lib/zlyme-armhf"
fi
if strings "$loader" | grep -qx '/lib/'; then
	fail "loader still searches /lib"
fi
if strings "$loader" | grep -qx '/usr/lib/'; then
	fail "loader still searches /usr/lib"
fi
target=$(CDPATH= cd -- "$(dirname "$loader")/.." && pwd)
# external.mk leaves links into the private directory for the linker of this
# sysroot. They are not a second libc, and the image does not get them.
for libc in "$target/lib/libc.so.6" "$target/usr/lib/libc.so.6"; do
	[ -e "$libc" ] || [ -L "$libc" ] || continue
	case "$(readlink "$libc")" in
		zlyme-armhf/libc.so.6) ;;
		*) fail "ARMHF libc is on the default library path" ;;
	esac
done
if [ ! -f "$target/usr/lib/zlyme-armhf/libc.so.6" ]; then
	fail "private libc is missing"
fi
if [ ! -f "$target/usr/lib/zlyme-armhf/libgcc_s.so.1" ]; then
	missing "private libgcc is not in the sysroot yet"
fi
out=$(CDPATH= cd -- "$target/.." && pwd)
[ "$(tr -d '[:space:]' < "$out/.zlyme-defconfig")" = "zlyme_my355_armhf_defconfig" ] \
	|| fail "sysroot stamp is not the ARMHF defconfig"
grep -qx 'BR2_arm=y' "$out/.config" || fail "sysroot is not BR2_arm"
grep -qx 'BR2_ARM_EABIHF=y' "$out/.config" || fail "sysroot is not hard-float"
if grep -qx 'BR2_aarch64=y' "$out/.config"; then
	fail "sysroot is AArch64"
fi
staging=$out/host/arm-buildroot-linux-gnueabihf/sysroot/usr/lib
if [ -d "$staging" ]; then
	[ -L "$staging/crti.o" ] || fail "toolchain crti.o is not linked into usr/lib"
	[ "$(readlink "$staging/crti.o")" = "zlyme-armhf/crti.o" ] || fail "crti.o link target"
	[ -L "$staging/libc.so.6" ] ||
		fail "toolchain libc.so.6 is not linked into usr/lib"
	[ "$(readlink "$staging/libc.so.6")" = "zlyme-armhf/libc.so.6" ] ||
		fail "libc.so.6 staging link target"
	[ -L "$staging/libm.so.6" ] ||
		fail "toolchain libm.so.6 is not linked into usr/lib"
	[ "$(readlink "$staging/libm.so.6")" = "zlyme-armhf/libm.so.6" ] ||
		fail "libm.so.6 staging link target"
fi
product=$ROOT/output/target
if [ -f "$product/lib/libc.so.6" ]; then
	class=$(od -An -t x1 -j 4 -N 1 "$product/lib/libc.so.6" | tr -d ' ')
	[ "$class" != "01" ] || fail "product libc is ELF32"
fi
if [ -e "$product/usr/lib/libc.so.6" ]; then
	fail "product /usr/lib/libc.so.6 exists"
fi
if [ -e "$product/lib/ld-linux-aarch64.so.1" ] && [ -e "$product/lib/ld-linux-armhf.so.3" ]; then
	arm_class=$(od -An -t x1 -j 4 -N 1 "$product/lib/ld-linux-armhf.so.3" | tr -d ' ')
	[ "$arm_class" = "01" ] || fail "installed ARMHF loader is not ELF32"
	[ -f "$product/usr/lib/zlyme-armhf/libc.so.6" ] || fail "installed private libc is missing"
fi
if find "$ROOT/board" "$ROOT/package" -name 'ld-linux-armhf.so.3' | grep -q .; then
	fail "an ARMHF loader is stored in the source tree"
fi
echo "armhf loader path ok"
