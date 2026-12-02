#!/usr/bin/env bash
# Apply or roll back the selected Buildroot pin on a checkout of the
# recorded base commit. The selection names the tag, the commit, and
# one optional patch. The whole patch is the state, not the version
# strings inside it. A stamp and a copy of the applied patch live in
# the Buildroot tree so a later selection can reverse that exact diff.
# Unrelated dirty files are left alone. This never resets or cleans.
set -euo pipefail

say() { printf 'buildroot-pins: %s\n' "$*" >&2; }
die() { say "$*"; exit 1; }

# shellcheck source=read-buildroot-selection.sh
. "$(CDPATH= cd -- "$(dirname "$0")" && pwd)/read-buildroot-selection.sh"

br=
base=
tag=
patch=
selection=
unpin=0
while [ "$#" -gt 0 ]; do
	case "$1" in
	--buildroot) br=$2; shift 2 ;;
	--base) base=$2; shift 2 ;;
	--tag) tag=$2; shift 2 ;;
	--patch) patch=$2; shift 2 ;;
	--selection) selection=$2; shift 2 ;;
	--unpin) unpin=1; shift ;;
	*) die "unknown argument $1" ;;
	esac
done
if [ -n "$selection" ]; then
	if [ -n "$base" ] || [ -n "$tag" ] || [ -n "$patch" ] || [ "$unpin" -eq 1 ]; then
		die "a selection replaces the base, the tag, and the patch"
	fi
	if ! read_buildroot_selection "$selection"; then
		die "Buildroot selection is incomplete"
	fi
	base=$BUILDROOT_COMMIT
	tag=$BUILDROOT_TAG
	case $BUILDROOT_PIN_PATCH in
	none)
		unpin=1
		;;
	*[!A-Za-z0-9._-]*)
		die "selected pin patch must be a file name, or none"
		;;
	*)
		patch="$(CDPATH= cd -- "$(dirname "$selection")" && pwd)/$BUILDROOT_PIN_PATCH"
		[ -f "$patch" ] || die "selected pin patch is missing: $patch"
		;;
	esac
fi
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

# git apply --check reports whether hunks match. A later edit outside
# those hunks still passes. The managed files are the paths in the
# patch, and they have to match the base tree plus that patch.
apply_check() {
	# $1 is empty or --reverse. $2 is the patch file.
	# shellcheck disable=SC2086
	git -C "$br" apply --check $1 "$2" >/dev/null 2>&1
}

apply_now() {
	# shellcheck disable=SC2086
	git -C "$br" apply $1 "$2" >/dev/null
}

patch_paths() {
	# The path is everything after the two counts, including spaces.
	git -C "$br" apply --numstat "$1" | cut -f3-
}

# 0 when every managed path's worktree matches HEAD plus the patch.
# A path the patch deletes has to be absent. git diff does not report
# a worktree file once the index entry is gone.
managed_match() {
	local patch=$1 tmp index f
	tmp=$(mktemp -d)
	index=$tmp/index
	if ! GIT_INDEX_FILE=$index git -C "$br" read-tree HEAD \
		|| ! GIT_INDEX_FILE=$index git -C "$br" apply --cached "$patch" >/dev/null 2>&1
	then
		rm -rf "$tmp"
		return 1
	fi
	while IFS= read -r -d '' f; do
		[ -n "$f" ] || continue
		if ! GIT_INDEX_FILE=$index git -C "$br" ls-files --error-unmatch -- "$f" >/dev/null 2>&1; then
			if [ -e "$br/$f" ] || [ -L "$br/$f" ]; then
				rm -rf "$tmp"
				return 1
			fi
			continue
		fi
		if ! GIT_INDEX_FILE=$index git -C "$br" diff --exit-code --quiet -- "$f" >/dev/null 2>&1; then
			rm -rf "$tmp"
			return 1
		fi
	done < <(GIT_INDEX_FILE=$index git -C "$br" diff-index -z --cached --name-only HEAD)
	rm -rf "$tmp"
	return 0
}

# 0 when those same paths still match HEAD, so applying cannot mix an
# outside edit into the result.
managed_at_base() {
	local patch=$1 f
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		git -C "$br" diff --exit-code --quiet HEAD -- "$f" >/dev/null 2>&1 || return 1
	done <<EOF
$(patch_paths "$patch")
EOF
}

# 0 when the patch applies to HEAD. The worktree may still hold an
# older pin. This check uses a temporary index so a refusal does not
# have to reverse that pin first.
applies_to_base() {
	local patch=$1 tmp index
	tmp=$(mktemp -d)
	index=$tmp/index
	if GIT_INDEX_FILE=$index git -C "$br" read-tree HEAD \
		&& GIT_INDEX_FILE=$index git -C "$br" apply --cached --check "$patch" >/dev/null 2>&1
	then
		rm -rf "$tmp"
		return 0
	fi
	rm -rf "$tmp"
	return 1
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
	if managed_match "$patch"; then
		cmp -s "$patch" "$stored" 2>/dev/null || cp -f "$patch" "$stored"
		exit 0
	fi
	die "managed files do not match the recorded pin. Refusing to reset them."
fi

pending_reverse=0
if [ "$recorded" != none ]; then
	[ -f "$stored" ] || die "the pin stamp has no saved patch. Refusing to reset."
	got=$(sha256sum "$stored" | awk '{print $1}')
	[ "$got" = "$recorded" ] || die "the saved pin patch does not match its stamp."
	if ! managed_match "$stored"; then
		die "managed files do not match the recorded pin. Refusing to reverse them."
	fi
	if ! apply_check --reverse "$stored"; then
		die "the recorded pin cannot be reversed. Managed files were left as they are."
	fi
	pending_reverse=1
fi

# Put a reversed recorded pin back. The stamp is still the old patch
# until a new selection is remembered.
restore_recorded() {
	[ "$pending_reverse" -eq 1 ] || return 0
	if apply_check "" "$stored"; then
		apply_now "" "$stored"
		return 0
	fi
	die "the selected pin was not applied, and the recorded pin could not be restored."
}

if [ "$selected" = none ]; then
	if [ "$pending_reverse" -eq 1 ]; then
		apply_now --reverse "$stored"
		forget
	fi
	exit 0
fi

# A patch that does not apply to the base must not reverse the pin
# that is already there. Matching only the selected paths is not
# enough: the recorded pin may still change a path this patch omits.
if ! applies_to_base "$patch"; then
	die "the selected pin is neither applied nor applicable. Refusing to reset."
fi
if [ "$pending_reverse" -eq 1 ]; then
	apply_now --reverse "$stored"
fi
if managed_match "$patch"; then
	remember "$patch"
	exit 0
fi
if managed_at_base "$patch" && apply_check "" "$patch"; then
	apply_now "" "$patch"
	if managed_match "$patch"; then
		remember "$patch"
		exit 0
	fi
	if apply_check --reverse "$patch"; then
		apply_now --reverse "$patch"
	fi
fi
restore_recorded
die "the selected pin is neither applied nor applicable. Refusing to reset."
