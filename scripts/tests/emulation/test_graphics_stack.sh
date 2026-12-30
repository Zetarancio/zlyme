#!/bin/sh
# Mesa, Vulkan and gl4es as the product uses them.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# One Vulkan ICD for each GPU stack
(
fresh
# shellcheck source=scripts/read-buildroot-selection.sh
. "$ROOT/scripts/read-buildroot-selection.sh"
read_buildroot_selection "$ROOT/board/my355/buildroot-pins/selection" \
	|| fail "Buildroot selection is incomplete"
grep -q 'read_buildroot_selection' "$ROOT/build.sh" \
	|| fail "build.sh does not read the Buildroot selection"
grep -q -- '--selection' "$ROOT/build.sh" \
	|| fail "build.sh does not pass the Buildroot selection"
printf '%s\n' "$BUILDROOT_COMMIT" | grep -Eq '^[0-9a-f]{40}$' \
	|| fail "Buildroot base is not a commit"
if [ "$BUILDROOT_PIN_PATCH" != none ]; then
	[ -f "$ROOT/board/my355/buildroot-pins/$BUILDROOT_PIN_PATCH" ] \
		|| fail "selected Buildroot patch is missing"
fi

prod=$ROOT/configs/zlyme_my355_defconfig
mini=$ROOT/configs/zlyme_my355_minimal_defconfig
grep -qx 'BR2_PACKAGE_MESA3D_VULKAN_DRIVER_PANFROST=y' "$prod" \
	|| fail "product defconfig has no PanVK"
grep -qx 'BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_PANFROST=y' "$prod" \
	|| fail "product defconfig has no Panfrost GLES"
grep -qx 'BR2_PACKAGE_MESA3D_VULKAN_DRIVER_PANFROST=y' "$mini" \
	&& fail "minimal defconfig selects PanVK"
grep -qx 'BR2_PACKAGE_MESA3D_GALLIUM_DRIVER_PANFROST=y' "$mini" \
	|| fail "minimal defconfig has no Panfrost GLES"
grep -qx 'BR2_PACKAGE_VULKAN_LOADER=y' "$prod" || fail "product has no Vulkan loader"
grep -qx 'BR2_PACKAGE_VULKAN_LOADER=y' "$mini" && fail "minimal selects the Vulkan loader"

grep -q -- '-Ddraw-use-llvm=false' "$ROOT/external.mk" \
	|| fail "draw-use-llvm override missing"
grep -q 'enable-sdl2' "$ROOT/external.mk" && fail "obsolete fluidsynth sdl2 override"
grep -q 'clang.br_real' "$ROOT/external.mk" || fail "libclc unwrapped clang override missing"

env_src=$ROOT/board/my355/fsoverlay/etc/zlyme-gpu-env.sh
grep -q 'PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1' "$env_src" \
	|| fail "gpu env does not record the Mali-G52 opt-in"
grep -q '^[[:space:]]*export PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1' "$env_src" \
	|| fail "gpu env does not export the broken-driver flag"

sed "s|/usr/share/vulkan/icd.d|$work/icd|g; s|/storage/.config/zlyme/gpu|$work/gpu|g" \
	"$env_src" > "$work/env.sh"
mkdir -p "$work/icd"
printf '%s\n' '{"file_format_version":"1.0.0","ICD":{"library_path":"libmali"}}' \
	> "$work/icd/mali_icd.json"
printf '%s\n' '{"file_format_version":"1.0.0","ICD":{"library_path":"libvulkan_panfrost.so"}}' \
	> "$work/icd/panfrost_icd.cortex-a55.json"

read_icd() {
	# shellcheck disable=SC2016
	env -u VK_ICD_FILENAMES -u VK_DRIVER_FILES -u PAN_I_WANT_A_BROKEN_VULKAN_DRIVER \
		sh -c '. "$1"
			printf "%s\n" "${VK_ICD_FILENAMES-}" "${VK_DRIVER_FILES-}" "${PAN_I_WANT_A_BROKEN_VULKAN_DRIVER-}"' \
		sh "$work/env.sh"
}

rm -f "$work/gpu"
got=$(read_icd)
line1=$(printf '%s\n' "$got" | sed -n '1p')
line2=$(printf '%s\n' "$got" | sed -n '2p')
line3=$(printf '%s\n' "$got" | sed -n '3p')
[ "$line1" = "$work/icd/mali_icd.json" ] || fail "default ICD is '$line1'"
[ "$line2" = "$work/icd/mali_icd.json" ] || fail "default driver files is '$line2'"
[ -z "$line3" ] || fail "default set the broken-driver flag"

printf '%s' panfrost > "$work/gpu"
got=$(read_icd)
line1=$(printf '%s\n' "$got" | sed -n '1p')
line2=$(printf '%s\n' "$got" | sed -n '2p')
line3=$(printf '%s\n' "$got" | sed -n '3p')
[ "$line1" = "$work/icd/panfrost_icd.cortex-a55.json" ] || fail "panfrost ICD is '$line1'"
[ "$line2" = "$work/icd/panfrost_icd.cortex-a55.json" ] || fail "panfrost driver files is '$line2'"
[ -z "$line3" ] || fail "panfrost GLES opted into PanVK: '$line3'"
printf '%s\n' "$got" | grep -q mali_icd && fail "panfrost selected the Mali ICD"

printf '%s' panvk > "$work/gpu"
got=$(read_icd)
line1=$(printf '%s\n' "$got" | sed -n '1p')
line3=$(printf '%s\n' "$got" | sed -n '3p')
[ "$line1" = "$work/icd/panfrost_icd.cortex-a55.json" ] || fail "panvk ICD is '$line1'"
[ "$line3" = 1 ] || fail "panvk opt-in is '$line3'"

for name in libmali mali mali_kbase; do
	printf '%s' "$name" > "$work/gpu"
	got=$(read_icd)
	line1=$(printf '%s\n' "$got" | sed -n '1p')
	line3=$(printf '%s\n' "$got" | sed -n '3p')
	[ "$line1" = "$work/icd/mali_icd.json" ] || fail "$name ICD is '$line1'"
	[ -z "$line3" ] || fail "$name set the broken-driver flag"
	printf '%s\n' "$got" | grep -q panfrost_icd && fail "$name selected PanVK"
done

printf '%s' something-else > "$work/gpu"
got=$(read_icd)
line1=$(printf '%s\n' "$got" | sed -n '1p')
line3=$(printf '%s\n' "$got" | sed -n '3p')
[ "$line1" = "$work/icd/panfrost_icd.cortex-a55.json" ] || fail "unknown ICD is '$line1'"
[ -z "$line3" ] || fail "unknown GPU opted into PanVK"

# An inherited opt-in must not survive a Mali or unknown selection.
# shellcheck disable=SC2016
read_inherited() {
	env -u VK_ICD_FILENAMES -u VK_DRIVER_FILES \
		PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1 \
		sh -c '. "$1"
			printf "%s\n" "${VK_ICD_FILENAMES-}" "${PAN_I_WANT_A_BROKEN_VULKAN_DRIVER-}"' \
		sh "$work/env.sh"
}
printf '%s' libmali > "$work/gpu"
got=$(read_inherited)
line2=$(printf '%s\n' "$got" | sed -n '2p')
[ -z "$line2" ] || fail "libmali kept an inherited opt-in"
printf '%s' something-else > "$work/gpu"
got=$(read_inherited)
line2=$(printf '%s\n' "$got" | sed -n '2p')
[ -z "$line2" ] || fail "unknown GPU kept an inherited opt-in"

rm -f "$work/icd/panfrost_icd.cortex-a55.json"
printf '%s' panfrost > "$work/gpu"
got=$(read_icd)
line1=$(printf '%s\n' "$got" | sed -n '1p')
line3=$(printf '%s\n' "$got" | sed -n '3p')
[ -z "$line1" ] || fail "missing PanVK ICD still exported '$line1'"
[ -z "$line3" ] || fail "panfrost GLES set the opt-in without an ICD"
printf '%s' panvk > "$work/gpu"
got=$(read_icd)
line3=$(printf '%s\n' "$got" | sed -n '3p')
[ "$line3" = 1 ] || fail "explicit panvk dropped the opt-in"
)

# gl4es and the retired probes
(
fresh
CFG=$ROOT/configs/zlyme_my355_defconfig
ARM_CFG=$ROOT/configs/zlyme_my355_armhf_defconfig
ARM_MK=$ROOT/package/system/gl4es-armhf/gl4es-armhf.mk
ARM_RUN=$ROOT/package/system/zlyme-box86/zlyme-box86-gl4es-run
POST=$ROOT/board/my355/post-update.sh

for option in BR2_PACKAGE_SDL3 BR2_PACKAGE_SDL3_KMSDRM \
	BR2_PACKAGE_SDL3_OPENGLES BR2_PACKAGE_MESA3D_OPENGL_EGL \
	BR2_PACKAGE_MESA3D_OPENGL_ES; do
	grep -qx "$option=y" "$CFG" || fail "$option is not selected"
done
grep -qx 'BR2_PACKAGE_GL4ES_ARMHF=y' "$ARM_CFG" ||
	fail "ARMHF GL4ES is not selected"
grep -q '2037865590d410bcd7b8d1f22b841472ed6d39ac' "$ARM_MK" ||
	fail "ARMHF GL4ES pin changed"
grep -q '/usr/lib/zlyme-armhf/gl4es/libGL.so.1' "$ARM_MK" ||
	fail "ARMHF GL4ES is not installed in its private path"
grep -q -- '-DCMAKE_SKIP_RPATH=ON' "$ARM_MK" ||
	fail "ARMHF GL4ES can retain a build-tree RPATH"
grep -q 'ZLYME_BOX86_NATIVE_LIBRARY_PATH=.*:\$gl4es' "$ARM_RUN" ||
	fail "ARMHF port-bundled library precedence is not preserved"

if grep -q '^BR2_PACKAGE_GL4ES=y\|^BR2_PACKAGE_ZLYME_GRAPHICS_PROBES=y' "$CFG"; then
	fail "retired AArch64 GL4ES or graphics probes are selected"
fi
if grep -rqs 'ZLYME_GL4ES_RUN\|zlyme-gl4es-run' \
	"$ROOT/package" "$ROOT/configs" "$ROOT/board" "$ROOT/build.sh"; then
	fail "retired AArch64 GL4ES selector remains in production source"
fi
if [ -f "$ROOT/package/system/gl4es/Config.in" ] ||
	[ -f "$ROOT/package/system/gl4es/gl4es.mk" ]; then
	fail "retired AArch64 GL4ES recipe remains"
fi
if [ -f "$ROOT/package/system/zlyme-graphics-probes/Config.in" ] ||
	[ -f "$ROOT/package/system/zlyme-graphics-probes/zlyme-graphics-probes.mk" ]; then
	fail "retired graphics-probe recipe remains"
fi
[ ! -e "$ROOT/scripts/device/phase14-probe-paks.sh" ] ||
	fail "retired probe PAK installer remains"
[ -x "$ROOT/scripts/device/phase14-port-observer.sh" ] ||
	fail "read-only PortMaster observer was removed"

make_probe() {
	dir=$1
	kind=$2
	mkdir -p "$dir"
	printf '%s\n' phase14-graphics-v1 > "$dir/.zlyme-phase14-probe"
	case "$kind" in
	sdl)
		cat > "$dir/launch.sh" << 'EOF'
#!/bin/sh
set -eu
export ZLYME_PROBE_SECONDS=120
exec /usr/libexec/zlyme-tests/zlyme-sdl3-kms-probe
EOF
		;;
	gl)
		cat > "$dir/launch.sh" << 'EOF'
#!/bin/sh
set -eu
export ZLYME_PROBE_SECONDS=120
exec /usr/bin/zlyme-gl4es-run /usr/libexec/zlyme-tests/zlyme-gl4es-probe
EOF
		;;
	pm)
		cat > "$dir/launch.sh" << 'EOF'
#!/bin/sh
set -eu
VALIDATE=${ZLYME_PHASE14_VALIDATE:-/usr/libexec/zlyme-tests/phase14-portmaster-validate}
exec "$VALIDATE" run
EOF
		;;
	esac
	chmod 0755 "$dir/launch.sh"
}

tools=$work/Tools/my355
make_probe "$tools/Zlyme SDL3 Validation.pak" sdl
make_probe "$tools/Zlyme GL4ES Validation.pak" gl
make_probe "$tools/Zlyme PortMaster Validation.pak" pm

changed="$work/changed"
mkdir -p "$changed/Tools/my355"
make_probe "$changed/Tools/my355/Zlyme SDL3 Validation.pak" sdl
printf '# user change\n' >> \
	"$changed/Tools/my355/Zlyme SDL3 Validation.pak/launch.sh"
make_probe "$changed/Tools/my355/Zlyme GL4ES Validation.pak" gl
printf 'save\n' > "$changed/Tools/my355/Zlyme GL4ES Validation.pak/user.dat"
mkdir -p "$changed/Tools/my355/Zlyme PortMaster Validation.pak"
printf 'user tool\n' > \
	"$changed/Tools/my355/Zlyme PortMaster Validation.pak/launch.sh"

# Those probes were never in a published image. The 44.4 hook does
# not delete them. A card that still has one keeps it.
ZLYME_STORAGE_ROOT=$work sh "$POST"
for name in 'Zlyme SDL3 Validation.pak' 'Zlyme GL4ES Validation.pak' \
	'Zlyme PortMaster Validation.pak'; do
	[ -d "$tools/$name" ] || fail "development probe was deleted: $name"
done
ZLYME_STORAGE_ROOT=$changed sh "$POST"
[ -f "$changed/Tools/my355/Zlyme GL4ES Validation.pak/user.dat" ] ||
	fail "a user file beside a probe was deleted"
)

# PPSSPP draws on KMS without a compositor
(
fresh
grep -q 'USE_WAYLAND_WSI=OFF' "$ROOT/package/emulators/ppsspp/ppsspp.mk"
grep -q 'USE_VULKAN_DISPLAY_KHR=ON' "$ROOT/package/emulators/ppsspp/ppsspp.mk"
grep -q 'enable-video-vulkan' "$ROOT/external.mk"
if grep -q 'zlyme-weston-run' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"; then
	echo "PPSSPP launch still wraps Weston" >&2
	exit 1
fi
grep -F -q 'GraphicsBackend *= *3' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"
grep -q 'exec PPSSPPSDL' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"
grep -q 'VK_KHR_display' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"
grep -q 'export CFW_NAME=Zlyme' "$ROOT/package/system/portmaster/control.txt"
grep -q 'zlyme-drm-release' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh"
)

echo "$suite ok"
