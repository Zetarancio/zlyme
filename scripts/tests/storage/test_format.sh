#!/bin/sh
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-storage-format"
export ZLYME_FMT_MOUNTS="$work/mounts"
export ZLYME_MOUNTS_LIB="$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh"
export ZLYME_FMT_BLKID="$work/blkid"
export ZLYME_FMT_BLOCKS="$work/blocks"
export ZLYME_FMT_LOG="$work/log"
cat > "$work/mounts" <<'EOF'
/dev/mmcblk0p2 / ext4 rw 0 0
/dev/mmcblk0p1 /boot vfat ro 0 0
/dev/mmcblk0p3 /storage exfat rw 0 0
/dev/mmcblk1p1 /mnt/sd2 exfat rw 0 0
EOF
cat > "$work/blkid" <<'EOF'
/dev/mmcblk0p1 parent=mmcblk0 LABEL=ZLYMEBOOT TYPE=vfat
/dev/mmcblk0p2 parent=mmcblk0 LABEL= TYPE=ext4
/dev/mmcblk0p3 parent=mmcblk0 LABEL=ZLYME TYPE=exfat
/dev/mmcblk0 parent=mmcblk0 LABEL= TYPE=
/dev/mmcblk1p1 parent=mmcblk1 LABEL=GAMES TYPE=exfat
/dev/mmcblk1 parent=mmcblk1 LABEL= TYPE=
/dev/sda1 parent=sda LABEL=USB TYPE=exfat
/dev/sda parent=sda LABEL= TYPE=
/dev/sdb1 parent=sdb LABEL=ZLYME TYPE=ext4
EOF
cat > "$work/blocks" <<'EOF'
/dev/mmcblk0
/dev/mmcblk0p1
/dev/mmcblk0p2
/dev/mmcblk0p3
/dev/mmcblk1
/dev/mmcblk1p1
/dev/sda
/dev/sda1
/dev/sdb1
/dev/sdz9
EOF
list=$("$BIN" list)
printf '%s\n' "$list" | grep -q '/dev/mmcblk1p1'
printf '%s\n' "$list" | grep -q '/dev/sda1'
if printf '%s\n' "$list" | grep -q '/dev/mmcblk0'; then
	echo "OS disk was listed" >&2
	exit 1
fi
if printf '%s\n' "$list" | grep -q '/dev/sdb1'; then
	echo "ZLYME label was listed" >&2
	exit 1
fi
for bad in /dev/mmcblk0 /dev/mmcblk0p1 /dev/mmcblk0p2 /dev/mmcblk0p3 /dev/mmcblk1 /dev/sda /dev/sdb1 /dev/sdz9 /tmp/not-a-disk; do
	if "$BIN" format "$bad" exfat ZLYME-LIB; then
		echo "accepted $bad" >&2
		exit 1
	fi
done
: > "$work/log"
"$BIN" format /dev/mmcblk1p1 exfat ZLYME-LIB
grep -q '^UMOUNT /mnt/sd2$' "$work/log"
grep -q '^MKFS exfat ZLYME-LIB /dev/mmcblk1p1$' "$work/log"
grep -q '^RESCAN /dev/mmcblk1p1$' "$work/log"
: > "$work/log"
export ZLYME_FMT_UMOUNT_FAIL=1
if "$BIN" format /dev/mmcblk1p1 exfat; then
	echo "busy unmount formatted" >&2
	exit 1
fi
if grep -q '^MKFS ' "$work/log"; then
	echo "mkfs ran after a failed unmount" >&2
	exit 1
fi
unset ZLYME_FMT_UMOUNT_FAIL
# Unmounted USB: no umount line, mkfs still runs.
grep -v mmcblk1p1 "$work/mounts" > "$work/mounts2"
export ZLYME_FMT_MOUNTS="$work/mounts2"
: > "$work/log"
export ZLYME_FMT_MKFS_FAIL=1
if "$BIN" format /dev/sda1 ext4; then
	echo "mkfs failure reported success" >&2
	exit 1
fi
grep -q '^RESCAN /dev/sda1$' "$work/log" || { echo "a failed format did not publish the libraries again" >&2; exit 1; }
unset ZLYME_FMT_MKFS_FAIL
# The question named one card. Another card on the same path is not erased.
export ZLYME_FMT_MOUNTS="$work/mounts"
export ZLYME_FMT_IDS="$work/ids"
printf '/dev/mmcblk1p1 7-1000\n' > "$work/ids"
"$BIN" list | grep -q "^/dev/mmcblk1p1	GAMES	7-1000\$" || { echo "the list does not name the medium" >&2; exit 1; }
printf '/dev/mmcblk1p1 9-1000\n' > "$work/ids"
: > "$work/log"
if "$BIN" format /dev/mmcblk1p1 exfat ZLYME-LIB 7-1000 2>/dev/null; then
	echo "a different card was formatted" >&2
	exit 1
fi
[ ! -s "$work/log" ] || { echo "a different card was touched" >&2; exit 1; }
"$BIN" format /dev/mmcblk1p1 exfat ZLYME-LIB 9-1000
grep -q '^MKFS exfat ZLYME-LIB /dev/mmcblk1p1$' "$work/log"
# The card is changed while the unmount waits: the second look at the medium
# finds another one.
mkdir -p "$work/swap"
cat > "$work/swap/awk" << EOF
#!/bin/sh
for last; do :; done
if [ "\$last" = "$work/ids" ]; then
	echo look >> "$work/looks"
	[ "\$(wc -l < "$work/looks")" -lt 2 ] || echo '/dev/mmcblk1p1 11-1000' > "$work/ids"
fi
exec $(command -v awk) "\$@"
EOF
chmod 0755 "$work/swap/awk"
: > "$work/log"
if PATH="$work/swap:$PATH" "$BIN" format /dev/mmcblk1p1 exfat ZLYME-LIB 9-1000 2>/dev/null; then
	fail "a card that was put in during the unmount was formatted"
fi
grep -q '^UMOUNT ' "$work/log" || fail "the card did not change during the unmount"
if grep -q '^MKFS ' "$work/log"; then
	fail "a card that was put in during the unmount was formatted"
fi
grep -q '^RESCAN /dev/mmcblk1p1$' "$work/log" || fail "the new card was not mounted again"
unset ZLYME_FMT_IDS
# The system can run from a card or a stick that has a removable name.
cp "$work/mounts" "$work/mounts.internal"
printf '/dev/sda1 /storage exfat rw 0 0\n' > "$work/mounts"
cp "$work/blkid" "$work/blkid.plain"
printf '/dev/mmcblk1p1 parent=sda LABEL=GAMES TYPE=exfat\n' > "$work/blkid"
: > "$work/log"
for os in /dev/sda1 /dev/mmcblk1p1; do
	if "$BIN" format "$os" exfat ZLYME-LIB 2>"$work/os.err"; then
		fail "the system's own disk was formatted as $os"
	fi
	grep -q 'OS disk' "$work/os.err" || fail "$os was refused for another reason: $(cat "$work/os.err")"
done
[ ! -s "$work/log" ] || fail "the system's own disk was touched"
mv "$work/mounts.internal" "$work/mounts"
mv "$work/blkid.plain" "$work/blkid"
printf '/dev/sda1 /mnt/media/My\\040Disk exfat rw 0 0\n' >> "$work/mounts"
: > "$work/log"
"$BIN" format /dev/sda1 exfat
grep -q '^UMOUNT /mnt/media/My Disk$' "$work/log" || { echo "a label with a space was not unmounted" >&2; exit 1; }
# The kernel's sequence number names the medium, also on a card without a
# partition table.
export ZLYME_FMT_SYS="$work/sys"
mkdir -p "$work/sys/mmcblk1/mmcblk1p1" "$work/sys/mmcblk1p1" "$work/sys/sda" "$work/sys/sda1"
echo 7 > "$work/sys/mmcblk1/diskseq"
echo 5000 > "$work/sys/mmcblk1/size"
echo 4000 > "$work/sys/mmcblk1p1/size"
"$BIN" list | grep -q "^/dev/mmcblk1p1	GAMES	7-4000\$" || { echo "a partition has no medium id" >&2; exit 1; }
sed -i '/mmcblk1p1/d' "$work/blocks" "$work/mounts"
"$BIN" list | grep -q "^/dev/mmcblk1	mmcblk1	7-5000\$" || { echo "a card without partitions has no medium id" >&2; exit 1; }
: > "$work/log"
"$BIN" format /dev/mmcblk1 exfat ZLYME-LIB 7-5000
grep -q '^MKFS exfat ZLYME-LIB /dev/mmcblk1$' "$work/log"
echo "storage format ok"
