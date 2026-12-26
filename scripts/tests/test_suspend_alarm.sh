#!/bin/sh
# Suspend preserves an externally configured RTC alarm because the
# production helper never touches the RTC alarm interface.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
helper=$ROOT/package/system/zlyme-session/suspend

check_helper() {
	file=$1
	if grep -q wakealarm "$file"; then
		echo "suspend helper references wakealarm: $file" >&2
		return 1
	fi
	if grep -q '/sys/class/rtc/rtc0' "$file"; then
		echo "suspend helper has rtc0 policy: $file" >&2
		return 1
	fi
	if grep -E 'echo[[:space:]]+\+[0-9]+' "$file" >/dev/null; then
		echo "suspend helper programs a relative RTC alarm: $file" >&2
		return 1
	fi
	if grep -q 86400 "$file"; then
		echo "suspend helper still mentions the 24-hour test alarm: $file" >&2
		return 1
	fi
	awk '
		/^[ \t]*sync[ \t]*$/ && !sync_line { sync_line = NR }
		/echo mem >/ && !mem_line { mem_line = NR }
		/^[ \t]*exit[ \t]+0[ \t]*$/ { forced = 1 }
		END {
			if (forced || !sync_line || !mem_line || !(sync_line < mem_line)) exit 1
		}
	' "$file"
}

check_helper "$helper"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cat > "$work/clear.sh" <<'EOF'
#!/bin/sh
echo 0 > /sys/class/rtc/rtc0/wakealarm
sync
echo mem > /sys/power/state
EOF
if check_helper "$work/clear.sh"; then
	echo "a helper that clears wakealarm was accepted" >&2
	exit 1
fi

cat > "$work/arm.sh" <<'EOF'
#!/bin/sh
echo +86400 > /sys/class/rtc/rtc0/wakealarm
sync
echo mem > /sys/power/state
EOF
if check_helper "$work/arm.sh"; then
	echo "a helper that arms a relative alarm was accepted" >&2
	exit 1
fi

# One production write, and no environment override. The fixture is a
# copy with that one destination replaced. The real helper is not run.
if grep -q 'ZLYME_SUSPEND_STATE' "$helper"; then
	echo "suspend helper still has a path override" >&2
	exit 1
fi
writes=$(grep -c 'echo mem > /sys/power/state' "$helper" || true)
if [ "$writes" != 1 ]; then
	echo "suspend helper does not have one fixed mem write ($writes)" >&2
	exit 1
fi
fixture=$work/suspend
sed 's#^echo mem > /sys/power/state$#echo mem > "$ZLYME_SUSPEND_FIXTURE"#' \
	"$helper" > "$fixture"
chmod 0755 "$fixture"
if grep -q '/sys/power/state' "$fixture"; then
	echo "suspend fixture can still reach the real power state" >&2
	exit 1
fi
if ! grep -qx 'echo mem > "$ZLYME_SUSPEND_FIXTURE"' "$fixture"; then
	echo "suspend fixture did not keep the production write" >&2
	exit 1
fi
ok=$work/state
ZLYME_SUSPEND_FIXTURE=$ok "$fixture"
[ "$(cat "$ok")" = mem ] || {
	echo "successful suspend write was not mem" >&2
	exit 1
}
if ZLYME_SUSPEND_FIXTURE=$work/missing/state "$fixture"; then
	echo "a failed suspend write returned success" >&2
	exit 1
fi

echo "suspend alarm ok"
