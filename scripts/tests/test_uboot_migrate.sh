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

# Initramfs applets used by the hook: cp, mkdir, rm. No head or sha256sum.
only=$work/applets
rm -rf "$only"
mkdir -p "$only"
for cmd in cp mkdir rm; do
	ln -s "$(command -v "$cmd")" "$only/$cmd"
done

fresh_root() {
	rm -rf "$1"
	mkdir -p "$1/.update/bootloader"
	printf 'loader-bytes\n' >"$1/.update/bootloader/idbloader.img"
	printf 'fit-bytes\n' >"$1/.update/bootloader/u-boot.itb"
}

# The old hook read the id with head. That command is absent here, so
# the read is empty and nothing is scheduled. This fixture starts empty.
old=$work/old-hook.sh
cat >"$old" <<'EOF'
#!/bin/sh
root=${ZLYME_STORAGE_ROOT:-/storage_root}
mig_src=$root/.update/pending/uboot-migrate-id
got=$(head -n 1 "$mig_src" 2>/dev/null || true)
if [ "$got" = zlyme44.6 ]; then
	printf '%s\n' zlyme44.6 >"$root/.update/uboot-migrate"
fi
EOF
oldroot=$work/oldroot
fresh_root "$oldroot"
mkdir -p "$oldroot/.update/pending"
printf '%s\n' zlyme44.6 >"$oldroot/.update/pending/uboot-migrate-id"
PATH=$only ZLYME_STORAGE_ROOT=$oldroot /bin/sh "$old"
if [ -e "$oldroot/.update/uboot-migrate" ]; then
	fail "the head-based hook scheduled without head"
fi

# The corrected hook, on a root that has no request, stamp, or kept pair.
newroot=$work/newroot
fresh_root "$newroot"
PATH=$only ZLYME_UBOOT_MIGRATE=zlyme44.6 ZLYME_STORAGE_ROOT=$newroot /bin/sh "$POST"
grep -qx zlyme44.6 "$newroot/.update/uboot-migrate" || fail "corrected hook did not schedule"
cmp "$newroot/.update/bootloader/idbloader.img" "$newroot/.update/uboot-44.6/idbloader.img" \
	|| fail "scheduled idbloader was not kept"
cmp "$newroot/.update/bootloader/u-boot.itb" "$newroot/.update/uboot-44.6/u-boot.itb" \
	|| fail "scheduled FIT was not kept"

blank=$work/blankroot
fresh_root "$blank"
PATH=$only ZLYME_STORAGE_ROOT=$blank /bin/sh "$POST"
if [ -e "$blank/.update/uboot-migrate" ]; then
	fail "an empty migration gate scheduled a write"
fi
other=$work/otherroot
fresh_root "$other"
PATH=$only ZLYME_UBOOT_MIGRATE=zlyme44.7 ZLYME_STORAGE_ROOT=$other /bin/sh "$POST"
if [ -e "$other/.update/uboot-migrate" ]; then
	fail "a later release scheduled a migration"
fi

# Published 44.5 delta extraction, commit 803664a9, lists these members
# and does not list a separate migration id. The archived hook carries it.
legacy=$work/legacy
mkdir -p "$legacy/in"
printf 'loader-bytes\n' >"$legacy/in/idbloader.img"
printf 'fit-bytes\n' >"$legacy/in/u-boot.itb"
printf 'k\n' >"$legacy/in/Image.gz"
printf 'd\n' >"$legacy/in/rk3566-miyoo-flip.dtb"
printf 'v\n' >"$legacy/in/VERSION"
printf '#!/bin/sh\n' >"$legacy/in/pre-update.sh"
sed 's/^ZLYME_UBOOT_MIGRATE=${ZLYME_UBOOT_MIGRATE-}$/ZLYME_UBOOT_MIGRATE=zlyme44.6/' \
	"$POST" >"$legacy/in/post-update.sh"
printf '%s\n' zlyme44.6 >"$legacy/in/uboot-migrate-id"
tar -C "$legacy/in" -cf "$legacy/delta.tar" Image.gz rk3566-miyoo-flip.dtb \
	idbloader.img u-boot.itb pre-update.sh post-update.sh VERSION uboot-migrate-id
mkdir -p "$legacy/work"
tar -xf "$legacy/delta.tar" -C "$legacy/work" Image.gz rk3566-miyoo-flip.dtb \
	idbloader.img u-boot.itb pre-update.sh post-update.sh VERSION
if [ -e "$legacy/work/uboot-migrate-id" ]; then
	fail "the 44.5 extractor unpacked the separate migration id"
fi
legroot=$work/legroot
rm -rf "$legroot"
mkdir -p "$legroot/.update/bootloader" "$legroot/.update/pending"
cp "$legacy/work/idbloader.img" "$legacy/work/u-boot.itb" "$legroot/.update/bootloader/"
cp "$legacy/work/post-update.sh" "$legroot/.update/pending/post-update.sh"
PATH=$only ZLYME_STORAGE_ROOT=$legroot /bin/sh "$legroot/.update/pending/post-update.sh"
grep -qx zlyme44.6 "$legroot/.update/uboot-migrate" || fail "44.5 delta hook did not schedule"
cmp "$legroot/.update/bootloader/idbloader.img" "$legroot/.update/uboot-44.6/idbloader.img" \
	|| fail "44.5 delta idbloader was not kept"
cmp "$legroot/.update/bootloader/u-boot.itb" "$legroot/.update/uboot-44.6/u-boot.itb" \
	|| fail "44.5 delta FIT was not kept"

# A full extract keeps the same archived hook.
mkdir -p "$legacy/full"
tar -xf "$legacy/delta.tar" -C "$legacy/full"
grep -qx 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$legacy/full/post-update.sh" \
	|| fail "full extract lost the baked migration gate"
grep -F 'ZLYME_UBOOT_MIGRATE=zlyme44.6' "$ROOT/board/my355/make-update-tar.sh" >/dev/null \
	|| fail "the packer does not bake the 44.6 gate"
grep -F 'ZLYME_VERSION' "$ROOT/board/my355/make-update-tar.sh" >/dev/null \
	|| fail "the packer does not limit the gate to this version"
grep -F 'zlyme_native_dev_candidate' "$ROOT/board/my355/make-update-tar.sh" >/dev/null \
	|| fail "the packer does not keep a native development OTA off the 44.6 gate"

# Dry-run follows the archived hook, not a separate id member.
dry=$work/dry
mkdir -p "$dry/in"
printf 'k\n' >"$dry/in/Image.gz"
printf 'd\n' >"$dry/in/rk3566-miyoo-flip.dtb"
printf 's\n' >"$dry/in/zlyme"
printf 'v\n' >"$dry/in/VERSION"
cp "$legacy/in/post-update.sh" "$dry/in/post-update.sh"
tar -C "$dry/in" -cf "$dry/yes.tar" Image.gz rk3566-miyoo-flip.dtb zlyme VERSION post-update.sh
sed 's/^ZLYME_UBOOT_MIGRATE=zlyme44.6$/ZLYME_UBOOT_MIGRATE=${ZLYME_UBOOT_MIGRATE-}/' \
	"$dry/in/post-update.sh" >"$dry/in/post-plain.sh"
mv "$dry/in/post-plain.sh" "$dry/in/post-update.sh"
tar -C "$dry/in" -cf "$dry/no.tar" Image.gz rk3566-miyoo-flip.dtb zlyme VERSION post-update.sh
mkdir -p "$work/storage/.update"
dry_out=$(ZLYME_DEVICE_CONF=$CONF ZLYME_STORAGE=$work/storage \
	"$UPDATE" dry-run "$dry/yes.tar")
printf '%s\n' "$dry_out" | grep -F 'schedules one U-Boot write' >/dev/null \
	|| fail "dry-run missed the baked hook"
dry_out=$(ZLYME_DEVICE_CONF=$CONF ZLYME_STORAGE=$work/storage \
	"$UPDATE" dry-run "$dry/no.tar")
printf '%s\n' "$dry_out" | grep -F 'not written unless you run' >/dev/null \
	|| fail "dry-run scheduled a hook with an empty gate"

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
