# shellcheck shell=sh
# shellcheck disable=SC2154 # ROOT and suite_work come from test.sh
# A scratch target tree that board/my355/assert-input-rootfs.sh accepts.
# The checker's own lists say which files it needs. The caller sets ROOT,
# and removes what it wants the checker to miss.
check=$ROOT/board/my355/assert-input-rootfs.sh
host=${ZLYME_TEST_HOST_DIR:-$ROOT/output/host}
if [ ! -x "$host/bin/mksquashfs" ] || [ ! -x "$host/bin/unsquashfs" ]; then
	# No Buildroot output. The tools of this host read the same format.
	host=$suite_work/host
	mkdir -p "$host/bin"
	for tool in mksquashfs unsquashfs; do
		command -v "$tool" >/dev/null 2>&1 || missing "$tool"
		ln -s "$(command -v "$tool")" "$host/bin/$tool"
	done
fi

fixture_tree() {
	tree=$1
	sed -n 's/^check_copy \([^$ ]*\) \([^$ ]*\)$/\1 \2/p' "$check" |
		while read -r from to; do
			mkdir -p "$(dirname "$tree/$to")"
			cp "$ROOT/$from" "$tree/$to"
		done
	sed -n '/^files=(/,/^)/s/^\t//p' "$check" | while read -r path; do
		[ ! -e "$tree/$path" ] || continue
		mkdir -p "$(dirname "$tree/$path")"
		printf 'Microsoft X-Box 360 pad\n' > "$tree/$path"
	done
	chmod 0755 "$tree/usr/bin/zlyme-ui" "$tree/usr/share/zlyme/github-release.py" "$tree/usr/sbin/zlyme-session"
	ln -sf ../share/zlyme/github-release.py "$tree/usr/sbin/zlyme-release-preview"
	python3 "$ROOT/scripts/tests/lib/artbook.py" "$ROOT" "$tree/usr/share/zlyme/artbook"
	mkdir -p "$tree/bin"
	printf 'busybox\n' > "$tree/bin/busybox"
	ln -s busybox "$tree/bin/stat"
	for applet in timeout flock setsid; do
		ln -s ../../bin/busybox "$tree/usr/bin/$applet"
	done
}

pack() {
	rm -f "$2"
	"$host/bin/mksquashfs" "$1" "$2" -noappend -quiet >/dev/null
}
