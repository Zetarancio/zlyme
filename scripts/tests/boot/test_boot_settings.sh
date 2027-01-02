#!/bin/sh
# Settings that need a restart: the snapshot that notices a change, and the
# overlay line in the boot configuration.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# A changed boot setting is dirty until the next snapshot
(
fresh
BIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bootcfg"
export ZLYME_CFG="$work/config"
mkdir -p "$ZLYME_CFG/zlyme"
snap=$work/snap

"$BIN" capture "$snap"
grep -qx 'gpu=libmali' "$snap"
grep -qx 'undervolt=off' "$snap"
grep -qx 'otg=on' "$snap"
grep -qx 'hdmi=on' "$snap"
grep -qx 'sd2=on' "$snap"
if grep -q ab_swap "$snap"; then
	echo "ab_swap is not a boot setting" >&2
	exit 1
fi
if "$BIN" dirty "$snap"; then
	echo "fresh snapshot was dirty" >&2
	exit 1
fi

printf '%s\n' off > "$ZLYME_CFG/zlyme/hdmi"
printf '%s\n' on > "$ZLYME_CFG/zlyme/hdmi"
if "$BIN" dirty "$snap"; then
	echo "hdmi toggled back to on was dirty" >&2
	exit 1
fi

printf '%s\n' off > "$ZLYME_CFG/zlyme/hdmi"
"$BIN" dirty "$snap"
printf '%s\n' l1 > "$ZLYME_CFG/zlyme/undervolt"
"$BIN" capture "$snap"
if "$BIN" dirty "$snap"; then
	echo "captured undervolt was still dirty" >&2
	exit 1
fi
rm -f "$ZLYME_CFG/zlyme/undervolt"
"$BIN" dirty "$snap"
)

# zlyme-ctl apply-overlays writes the boot configuration
(
fresh
CTL="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ctl"

export ZLYME_CONF="$ROOT/board/my355/fsoverlay/etc/zlyme.conf"
export ZLYME_STORAGE="$work/storage"
export ZLYME_EXTLINUX="$work/extlinux.conf"
export ZLYME_BOOT_WRITE="$work/boot-write"
mkdir -p "$ZLYME_STORAGE/.config/zlyme" "$work/bin"
printf '%s\n' off > "$ZLYME_STORAGE/.config/zlyme/undervolt"
printf '%s\n' on > "$ZLYME_STORAGE/.config/zlyme/otg"
printf '%s\n' on > "$ZLYME_STORAGE/.config/zlyme/hdmi"
printf '%s\n' on > "$ZLYME_STORAGE/.config/zlyme/sd2"

cat > "$work/extlinux.conf" << 'EOF'
LABEL zlyme
    KERNEL /Image
    FDT /rk3566-miyoo-flip.dtb
    APPEND earlycon quiet
EOF

cat > "$work/boot-write" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/boot-write.log"
case "\$*" in
	/boot/*|*' /boot/'*)
		echo "fixture refused a /boot write" >&2
		exit 1
		;;
esac
if [ -f "$work/boot-write.fail" ]; then
	exit 1
fi
if [ -f "$work/boot-write.noop" ]; then
	exit 0
fi
[ "\$1" = cp ] && [ "\$2" = -f ] || exit 1
cp -f "\$3" "\$4"
EOF
chmod 0755 "$work/boot-write"
: > "$work/boot-write.log"

run_apply() {
	"$CTL" apply-overlays
}

# Missing configuration fails.
rm -f "$ZLYME_EXTLINUX"
if run_apply; then
	fail "missing boot configuration was reported as success"
fi
[ ! -s "$work/boot-write.log" ] || fail "missing configuration still invoked boot-write"

# Restore a readable configuration.
cat > "$work/extlinux.conf" << 'EOF'
LABEL zlyme
    KERNEL /Image
    FDT /rk3566-miyoo-flip.dtb
    APPEND earlycon quiet
EOF

# Failed temporary-file creation fails.
: > "$work/notdir"
if TMPDIR="$work/notdir" run_apply; then
	fail "failed temporary-file creation was reported as success"
fi
[ ! -s "$work/boot-write.log" ] || fail "failed temporary-file creation still invoked boot-write"

# Missing boot-write fails when a write is required.
printf '%s\n' off > "$ZLYME_STORAGE/.config/zlyme/hdmi"
if ZLYME_BOOT_WRITE="$work/missing-boot-write" run_apply; then
	fail "missing boot-write was reported as success"
fi
grep -q FDTOVERLAYS "$work/extlinux.conf" && fail "missing boot-write changed the configuration"

# Combined composition writes every disable overlay and the undervolt level.
printf '%s\n' l2 > "$ZLYME_STORAGE/.config/zlyme/undervolt"
printf '%s\n' off > "$ZLYME_STORAGE/.config/zlyme/otg"
printf '%s\n' off > "$ZLYME_STORAGE/.config/zlyme/hdmi"
printf '%s\n' off > "$ZLYME_STORAGE/.config/zlyme/sd2"
: > "$work/boot-write.log"
run_apply || fail "combined overlay composition failed"
grep -q 'FDTOVERLAYS /overlays/rk3566-undervolt-cpu-l2.dtbo /overlays/rk3566-disable-otg.dtbo /overlays/rk3566-disable-hdmi.dtbo /overlays/rk3566-disable-sd2.dtbo' \
	"$work/extlinux.conf" || fail "combined FDTOVERLAYS line was not composed"
[ "$(grep -c 'cp -f' "$work/boot-write.log")" -eq 1 ] || fail "combined composition did not publish once"

# A readable but malformed configuration without FDT cannot prepare overlays.
cp "$work/extlinux.conf" "$work/extlinux.good"
printf '%s\n' 'LABEL zlyme' '    KERNEL /Image' > "$work/extlinux.conf"
: > "$work/boot-write.log"
if run_apply; then
	fail "configuration without FDT was reported as prepared"
fi
[ ! -s "$work/boot-write.log" ] || fail "malformed configuration invoked boot-write"
cp "$work/extlinux.good" "$work/extlinux.conf"

# An already matching configuration does not write again.
: > "$work/boot-write.log"
run_apply || fail "matching configuration was reported as failure"
[ ! -s "$work/boot-write.log" ] || fail "matching configuration caused an unnecessary write"

# Failed publication stays failed. A later retry can publish.
printf '%s\n' l1 > "$ZLYME_STORAGE/.config/zlyme/undervolt"
: > "$work/boot-write.fail"
: > "$work/boot-write.log"
if run_apply; then
	fail "failed boot-write was reported as success"
fi
grep -q 'rk3566-undervolt-cpu-l2.dtbo' "$work/extlinux.conf" ||
	fail "failed publication lost the previous configuration"
rm -f "$work/boot-write.fail"
: > "$work/boot-write.log"
run_apply || fail "retry after failed preparation did not publish"
grep -q 'rk3566-undervolt-cpu-l1.dtbo' "$work/extlinux.conf" ||
	fail "retry did not publish the saved undervolt level"
[ "$(grep -c 'cp -f' "$work/boot-write.log")" -eq 1 ] || fail "retry did not publish once"

# A writer exit of zero is not proof that the requested bytes were published.
cp "$work/extlinux.conf" "$work/extlinux.previous"
printf '%s\n' off > "$ZLYME_STORAGE/.config/zlyme/undervolt"
: > "$work/boot-write.noop"
if run_apply; then
	fail "a successful writer exit without publication was reported as prepared"
fi
cmp -s "$work/extlinux.conf" "$work/extlinux.previous" || fail "no-op writer changed configuration"
rm -f "$work/boot-write.noop"
run_apply || fail "retry to remove the undervolt overlay failed"
if grep -q 'rk3566-undervolt-cpu-' "$work/extlinux.conf"; then
	fail "clearing undervolt left its overlay in the boot configuration"
fi
)

echo "$suite ok"
