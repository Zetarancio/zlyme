#!/bin/bash
# Harmless isolation probes for the radio-test sandbox.
# These checks inspect namespaces, mounts, capabilities, devices, sockets,
# environment, descriptors, and path substitution. They do not block a
# radio, load a module, or change host networking.
# Bash, because dash keeps its script open on an ordinary descriptor.
# CI: no. Hosted runners refuse the user namespace of the radio sandbox.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

# Host-side checks run before re-entry. They use synthetic commands only.
if [ "${ZLYME_RADIO_TEST_ISOLATED:-}" != 1 ] || [ -e /dev/rfkill ]; then
	# A missing bubblewrap binary must fail closed.
	if ZLYME_RADIO_TEST_BWRAP=/no/such/zlyme-bwrap \
		"$ROOT/scripts/tests/lib/radio-sandbox.sh" /usr/bin/true \
		>"$work/missing-bwrap.out" 2>&1; then
		fail "missing bwrap did not fail closed"
	fi
	grep -q 'bwrap is required and was not found' "$work/missing-bwrap.out" || \
		fail "missing bwrap did not report the fail-closed error"

	# An environment marker alone must not skip the sandbox.
	marker_out=$(ZLYME_RADIO_TEST_ISOLATED=1 \
		"$ROOT/scripts/tests/lib/radio-marker-probe.sh") || \
		fail "marker-only re-entry failed"
	printf '%s\n' "$marker_out" | grep -q 'marker-bypass host_rfkill=no python3=no' || \
		fail "environment marker skipped the sandbox"

	# Open a harmless host descriptor before re-entry. The sandbox must
	# not inherit it.
	exec 9</etc/passwd
	rm -rf "$suite_work"
	TMPDIR=${suite_work%/*}
fi

# The checks above ran on the host. This starts the suite again in the sandbox.
# shellcheck source=scripts/tests/lib/radio-isolation.sh
. "$TESTS/lib/radio-isolation.sh"

dir_has_entries() {
	dir=$1
	[ -d "$dir" ] || return 1
	for entry in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
		if [ -e "$entry" ] || [ -L "$entry" ]; then
			return 0
		fi
	done
	return 1
}

sentinel_at() {
	path=$1
	[ -e "$path" ] || fail "$path sentinel is missing"
	grep -q 'refusing host radio command' "$path" || \
		fail "$path is not the fail-closed sentinel"
}

# Namespace identities must differ from a host process when those
# namespaces are readable. The probe records the sandbox identities.
[ -r /proc/self/ns/mnt ] || fail "mount namespace is not readable"
[ -r /proc/self/ns/pid ] || fail "pid namespace is not readable"
[ -r /proc/self/ns/net ] || fail "network namespace is not readable"
[ -r /proc/self/ns/user ] || fail "user namespace is not readable"
sandbox_mnt=$(readlink /proc/self/ns/mnt)
sandbox_pid=$(readlink /proc/self/ns/pid)
sandbox_net=$(readlink /proc/self/ns/net)
sandbox_user=$(readlink /proc/self/ns/user)
printf 'sandbox-ns mnt=%s pid=%s net=%s user=%s\n' \
	"$sandbox_mnt" "$sandbox_pid" "$sandbox_net" "$sandbox_user"

# Mount layout: synthetic root, no host executable tree, private proc/sys.
awk '$5 == "/" && $0 ~ / - tmpfs tmpfs / { found = 1 } END { exit !found }' \
	/proc/self/mountinfo || fail "sandbox root is not a tmpfs"
grep -q ' /usr/bin ' /proc/self/mountinfo || fail "synthetic /usr/bin is not mounted"
grep ' /usr/bin ' /proc/self/mountinfo | grep -q 'zlyme-radio-iso' || \
	fail "synthetic /usr/bin is not the fixture allowlist"
if grep ' /usr ' /proc/self/mountinfo | grep -vq ' /usr/bin \| /usr/lib/'; then
	fail "host /usr appears to be bind-mounted"
fi
if grep -q ' /usr/bin .* /usr/bin ' /proc/self/mountinfo; then
	fail "host /usr/bin appears to be bind-mounted"
fi
[ -e /usr/bin/python3 ] && fail "host python3 is reachable"
[ -e /usr/bin/sudo ] && fail "host sudo is reachable"
[ -e /usr/bin/bwrap ] && fail "host bwrap is reachable"
[ -e /opt ] && fail "host /opt is reachable"
if [ -n "${HOME:-}" ]; then
	[ -e "$HOME/.ssh" ] && fail "host home credentials are reachable"
	[ -e "$HOME/.gnupg" ] && fail "host home credentials are reachable"
fi
for _cred in /home/*/.ssh /home/*/.gnupg /root/.ssh /root/.gnupg; do
	[ -e "$_cred" ] && fail "host home credentials are reachable"
done
# The sandbox may create the repository parent directories. Those
# parents must not expose host home contents besides the checkout.
_repo_parent=${ROOT%/*}
for _home in /home/* /root; do
	[ -d "$_home" ] || continue
	if [ "$_home" = "$_repo_parent" ]; then
		for _entry in "$_home"/* "$_home"/.[!.]* "$_home"/..?*; do
			if [ -e "$_entry" ] || [ -L "$_entry" ]; then
				case "$ROOT" in
					"$_entry"|"$_entry"/*) ;;
					*) fail "host home directory is reachable" ;;
				esac
			fi
		done
	elif [ "$_home" != "$ROOT" ]; then
		case "$ROOT" in
			"$_home"/*) ;;
			*)
				if dir_has_entries "$_home"; then
					fail "host home directory is reachable"
				fi
				;;
		esac
	fi
done

# Capabilities must not permit host radio, network, or kernel mutation.
bnd=$(awk '/^CapBnd:/ { print $2 }' /proc/self/status)
eff=$(awk '/^CapEff:/ { print $2 }' /proc/self/status)
[ "$bnd" = 0000000000000000 ] || fail "capability bounding set is not empty"
[ "$eff" = 0000000000000000 ] || fail "effective capabilities are not empty"
printf 'sandbox-caps CapBnd=%s CapEff=%s\n' "$bnd" "$eff"

# Accessible device nodes: the synthetic /dev must not include radio control.
[ -e /dev/rfkill ] && fail "real /dev/rfkill is reachable"
[ -e /dev/net/tun ] && fail "host tun device is reachable"
[ -e /dev/kmsg ] && fail "host kmsg device is reachable"
printf 'sandbox-dev'
for node in /dev/*; do
	[ -e "$node" ] || continue
	printf ' %s' "${node##*/}"
done
printf '\n'

# Host sockets and radio stores stay inaccessible.
[ -S /run/dbus/system_bus_socket ] && fail "real system bus is reachable"
_uid=$(id -u 2>/dev/null || true)
if [ -n "$_uid" ] && [ -S "/run/user/$_uid/bus" ]; then
	fail "real session bus is reachable"
fi
if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "${XDG_RUNTIME_DIR}/bus" ]; then
	fail "real session bus is reachable"
fi
for _sock in /run/user/*/bus; do
	[ -S "$_sock" ] && fail "real session bus is reachable"
done
[ -e /sys/class/rfkill ] && fail "host rfkill sysfs is reachable"
if grep -q ' /sys sysfs ' /proc/self/mountinfo; then
	fail "host sysfs is mounted"
fi
if dir_has_entries /var/lib/bluetooth; then
	fail "host Bluetooth store is reachable"
fi
if dir_has_entries /etc/bluetooth; then
	fail "host Bluetooth configuration is reachable"
fi
if dir_has_entries /etc/wpa_supplicant; then
	fail "host Wi-Fi configuration is reachable"
fi
if dir_has_entries /etc/NetworkManager; then
	fail "host NetworkManager configuration is reachable"
fi
# Do not write under /sys. Host rfkill sysfs must be absent, and /sys
# must not be the host sysfs mount.

# Environment sanitization.
[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && fail "session bus address survived"
[ -n "${XDG_RUNTIME_DIR:-}" ] && fail "host runtime directory survived"
[ -n "${SSH_AUTH_SOCK:-}" ] && fail "SSH agent socket survived"
[ "${HOME:-}" = /tmp ] || fail "HOME is not the isolated temporary directory"
[ "${PATH:-}" = /usr/bin ] || fail "PATH is not the synthetic executable directory"

# File descriptor inheritance: only stdin, stdout, and stderr remain.
# Enumerate by number so the check does not open /proc/self/fd.
n=3
while [ "$n" -le 254 ]; do
	if [ -e "/proc/self/fd/$n" ] || [ -L "/proc/self/fd/$n" ]; then
		target=$(readlink "/proc/self/fd/$n" 2>/dev/null || true)
		printf 'unexpected-fd %s -> %s\n' "$n" "$target" >&2
		fail "inherited descriptor $n is still open"
	fi
	n=$((n + 1))
done
# Bash keeps an internal script descriptor at 255. It is not a host
# socket when the target cannot be resolved to a path.
if [ -e /proc/self/fd/255 ] || [ -L /proc/self/fd/255 ]; then
	target=$(readlink /proc/self/fd/255 2>/dev/null || true)
	case "$target" in
		'' ) printf 'sandbox-fd 255=shell-internal\n' ;;
		socket:*|/run/*|/home/*|/var/*)
			fail "descriptor 255 is a host socket or path"
			;;
		*)
			fail "descriptor 255 resolves to $target"
			;;
	esac
fi
[ ! -e /proc/self/fd/9 ] && [ ! -L /proc/self/fd/9 ] || \
	fail "host descriptor 9 survived into the sandbox"

# Host PID 1 must not remain visible through a bound /proc.
proc_pids=0
for _pid in /proc/[0-9]*; do
	[ -d "$_pid" ] || continue
	proc_pids=$((proc_pids + 1))
done
[ "$proc_pids" -lt 32 ] || fail "host /proc is still visible"
if [ -e /proc/1/root/dev/rfkill ]; then
	fail "host /dev/rfkill is reachable through /proc/1/root"
fi

# Private network namespace: only loopback should appear.
if [ -r /proc/net/dev ]; then
	awk 'NR > 2 { gsub(":", "", $1); if ($1 != "lo") exit 1 }' /proc/net/dev || \
		fail "host network interfaces are visible"
fi

# Absolute-path substitution: inspect the files, do not execute them.
sentinel_at /usr/bin/rfkill
sentinel_at /bin/rfkill
sentinel_at /usr/sbin/rfkill
sentinel_at /usr/bin/modprobe
sentinel_at /bin/modprobe
sentinel_at /usr/sbin/modprobe
sentinel_at /usr/sbin/zlyme-combo
sentinel_at /etc/init.d/S30wifi
[ -x /usr/lib/bluetooth/bluetoothd ] && fail "host bluetoothd is reachable"
[ -x /usr/libexec/bluetooth/bluetoothd ] && fail "host bluetoothd is reachable"
command -v rfkill | grep -q '/rfkill$' || fail "PATH rfkill is missing"
grep -q 'refusing host radio command' "$(command -v rfkill)" || \
	fail "PATH rfkill is not the sentinel"

# Missing mock: the production helper path is the fail-closed sentinel.
sentinel_at /usr/bin/dbus-send
sentinel_at /usr/bin/bluetoothctl
sentinel_at /usr/bin/wpa_cli

# BusyBox remains the real multicall binary. Isolation does not depend
# on hiding applets. Inspect the file and the interpreter path only.
if [ -x /tmp/zlyme-bb-host/busybox ]; then
	# ELF magic, without running a radio applet.
	magic=$(od -An -tx1 -N4 /tmp/zlyme-bb-host/busybox | tr -d ' \n')
	[ "$magic" = "7f454c46" ] || fail "BusyBox fixture is not an ELF binary"
	if [ -r /tmp/zlyme-bb-host/busybox ]; then
		# The interpreter path is recorded from the host ldd output later.
		:
	fi
fi

# Interpreter and loader paths used by the sandbox shell.
[ -x /usr/bin/sh ] || fail "sandbox sh is missing"
[ -e /lib64/ld-linux-x86-64.so.2 ] || [ -e /usr/lib/ld-linux-x86-64.so.2 ] || \
	fail "dynamic loader is missing"
if [ -r /proc/self/maps ]; then
	grep -q 'ld-linux' /proc/self/maps || fail "sandbox process did not load the dynamic loader"
fi

# Subprocess confinement: a child sees the same missing host paths.
child=$(/bin/sh -c '
	printf "child python3=%s rfkill_sentinel=%s capbnd=%s net=%s\n" \
		"$([ -e /usr/bin/python3 ] && echo yes || echo no)" \
		"$(grep -q "refusing host radio command" /usr/sbin/rfkill && echo yes || echo no)" \
		"$(awk "/^CapBnd:/ { print \$2 }" /proc/self/status)" \
		"$(readlink /proc/self/ns/net)"
')
printf '%s\n' "$child" | grep -q 'child python3=no rfkill_sentinel=yes capbnd=0000000000000000' || \
	fail "subprocess escaped the sandbox"
printf '%s\n' "$child" | grep -F -q "net=$sandbox_net" || \
	fail "subprocess left the private network namespace"

echo "radio-isolation ok"
