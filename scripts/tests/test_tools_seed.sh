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

# Native Tools errors use the session record. NextUI still toasts.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/bin" "$work/marker"
printf 'name=zlyme-ui\n' > "$work/marker/frontend"
cat > "$work/bin/show.elf" <<'EOF'
#!/bin/sh
printf 'show\n' > "$SHOW_CALLED"
EOF
chmod +x "$work/bin/show.elf"
# PortMaster reports a missing binary through msg().
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-native ZLYME_FRONTEND_MARKER=$work/marker/frontend \
	"$ROOT/package/system/nextui/paks/Tools/PortMaster.pak/launch.sh" >/dev/null 2>&1 || rc=$?
[ "$rc" -ne 0 ] || fail "PortMaster continued without its binary"
[ ! -e "$work/show-native" ] || fail "native PortMaster called show.elf"
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-nextui ZLYME_FRONTEND_MARKER=$work/marker/missing \
	"$ROOT/package/system/nextui/paks/Tools/PortMaster.pak/launch.sh" >/dev/null 2>&1 || rc=$?
[ "$rc" -ne 0 ] || fail "PortMaster continued without its binary on NextUI"
[ -e "$work/show-nextui" ] || fail "NextUI PortMaster skipped show.elf"
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-override-nextui \
	ZLYME_SESSION_FRONTEND=nextui.elf ZLYME_FRONTEND_MARKER=$work/marker/frontend \
	"$ROOT/package/system/nextui/paks/Tools/PortMaster.pak/launch.sh" >/dev/null 2>&1 || rc=$?
[ -e "$work/show-override-nextui" ] || fail "NextUI override on a native marker skipped show.elf"
rc=0
PATH="$work/bin:$PATH" SHOW_CALLED=$work/show-override-native \
	ZLYME_SESSION_FRONTEND=zlyme-ui ZLYME_FRONTEND_MARKER=$work/marker/missing \
	"$ROOT/package/system/nextui/paks/Tools/PortMaster.pak/launch.sh" >/dev/null 2>&1 || rc=$?
[ ! -e "$work/show-override-native" ] || fail "native override on a product marker called show.elf"
echo "tools seed ok"
