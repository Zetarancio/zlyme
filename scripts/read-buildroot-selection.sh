# Read board/my355/buildroot-pins/selection.
# Usage: read_buildroot_selection /path/to/selection
# Sets BUILDROOT_TAG, BUILDROOT_COMMIT, and BUILDROOT_PIN_PATCH.
# A comment starts with '#'. The patch value is a file name or none.
read_buildroot_selection() {
	_sel_file=$1
	[ -f "$_sel_file" ] || return 1
	BUILDROOT_TAG=
	BUILDROOT_COMMIT=
	BUILDROOT_PIN_PATCH=
	while read -r _sel_key _sel_value; do
		case $_sel_key in
		'' | \#*) continue ;;
		tag) BUILDROOT_TAG=$_sel_value ;;
		commit) BUILDROOT_COMMIT=$_sel_value ;;
		patch) BUILDROOT_PIN_PATCH=$_sel_value ;;
		*) return 1 ;;
		esac
	done < "$_sel_file"
	[ -n "$BUILDROOT_TAG" ] && [ -n "$BUILDROOT_COMMIT" ] && [ -n "$BUILDROOT_PIN_PATCH" ]
}
