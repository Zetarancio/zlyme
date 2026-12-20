#!/bin/sh
# Volume and brightness helpers must not stall keylidmon without a bound.
# A sleeping helper, including a leftover child in the same group, is killed.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "keylid-bound: $*" >&2; exit 1; }
src=$ROOT/package/system/zlyme-keylidmon
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}

cat > "$work/ok" << 'EOF'
#!/bin/sh
printf '%s\n' 40
EOF
cat > "$work/stall" << EOF
#!/bin/sh
sleep 30 &
echo \$! > "$work/stall.child"
wait
printf '%s\n' 40
EOF
cat > "$work/closed" << 'EOF'
#!/bin/sh
exec 1>&-
exec sleep 0.3
EOF
chmod 0755 "$work/ok" "$work/stall" "$work/closed"

cat > "$work/bound_test.c" << 'EOF'
#include "bounded_cmd.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv)
{
	char buf[32];
	long start, elapsed;
	int status = 0;

	if (argc < 3)
		return 2;
	start = zlyme_mono_ms();
	if (strcmp(argv[1], "ok") == 0) {
		char *args[] = { argv[2], NULL };
		if (zlyme_run_bounded(args, 1500, buf, sizeof buf, &status) != 0)
			return 1;
		if (strncmp(buf, "40", 2) != 0)
			return 1;
		return 0;
	}
	if (strcmp(argv[1], "stall") == 0) {
		char *args[] = { argv[2], NULL };
		if (zlyme_run_bounded(args, 400, buf, sizeof buf, &status) == 0)
			return 1;
		elapsed = zlyme_mono_ms() - start;
		printf("stall_ms=%ld\n", elapsed);
		if (elapsed > 1200)
			return 1;
		return 0;
	}
	if (strcmp(argv[1], "closed") == 0) {
		char *args[] = { argv[2], NULL };
		const clock_t cpu = clock();
		if (zlyme_run_bounded(args, 1000, buf, sizeof buf, &status) != 0)
			return 1;
		elapsed = zlyme_mono_ms() - start;
		const long cpu_ms = (long)((clock() - cpu) * 1000 / CLOCKS_PER_SEC);
		printf("closed_stdout_ms=%ld cpu_ms=%ld\n", elapsed, cpu_ms);
		return elapsed >= 250 && cpu_ms < 90 ? 0 : 1;
	}
	return 2;
}
EOF

"$cc" -Wall -Wextra -Werror -I"$src" -o "$work/bound" "$work/bound_test.c"
"$work/bound" ok "$work/ok" || fail "a normal helper did not return its value"
"$work/bound" closed "$work/closed" || fail "closing stdout spun or returned before helper exit"

# The poll loop must resume after the bound. A 3 s stall is the old defect.
start=$(date +%s%3N)
"$work/bound" stall "$work/stall" || fail "a stalled helper was not bounded"
end=$(date +%s%3N)
elapsed=$((end - start))
[ "$elapsed" -lt 1500 ] || fail "stalled helper blocked for ${elapsed} ms"

if [ -f "$work/stall.child" ]; then
	child=$(cat "$work/stall.child")
	if [ -n "$child" ] && kill -0 "$child" 2>/dev/null; then
		fail "stalled helper left child $child running"
	fi
fi

# The native daemon object must use the bounded runner, not popen/system, for
# volume and brightness helpers. Suspend still uses system().
"$cc" -Wall -Wextra -Werror -I"$src" -I"$ROOT/package/system/zlyme-input" \
	-c -o "$work/native.o" "$src/zlyme-keylidmon.c"
if grep -a -F 'popen' "$work/native.o" >/dev/null; then
	fail "native keylidmon still names popen"
fi
echo "keylid bound ok"
