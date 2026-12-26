# shellcheck shell=sh
# Product identity stays ZLYME_VERSION. The native-only development
# defconfig stamps ZLYME_DEV_VERSION so a trial image cannot be mistaken
# for published zlyme44.6 or a later zlyme45.
#
# The configured tree wins when BR2_CONFIG names the frontend packages.
# A disagreeing ZLYME_DEFCONFIG or .zlyme-defconfig fails closed.

zlyme_read_version_file() {
	_zlyme_ver_file=$1
	if [ ! -f "$_zlyme_ver_file" ]; then
		echo "image-version: $_zlyme_ver_file is missing" >&2
		return 1
	fi
	_zlyme_ver_got=$(tr -d ' \t\r\n' < "$_zlyme_ver_file")
	if [ -z "$_zlyme_ver_got" ]; then
		echo "image-version: $_zlyme_ver_file is empty" >&2
		return 1
	fi
	printf '%s\n' "$_zlyme_ver_got"
}

zlyme_product_version() {
	zlyme_read_version_file "${1:?}/ZLYME_VERSION"
}

zlyme_dev_version() {
	zlyme_read_version_file "${1:?}/ZLYME_DEV_VERSION"
}

zlyme_config_kind() {
	_zlyme_cfg="${BR2_CONFIG:-}"
	[ -n "$_zlyme_cfg" ] && [ -f "$_zlyme_cfg" ] || return 1
	if grep -qx 'BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y' "$_zlyme_cfg"; then
		if grep -qx 'BR2_PACKAGE_ZLYME_UI=y' "$_zlyme_cfg" \
			&& grep -qx 'BR2_PACKAGE_NEXTUI=y' "$_zlyme_cfg"
		then
			printf '%s\n' coexist
			return 0
		fi
		echo "image-version: BR2_ZLYME_DEV_COEXIST_ZLYME_UI requires both ZLYME_UI and NEXTUI" >&2
		return 2
	fi
	if grep -qx 'BR2_PACKAGE_ZLYME_UI=y' "$_zlyme_cfg" \
		&& ! grep -qx 'BR2_PACKAGE_NEXTUI=y' "$_zlyme_cfg"
	then
		printf '%s\n' native
		return 0
	fi
	if grep -q '^BR2_PACKAGE_' "$_zlyme_cfg"; then
		printf '%s\n' product
		return 0
	fi
	return 1
}

zlyme_name_kind() {
	case "$1" in
		zlyme_my355_native_defconfig) printf '%s\n' native ;;
		zlyme_my355_coexist_defconfig) printf '%s\n' coexist ;;
		'') return 1 ;;
		*) printf '%s\n' product ;;
	esac
}

zlyme_recorded_name() {
	_zlyme_cfg="${BR2_CONFIG:-}"
	if [ -n "$_zlyme_cfg" ] && [ -f "$_zlyme_cfg" ]; then
		_zlyme_dir=$(dirname "$_zlyme_cfg")
		if [ -f "$_zlyme_dir/.zlyme-defconfig" ]; then
			_zlyme_recorded=$(tr -d ' \t\r\n' < "$_zlyme_dir/.zlyme-defconfig")
			if [ -n "$_zlyme_recorded" ]; then
				printf '%s\n' "$_zlyme_recorded"
				return 0
			fi
		fi
	fi
	return 1
}

zlyme_identity_kind() {
	_zlyme_kind=
	_zlyme_from_config=
	_zlyme_cfg_rc=0
	_zlyme_from_config=$(zlyme_config_kind) || _zlyme_cfg_rc=$?
	if [ "$_zlyme_cfg_rc" -eq 2 ]; then
		return 1
	elif [ "$_zlyme_cfg_rc" -eq 0 ]; then
		_zlyme_kind=$_zlyme_from_config
	fi
	if _zlyme_recorded=$(zlyme_recorded_name); then
		_zlyme_recorded_kind=$(zlyme_name_kind "$_zlyme_recorded")
		if [ -n "$_zlyme_kind" ] && [ "$_zlyme_kind" != "$_zlyme_recorded_kind" ]; then
			echo "image-version: recorded defconfig $_zlyme_recorded disagrees with BR2_CONFIG" >&2
			return 1
		fi
		[ -n "$_zlyme_kind" ] || _zlyme_kind=$_zlyme_recorded_kind
	fi
	if [ -n "${ZLYME_DEFCONFIG:-}" ]; then
		_zlyme_env_kind=$(zlyme_name_kind "$ZLYME_DEFCONFIG")
		if [ -n "$_zlyme_kind" ] && [ "$_zlyme_kind" != "$_zlyme_env_kind" ]; then
			echo "image-version: ZLYME_DEFCONFIG $ZLYME_DEFCONFIG disagrees with the configured tree" >&2
			return 1
		fi
		[ -n "$_zlyme_kind" ] || _zlyme_kind=$_zlyme_env_kind
	fi
	[ -n "$_zlyme_kind" ] || _zlyme_kind=product
	printf '%s\n' "$_zlyme_kind"
}

zlyme_dev_candidate() {
	_zlyme_kind=$(zlyme_identity_kind) || return 1
	[ "$_zlyme_kind" = native ] || [ "$_zlyme_kind" = coexist ]
}

zlyme_native_dev_candidate() {
	zlyme_dev_candidate
}

zlyme_image_version() {
	_zlyme_kind=$(zlyme_identity_kind) || return 1
	if [ "$_zlyme_kind" = native ] || [ "$_zlyme_kind" = coexist ]; then
		zlyme_dev_version "${1:?}"
	else
		zlyme_product_version "${1:?}"
	fi
}
