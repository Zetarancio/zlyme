# shellcheck shell=sh
# Shared re-entry check for host radio tests. An environment marker
# alone is not isolation: the sandbox invariants have to be visible.
# This file is sourced. It expects ROOT to name the repository.

zlyme_radio_session_bus_visible() {
	_uid=$(id -u 2>/dev/null || true)
	if [ -n "$_uid" ] && [ -S "/run/user/$_uid/bus" ]; then
		return 0
	fi
	if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "${XDG_RUNTIME_DIR}/bus" ]; then
		return 0
	fi
	for _sock in /run/user/*/bus; do
		[ -S "$_sock" ] && return 0
	done
	return 1
}

zlyme_radio_home_credentials_visible() {
	if [ -n "${HOME:-}" ]; then
		[ -e "$HOME/.ssh" ] && return 0
		[ -e "$HOME/.gnupg" ] && return 0
	fi
	for _cred in /home/*/.ssh /home/*/.gnupg /root/.ssh /root/.gnupg; do
		[ -e "$_cred" ] && return 0
	done
	return 1
}

zlyme_radio_test_in_sandbox() {
	[ "${ZLYME_RADIO_TEST_ISOLATED:-}" = 1 ] || return 1
	[ -e /dev/rfkill ] && return 1
	[ -e /sys/class/rfkill ] && return 1
	[ -S /run/dbus/system_bus_socket ] && return 1
	zlyme_radio_session_bus_visible && return 1
	zlyme_radio_home_credentials_visible && return 1
	[ -e /usr/bin/python3 ] && return 1
	[ -e /usr/bin/sudo ] && return 1
	[ -x /usr/lib/bluetooth/bluetoothd ] && return 1
	[ -e /usr/bin/rfkill ] || return 1
	grep -q 'refusing host radio command' /usr/bin/rfkill 2>/dev/null || return 1
	[ -e /bin/rfkill ] || return 1
	grep -q 'refusing host radio command' /bin/rfkill 2>/dev/null || return 1
	[ -e /usr/sbin/rfkill ] || return 1
	grep -q 'refusing host radio command' /usr/sbin/rfkill 2>/dev/null || return 1
	if [ -r /proc/self/status ]; then
		bnd=$(awk '/^CapBnd:/ { print $2 }' /proc/self/status)
		[ "$bnd" = 0000000000000000 ] || return 1
	else
		return 1
	fi
	return 0
}

if ! zlyme_radio_test_in_sandbox; then
	if [ "${ZLYME_RADIO_TEST_REEXEC:-1}" != 1 ]; then
		printf '%s\n' "unsafe radio test invocation requires the isolated environment" >&2
		exit 1
	fi
	_zlyme_radio_env="$ROOT/scripts/tests/lib/radio-sandbox.sh"
	[ -x "$_zlyme_radio_env" ] || {
		printf '%s\n' "radio isolation wrapper is missing" >&2
		exit 1
	}
	case "$0" in
		/*) _zlyme_radio_self=$0 ;;
		*)
			_zlyme_radio_self=$(CDPATH='' cd -- "$(dirname "$0")" && pwd)/${0##*/}
			;;
	esac
	# The wrapper refuses to run without bubblewrap. For a suite that is a
	# missing prerequisite, and nothing has run yet.
	command -v bwrap >/dev/null 2>&1 || {
		printf '%s\n' "not run: bubblewrap" >&2
		exit 77
	}
	exec "$_zlyme_radio_env" "$_zlyme_radio_self" "$@"
fi
