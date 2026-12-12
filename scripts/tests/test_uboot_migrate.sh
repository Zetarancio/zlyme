#!/bin/sh
# zlyme44.6 schedules one bootloader migration and does not repeat it.
# The image file stands in for the OS disk. Nothing here opens a real device.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
UPDATE=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-update
POST=$ROOT/board/my355/post-update.sh
CONF=$ROOT/board/my355/fsoverlay/usr/share/zlyme/device.conf
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
	echo "uboot migrate: $*" >&2
	exit 1
}

add_disk() {
	disk=$1
	mkdir -p "$work/sys/devices/$disk/$disk/queue" "$work/sys/class/block"
	ln -sfn "../../devices/$disk/$disk" "$work/sys/class/block/$disk"
	printf '512\n' >"$work/sys/devices/$disk/$disk/queue/logical_block_size"
}

add_part() {
	disk=$1
	part=$2
	start=$3
	sectors=$4
	label=$5
	base=$work/sys/devices/$disk/$disk/$part
	mkdir -p "$base"
	ln -sfn "../../devices/$disk/$disk/$part" "$work/sys/class/block/$part"
	printf '1\n' >"$base/partition"
	printf 'PARTNAME=%s\n' "$label" >"$base/uevent"
	printf '%s\n' "$start" >"$base/start"
	printf '%s\n' "$sectors" >"$base/size"
}

prime() {
	rm -rf "$work/storage" "$work/image" "$work/reboot.log" "$work/dd.log"
	mkdir -p "$work/storage/.update/bootloader" \
		"$work/storage/.update/uboot-44.6" \
		"$work/power/battery" "$work/power/ac" "$work/bin"
	printf '/dev/mmcblk0p2 /boot vfat ro 0 0\n' >"$work/mounts"
	dd if=/dev/zero of="$work/image" bs=1048576 count=12 status=none
	printf 'loader-bytes\n' >"$work/storage/.update/uboot-44.6/idbloader.img"
	printf 'fit-bytes\n' >"$work/storage/.update/uboot-44.6/u-boot.itb"
	printf 'later-loader\n' >"$work/storage/.update/bootloader/idbloader.img"
	printf 'later-fit\n' >"$work/storage/.update/bootloader/u-boot.itb"
	printf '%s\n' zlyme44.6 >"$work/storage/.update/uboot-migrate"
	printf '80\n' >"$work/power/battery/capacity"
	printf '1\n' >"$work/power/ac/online"
	: >"$work/reboot.log"
}

run_migrate() {
	ZLYME_UPDATE_TEST=1 \
	ZLYME_DEVICE_CONF=$CONF \
	ZLYME_STORAGE=$work/storage \
	ZLYME_SYS_BLOCK=$work/sys/class/block \
	ZLYME_PROC_MOUNTS=$work/mounts \
	ZLYME_UBOOT_IMAGE=$work/image \
	ZLYME_UBOOT_REBOOT_LOG=$work/reboot.log \
	ZLYME_BATTERY_CAPACITY=$work/power/battery/capacity \
	ZLYME_POWER_ROOT=$work/power \
		"$UPDATE" uboot-migrate
}

stamp_result() {
	sed -n '2p' "$work/storage/.config/zlyme/uboot-44.6"
}

add_disk mmcblk0
add_part mmcblk0 mmcblk0p1 16384 8192 uboot
add_part mmcblk0 mmcblk0p2 24576 8192 boot

# Full and delta staging both deliver the blobs to the shared installer.
grep -F 'idbloader.img u-boot.itb' "$UPDATE" >/dev/null || fail "delta extract dropped the bootloader"
grep -F 'install_boot "$PENDING"' "$UPDATE" >/dev/null || fail "apply no longer installs boot files"
grep -F 'tar -xf "$tarf" -C "$incoming"' "$UPDATE" >/dev/null || fail "full extract is gone"

# The hook schedules only when the applied tar carried this id.
post=$work/post
mkdir -p "$post"
ZLYME_STORAGE_ROOT=$post sh "$POST"
if [ -e "$post/.update/uboot-migrate" ]; then
	fail "post-update armed a tar with no migration id"
fi
mkdir -p "$post/.update/pending"
printf '%s\n' zlyme44.7 >"$post/.update/pending/uboot-migrate-id"
ZLYME_STORAGE_ROOT=$post sh "$POST"
if [ -e "$post/.update/uboot-migrate" ]; then
	fail "post-update armed a different release"
fi
printf '%s\n' zlyme44.6 >"$post/.update/pending/uboot-migrate-id"
mkdir -p "$post/.update/bootloader"
printf 'loader-bytes\n' >"$post/.update/bootloader/idbloader.img"
printf 'fit-bytes\n' >"$post/.update/bootloader/u-boot.itb"
ZLYME_STORAGE_ROOT=$post sh "$POST"
grep -qx zlyme44.6 "$post/.update/uboot-migrate" || fail "post-update did not schedule"
cmp "$post/.update/bootloader/idbloader.img" "$post/.update/uboot-44.6/idbloader.img" \
	|| fail "scheduled idbloader was not kept"
cmp "$post/.update/bootloader/u-boot.itb" "$post/.update/uboot-44.6/u-boot.itb" \
	|| fail "scheduled FIT was not kept"
mkdir -p "$post/.config/zlyme"
lsum=$(sha256sum "$post/.update/bootloader/idbloader.img" | awk '{print $1}')
fsum=$(sha256sum "$post/.update/bootloader/u-boot.itb" | awk '{print $1}')
printf '%s\n' zlyme44.6 written "readback matched" "$lsum" "$fsum" >"$post/.config/zlyme/uboot-44.6"
rm -f "$post/.update/uboot-migrate"
ZLYME_STORAGE_ROOT=$post sh "$POST"
if [ -e "$post/.update/uboot-migrate" ]; then
	fail "post-update armed a second migration"
fi
printf 'other-loader\n' >"$post/.update/bootloader/idbloader.img"
printf 'other-fit\n' >"$post/.update/bootloader/u-boot.itb"
ZLYME_STORAGE_ROOT=$post sh "$POST"
grep -qx zlyme44.6 "$post/.update/uboot-migrate" || fail "a different pair was suppressed"
cmp "$post/.update/bootloader/idbloader.img" "$post/.update/uboot-44.6/idbloader.img" \
	|| fail "the new idbloader was not kept"
grep -F 'uboot-migrate-id' "$ROOT/board/my355/make-update-tar.sh" >/dev/null \
	|| fail "the packer does not carry the migration id"
grep -F 'ZLYME_VERSION' "$ROOT/board/my355/make-update-tar.sh" >/dev/null \
	|| fail "the packer does not gate the migration id on the version"

# Low battery does not write and does not consume the request.
prime
printf '10\n' >"$work/power/battery/capacity"
rm -f "$work/power/ac/online"
run_migrate
[ -f "$work/storage/.update/uboot-migrate" ] || fail "power refusal consumed the request"
[ ! -e "$work/storage/.config/zlyme/uboot-44.6" ] || fail "power refusal recorded a write"
[ ! -s "$work/reboot.log" ] || fail "power refusal rebooted"

# A disk that is not the primary OS card is recorded and not retried.
prime
printf '/dev/mmcblk1p2 /boot vfat ro 0 0\n' >"$work/mounts"
if run_migrate; then
	fail "wrong card succeeded"
fi
[ "$(stamp_result)" = failed ] || fail "wrong card was not recorded"
[ ! -e "$work/storage/.update/uboot-migrate" ] || fail "failed attempt left the request"
[ ! -s "$work/reboot.log" ] || fail "wrong card rebooted"
printf '%s\n' zlyme44.6 >"$work/storage/.update/uboot-migrate"
before=$(wc -c <"$work/image")
run_migrate
[ "$(wc -c <"$work/image")" = "$before" ] || fail "recorded failure wrote again"
[ ! -s "$work/reboot.log" ] || fail "recorded failure rebooted"

# Differing regions are written, read back, and rebooted once.
prime
run_migrate
[ "$(stamp_result)" = written ] || fail "successful migration result $(stamp_result)"
loader=$(sha256sum "$work/storage/.update/uboot-44.6/idbloader.img" | awk '{print $1}')
fit=$(sha256sum "$work/storage/.update/uboot-44.6/u-boot.itb" | awk '{print $1}')
gotl=$(dd if="$work/image" bs=512 skip=64 count=1 2>/dev/null | head -c 13 | sha256sum | awk '{print $1}')
gotf=$(dd if="$work/image" bs=512 skip=16384 count=1 2>/dev/null | head -c 10 | sha256sum | awk '{print $1}')
[ "$gotl" = "$loader" ] || fail "idbloader readback"
[ "$gotf" = "$fit" ] || fail "FIT readback"
[ "$(wc -l <"$work/reboot.log" | tr -d ' ')" = 1 ] || fail "successful migration did not reboot once"
printf '%s\n' zlyme44.6 >"$work/storage/.update/uboot-migrate"
run_migrate
[ "$(wc -l <"$work/reboot.log" | tr -d ' ')" = 1 ] || fail "migration rebooted again"
printf 'other-loader\n' >"$work/storage/.update/uboot-44.6/idbloader.img"
printf 'other-fit\n' >"$work/storage/.update/uboot-44.6/u-boot.itb"
printf '%s\n' zlyme44.6 >"$work/storage/.update/uboot-migrate"
run_migrate
[ "$(wc -l <"$work/reboot.log" | tr -d ' ')" = 2 ] || fail "a different pair was not written"
ol=$(sha256sum "$work/storage/.update/uboot-44.6/idbloader.img" | awk '{print $1}')
of=$(sha256sum "$work/storage/.update/uboot-44.6/u-boot.itb" | awk '{print $1}')
gotl=$(dd if="$work/image" bs=512 skip=64 count=1 2>/dev/null | head -c 13 | sha256sum | awk '{print $1}')
gotf=$(dd if="$work/image" bs=512 skip=16384 count=1 2>/dev/null | head -c 10 | sha256sum | awk '{print $1}')
[ "$gotl" = "$ol" ] || fail "replacement idbloader was not written"
[ "$gotf" = "$of" ] || fail "replacement FIT was not written"

# Matching regions are left alone.
prime
dd if="$work/storage/.update/uboot-44.6/idbloader.img" of="$work/image" bs=512 seek=64 conv=notrunc status=none
dd if="$work/storage/.update/uboot-44.6/u-boot.itb" of="$work/image" bs=512 seek=16384 conv=notrunc status=none
before=$(sha256sum "$work/image" | awk '{print $1}')
run_migrate
[ "$(stamp_result)" = skipped ] || fail "match was not skipped ($(stamp_result))"
after=$(sha256sum "$work/image" | awk '{print $1}')
[ "$before" = "$after" ] || fail "skip rewrote a matching image"
[ ! -s "$work/reboot.log" ] || fail "skip rebooted"

# A write error is recorded and the next boot does not try again.
prime
cat >"$work/bin/dd" <<'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$work/bin/dd"
if PATH="$work/bin:$PATH" run_migrate; then
	fail "failing dd succeeded"
fi
[ "$(stamp_result)" = failed ] || fail "write failure was not recorded"
[ ! -s "$work/reboot.log" ] || fail "write failure rebooted"
printf '%s\n' zlyme44.6 >"$work/storage/.update/uboot-migrate"
PATH="$work/bin:$PATH" run_migrate
[ "$(stamp_result)" = failed ] || fail "second boot changed the failure record"

echo "uboot migrate ok"
