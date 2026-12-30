#!/bin/sh
# The time zone and the clock hardware.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# The zone file exists before the frontend and outside the background seed
(
fresh
S15="$ROOT/board/my355/fsoverlay/etc/init.d/S15bootpart"
awk '
	/^seed\(\)/ { in_seed = 1 }
	in_seed && /^}/ { in_seed = 0 }
	in_seed && /zlyme-timezone/ { print "timezone ensure is inside seed()" > "/dev/stderr"; bad = 1 }
	/^start\(\)/ { in_start = 1 }
	in_start && /^}/ { in_start = 0 }
	in_start && /zlyme-timezone ensure/ { seen_tz = 1 }
	in_start && seen_tz && /seed &/ { seen_bg = 1 }
	in_start && /seed &/ && !seen_tz { print "seed & is before timezone ensure" > "/dev/stderr"; bad = 1 }
	END {
		if (!seen_tz) { print "missing synchronous timezone ensure" > "/dev/stderr"; bad = 1 }
		if (!seen_bg) { print "background seed missing after timezone ensure" > "/dev/stderr"; bad = 1 }
		if (bad) exit 1
	}
' "$S15"
)

# zlyme-timezone
(
fresh
TZBIN="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-timezone"
zi=$work/zoneinfo
mkdir -p "$zi/Etc" "$zi/Europe"
printf 'TZifUTC' > "$zi/UTC"
printf 'TZifROME' > "$zi/Europe/Rome"
file=$work/localtime

ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" ensure
cmp "$file" "$zi/UTC"

printf 'TZifKEEP' > "$file"
ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" ensure
cmp "$file" "$file"
printf 'TZifKEEP' > "$work/expect-keep"
cmp "$file" "$work/expect-keep"

printf 'bad' > "$file"
ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" ensure
cmp "$file" "$zi/UTC"

: > "$file"
ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" ensure
cmp "$file" "$zi/UTC"

ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" apply Europe/Rome
cmp "$file" "$zi/Europe/Rome"
printf 'Europe/Rome\n' > "$work/expect-name"
cmp "$file.zone" "$work/expect-name"

printf 'not-a-zone\n' > "$file.zone"
printf 'bad' > "$file"
ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" ensure
cmp "$file" "$zi/UTC"
if [ -e "$file.zone" ]; then
	echo "corrupt zone kept a name" >&2
	exit 1
fi

ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" apply Europe/Rome
printf 'TZifKEEP' > "$file"
printf 'Europe/Rome\n' > "$file.zone"
ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" ensure
cmp "$file.zone" "$work/expect-name"

if ZLYME_ZONEINFO=$zi ZLYME_TZ_FILE=$file "$TZBIN" apply '../etc/passwd'; then
	echo "path escape was accepted" >&2
	exit 1
fi
cmp "$file" "$work/expect-keep"
)

# The RTC keeps UTC
(
fresh
ntp=$ROOT/board/my355/fsoverlay/etc/init.d/S49ntp
grep -q 'hwclock -u -w' "$ntp"
if grep -E 'hwclock (-w|--systohc)( |$)' "$ntp" | grep -v -- '-u'; then
	echo "S49ntp writes the RTC without -u" >&2
	exit 1
fi
grep -q 'date -u -s' "$ntp"
if find "$ROOT/board/my355/fsoverlay" -type f -print0 |
	xargs -0 grep -n hwclock | grep -v S49ntp; then
	echo "another rootfs script writes the RTC" >&2
	exit 1
fi
)

echo "$suite ok"
