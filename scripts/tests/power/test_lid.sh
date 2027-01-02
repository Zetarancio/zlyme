#!/bin/sh
# Lid, power key and screen ownership of zlyme-keylidmon.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# Lid and power events
(
fresh
keylid=$ROOT/package/system/zlyme-keylidmon/zlyme-keylidmon.c
policy=$ROOT/package/system/zlyme-keylidmon/lid_policy.h
testc=$ROOT/package/system/zlyme-keylidmon/lid_policy_test.c
suspend=$ROOT/package/system/zlyme-session/suspend

if grep -n 'wakealarm' "$keylid" "$suspend" "$policy"; then
	echo "suspend path touches the RTC wakealarm" >&2
	exit 1
fi
if grep -n 'do_lid_sleep\|FB_BLANK_POWERDOWN' "$keylid"; then
	echo "lid path still has the shallow sleep" >&2
	exit 1
fi
if grep -n 'kill(' "$keylid"; then
	echo "keylidmon terminates a process" >&2
	exit 1
fi
if ! grep -q 'zlyme_lid_observe(&lid_policy, hall_switch_closed' "$keylid"; then
	echo "owner sync does not reconcile the hall switch" >&2
	exit 1
fi

awk '
	/do_mem_sleep/ { fn = 1 }
	fn && /zlyme-governor idle/ && !idle { idle = NR }
	fn && /zlyme-radios pre/ && !pre { pre = NR }
	fn && /zlyme-suspend/ && !sus { sus = NR }
	fn && /zlyme-governor resume/ && !res { res = NR }
	fn && /zlyme-radios resume/ && !rad { rad = NR }
	END {
		if (!(idle && pre && sus && res && rad && idle < pre && pre < sus && sus < res && res < rad))
			exit 1
	}
' "$keylid"

cc=${CC:-gcc}
"$cc" -Wall -Wextra -Werror -I"$ROOT/package/system/zlyme-keylidmon" \
	-o "$work/lid_policy_test" "$testc"
"$work/lid_policy_test"
)

# Ownership transitions
(
fresh
src=$ROOT/package/system/zlyme-keylidmon
cc=${CC:-cc}
"$cc" -Wall -Wextra -Werror -I"$src" -o "$work/owner" "$src/keylid_owner_test.c"
"$work/owner" || fail "ownership transitions failed"
)

# Volume and brightness notices
(
fresh
cc -Wall -Wextra -Werror -I"$ROOT/package/system/zlyme-keylidmon" -o "$work/osd-bin" -x c - <<'EOF'
#include "osd_notify.h"
#include <stdio.h>
int main(void)
{
	if (zlyme_osd_publish("volume", "25", 25, "ok") != 0)
		return 1;
	if (zlyme_osd_publish("brightness", "4", 4, "ok") != 0)
		return 1;
	return 0;
}
EOF
ZLYME_OSD_FILE="$work/osd" "$work/osd-bin"
grep -qx 'kind=brightness' "$work/osd"
grep -qx 'value=4' "$work/osd"
grep -qx 'saved=4' "$work/osd"
grep -qx 'effective=unknown' "$work/osd"
grep -qx 'status=ok' "$work/osd"
grep -qx 'seq=2' "$work/osd"
test "$(grep -c '^seq=' "$work/osd")" = 1
ZLYME_OSD_FILE="$work/osd" "$work/osd-bin"
grep -qx 'seq=4' "$work/osd"
)

echo "$suite ok"
