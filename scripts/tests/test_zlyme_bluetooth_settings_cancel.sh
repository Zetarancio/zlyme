#!/bin/sh
# Cancel Bluetooth discovery through the same run_bounded command boundary Settings uses.
# Host compilation stays outside the radio sandbox. Isolated execution sees only
# the compiled fixture and its runtime libraries.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "bluetooth-settings-cancel: $*" >&2; exit 1; }

if [ "${ZLYME_RADIO_TEST_ISOLATED:-}" != 1 ]; then
	pkg-config --exists sdl3 || fail "host SDL 3 is required"
	host_bin=$(mktemp /tmp/zlyme-bt-cancel.XXXXXX)
	trap 'rm -f "$host_bin" "$host_bin.cpp"' EXIT
	cat >"$host_bin.cpp" <<'EOF'
#include "os_status.h"
#include <atomic>
#include <chrono>
#include <thread>
int main(int argc, char** argv) {
    if (argc < 2)
        return 2;
    std::atomic<bool> cancel{false};
    std::thread killer([&] {
        std::this_thread::sleep_for(std::chrono::milliseconds(800));
        cancel.store(true);
    });
    const char* args[] = {argv[1], "scan", nullptr};
    const auto result = zlyme::run_bounded(args, 24000, 4096, &cancel);
    killer.join();
    const char* off[] = {argv[1], "scan-off", nullptr};
    zlyme::run_bounded(off, 3000, 512, nullptr);
    return result.killed ? 0 : 1;
}
EOF
	c++ -std=c++17 -Wall -Wextra -Werror -I"$ROOT/package/system/zlyme-ui/src" \
		$(pkg-config --cflags sdl3) -o "$host_bin" "$host_bin.cpp" \
		"$ROOT/package/system/zlyme-ui/src/os_status.cpp" \
		"$ROOT/package/system/zlyme-ui/src/tool_parse.cpp" $(pkg-config --libs sdl3)
	ZLYME_RADIO_TEST_EXTRA_BIN=$host_bin \
		"$ROOT/scripts/tests/zlyme-radio-test-env.sh" "$0" "$@"
	exit $?
fi

# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
cancel=${ZLYME_RADIO_TEST_EXTRA_BIN:-/tmp/zlyme-radio-extra-bin}
[ -x "$cancel" ] || fail "compiled cancel fixture is missing"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/hci0" "$work/bin"
cat >"$work/bin/bluetoothctl" <<'EOF'
#!/bin/sh
case "$1" in
scan)
	printf '%s\n' "$2" >> "$ZLYME_BT_SCAN_LOG"
	if [ "$2" = on ]; then
		printf 'Discovery started\n'
		sleep 8
	fi
	exit 0
	;;
devices) printf 'Device 11:22:33:44:55:66 Headset\n'; exit 0 ;;
*) exit 1 ;;
esac
EOF
cat >"$work/bin/dbus-send" <<'EOF'
#!/bin/sh
printf 'variant boolean false\n'
EOF
chmod 0755 "$work/bin/bluetoothctl" "$work/bin/dbus-send"
: > "$work/scan.log"
PATH="$work/bin:$PATH" ZLYME_BT_HCI="$work/hci0" ZLYME_BT_CTL="$work/bin/bluetoothctl" \
	ZLYME_BT_DBUS="$work/bin/dbus-send" ZLYME_BT_SCAN_LOG="$work/scan.log" \
	ZLYME_BT_SCAN_PID="$work/scan.pid" \
	"$cancel" "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-bluetooth" ||
	fail "Settings command boundary did not kill the scan helper"
sleep 1
grep -qx off "$work/scan.log" || fail "cancelled Settings scan did not attempt scan off"
echo "bluetooth settings cancel ok"
