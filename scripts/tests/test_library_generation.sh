#!/bin/sh
# Library generation is one locked identity. The NextUI signal stays.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
storage=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-storage
fail() { echo "library-generation: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/run"

publish() {
	ZLYME_STORAGE_RUN=$work/run ZLYME_STORAGE_PUBLISH_ONLY=1 "$storage"
}

publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "first generation was not 1"
[ "$(readlink "$work/run/library-generation")" = bios-generation ] || fail "library generation is a second file"
[ "$(cat "$work/run/library-generation")" = 1 ] || fail "library generation does not follow the BIOS generation"

printf '%s\n' 'nope' > "$work/run/bios-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "a non-numeric generation was incremented"
printf '%s\n' '12abc' > "$work/run/bios-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "digits inside other text were treated as the counter"
printf '%s\n' 2147483646 > "$work/run/bios-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 2147483647 ] || fail "the last accepted counter was rejected"
publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "the counter did not wrap to a readable value"
[ "$(cat "$work/run/library-generation")" = 1 ] || fail "the compatibility name diverged"

rm -f "$work/run/library-generation"
printf '%s\n' 4 > "$work/run/bios-generation"
printf '%s\n' 9 > "$work/run/library-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 5 ] || fail "a valid generation was not incremented"
[ -L "$work/run/library-generation" ] || fail "a regular library-generation file was kept"
[ "$(cat "$work/run/library-generation")" = 5 ] || fail "the two names disagree"

# The alias cannot replace a directory. The counter must not be published first.
printf '%s\n' 7 > "$work/run/bios-generation"
rm -f "$work/run/library-generation"
mkdir "$work/run/library-generation"
mvlog=$work/mv.log
: > "$mvlog"
mvbin=$work/mvbin
mkdir -p "$mvbin"
cat > "$mvbin/mv" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$mvlog"
exec /bin/mv "\$@"
EOF
chmod 755 "$mvbin/mv"
if ZLYME_STORAGE_PATH="$mvbin:$PATH" ZLYME_STORAGE_RUN=$work/run ZLYME_STORAGE_PUBLISH_ONLY=1 "$storage"; then
	fail "publication succeeded when the alias could not be installed"
fi
if grep -q 'bios-generation' "$mvlog"; then
	fail "the counter was published before the alias failed"
fi
[ "$(cat "$work/run/bios-generation")" = 7 ] || fail "a failed alias advanced the counter ($(cat "$work/run/bios-generation"))"
rm -rf "$work/run/library-generation"
ln -s bios-generation "$work/run/library-generation"
printf '%s\n' '4 trailing' > "$work/run/bios-generation"
publish
[ "$(cat "$work/run/bios-generation")" = 1 ] || fail "trailing text was accepted as a counter"

# No lock command, no write.
printf '%s\n' 3 > "$work/run/bios-generation"
nof=$work/nof
mkdir -p "$nof"
for _c in mkdir printf; do
	ln -s "$(command -v "$_c")" "$nof/$_c"
done
if ZLYME_STORAGE_PATH=$nof ZLYME_STORAGE_RUN=$work/run ZLYME_STORAGE_PUBLISH_ONLY=1 "$storage"; then
	fail "publication ran without flock"
fi
[ "$(cat "$work/run/bios-generation")" = 3 ] || fail "an unlocked publish changed the counter"

# Publication cannot create the directory.
rm -rf "$work/blocked"
printf '%s\n' x > "$work/blocked"
if ZLYME_STORAGE_RUN=$work/blocked ZLYME_STORAGE_PUBLISH_ONLY=1 "$storage"; then
	fail "publication succeeded when the run directory was a file"
fi

# Two publishers serialize. The result is two increments, not a lost update.
rm -rf "$work/run"
mkdir -p "$work/run"
publish &
publish &
wait
[ "$(cat "$work/run/bios-generation")" = 2 ] || fail "concurrent publication lost an increment ($(cat "$work/run/bios-generation"))"

# A failed generation bump must not leave new membership under the old counter.
pub=$work/pub
mkdir -p "$pub/run" "$pub/bin"
cat > "$pub/bin/mv" << 'EOF'
#!/bin/sh
last=
for arg in "$@"; do
	last=$arg
done
case "$last" in
	*/bios-generation) exit 1 ;;
esac
exec /bin/mv "$@"
EOF
chmod 755 "$pub/bin/mv"
printf '/dev/sda1 /storage ext4 rw 0 0\n' > "$pub/mounts"
printf 'OLD\n' > "$pub/libraries"
printf '/storage\told\n' > "$pub/volumes"
printf '4\n' > "$pub/run/bios-generation"
ln -s bios-generation "$pub/run/library-generation"
pub_env() {
	ZLYME_STORAGE_RUN=$pub/run \
	ZLYME_LIBRARIES_FILE=$pub/libraries \
	ZLYME_LIBRARY_VOLUMES=$pub/volumes \
	ZLYME_STORAGE_MOUNTS=$pub/mounts \
	ZLYME_MOUNTS_LIB=$ROOT/board/my355/fsoverlay/usr/share/zlyme/mounts.sh \
	ZLYME_STORAGE_MEDIA=$pub/media \
	ZLYME_STORAGE_SD2=$pub/sd2 \
	ZLYME_STORAGE_PATH="$pub/bin:/usr/bin:/bin" \
		"$@"
}
mkdir -p "$pub/media"
if pub_env "$storage" libraries >/dev/null; then
	fail "publication succeeded when the generation could not be replaced"
fi
[ "$(cat "$pub/libraries")" = OLD ] || fail "a failed bump kept the new path list ($(cat "$pub/libraries"))"
[ "$(cat "$pub/volumes")" = '/storage	old' ] || fail "a failed bump kept the new sidecar"
[ "$(cat "$pub/run/bios-generation")" = 4 ] || fail "a failed bump changed the generation"

rm -f "$pub/libraries"
mkdir "$pub/libraries"
if pub_env "$storage" libraries >/dev/null; then
	fail "publication replaced a directory destination"
fi
[ -d "$pub/libraries" ] || fail "the directory destination was removed"
[ "$(cat "$pub/run/bios-generation")" = 4 ] || fail "a directory destination advanced the generation"
rmdir "$pub/libraries"
printf 'OLD\n' > "$pub/libraries"

cat > "$pub/bin/mktemp" << 'EOF'
#!/bin/sh
exit 1
EOF
chmod 755 "$pub/bin/mktemp"
if pub_env "$storage" libraries >/dev/null; then
	fail "publication succeeded when mktemp failed"
fi
[ "$(cat "$pub/libraries")" = OLD ] || fail "a failed mktemp replaced the path list"
rm -f "$pub/bin/mktemp"

if ZLYME_MOUNTS_LIB=$pub/missing-mounts pub_env "$storage" libraries >/dev/null; then
	fail "publication succeeded without the mount helper"
fi
[ "$(cat "$pub/libraries")" = OLD ] || fail "a missing mount helper replaced the path list"

# The path list is replaced before the sidecar. A sidecar mv failure must
# put the previous path list back. The outer owner restores both files.
cat > "$pub/bin/mv" << 'EOF'
#!/bin/sh
last=
for arg in "$@"; do
	last=$arg
done
case "$last" in
	*/volumes)
		_n=0
		[ -f "$ZLYME_VOL_MV_COUNT" ] && _n=$(cat "$ZLYME_VOL_MV_COUNT")
		_n=$((_n + 1))
		printf '%s\n' "$_n" > "$ZLYME_VOL_MV_COUNT"
		[ $((_n % 2)) -eq 1 ] && exit 1
		;;
esac
exec /bin/mv "$@"
EOF
chmod 755 "$pub/bin/mv"
export ZLYME_VOL_MV_COUNT=$pub/vol-mv-count
printf 'OLD\n' > "$pub/libraries"
printf '/storage\told\n' > "$pub/volumes"
if pub_env "$storage" libraries >/dev/null; then
	fail "publication succeeded when the sidecar could not be replaced"
fi
[ "$(cat "$pub/libraries")" = OLD ] || fail "a sidecar failure left the new path list ($(cat "$pub/libraries"))"
[ "$(cat "$pub/volumes")" = '/storage	old' ] || fail "a sidecar failure replaced the volume file"
[ "$(cat "$pub/run/bios-generation")" = 4 ] || fail "a sidecar failure advanced the generation"
: > "$pub/libraries"
if pub_env "$storage" libraries >/dev/null; then
	fail "publication succeeded when restoring an empty path list"
fi
[ -f "$pub/libraries" ] || fail "an empty path list was deleted instead of restored"
[ ! -s "$pub/libraries" ] || fail "an empty path list was replaced ($(cat "$pub/libraries"))"

grep -q 'kill -USR1' "$storage" || fail "NextUI SIGUSR1 adapter was removed"
if grep -q 'rm -rf /run/zlyme/bios-cache' "$storage"; then
	fail "storage deletes the BIOS cache"
fi
echo "library generation ok"
