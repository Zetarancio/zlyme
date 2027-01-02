#!/bin/sh
# HTTPS certificate checks of the Music Player network code, against loopback
# servers with their own certificates. It needs the extracted player source,
# so Validation does not run it.
# CI: no. It needs the Music Player source that Buildroot unpacks.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
servers=
cleanup() {
	for pid in $servers; do
		kill "$pid" 2>/dev/null || true
	done
	rm -rf "$suite_work"
}
trap cleanup EXIT
patch=$ROOT/package/system/music-player/0005-verify-tls-certificates.patch

. "$ROOT/scripts/dev/zlyme-music-host-src.sh"
zlyme_music_host_src "$ROOT" "$work/src" || missing "the extracted player source is not available"
mkdir "$work/new"
sed -n '/^--- \/dev\/null/,/^--- a\/src\/include/p' "$patch" | sed '$d' > "$work/header.patch"
patch -s -d "$work/new" -p2 < "$work/header.patch" || fail "the TLS header does not extract"
cmp -s "$work/new/zlyme_tls.h" "$work/src/zlyme_tls.h" || missing "the extracted source is older than the patch; rebuild music-player"
if grep -rn 'MBEDTLS_SSL_VERIFY_NONE' "$work/src"/*.c; then
	fail "a connection still accepts any certificate"
fi
for file in http_download.c radio.c radio_net.c; do
	grep -q 'zlyme_tls_require_ca(' "$work/src/$file" || fail "$file does not require a certificate"
done

# One RSA root, so both threads of the race case meet the same key first.
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=zlyme-test-root \
	-keyout "$work/ca.key" -out "$work/ca.pem" 2>/dev/null
openssl req -x509 -newkey rsa:2048 -nodes -days 30 -subj /CN=other-root \
	-keyout "$work/other.key" -out "$work/other.pem" 2>/dev/null
# name, host, issuer, first day, last day
issue() {
	openssl req -newkey rsa:2048 -nodes -subj "/CN=$2" -keyout "$work/$1.key" -out "$work/$1.csr" 2>/dev/null
	printf 'subjectAltName=DNS:%s\n' "$2" > "$work/$1.ext"
	openssl x509 -req -in "$work/$1.csr" -CA "$work/$3.pem" -CAkey "$work/$3.key" -CAcreateserial \
		-not_before "$(date -u -d "$4" +%Y%m%d000000Z)" -not_after "$(date -u -d "$5" +%Y%m%d000000Z)" \
		-extfile "$work/$1.ext" -out "$work/$1.pem" 2>/dev/null
}
issue good localhost ca '1 day ago' '10 days'
issue wronghost elsewhere.invalid ca '1 day ago' '10 days'
issue untrusted localhost other '1 day ago' '10 days'
issue expired localhost ca '20 days ago' '2 days ago'
issue future localhost ca '2 days' '10 days'

cat > "$work/serve.py" << 'EOF'
import http.server, ssl, sys
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("Content-Length", "5")
        self.end_headers()
        self.wfile.write(b"hello")
    def log_message(self, *args):
        pass
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(sys.argv[1], sys.argv[2])
server = http.server.ThreadingHTTPServer(("127.0.0.1", 0), H)
server.socket = context.wrap_socket(server.socket, server_side=True)
with open(sys.argv[3] + ".tmp", "w") as out:
    out.write(str(server.server_port))
import os
os.rename(sys.argv[3] + ".tmp", sys.argv[3])
server.serve_forever()
EOF
for name in good wronghost untrusted expired future; do
	python3 "$work/serve.py" "$work/$name.pem" "$work/$name.key" "$work/$name.port" 2>/dev/null &
	servers="$servers $!"
	i=0
	while [ ! -s "$work/$name.port" ] && [ "$i" -lt 100 ]; do
		sleep 0.05
		i=$((i + 1))
	done
	[ -s "$work/$name.port" ] || fail "the $name server did not start"
done

cat > "$work/main.c" << 'EOF'
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include "radio_net.h"
#include "zlyme_tls.h"
static const char *target;
static pthread_barrier_t gate;
static int fetch(void)
{
	uint8_t body[256];
	int got = radio_net_fetch(target, body, sizeof body, NULL, 0);
	return got == 5 && memcmp(body, "hello", 5) == 0;
}
/* What each connection does with the shared roots, without a server that
 * would put the two in order. */
static void *verify(void *ok)
{
	mbedtls_ssl_config conf;
	mbedtls_x509_crt leaf;
	uint32_t flags = 0;
	int parsed;
	mbedtls_ssl_config_init(&conf);
	mbedtls_x509_crt_init(&leaf);
	parsed = mbedtls_x509_crt_parse_file(&leaf, target);
	pthread_barrier_wait(&gate);
	zlyme_tls_require_ca(&conf);
	*(int *)ok = parsed == 0 && mbedtls_x509_crt_verify(&leaf, &zlyme_tls_roots, NULL,
		"localhost", &flags, NULL, NULL) == 0;
	mbedtls_x509_crt_free(&leaf);
	return NULL;
}
int main(int argc, char **argv)
{
	pthread_t thread[2];
	int ok[2] = {0, 0};
	if (argc != 3)
		return 2;
	target = argv[2];
	if (strcmp(argv[1], "fetch") == 0)
		return fetch() ? 0 : 1;
	pthread_barrier_init(&gate, NULL, 2);
	for (int i = 0; i < 2; i++)
		pthread_create(&thread[i], NULL, verify, &ok[i]);
	for (int i = 0; i < 2; i++)
		pthread_join(thread[i], NULL);
	return ok[0] && ok[1] ? 0 : 1;
}
EOF
# The network code uses only logging from the player's shared headers.
mkdir "$work/stub"
printf '#include <stdio.h>\n#include <stdint.h>\n#include <stdbool.h>\n' > "$work/stub/defines.h"
printf '#define LOG_error(...) fprintf(stderr, __VA_ARGS__)\n#define LOG_info(...) (void)0\n#define LOG_debug(...) (void)0\n#define LOG_warn(...) (void)0\n' > "$work/stub/api.h"
cd "$work/src"
build() {
	out=$1
	shift
	cc -w -O1 -g -std=gnu11 "$@" -DMBEDTLS_CONFIG_FILE='<mbedtls_config.h>' \
		-DZLYME_TLS_CA_BUNDLE="\"$work/ca.pem\"" \
		-I"$work/stub" -I. -Iinclude -Iinclude/mbedtls_lib -o "$out" "$work/main.c" radio_net.c \
		include/mbedtls_entropy_alt.c include/mbedtls_lib/*.c -lz -lpthread -lm
}
build "$work/client" || fail "the client did not build"
build "$work/client-tsan" -fsanitize=thread || fail "the race client did not build"

"$work/client" fetch "https://localhost:$(cat "$work/good.port")/" || fail "a valid certificate was refused"
for name in wronghost untrusted expired future; do
	if "$work/client" fetch "https://localhost:$(cat "$work/$name.port")/"; then
		fail "the $name certificate was accepted"
	fi
done

# HLS prefetch, lyrics and the stream can connect at the same time.
TSAN_OPTIONS=exitcode=66 "$work/client-tsan" verify "$work/good.pem" > "$work/race.log" 2>&1 || {
	sed -n 1,30p "$work/race.log" >&2
	fail "two first connections share unprotected certificate state"
}
echo "music player tls ok"
