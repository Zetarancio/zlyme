#!/bin/sh
# Hardware OSD publication is one replaced file, not a queue.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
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
echo "osd notify ok"
