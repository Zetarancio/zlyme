# shellcheck shell=sh
# A scratch target tree that board/my355/assert-input-rootfs.sh accepts.
# The checker's own lists say which files it needs. The caller sets ROOT,
# and removes what it wants the checker to miss.
check=$ROOT/board/my355/assert-input-rootfs.sh
host=${ZLYME_TEST_HOST_DIR:-$ROOT/output/host}
[ -x "$host/bin/mksquashfs" ] && [ -x "$host/bin/unsquashfs" ] || {
	echo "input-rootfs fixture: host squashfs tools are missing" >&2
	exit 1
}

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
	python3 "$ROOT/scripts/tests/artbook_fixture.py" "$ROOT" "$tree/usr/share/zlyme/artbook"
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
