#!/bin/sh
# Local host integration test.
# The published zlyme44.5 updater and boot-write helper are the
# historical input. The archive is what the current packer emits.
# commit_update is copied from the current initramfs and run here.
# The production init has no host-only branch.
#
# The GitHub source job does not run this script. It needs the
# zlyme44.5 commit in this clone, mksquashfs, and a user namespace.
#
# Not covered: a production kernel boot, FAT durability, a real power
# loss, physical card recovery, boot_open_rw, boot_close_ro, and
# switch_root.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
BASE=803664a98875b0c128f16726b8d117e2b1b41e25
UPDATE_PATH=board/my355/fsoverlay/usr/sbin/zlyme-update
BOOT_WRITE_PATH=board/my355/fsoverlay/usr/sbin/zlyme-boot-write
INIT_PATH=package/boot/zlyme-initramfs/init
fail() { echo "ota-compat: $*" >&2; exit 1; }

for cmd in git unshare python3 hexdump flock; do
	command -v "$cmd" >/dev/null 2>&1 || fail "missing $cmd"
done

work=$(mktemp -d)
trap 'status=$?
if [ "$status" -ne 0 ]; then
	echo "---- ota-compat logs ----" >&2
	find "$work" -type f \( -name "apply.out" -o -name "apply.err" -o -name "apply.log" -o -name "commit.out" -o -name "commit.err" -o -name "fit.out" -o -name "fit.err" -o -name "uboot.out" -o -name "uboot.err" -o -name "mount.log" \) -print 2>/dev/null |
		while IFS= read -r logged; do
			echo "== $logged ==" >&2
			cat "$logged" >&2
		done
fi
rm -rf "$work"
exit "$status"' EXIT

git -C "$ROOT" cat-file -e "$BASE^{commit}" || fail "published 44.5 commit is not in this clone"
if grep -F -q 'HOST COMMIT FIXTURE' "$ROOT/$INIT_PATH" \
	|| grep -F -q 'ZLYME_INIT_TEST=commit' "$ROOT/$INIT_PATH"; then
	fail "production init contains a host commit branch"
fi
if grep -F -q 'keeping current zlyme' "$ROOT/$INIT_PATH"; then
	fail "init still claims a failed copy kept the current root"
fi

python3 - "$ROOT/$INIT_PATH" "$work/commit-update" <<'PY' || fail "could not extract commit_update"
import pathlib, sys
src = pathlib.Path(sys.argv[1]).read_text()
key = "commit_update() {"
start = src.find(key)
if start < 0 or src.find(key, start + 1) >= 0:
    raise SystemExit("commit_update is not defined once")
depth = 0
end = None
for index in range(src.find("{", start), len(src)):
    char = src[index]
    if char == "{":
        depth += 1
    elif char == "}":
        depth -= 1
        if depth == 0:
            end = index + 1
            break
if end is None:
    raise SystemExit("commit_update is unclosed")
body = src[start:end]
if body not in src:
    raise SystemExit("extracted function is not the source function")
path = pathlib.Path(sys.argv[2])
path.write_text(
    "#!/bin/sh\n"
    "set -eu\n"
    "log() { printf '%s\\n' \"$*\"; }\n"
    + body
    + "\nset +e\n"
    "commit_update\n"
    "status=$?\n"
    "set -e\n"
    "if [ -f /storage_root/.update/pending/zlyme ]; then\n"
    "\techo pending=kept\n"
    "else\n"
    "\techo pending=cleared\n"
    "fi\n"
    "exit \"$status\"\n"
)
PY
chmod 0755 "$work/commit-update"

git -C "$ROOT" show "$BASE:$UPDATE_PATH" >"$work/zlyme-update-44.5"
git -C "$ROOT" show "$BASE:$BOOT_WRITE_PATH" >"$work/zlyme-boot-write"
chmod 0755 "$work/zlyme-update-44.5" "$work/zlyme-boot-write"

if [ -x "$ROOT/output/host/bin/mksquashfs" ]; then
	MKSQ=$ROOT/output/host/bin/mksquashfs
else
	MKSQ=$(command -v mksquashfs)
fi

write_squashfs() {
	dest=$1
	tag=$2
	src=$work/tree-$tag
	rm -rf "$src"
	mkdir -p "$src/dir"
	printf '%s\n' "$tag" >"$src/dir/file"
	rm -f "$dest"
	"$MKSQ" "$src" "$dest" -comp zstd -all-root -noappend >/dev/null
}

cat >"$work/device.conf" <<'EOF'
ZLYME_DEVICE_ID=my355
ZLYME_DTB=rk3566-miyoo-flip.dtb
ZLYME_UPDATE_PREFIX=zlyme-my355
ZLYME_BOOT_DEVICE=tmpfs
ZLYME_STORAGE_DEVICE=tmpfs
ZLYME_BOOT_LABEL=ZLYMEBOOT
ZLYME_STORAGE_LABEL=ZLYME
EOF

cat >"$work/reboot" <<'EOF'
#!/bin/sh
# Stand in for reboot -f. Record the boot and staged root, then wait
# to be killed. Do not return into the updater's failure handler.
set -eu
snap=/storage/reboot-snapshot
rm -rf "$snap"
mkdir -p "$snap/boot"
cp -a /boot/. "$snap/boot/"
cp -a /storage/.update/pending "$snap/pending"
: > /storage/reboot-called
exec /opt/bin/sleep.real 300
EOF
chmod 0755 "$work/reboot"

cat >"$work/cp" <<'EOF'
#!/bin/sh
dest=
for arg in "$@"; do
	dest=$arg
done
if [ "${ZLYME_FAIL_COPY:-}" = kernel ]; then
	case "$dest" in
		*/Image.gz)
			: >"$dest"
			printf 'partial' >>"$dest"
			exit 1
			;;
	esac
fi
if [ "${ZLYME_FAIL_COPY:-}" = kill-kernel ]; then
	case "$dest" in
		*/Image.gz)
			: >"$dest"
			printf 'partial' >>"$dest"
			: > /storage/kernel-cut
			# Stay here so the updater cannot take its failure path.
			exec /opt/bin/sleep.real 30
			;;
	esac
fi
if [ "${ZLYME_FAIL_COPY:-}" = root ]; then
	case "$dest" in
		*/zlyme)
			rm -f "$dest"
			printf 'partial' >"$dest"
			exit 1
			;;
	esac
fi
exec /opt/bin/cp.real "$@"
EOF
chmod 0755 "$work/cp"

cat >"$work/mount" <<'EOF'
#!/bin/sh
# Same idea as test_boot_write_lock.sh: record the remount the boot
# helper asks for. This namespace cannot mount the host proc.
set -eu
opt=
path=
while [ "$#" -gt 0 ]; do
	case "$1" in
		-o) opt=$2; shift 2 ;;
		*) path=$1; shift ;;
	esac
done
case "$opt" in
	remount,rw) mode=rw ;;
	remount,ro) mode=ro ;;
	*) echo "unexpected mount: $*" >&2; exit 1 ;;
esac
printf 'tmpfs %s tmpfs %s,relatime 0 0\n' "$path" "$mode" > /proc/mounts
printf '%s %s\n' "$mode" "$path" >> /storage/mount.log
EOF
chmod 0755 "$work/mount"

cat >"$work/dd" <<'EOF'
#!/bin/sh
echo "$*" >> /storage/dd-called
exit 99
EOF
chmod 0755 "$work/dd"

write_squashfs "$work/old-root" old
write_squashfs "$work/new-root" new
python3 - "$work/fat-root" <<'PY'
import sys
open(sys.argv[1], "wb").write(b"\xa5" * (4 * 1024 * 1024))
PY
src=$work/tree-fat
rm -rf "$src"
mkdir -p "$src"
cp "$work/fat-root" "$src/payload"
# Uncompressed, non-sparse blocks stay larger than the 2 MiB boot tmpfs.
"$MKSQ" "$src" "$work/fat-sq" -no-sparse -noD -noF -all-root -noappend >/dev/null
fat_sz=$(wc -c <"$work/fat-sq")
[ "$fat_sz" -gt $((3 * 1024 * 1024)) ] || fail "fixture root compressed to $fat_sz"

bin=$work/binaries
mkdir -p "$bin"
printf 'new-kernel\n' >"$bin/Image.gz"
printf 'new-dtb\n' >"$bin/rk3566-miyoo-flip.dtb"
cp "$work/new-root" "$bin/zlyme"
printf 'idb\n' >"$bin/idbloader.img"
printf 'itb\n' >"$bin/u-boot.itb"
# A release has no ZLYME_DEV_VERSION. With that file the packer emits the
# development hook, which test_dev_ota.sh covers.
mkdir -p "$work/release/board"
cp -a "$ROOT/board/my355" "$work/release/board/"
cp "$ROOT/ZLYME_VERSION" "$work/release/"
ZLYME_IMAGE_DATE=2026-11-30 "$work/release/board/my355/make-update-tar.sh" "$bin" >"$work/pack.out"
packed=$(awk '/^make-update-tar: / && /\.tar$/ && !/\.sha256$/ { print $2; exit }' "$work/pack.out")
[ -s "$packed" ] || fail "current packer produced no archive"
python3 - "$packed" "$work/good.tar" <<'PY' || fail "could not normalize the candidate archive"
import tarfile, sys
source, dest = sys.argv[1:]
need = {
    "Image.gz",
    "rk3566-miyoo-flip.dtb",
    "zlyme",
    "idbloader.img",
    "u-boot.itb",
    "VERSION",
    "pre-update.sh",
    "post-update.sh",
    "extlinux/extlinux.conf",
}
with tarfile.open(source, "r") as incoming, tarfile.open(dest, "w") as outgoing:
    names = set(incoming.getnames())
    missing = sorted(need - names)
    if missing:
        raise SystemExit("missing " + " ".join(missing))
    for member in incoming.getmembers():
        member.uid = 0
        member.gid = 0
        member.uname = "root"
        member.gname = "root"
        payload = incoming.extractfile(member) if member.isfile() else None
        outgoing.addfile(member, payload)
PY

seed_storage() {
	store=$1
	rm -rf "$store"
	mkdir -p "$store/Roms" "$store/Bios" "$store/Saves" \
		"$store/.config/nextui/shared" \
		"$store/Tools/my355" \
		"$store/Recently Played/.media"
	printf 'rom\n' >"$store/Roms/game.rom"
	printf 'bios\n' >"$store/Bios/exec.bin"
	printf 'save\n' >"$store/Saves/slot"
	printf 'settings\n' >"$store/.config/nextui/shared/settings"
	printf 'personalized-art\n' >"$store/Recently Played/.media/bg.png"
	printf 'old-tool\n' >"$store/Tools/my355/Autocal.pak"
}

# Invalid archive: the 44.5 updater rejects it and leaves the live root.
host_store=$work/host-storage
mkdir -p "$host_store" "$work/host-boot"
printf 'live-root\n' >"$work/host-boot/zlyme"
mkdir -p "$work/nodtb"
printf 'kernel\n' >"$work/nodtb/Image.gz"
cp "$work/new-root" "$work/nodtb/zlyme"
tar -C "$work/nodtb" -cf "$work/nodtb.tar" Image.gz zlyme
set +e
ZLYME_UPDATE_TEST=1 \
ZLYME_DEVICE_CONF=$work/device.conf \
ZLYME_STORAGE=$host_store \
ZLYME_BOOT=$work/host-boot \
	"$work/zlyme-update-44.5" verify "$work/nodtb.tar" >"$work/verify.out" 2>"$work/verify.err"
rc=$?
set -e
[ "$rc" != 0 ] || fail "tar without a dtb was accepted"
grep -q 'tar has no dtb' "$work/verify.out" "$work/verify.err" || fail "missing dtb was not named"
printf 'live-root\n' | cmp - "$work/host-boot/zlyme" || fail "verify replaced the live root"
if [ -e "$host_store/.update/pending" ]; then
	fail "rejected tar was staged"
fi

# A listed root that is not a SquashFS is not published.
mkdir -p "$work/badroot"
printf 'kernel\n' >"$work/badroot/Image.gz"
printf 'dtb\n' >"$work/badroot/rk3566-miyoo-flip.dtb"
python3 -c 'open("'"$work/badroot/zlyme"'","wb").write(b"n"*128)'
printf 'ver\n20261130\n' >"$work/badroot/VERSION"
tar -C "$work/badroot" -cf "$work/bad.tar" Image.gz rk3566-miyoo-flip.dtb zlyme VERSION
rm -rf "$host_store/.update"
mkdir -p "$host_store/.update"
cp "$work/bad.tar" "$host_store/.update/zlyme-my355-bad.tar"
set +e
ZLYME_UPDATE_TEST=1 \
ZLYME_DEVICE_CONF=$work/device.conf \
ZLYME_STORAGE=$host_store \
ZLYME_BOOT=$work/host-boot \
	"$work/zlyme-update-44.5" boot-apply >"$work/bad.out" 2>"$work/bad.err"
rc=$?
set -e
[ "$rc" = 0 ] || fail "bad-root boot-apply rc $rc"
if [ -e "$host_store/.update/pending/zlyme" ]; then
	fail "bad root was published"
fi
printf 'live-root\n' | cmp - "$work/host-boot/zlyme" || fail "bad root replaced the live root"
grep -q 'not a squashfs' "$host_store/.update/apply.log" || fail "bad root was not classified"

cat >"$work/inside.sh" <<'EOF'
#!/bin/bash
set -euo pipefail
mode=${ZLYME_NS_MODE:?}
store=/storage
mkdir -p /boot /seed /opt/bin /tmp /run /etc /storage_root /boot_root
mount -t tmpfs -o size=2M tmpfs /boot
mount --bind /boot /boot_root
mount --bind /storage /storage_root
# A private mounts table. User namespaces cannot mount proc here, and
# the real one would expose the host sysrq trigger.
mount -t tmpfs tmpfs /proc
printf 'tmpfs /boot tmpfs ro,relatime 0 0\n' > /proc/mounts
export PATH="/opt/bin:/usr/bin:/bin"
export ZLYME_DEVICE_CONF=/etc/device.conf
export ZLYME_STORAGE=/storage
export ZLYME_BOOT=/boot
export ZLYME_UPDATE_TEST=1
export ZLYME_BOOT_WRITE_LOCK=/run/boot.lock
export ZLYME_BOOT_WRITE_POISON=/run/boot.poison
printf 'old-kernel\n' > /boot/Image.gz
cp /seed/old-root /boot/zlyme
cp /seed/old-root /boot/zlyme.live
if [ "$mode" = fit ]; then
	rm -rf "$store/.update"
	mkdir -p "$store/.update"
	cp /seed/fat.tar "$store/.update/zlyme-my355-fat.tar"
	printf '%s\n' "$store/.update/zlyme-my355-fat.tar" >"$store/.update/WANT"
	set +e
	/usr/sbin/zlyme-update boot-apply >"$store/fit.out" 2>"$store/fit.err"
	rc=$?
	set -e
	printf '%s\n' "$rc" >"$store/fit.rc"
	cp /boot/zlyme "$store/fit-root"
	cp /boot/Image.gz "$store/fit-kernel"
	exit 0
fi
rm -rf "$store/.update"
mkdir -p "$store/.update"
cp /seed/good.tar /tmp/good.tar
if [ "$mode" = kernel ]; then
	export ZLYME_FAIL_COPY=kernel
fi
if [ "$mode" = kill-kernel ]; then
	export ZLYME_FAIL_COPY=kill-kernel
fi
set -m
/usr/sbin/zlyme-update apply /tmp/good.tar >"$store/apply.out" 2>"$store/apply.err" &
pid=$!
i=0
while [ "$i" -lt 100 ]; do
	if [ -f "$store/reboot-called" ] || [ -f "$store/kernel-cut" ]; then
		break
	fi
	if ! kill -0 "$pid" 2>/dev/null; then
		break
	fi
	i=$((i + 1))
	/opt/bin/sleep.real 0.1
done
if [ -f "$store/kernel-cut" ]; then
	kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
	wait "$pid" 2>/dev/null || true
	printf 'killed\n' >"$store/apply.class"
elif [ -f "$store/reboot-called" ]; then
	kill -KILL -- "-$pid" 2>/dev/null || kill -KILL "$pid" 2>/dev/null || true
	wait "$pid" 2>/dev/null || true
	printf 'reboot\n' >"$store/apply.class"
else
	wait "$pid" 2>/dev/null || true
	printf 'returned\n' >"$store/apply.class"
fi
if [ "$mode" = success ]; then
	[ -f "$store/reboot-called" ] || exit 2
	cmp /seed/old-root "$store/reboot-snapshot/boot/zlyme"
	printf 'new-kernel\n' | cmp - "$store/reboot-snapshot/boot/Image.gz"
	cmp /seed/new-root "$store/reboot-snapshot/pending/zlyme"
	[ -s "$store/.update/bootloader/idbloader.img" ]
	[ -s "$store/.update/bootloader/u-boot.itb" ]
	# The kill can race the parent. Put the staged root back if needed.
	if [ ! -s "$store/.update/pending/zlyme" ]; then
		rm -rf "$store/.update/pending"
		cp -a "$store/reboot-snapshot/pending" "$store/.update/pending"
	fi
	cmp /seed/new-root "$store/.update/pending/zlyme"
	printf 'rom\n' | cmp - "$store/Roms/game.rom"
	set +e
	/bin/sh /commit-update >"$store/commit.out" 2>"$store/commit.err"
	crc=$?
	set -e
	printf '%s\n' "$crc" >"$store/commit.rc"
	cmp /seed/new-root /boot/zlyme
	[ ! -e "$store/.update/pending" ]
	grep -q 'pending=cleared' "$store/commit.out"
	cp /boot/zlyme "$store/committed-root"
	cp /boot/Image.gz "$store/committed-kernel"
	set +e
	/usr/sbin/zlyme-update uboot >"$store/uboot.out" 2>"$store/uboot.err"
	urc=$?
	set -e
	printf '%s\n' "$urc" >"$store/uboot.rc"
fi
if [ "$mode" = kernel ]; then
	[ ! -f "$store/reboot-called" ]
	printf 'returned\n' | cmp - "$store/apply.class"
	cmp /seed/old-root /boot/zlyme
	[ ! -e "$store/.update/pending/zlyme" ]
	printf 'partial' | cmp - /boot/Image.gz
	cp /boot/Image.gz "$store/torn-kernel"
	cp /boot/zlyme "$store/kernel-fail-root"
fi
if [ "$mode" = kill-kernel ]; then
	printf 'killed\n' | cmp - "$store/apply.class"
	[ ! -f "$store/reboot-called" ]
	cmp /seed/old-root /boot/zlyme
	printf 'partial' | cmp - /boot/Image.gz
	cmp /seed/new-root "$store/.update/pending/zlyme"
	[ -s "$store/.update/zlyme-my355-update.tar" ]
	[ ! -e "$store/.update/FAILED" ]
	cp /boot/Image.gz "$store/crash-kernel"
	cp /boot/zlyme "$store/crash-root"
fi
if [ "$mode" = root ]; then
	[ -f "$store/reboot-called" ] || exit 2
	if [ ! -s "$store/.update/pending/zlyme" ]; then
		rm -rf "$store/.update/pending"
		cp -a "$store/reboot-snapshot/pending" "$store/.update/pending"
	fi
	export ZLYME_FAIL_COPY=root
	set +e
	/bin/sh /commit-update >"$store/commit.out" 2>"$store/commit.err"
	crc=$?
	set -e
	printf '%s\n' "$crc" >"$store/commit.rc"
	cp /boot/zlyme "$store/torn-root" 2>/dev/null || : >"$store/torn-root"
fi
EOF
chmod 0755 "$work/inside.sh"

enter_ns() {
	mode=$1
	store=$2
	seed=$3
	root=$work/root-$mode
	rm -rf "$root"
	mkdir -p "$root/usr" "$root/bin" "$root/lib" "$root/opt/bin" "$root/etc" \
		"$root/storage" "$root/seed" "$root/tmp" "$root/proc" "$root/run" \
		"$root/boot" "$root/boot_root" "$root/storage_root" "$root/dev"
	if [ -d /lib64 ]; then
		mkdir -p "$root/lib64"
	fi
	cp "$work/inside.sh" "$root/inside.sh"
	chmod 0755 "$root/inside.sh"
	# shellcheck disable=SC2016
	unshare --user --map-root-user --mount bash -c '
		set -euo pipefail
		mount --make-rprivate /
		mount --bind /usr "$1/usr"
		mount --bind /bin "$1/bin"
		mount --bind /lib "$1/lib"
		if [ -d /lib64 ]; then
			mount --bind /lib64 "$1/lib64"
		fi
		mkdir -p "$1/private-sbin"
		cp "$2" "$1/private-sbin/zlyme-update"
		cp "$3" "$1/private-sbin/zlyme-boot-write"
		chmod 0755 "$1/private-sbin/zlyme-update" "$1/private-sbin/zlyme-boot-write"
		touch "$1/commit-update"
		mount --bind "$1/private-sbin" "$1/usr/sbin"
		mount --bind "$4" "$1/commit-update"
		cp /bin/cp "$1/opt/bin/cp.real"
		cp /bin/sleep "$1/opt/bin/sleep.real"
		cp "$5" "$1/opt/bin/reboot"
		cp "$6" "$1/opt/bin/cp"
		cp "$7" "$1/opt/bin/dd"
		cp "$8" "$1/etc/device.conf"
		cp "${12}" "$1/opt/bin/mount"
		chmod 0755 "$1/opt/bin/reboot" "$1/opt/bin/cp" "$1/opt/bin/dd" "$1/opt/bin/mount"
		export ZLYME_NS_MODE="$9"
		mount --bind "${10}" "$1/seed"
		mount --bind "${11}" "$1/storage"
		chroot "$1" /bin/bash /inside.sh
	' bash "$root" \
		"$work/zlyme-update-44.5" \
		"$work/zlyme-boot-write" \
		"$work/commit-update" \
		"$work/reboot" \
		"$work/cp" \
		"$work/dd" \
		"$work/device.conf" \
		"$mode" \
		"$seed" \
		"$store" \
		"$work/mount"
}

run_mode() {
	mode=$1
	store=$work/store-$mode
	seed=$work/seed-$mode
	rm -rf "$store" "$seed"
	seed_storage "$store"
	mkdir -p "$seed"
	cp "$work/old-root" "$seed/old-root"
	cp "$work/new-root" "$seed/new-root"
	cp "$work/good.tar" "$seed/good.tar"
	enter_ns "$mode" "$store" "$seed"
	printf '%s\n' "$store"
}

# Orderly apply, then the initramfs commit.
store=$(run_mode success)
cmp -s "$work/new-root" "$store/committed-root" || fail "commit did not install the staged root"
printf 'new-kernel\n' | cmp - "$store/committed-kernel" || fail "kernel was not the new Image.gz at commit"
grep -q 'pending=cleared' "$store/commit.out" || fail "pending survived the commit $(cat "$store/commit.out")"
[ "$(cat "$store/commit.rc")" = 0 ] || fail "orderly commit status $(cat "$store/commit.rc")"
printf 'rom\n' | cmp - "$store/Roms/game.rom" || fail "ROM changed"
printf 'bios\n' | cmp - "$store/Bios/exec.bin" || fail "BIOS changed"
printf 'save\n' | cmp - "$store/Saves/slot" || fail "save changed"
printf 'settings\n' | cmp - "$store/.config/nextui/shared/settings" || fail "settings changed"
printf 'personalized-art\n' | cmp - "$store/Recently Played/.media/bg.png" || fail "artwork changed"
if [ -e "$store/Tools/my355/Autocal.pak" ]; then
	fail "established Autocal removal did not run"
fi
[ ! -e "$store/dd-called" ] || fail "U-Boot dd ran: $(cat "$store/dd-called")"
grep -q 'refusing raw bootloader write' "$store/uboot.out" "$store/uboot.err" || fail "uboot was not refused $(cat "$store/uboot.out" "$store/uboot.err")"
[ "$(cat "$store/uboot.rc")" != 0 ] || fail "uboot command succeeded"
grep -q 'running pre-update.sh' "$store/apply.out" "$store/.update/apply.log" || fail "pre-update did not run"
grep -q 'installing kernel' "$store/.update/apply.log" || fail "kernel install was not logged"
grep -q 'running post-update.sh' "$store/commit.out" || fail "post-update did not run"
python3 - "$store/.update/apply.log" <<'PY' || fail "pre-update was not before the kernel copy"
import sys
text = open(sys.argv[1], encoding="utf-8", errors="replace").read()
pre = text.find("running pre-update.sh")
kern = text.find("installing kernel")
if pre < 0 or kern < 0 or pre > kern:
    raise SystemExit("order")
PY

# The kernel copy returns an error and this process does not reboot.
# The root file is still the old squashfs. Image.gz is a short file, so
# a later boot of this FAT cannot load a kernel.
store=$(run_mode kernel)
cmp -s "$work/old-root" "$store/kernel-fail-root" || fail "kernel failure replaced the live root"
printf 'partial' | cmp - "$store/torn-kernel" || fail "kernel failure did not leave the short Image.gz"
if [ -e "$store/.update/pending/zlyme" ]; then
	fail "kernel failure left a pending root"
fi
[ -f "$store/reboot-called" ] && fail "kernel failure rebooted"
[ ! -e "$store/dd-called" ] || fail "kernel failure wrote the bootloader"

# The copy returns an error after unlinking the old root and writing a
# short file. The staged squashfs stays. The live file is not a squashfs,
# so another boot cannot mount this root. The log is not that evidence.
store=$(run_mode root)
[ "$(cat "$store/commit.rc")" != 0 ] || fail "torn root copy returned success"
grep -q 'pending=kept' "$store/commit.out" || fail "torn root copy cleared pending $(cat "$store/commit.out")"
if grep -q 'keeping current zlyme' "$store/commit.out" "$ROOT/$INIT_PATH"; then
	fail "a failed copy claimed the current root was kept"
fi
printf 'partial' | cmp - "$store/torn-root" || fail "torn root was not the short file"
if cmp -s "$work/old-root" "$store/torn-root"; then
	fail "torn root copy left the old root"
fi
python3 - "$store/torn-root" <<'PY' || fail "torn root still looks like a squashfs"
import pathlib, sys
live = pathlib.Path(sys.argv[1]).read_bytes()
if live.startswith(b"hsqs"):
    raise SystemExit("squashfs")
PY
[ -s "$store/.update/pending/zlyme" ] || fail "torn root copy dropped the staged root"
cmp -s "$work/new-root" "$store/.update/pending/zlyme" || fail "staged root changed after the torn copy"
printf 'rom\n' | cmp - "$store/Roms/game.rom" || fail "torn root copy changed the ROM"

# The kernel copy is killed before the updater's failure handler. The
# old root and the staged root both remain. Image.gz is short, so a
# later boot still cannot load a kernel or reach the staged root.
store=$(run_mode kill-kernel)
cmp -s "$work/old-root" "$store/crash-root" || fail "killed kernel copy replaced the live root"
printf 'partial' | cmp - "$store/crash-kernel" || fail "killed kernel copy did not leave the short Image.gz"
cmp -s "$work/new-root" "$store/.update/pending/zlyme" || fail "killed kernel copy dropped the staged root"
[ -s "$store/.update/zlyme-my355-update.tar" ] || fail "killed kernel copy removed the queued tar"
[ ! -e "$store/.update/FAILED" ] || fail "killed kernel copy ran the failure handler"
[ ! -f "$store/reboot-called" ] || fail "killed kernel copy rebooted"

# The new root does not fit on the boot tmpfs. Nothing is published.
fit_store=$work/store-fit
fit_seed=$work/seed-fit
rm -rf "$fit_store" "$fit_seed"
seed_storage "$fit_store"
mkdir -p "$fit_seed/full"
printf 'new-kernel\n' >"$fit_seed/full/Image.gz"
printf 'dtb\n' >"$fit_seed/full/rk3566-miyoo-flip.dtb"
cp "$work/fat-sq" "$fit_seed/full/zlyme"
printf 'idb\n' >"$fit_seed/full/idbloader.img"
printf 'itb\n' >"$fit_seed/full/u-boot.itb"
printf 'ver\n20261130\n' >"$fit_seed/full/VERSION"
cp "$ROOT/board/my355/pre-update.sh" "$fit_seed/full/pre-update.sh"
cp "$ROOT/board/my355/post-update.sh" "$fit_seed/full/post-update.sh"
mkdir -p "$fit_seed/full/overlays" "$fit_seed/full/extlinux"
printf 'x\n' >"$fit_seed/full/overlays/x.dtbo"
printf 'm\n' >"$fit_seed/full/extlinux/extlinux.conf"
tar --owner=0 --group=0 -C "$fit_seed/full" -cf "$fit_seed/fat.tar" Image.gz rk3566-miyoo-flip.dtb zlyme \
	idbloader.img u-boot.itb overlays extlinux VERSION pre-update.sh post-update.sh
cp "$work/old-root" "$fit_seed/old-root"
enter_ns fit "$fit_store" "$fit_seed"
[ "$(cat "$fit_store/fit.rc")" = 0 ] || fail "oversized boot-apply rc $(cat "$fit_store/fit.rc")"
if [ -e "$fit_store/.update/pending/zlyme" ]; then
	fail "oversized root was published"
fi
grep -q 'does not fit' "$fit_store/fit.out" "$fit_store/fit.err" "$fit_store/.update/apply.log" || fail "oversized root was not classified $(cat "$fit_store/fit.out" "$fit_store/fit.err")"
cmp -s "$work/old-root" "$fit_store/fit-root" || fail "oversized root replaced the live root"
printf 'old-kernel\n' | cmp - "$fit_store/fit-kernel" || fail "oversized root replaced the kernel"
cmp -s "$work/old-root" "$fit_seed/old-root" || fail "fit fixture moved the seed root"

echo "ota-compat ok"
