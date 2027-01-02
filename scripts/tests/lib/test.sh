# shellcheck shell=sh
# Sourced first by every shell suite. It sets ROOT, the repository, TESTS, this
# directory, and work, a scratch directory that is removed on exit.
#
# A suite that can reach a radio sets isolated=1 before it sources this file.
# It is then started again in the sandbox, or stops.
TESTS=$(CDPATH='' cd -- "$(dirname "$0")/.." && pwd)
ROOT=$(CDPATH='' cd -- "$TESTS/../.." && pwd)
suite=${0##*/}
suite=${suite#test_}
suite=${suite%.sh}

fail() {
	echo "$suite: $*" >&2
	exit 1
}

# Something this host does not have. The runner reports the suite as not run,
# which is not a pass.
missing() {
	echo "$suite: not run: $*" >&2
	exit 77
}

if [ "${isolated:-}" = 1 ]; then
	# shellcheck source=scripts/tests/lib/radio-isolation.sh
	. "$TESTS/lib/radio-isolation.sh"
fi

work=$(mktemp -d)
suite_work=$work
trap 'rm -rf "$suite_work"' EXIT
# A program under test, or one that is killed, leaves its own files here too.
export TMPDIR="$work"

# Waits until a file exists. A fixture that has to be ready says so with a file,
# and the suite does not guess a delay.
wait_for() {
	_wf_n=0
	while [ ! -e "$1" ]; do
		[ "$_wf_n" -lt 200 ] || fail "$2 is not ready after 10 s"
		sleep 0.05
		_wf_n=$((_wf_n + 1))
	done
}

# A copy of a target script with its fixed files under /tmp moved to the scratch
# directory, so that suites can run side by side. Prints the path of the copy.
scratch_copy() {
	mkdir -p "$suite_work/tmp" "$suite_work/scripts"
	sed "s#/tmp/#$suite_work/tmp/#g" "$1" > "$suite_work/scripts/${1##*/}"
	chmod 0755 "$suite_work/scripts/${1##*/}"
	printf '%s\n' "$suite_work/scripts/${1##*/}"
}

# A new scratch directory for the next contract of a suite. Call it first in a
# subshell, so that nothing the contract sets reaches the one after it.
fresh() {
	work=$(mktemp -d "$suite_work/case.XXXXXX")
}
