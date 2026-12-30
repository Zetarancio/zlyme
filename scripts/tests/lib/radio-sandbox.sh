#!/bin/sh
# Fail-closed host environment for radio lifecycle tests.
# A temporary directory and a modified PATH are not enough: production
# helpers call absolute paths, host rfkill, sysfs, and the system bus.
# This wrapper builds a minimal synthetic root with the already-installed
# unprivileged bwrap binary. It does not bind the host root or the host
# executable trees. It does not install packages, change host security
# policy, or touch the host radio.

set -eu

fail() {
	printf 'zlyme-radio-test-env: %s\n' "$1" >&2
	exit 1
}

[ "$#" -ge 1 ] || fail "usage: $0 command [args...]"

# Locate bwrap from the host system path. A test PATH must not hide it,
# and a missing binary must fail closed.
PATH="/usr/bin:/bin${PATH:+:$PATH}"
export PATH
if [ -n "${ZLYME_RADIO_TEST_BWRAP:-}" ]; then
	BWRAP=$ZLYME_RADIO_TEST_BWRAP
else
	BWRAP=/usr/bin/bwrap
fi
[ -x "$BWRAP" ] || fail "bwrap is required and was not found"
command -v ldd >/dev/null 2>&1 || fail "ldd is required to include runtime libraries"

ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../../.." && pwd)
BB=${ZLYME_TEST_BUSYBOX:-/tmp/zlyme-bb-host/busybox}

fixture=$(mktemp -d "${TMPDIR:-/tmp}/zlyme-radio-iso.XXXXXX")
cleanup() {
	rm -rf "$fixture"
}
trap cleanup EXIT

mkdir -p "$fixture/usr-bin" "$fixture/etc/init.d" "$fixture/tmp/zlyme-bb-host"
: > "$fixture/needed-libs"
printf '%s\n' "$@" > "$fixture/command"

sentinel="$fixture/sentinel"
cat > "$sentinel" << 'EOF'
#!/bin/sh
log=${ZLYME_RADIO_TEST_SENTINEL_LOG:-/tmp/zlyme-radio-sentinel.log}
printf '%s %s\n' "${0##*/}" "$*" >> "$log"
printf 'zlyme-radio-test-env: refusing host radio command %s\n' "${0##*/}" >&2
exit 127
EOF
chmod 0755 "$sentinel"

resolve_tool() {
	tool=$1
	src=$(command -v "$tool" 2>/dev/null || true)
	[ -n "$src" ] || return 1
	# Shell builtins such as true and false are not files.
	case "$src" in
		/*) ;;
		*)
			if [ -e "/usr/bin/$tool" ]; then
				src=/usr/bin/$tool
			else
				return 1
			fi
			;;
	esac
	[ -e "$src" ] || return 1
	readlink -f "$src"
}

record_libs() {
	file=$1
	ldd "$file" > "$fixture/ldd.out" 2>/dev/null || return 0
	while IFS= read -r line; do
		lib=
		case "$line" in
			*'=> not found'*)
				fail "runtime library is missing for $file"
				;;
			*'=>'*)
				lib=$(printf '%s\n' "$line" | sed 's/.*=> //; s/ (.*//')
				;;
			/*)
				lib=$(printf '%s\n' "$line" | awk '{ print $1 }')
				;;
		esac
		case "$lib" in
			''|linux-vdso*) continue ;;
		esac
		printf '%s\n' "$lib" >> "$fixture/needed-libs"
	done < "$fixture/ldd.out"
}

# Copy only the host tools the focused radio tests need. The sandbox
# root starts empty, so an unlisted host binary is simply absent.
for tool in \
	sh bash ash cat grep egrep fgrep sed awk gawk sleep mkdir rmdir rm \
	chmod cp mv ln mktemp tr wc kill timeout flock setsid cut head tail \
	sort uniq date readlink basename dirname env true false touch ls \
	find xargs tee cmp diff sha256sum id uname tar gzip gunzip stat od \
	expr seq sync dd install realpath nproc getconf ps pwd \
	printf echo test which '['
do
	src=$(resolve_tool "$tool") || continue
	[ -f "$src" ] || continue
	cp "$src" "$fixture/usr-bin/$tool"
	chmod 0755 "$fixture/usr-bin/$tool"
	record_libs "$src"
done

[ -x "$fixture/usr-bin/sh" ] || fail "sandbox is missing sh"
[ -x "$fixture/usr-bin/bash" ] || fail "sandbox is missing bash"
[ -x "$fixture/usr-bin/cat" ] || fail "sandbox is missing cat"
[ -x "$fixture/usr-bin/ls" ] || fail "sandbox is missing ls"
[ -x "$fixture/usr-bin/awk" ] || fail "sandbox is missing awk"
[ -x "$fixture/usr-bin/grep" ] || fail "sandbox is missing grep"

for cmd in \
	rfkill modprobe insmod rmmod ip iw nmcli bluetoothctl dbus-send \
	systemctl start-stop-daemon killall wpa_supplicant wpa_cli udhcpc \
	hciconfig hcitool btmgmt kmod zlyme-combo zlyme-radios zlyme-bluetooth \
	zlyme-wifi zlyme-ctl zlyme-net-services zlyme-logstamp
do
	cp "$sentinel" "$fixture/usr-bin/$cmd"
	chmod 0755 "$fixture/usr-bin/$cmd"
done

for script in S30wifi S35btusb S40bluetoothd S49ntp
do
	cp "$sentinel" "$fixture/etc/init.d/$script"
	chmod 0755 "$fixture/etc/init.d/$script"
done

# Synthetic identity files only. Host credential stores stay outside.
printf 'root:x:0:0:root:/tmp:/bin/sh\n' > "$fixture/etc/passwd"
printf 'root:x:0:\n' > "$fixture/etc/group"
if [ "$(id -u)" != 0 ]; then
	printf '%s:x:%s:%s::/tmp:/bin/sh\n' "$(id -un)" "$(id -u)" "$(id -g)" \
		>> "$fixture/etc/passwd"
	printf '%s:x:%s:\n' "$(id -gn)" "$(id -g)" >> "$fixture/etc/group"
fi
printf 'passwd: files\ngroup: files\n' > "$fixture/etc/nsswitch.conf"

# Optional compiled fixture for tests that must compile on the host.
# The sandbox receives only that binary and its runtime libraries.
if [ -n "${ZLYME_RADIO_TEST_EXTRA_BIN:-}" ]; then
	[ -x "$ZLYME_RADIO_TEST_EXTRA_BIN" ] || fail "extra test binary is missing"
	cp "$ZLYME_RADIO_TEST_EXTRA_BIN" "$fixture/tmp/zlyme-radio-extra-bin"
	chmod 0755 "$fixture/tmp/zlyme-radio-extra-bin"
	record_libs "$ZLYME_RADIO_TEST_EXTRA_BIN"
fi

if [ -x "$BB" ]; then
	# Keep the real BusyBox binary. Ash, timeout, flock, and setsid
	# behavior stay representative. Radio applets cannot mutate the
	# host because the sandbox has no module capability, no rfkill
	# device, empty sysfs, and a private network namespace.
	cp "$BB" "$fixture/tmp/zlyme-bb-host/busybox"
	chmod 0755 "$fixture/tmp/zlyme-bb-host/busybox"
	record_libs "$BB"
fi

if [ -e /lib64/ld-linux-x86-64.so.2 ]; then
	printf '%s\n' /lib64/ld-linux-x86-64.so.2 >> "$fixture/needed-libs"
elif [ -e /usr/lib/ld-linux-x86-64.so.2 ]; then
	printf '%s\n' /usr/lib/ld-linux-x86-64.so.2 >> "$fixture/needed-libs"
else
	fail "dynamic loader is missing"
fi

# NSS modules are opened after start and are not always named by ldd.
for nss in /usr/lib/libnss_files.so.2 /usr/lib/libnss_compat.so.2
do
	[ -e "$nss" ] && printf '%s\n' "$nss" >> "$fixture/needed-libs"
done

# Close the library set so indirect dependencies are present.
while :; do
	sort -u "$fixture/needed-libs" > "$fixture/needed-libs.sorted"
	mv "$fixture/needed-libs.sorted" "$fixture/needed-libs"
	before=$(wc -l < "$fixture/needed-libs")
	while IFS= read -r lib; do
		[ -e "$lib" ] || fail "required library is missing: $lib"
		record_libs "$lib"
	done < "$fixture/needed-libs"
	sort -u "$fixture/needed-libs" > "$fixture/needed-libs.sorted"
	mv "$fixture/needed-libs.sorted" "$fixture/needed-libs"
	after=$(wc -l < "$fixture/needed-libs")
	[ "$before" = "$after" ] && break
done

preflight="$fixture/tmp/preflight"
# Bash, because dash cannot close a descriptor above 9.
cat > "$preflight" << 'EOF'
#!/usr/bin/bash
set -eu
fail() {
	printf 'zlyme-radio-test-env: %s\n' "$1" >&2
	exit 1
}
# Drop inherited descriptors other than stdin, stdout, and stderr.
for fd in /proc/self/fd/*; do
	n=${fd##*/}
	[ "$n" -gt 2 ] || continue
	eval "exec ${n}>&-" 2>/dev/null || true
done
[ "${ZLYME_RADIO_TEST_ISOLATED:-}" = 1 ] || fail "isolation flag is missing"
[ -e /dev/rfkill ] && fail "real /dev/rfkill is visible"
[ -S /run/dbus/system_bus_socket ] && fail "real system bus is visible"
_uid=$(id -u 2>/dev/null || true)
if [ -n "$_uid" ] && [ -S "/run/user/$_uid/bus" ]; then
	fail "real session bus is visible"
fi
if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -S "${XDG_RUNTIME_DIR}/bus" ]; then
	fail "real session bus is visible"
fi
for _sock in /run/user/*/bus; do
	[ -S "$_sock" ] && fail "real session bus is visible"
done
[ -e /sys/class/rfkill ] && fail "host rfkill sysfs is visible"
[ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && fail "session bus address is still set"
[ -n "${XDG_RUNTIME_DIR:-}" ] && fail "host runtime directory is still set"
[ -n "${SSH_AUTH_SOCK:-}" ] && fail "host SSH agent socket is still set"
[ -e /usr/bin/python3 ] && fail "host python3 is visible"
[ -e /usr/bin/sudo ] && fail "host sudo is visible"
[ -x /usr/lib/bluetooth/bluetoothd ] && fail "host bluetoothd is visible"
[ -x /usr/libexec/bluetooth/bluetoothd ] && fail "host bluetoothd is visible"
if [ -n "${HOME:-}" ]; then
	[ -e "$HOME/.ssh" ] && fail "host home credentials are visible"
	[ -e "$HOME/.gnupg" ] && fail "host home credentials are visible"
fi
for _cred in /home/*/.ssh /home/*/.gnupg /root/.ssh /root/.gnupg; do
	[ -e "$_cred" ] && fail "host home credentials are visible"
done
[ -e /usr/bin/bwrap ] && fail "host bwrap is visible inside the sandbox"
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
if dir_has_entries /var/lib/bluetooth; then
	fail "host Bluetooth store contents are visible"
fi
if dir_has_entries /etc/bluetooth; then
	fail "host Bluetooth configuration is visible"
fi
if dir_has_entries /etc/wpa_supplicant; then
	fail "host Wi-Fi configuration is visible"
fi
if dir_has_entries /etc/NetworkManager; then
	fail "host NetworkManager configuration is visible"
fi
sentinel_at() {
	path=$1
	[ -e "$path" ] || fail "$path sentinel is missing"
	grep -q 'refusing host radio command' "$path" || \
		fail "$path is not the fail-closed sentinel"
}
sentinel_at /usr/bin/rfkill
sentinel_at /bin/rfkill
sentinel_at /usr/sbin/rfkill
sentinel_at /usr/bin/modprobe
sentinel_at /bin/modprobe
if [ -e /usr/sbin/zlyme-combo ]; then
	sentinel_at /usr/sbin/zlyme-combo
fi
proc_pids=0
for _pid in /proc/[0-9]*; do
	[ -d "$_pid" ] || continue
	proc_pids=$((proc_pids + 1))
done
[ "$proc_pids" -lt 32 ] || fail "host /proc is still visible"
if [ -r /proc/self/status ]; then
	bnd=$(awk '/^CapBnd:/ { print $2 }' /proc/self/status)
	[ "$bnd" = 0000000000000000 ] || fail "capability bounding set is not empty"
fi
[ "$#" -ge 1 ] || fail "sandbox command is missing"
exec "$@"
EOF
chmod 0755 "$preflight"

: > "$fixture/tmp/zlyme-radio-sentinel.log"

save_cmd=$fixture/command

# Empty synthetic root. Host executable trees are not mounted.
set -- \
	--unshare-user \
	--unshare-pid \
	--unshare-ipc \
	--unshare-uts \
	--unshare-net \
	--die-with-parent \
	--clearenv \
	--cap-drop ALL \
	--tmpfs / \
	--dir /usr \
	--dir /usr/bin \
	--dir /usr/lib \
	--dir /etc \
	--dir /etc/init.d \
	--dir /tmp \
	--dir /proc \
	--dir /dev \
	--dir /sys \
	--dir /run \
	--ro-bind "$fixture/usr-bin" /usr/bin \
	--ro-bind "$fixture/etc" /etc \
	--symlink usr/bin /bin \
	--symlink usr/bin /sbin \
	--symlink bin /usr/sbin \
	--symlink usr/lib /lib \
	--symlink usr/lib /lib64 \
	--symlink lib /usr/lib64 \
	--bind "$fixture/tmp" /tmp \
	--tmpfs /sys \
	--tmpfs /run \
	--dev /dev \
	--proc /proc \
	--chdir "$ROOT" \
	--setenv ZLYME_RADIO_TEST_ISOLATED 1 \
	--setenv ZLYME_RADIO_TEST_SENTINEL_LOG /tmp/zlyme-radio-sentinel.log \
	--setenv ZLYME_TEST_BUSYBOX /tmp/zlyme-bb-host/busybox \
	--setenv TMPDIR /tmp \
	--setenv HOME /tmp \
	--setenv PATH /usr/bin \
	--setenv DBUS_SYSTEM_BUS_ADDRESS unix:path=/run/dbus/system_bus_socket
if [ -n "${ZLYME_RADIO_TEST_EXTRA_BIN:-}" ]; then
	set -- "$@" --setenv ZLYME_RADIO_TEST_EXTRA_BIN /tmp/zlyme-radio-extra-bin
fi
set -- "$@"

# Create the repository parent directories, then bind the repository
# read-only. The rest of the host home stays absent.
parent=$ROOT
parents=
while [ "$parent" != / ]; do
	parent=${parent%/*}
	[ -n "$parent" ] || parent=/
	parents="$parent
$parents"
	[ "$parent" = / ] && break
done
# parents now lists from ROOT's parent up to /. Bind after creating dirs
# from the top down.
printf '%s' "$parents" | while IFS= read -r dir; do
	[ -n "$dir" ] || continue
	[ "$dir" = / ] && continue
	printf '%s\n' "$dir"
done > "$fixture/root-parents"
# The pipeline above cannot mutate the bwrap argument list, so add the
# parents here from the saved file. ROOT itself is bound after its parents.
# Rebuild parent list without a pipeline.
: > "$fixture/root-parents"
parent=$ROOT
while [ "$parent" != / ]; do
	parent=${parent%/*}
	[ -n "$parent" ] || parent=/
	if [ "$parent" != / ]; then
		printf '%s\n' "$parent" >> "$fixture/root-parents.rev"
	fi
	[ "$parent" = / ] && break
done
if [ -f "$fixture/root-parents.rev" ]; then
	# Reverse so parent directories are created from the top down.
	awk '{ line[NR] = $0 } END { for (i = NR; i >= 1; i--) print line[i] }' \
		"$fixture/root-parents.rev" > "$fixture/root-parents"
	while IFS= read -r dir; do
		[ -n "$dir" ] || continue
		set -- "$@" --dir "$dir"
	done < "$fixture/root-parents"
fi
set -- "$@" --ro-bind "$ROOT" "$ROOT"

while IFS= read -r lib; do
	resolved=$(readlink -f "$lib")
	[ -f "$resolved" ] || fail "required library is missing: $lib"
	# Bind at the SONAME path the loader requested. Binding only the
	# resolved target leaves libfoo.so.N missing when that name is a
	# symlink.
	dest=$lib
	case "$dest" in
		/lib/*) dest=/usr/lib/${dest#/lib/} ;;
		/lib64/*) dest=/usr/lib/${dest#/lib64/} ;;
		/usr/lib64/*) dest=/usr/lib/${dest#/usr/lib64/} ;;
	esac
	parent=${dest%/*}
	case "$parent" in
		/usr/lib|/usr/lib/*) set -- "$@" --dir "$parent" ;;
		*)
			fail "runtime library is outside the synthetic library directory: $dest"
			;;
	esac
	set -- "$@" --ro-bind "$resolved" "$dest"
	if [ "$resolved" != "$dest" ]; then
		rparent=${resolved%/*}
		case "$rparent" in
			/usr/lib|/usr/lib/*)
				set -- "$@" --dir "$rparent"
				set -- "$@" --ro-bind "$resolved" "$resolved"
				;;
		esac
	fi
done < "$fixture/needed-libs"

set -- "$@" /tmp/preflight
while IFS= read -r arg; do
	set -- "$@" "$arg"
done < "$save_cmd"

# The fixture must remain until the sandboxed command exits.
trap - EXIT
"$BWRAP" "$@"
status=$?
rm -rf "$fixture"
exit "$status"
