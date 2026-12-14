# Mandatory launch preparation. Logging is not this file.
# A second source in the same shell does not prepare the same ROM twice.
# An empty ROM does not mark preparation done, so a later ROM still prepares.
if [ "${ZLYME_LAUNCH_PREP_DONE:-}" = 1 ]; then
	return 0 2>/dev/null || exit 0
fi
if [ -z "${ROM:-}" ]; then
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
ZLYME_LAUNCH_PREP_DONE=1
export ZLYME_LAUNCH_PREP_DONE
