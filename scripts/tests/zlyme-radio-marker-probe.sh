#!/bin/sh
# Host-side helper for the isolation probe. An environment marker alone
# must not skip the sandbox. This script lives in the repository so the
# synthetic root can execute it after re-entry.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
printf 'marker-bypass host_rfkill=%s python3=%s\n' \
	"$([ -e /dev/rfkill ] && echo yes || echo no)" \
	"$([ -e /usr/bin/python3 ] && echo yes || echo no)"
