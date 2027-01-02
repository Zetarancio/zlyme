#!/bin/sh
# A libpulse program with the shipped client.conf. Without pipewire-pulse it
# fails, and it never starts a PulseAudio daemon.
# CI: no. The runner has no libpulse headers.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
mkdir -p "$work/run" "$work/state" "$work/cfg"
sed "s#/run/zlyme/pipewire#$work/run#g" "$ROOT/board/my355/fsoverlay/etc/pulse/client.conf" > "$work/client.conf"
grep -q "unix:$work/run/pulse/native" "$work/client.conf" || fail "client.conf names another socket"
cat > "$work/noserver.c" << 'EOF'
#include <pulse/simple.h>
#include <pulse/error.h>
int main(void)
{
    pa_sample_spec ss = { PA_SAMPLE_S16LE, 48000, 2 };
    int err = 0;
    pa_simple *s = pa_simple_new(NULL, "zlyme-test", PA_STREAM_PLAYBACK,
                                 NULL, "tone", &ss, NULL, NULL, &err);
    if (s) {
        pa_simple_free(s);
        return 0;
    }
    return 1;
}
EOF
pkg-config --exists libpulse-simple || missing "the libpulse headers"
cc -std=c11 -Wall -Wextra -Werror -o "$work/noserver" "$work/noserver.c" -lpulse-simple
if PULSE_CLIENTCONFIG="$work/client.conf" "$work/noserver"; then
	fail "libpulse connected or autospawned without a server"
fi
echo "$suite ok"
