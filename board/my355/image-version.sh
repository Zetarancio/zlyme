# shellcheck shell=sh
# The product identity is ZLYME_VERSION. While ZLYME_DEV_VERSION exists,
# every image is a development candidate and carries that name instead, so
# a trial image cannot be mistaken for a release. Preparing a release
# removes the file.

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

zlyme_dev_candidate() {
	[ -e "${1:?}/ZLYME_DEV_VERSION" ]
}

zlyme_image_version() {
	if zlyme_dev_candidate "${1:?}"; then
		zlyme_dev_version "$1"
	else
		zlyme_product_version "$1"
	fi
}
