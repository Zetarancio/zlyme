#!/bin/sh
# Host tests for native-session vs NextUI-session behavior in shared wrappers.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "native-session-wrappers: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/bin" "$work/markers"
printf 'name=nextui\n' > "$work/markers/nextui"
printf 'name=zlyme-ui\n' > "$work/markers/native"

cat > "$work/bin/show.elf" << EOF
#!/bin/sh
printf '%s\n' "\$1" >> "$work/show.log"
exit 0
EOF
chmod +x "$work/bin/show.elf"

# 1. portmaster-launch: native session must NOT call show.elf on failure.
if PATH="$work/bin:$PATH" \
	ZLYME_SESSION_FRONTEND=zlyme-ui \
	ZLYME_FRONTEND_MARKER="$work/markers/nextui" \
	ZLYME_PM_PREPARE="$work/missing-prepare" \
	sh "$ROOT/package/system/portmaster/portmaster-launch" >/dev/null 2>&1; then
	fail "portmaster-launch unexpectedly succeeded with missing prepare"
fi
[ ! -s "$work/show.log" ] || fail "native portmaster-launch invoked show.elf"

# NextUI session still uses show.elf when present.
if PATH="$work/bin:$PATH" \
	ZLYME_SESSION_FRONTEND=nextui.elf \
	ZLYME_FRONTEND_MARKER="$work/markers/nextui" \
	ZLYME_PM_PREPARE="$work/missing-prepare" \
	sh "$ROOT/package/system/portmaster/portmaster-launch" >/dev/null 2>&1; then
	fail "nextui portmaster-launch unexpectedly succeeded"
fi
grep -q 'PortMaster is not installed' "$work/show.log" || fail "NextUI portmaster-launch skipped show.elf"

# 2. USB Transfer.pak: ZLYME_SESSION_FRONTEND wins over static marker.
cat > "$work/bin/fake-usb-native" << EOF
#!/bin/sh
echo "native-usb" > "$work/usb.log"
exit 0
EOF
cat > "$work/bin/fake-presenter" << EOF
#!/bin/sh
echo "presenter-usb" > "$work/usb.log"
exit 1
EOF
cat > "$work/bin/fake-transfer" << 'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "$work/bin/fake-usb-native" "$work/bin/fake-presenter" "$work/bin/fake-transfer"

ZLYME_SESSION_FRONTEND=zlyme-ui \
	ZLYME_FRONTEND_MARKER="$work/markers/nextui" \
	ZLYME_USB_NATIVE_LAUNCH="$work/bin/fake-usb-native" \
	ZLYME_USB_PRESENTER="$work/bin/fake-presenter" \
	ZLYME_USB_TRANSFER="$work/bin/fake-transfer" \
	sh "$ROOT/package/system/nextui/paks/Tools/USB Transfer.pak/launch.sh"
grep -qx 'native-usb' "$work/usb.log" || fail "native USB Transfer did not launch native helper"

rm -f "$work/usb.log"
if ZLYME_SESSION_FRONTEND=nextui.elf \
	ZLYME_FRONTEND_MARKER="$work/markers/native" \
	ZLYME_USB_NATIVE_LAUNCH="$work/bin/fake-usb-native" \
	ZLYME_USB_PRESENTER="$work/bin/fake-presenter" \
	ZLYME_USB_TRANSFER="$work/bin/fake-transfer" \
	sh "$ROOT/package/system/nextui/paks/Tools/USB Transfer.pak/launch.sh"; then
	fail "NextUI USB Transfer with cancelled presenter should exit non-zero"
fi
grep -qx 'presenter-usb' "$work/usb.log" || fail "NextUI USB Transfer did not stay on minui-presenter"

# 3. Shared emulator launchers guard zlyme-bcsh against native sessions.
for f in \
	"$ROOT/package/system/zlyme-session/ra-run.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/DC.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/GC.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/NDS.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/PS2.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh" \
	"$ROOT/package/system/zlyme-emu-paks/paks/Emus/WII.pak/launch.sh"; do
	grep -q 'ZLYME_SESSION_FRONTEND.*!= zlyme-ui.*zlyme-bcsh' "$f" || fail "$f calls zlyme-bcsh without native guard"
done

echo "native-session-wrappers ok"
