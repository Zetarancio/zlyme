#!/usr/bin/env bash
# Pack kernel + DTB + overlays + squashfs + U-Boot blobs for OTA.
# apply_files copies the kernel; it does not write the FIT.
# Device picks the newest /storage/.update/${ZLYME_UPDATE_PREFIX}-*.tar
# (the pak still renames a GitHub download to update.tar). Releases
# ship the versioned tar and its .sha256.

set -euo pipefail

BINARIES_DIR="${1:?make-update-tar.sh: expected BINARIES_DIR}"
BOARD_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "${BOARD_DIR}/../.." && pwd)"
# shellcheck disable=SC1091
. "${BOARD_DIR}/fsoverlay/usr/share/zlyme/device.conf"
: "${ZLYME_UPDATE_PREFIX:?}"
: "${ZLYME_DTB:?}"

ver="unknown"
if [ -d "${ROOT}/.git" ]; then
	ver=$(git -C "$ROOT" describe --always --dirty --abbrev=12 2>/dev/null || git -C "$ROOT" rev-parse --short=12 HEAD)
fi
# An annotated tag such as archive/pre-phase-19-docs contains a slash.
# The OTA name is one file, not a directory.
ver=${ver//\//-}
# shellcheck disable=SC1091
. "${BOARD_DIR}/image-date.sh"
stamp=$(zlyme_image_stamp)

need=(
	"${BINARIES_DIR}/Image.gz"
	"${BINARIES_DIR}/${ZLYME_DTB}"
	"${BINARIES_DIR}/zlyme"
	"${BINARIES_DIR}/idbloader.img"
	"${BINARIES_DIR}/u-boot.itb"
)
for f in "${need[@]}"; do
	[ -s "$f" ] || { echo "make-update-tar: missing $f" >&2; exit 1; }
done

stage=$(mktemp -d)
part=""
sumpart=""
out=""
published=0
cleanup_pack() {
	status=$?
	rm -rf "$stage"
	if [ -n "$part" ]; then
		rm -f "$part"
	fi
	if [ -n "$sumpart" ]; then
		rm -f "$sumpart"
	fi
	# Only the tar this invocation published. An older differently
	# named artifact is left where it is.
	if [ "$status" -ne 0 ] && [ "$published" = 1 ]; then
		rm -f "$out" "${out}.sha256"
	fi
	exit "$status"
}
trap cleanup_pack EXIT
mkdir -p "$stage/overlays" "$stage/extlinux"

install -m 0644 "${BINARIES_DIR}/Image.gz" "$stage/Image.gz"
install -m 0644 "${BINARIES_DIR}/${ZLYME_DTB}" "$stage/${ZLYME_DTB}"
install -m 0644 "${BINARIES_DIR}/zlyme" "$stage/zlyme"
install -m 0644 "${BINARIES_DIR}/idbloader.img" "$stage/idbloader.img"
install -m 0644 "${BINARIES_DIR}/u-boot.itb" "$stage/u-boot.itb"
ota_files="Image.gz ${ZLYME_DTB} zlyme idbloader.img u-boot.itb overlays extlinux VERSION pre-update.sh post-update.sh"
if [ -s "${BINARIES_DIR}/splash.anim" ]; then
	install -m 0644 "${BINARIES_DIR}/splash.anim" "$stage/splash.anim"
	ota_files="$ota_files splash.anim"
fi
if [ -s "${BINARIES_DIR}/progress.anim" ]; then
	install -m 0644 "${BINARIES_DIR}/progress.anim" "$stage/progress.anim"
	ota_files="$ota_files progress.anim"
fi
install -m 0644 "${BOARD_DIR}/extlinux.conf" "$stage/extlinux/extlinux.conf"
if [ -d "${BINARIES_DIR}/overlays" ]; then
	cp -a "${BINARIES_DIR}/overlays/." "$stage/overlays/"
fi
printf '%s\n' "$ver" "$stamp" > "$stage/VERSION"
install -m 0755 "${BOARD_DIR}/pre-update.sh" "$stage/pre-update.sh"
# shellcheck disable=SC1091
. "${BOARD_DIR}/image-version.sh"
image_ver=$(zlyme_image_version "$ROOT") || exit 1
product_ver=$(zlyme_product_version "$ROOT") || exit 1
if [ -n "${TARGET_DIR:-}" ] && [ -f "${TARGET_DIR}/usr/share/zlyme/version" ]; then
	installed_ver=$(awk '{print $1; exit}' "${TARGET_DIR}/usr/share/zlyme/version")
	if [ "$installed_ver" != "$image_ver" ]; then
		echo "make-update-tar: installed version ($installed_ver) disagrees with image version ($image_ver)" >&2
		exit 1
	fi
fi
# Development candidates (native-only and coexistence) pack a hook that does
# not touch persistent state and cannot arm the historical 44.6 bootloader write.
if zlyme_native_dev_candidate; then
	if [ "$image_ver" = zlyme44.6 ] || [ "$image_ver" = zlyme45 ]; then
		echo "make-update-tar: development identity is a release name" >&2
		exit 1
	fi
	install -m 0755 "${BOARD_DIR}/post-update-dev.sh" "$stage/post-update.sh"
	if grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$stage/post-update.sh" >/dev/null; then
		echo "make-update-tar: development hook still arms U-Boot" >&2
		exit 1
	fi
else
	install -m 0755 "${BOARD_DIR}/post-update.sh" "$stage/post-update.sh"
	# zlyme44.6 is the only release whose archived hook schedules a bootloader
	# write. A later ZLYME_VERSION, and every development identity, leaves
	# the line empty.
	if [ "$product_ver" = zlyme44.6 ] && [ "$image_ver" = zlyme44.6 ]; then
		grep -qx 'ZLYME_UBOOT_MIGRATE=${ZLYME_UBOOT_MIGRATE-}' "$stage/post-update.sh" \
			|| { echo "make-update-tar: post-update.sh lost the migration gate" >&2; exit 1; }
		sed -i 's/^ZLYME_UBOOT_MIGRATE=${ZLYME_UBOOT_MIGRATE-}$/ZLYME_UBOOT_MIGRATE=zlyme44.6/' \
			"$stage/post-update.sh"
	fi
fi

base="${ZLYME_UPDATE_PREFIX}-${stamp}-${ver}.tar"
out="${BINARIES_DIR}/${base}"
part="${out}.part"
sumpart="${out}.sha256.part"
rm -f "$part" "$sumpart"
rm -f "${BINARIES_DIR}/${ZLYME_UPDATE_PREFIX}-update.tar"
# shellcheck disable=SC2086
tar -C "$stage" -cf "$part" $ota_files
mv "$part" "$out"
part=""
published=1
(
	cd "${BINARIES_DIR}"
	sha256sum "${base}" > "${base}.sha256.part"
)
mv "$sumpart" "${out}.sha256"
sumpart=""
echo "make-update-tar: $out"
echo "make-update-tar: ${out}.sha256"
