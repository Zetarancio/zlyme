#!/bin/sh
# Settings work the session runs after the shell has exited.
# shellcheck disable=SC1007,SC2034
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "frontend-task: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"
eval "$(sed -n '/^frontend_task() {/,/^}/p' "$ROOT/package/system/zlyme-session/native-launch.sh")"
eval "$(sed -n '/^write_ui_error() {/,/^}/p' "$ROOT/package/system/zlyme-session/zlyme-session")"
for tool in zlyme-config-backup zlyme-reset; do
	printf '#!/bin/sh\nprintf "%%s %%s\\n" %s "$*" >> "%s/calls"\n[ ! -e "%s/fail" ]\n' "$tool" "$work" "$work" > "$work/bin/$tool"
done
chmod +x "$work/bin"/*
ZLYME_FRONTEND_TASK=$work/task
ZLYME_REBOOT_FLAG=$work/reboot
ZLYME_TASK_BIN=$work/bin
ZLYME_UI_ERROR=$work/run/ui-error
SESSION_LOG=$work/log

# task, command, reboot asked for, record on success, record on failure
check() {
	for result in ok bad; do
		rm -rf "$work/calls" "$work/reboot" "$work/run" "$work/fail"
		[ "$result" = ok ] || : > "$work/fail"
		printf '%s\n' "$1" > "$work/task"
		frontend_task || fail "$1 was not run"
		[ "$(cat "$work/calls")" = "$2" ] || fail "$1 ran $(cat "$work/calls")"
		[ ! -e "$work/task" ] || fail "$1 would run again"
		want=$4
		[ "$result" = ok ] || want=$5
		if [ -n "$want" ]; then
			grep -qx "kind=$want" "$work/run/ui-error" || fail "$1 $result did not report $want"
		else
			[ ! -e "$work/run/ui-error" ] || fail "$1 $result reported an error"
		fi
		if [ "$result" = ok ] && [ "$3" = yes ]; then
			[ -e "$work/reboot" ] || fail "$1 did not ask for a restart"
		else
			[ ! -e "$work/reboot" ] || fail "$1 $result asked for a restart"
		fi
	done
}
check restore 'zlyme-config-backup commit-restore' yes '' restore-failed
check reset 'zlyme-reset settings' no reset-done reset-failed
check factory 'zlyme-reset factory' yes '' reset-failed

rm -f "$work/calls"
if frontend_task; then
	fail "a normal exit ran a task"
fi
printf 'poweroff\n' > "$work/task"
if frontend_task || [ -e "$work/task" ]; then
	fail "an unknown task was accepted or kept"
fi
printf 'factory\n' > "$work/real"
ln -s "$work/real" "$work/task"
if frontend_task; then
	fail "a linked task was accepted"
fi
[ ! -e "$work/calls" ] || fail "a refused task ran a command"
echo "frontend task ok"
