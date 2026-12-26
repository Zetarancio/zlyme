# Mandatory launch preparation. Logging is not this file.
# The same ROM with both resolved paths is not prepared again.
# A different ROM, or a missing path, is. An empty ROM does not
# record a resolved launch.
if [ -z "${ROM:-}" ]; then
	return 0 2>/dev/null || exit 0
fi
if [ "${ZLYME_RESOLVED_ROM:-}" = "$ROM" ] && [ -n "${BIOS_PATH:-}" ] \
	&& [ -n "${SAVES_PATH:-}" ]; then
	return 0 2>/dev/null || exit 0
fi
_prep_lib=${ZLYME_LIBRARY_SH:-}
if [ -z "$_prep_lib" ]; then
	if [ -r /usr/share/zlyme/zlyme-library.sh ]; then
		_prep_lib=/usr/share/zlyme/zlyme-library.sh
	else
		_prep_lib=/usr/share/nextui/bin/zlyme-library.sh
	fi
fi
if [ ! -r "$_prep_lib" ]; then
	echo "zlyme: launch preparation is missing" >&2
	exit 1
fi
# shellcheck disable=SC1090
. "$_prep_lib"
if ! zlyme_library_for "$ROM"; then
	echo "zlyme: launch setup failed for $ROM" >&2
	exit 1
fi
unset _prep_lib
