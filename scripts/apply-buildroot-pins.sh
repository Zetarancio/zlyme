#!/usr/bin/env bash
# Apply or roll back the Buildroot pin patch on a checkout of the
# recorded base commit. The whole patch is the state, not the version
# strings inside it. A stamp and a copy of the applied patch live in
# the Buildroot tree so a later selection can reverse that exact diff.
# Unrelated dirty files are left alone. This never resets or cleans.
set -euo pipefail

say() { printf 'buildroot-pins: %s\n' "$*" >&2; }
die() { say "$*"; exit 1; }

br=
base=
tag=
patch=
unpin=0
while [ "$#" -gt 0 ]; do
	case "$1" in
	--buildroot) br=$2; shift 2 ;;
	--base) base=$2; shift 2 ;;
	--tag) tag=$2; shift 2 ;;
	--patch) patch=$2; shift 2 ;;
	--unpin) unpin=1; shift ;;
	*) die "unknown argument $1" ;;
	esac
done
[ -n "$br" ] && [ -d "$br/.git" ] || die "Buildroot checkout is missing"
[ -n "$base" ] && [ -n "$tag" ] || die "base commit and tag are required"
if [ "$unpin" -eq 1 ] && [ -n "$patch" ]; then
	die "unpin and a selected patch cannot both be set"
fi
if [ "$unpin" -eq 0 ]; then
	[ -n "$patch" ] && [ -f "$patch" ] || die "selected pin patch is missing"
fi

stamp=$br/.zlyme-pin-stamp
stored=$br/.zlyme-pin.patch
lock=$br/.zlyme-pin.lock

exec 9>"$lock"
flock 9

have=$(git -C "$br" rev-parse HEAD)
[ "$have" = "$base" ] || die "HEAD $have is not the recorded base $base"
described=$(git -C "$br" describe --tags --exact-match 2>/dev/null || echo none)
[ "$described" = "$tag" ] || die "tag $described is not $tag"

if [ "$unpin" -eq 1 ]; then
	selected=none
else
	selected=$(sha256sum "$patch" | awk '{print $1}')
fi
if [ -f "$stamp" ]; then
	recorded=$(tr -d '[:space:]' < "$stamp")
else
	recorded=none
fi

# git apply does not flip direction when one file already matches.
# patch(1) does, and a partial tree can then look successful.
apply_check() {
	# $1 is empty or --reverse. $2 is the patch file.
	# shellcheck disable=SC2086
	git -C "$br" apply --check $1 "$2" >/dev/null 2>&1
}

apply_now() {
	# shellcheck disable=SC2086
	git -C "$br" apply $1 "$2" >/dev/null
}

remember() {
	# $1 is the source patch. The stamp is written after the copy.
	cp -f "$1" "$stored"
	printf '%s\n' "$selected" > "$stamp"
}

forget() {
	rm -f "$stamp" "$stored"
}

if [ "$recorded" = "$selected" ]; then
	if [ "$selected" = none ]; then
		exit 0
	fi
	if apply_check --reverse "$patch"; then
		cmp -s "$patch" "$stored" 2>/dev/null || cp -f "$patch" "$stored"
		exit 0
	fi
	die "the recorded pin does not match the tree. Refusing to reset managed files."
fi

if [ "$recorded" != none ]; then
	[ -f "$stored" ] || die "the pin stamp has no saved patch. Refusing to reset."
	got=$(sha256sum "$stored" | awk '{print $1}')
	[ "$got" = "$recorded" ] || die "the saved pin patch does not match its stamp."
	if ! apply_check --reverse "$stored"; then
		die "the recorded pin cannot be reversed. Managed files were left as they are."
	fi
	apply_now --reverse "$stored"
	forget
fi

if [ "$selected" = none ]; then
	exit 0
fi

if apply_check "" "$patch"; then
	apply_now "" "$patch"
	remember "$patch"
	exit 0
fi
if apply_check --reverse "$patch"; then
	remember "$patch"
	exit 0
fi
die "the selected pin is neither applied nor applicable. Refusing to reset."
