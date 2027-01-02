#!/bin/sh
# zlyme-proxy: one parser, no proxy when anything is wrong, and only for the
# programs that ask.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
PROXY=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-proxy
export ZLYME_PROXY_CONF=$work/proxy.conf

# Disabled, including a missing file, emits no proxy URL.
out=$("$PROXY" env)
printf '%s\n' "$out" | grep -q '://' && fail "disabled env emitted a proxy URL"
"$PROXY" curl-args | grep -qx -- '--noproxy'

# HTTP and SOCKS5 rendering, plus the local bypass.
"$PROXY" set 1 http proxy.example 8080
"$PROXY" curl-args > "$work/http.args"
grep -qx 'http://proxy.example:8080' "$work/http.args"
grep -qx 'localhost,127.0.0.1,::1' "$work/http.args"
"$PROXY" set 1 socks5 proxy.example 1080
"$PROXY" env | grep -q "socks5h://proxy.example:1080" || fail "socks5h URL"
"$PROXY" env | grep -q 'no_proxy='"'"'localhost,127.0.0.1,::1'"'" || fail "no_proxy"

# Malformed protocol, host, and port are rejected or fail closed.
"$PROXY" set 1 ftp proxy.example 80 >/dev/null 2>&1 && fail "ftp protocol accepted"
"$PROXY" set 1 http '' 80 >/dev/null 2>&1 && fail "empty host accepted"
"$PROXY" set 1 http proxy.example 0 >/dev/null 2>&1 && fail "port 0 accepted"
"$PROXY" set 1 http proxy.example 65536 >/dev/null 2>&1 && fail "port 65536 accepted"
"$PROXY" set 1 http 'bad;host' 80 >/dev/null 2>&1 && fail "host metacharacter accepted"
# The line and argv protocol rejects whitespace, quotes, and control bytes.
# Bracketed IPv6 stays usable. A bare colon cannot smuggle a port.
"$PROXY" set 1 http 'bad host' 80 >/dev/null 2>&1 && fail "host space accepted"
"$PROXY" set 1 http 'bad/host' 80 >/dev/null 2>&1 && fail "host slash accepted"
"$PROXY" set 1 http 'bad@host' 80 >/dev/null 2>&1 && fail "host at-sign accepted"
"$PROXY" set 1 http "bad'host" 80 >/dev/null 2>&1 && fail "host quote accepted"
"$PROXY" set 1 http '$(id)' 80 >/dev/null 2>&1 && fail "host command substitution accepted"
"$PROXY" set 1 http '`id`' 80 >/dev/null 2>&1 && fail "host backtick accepted"
"$PROXY" set 1 http '2001:db8::1' 80 >/dev/null 2>&1 && fail "unbracketed IPv6 accepted"
"$PROXY" set 1 http "$(printf 'bad\nhost.example')" 80 >/dev/null 2>&1 && fail "host newline accepted"
"$PROXY" set 1 http "$(printf 'bad\rhost.example')" 80 >/dev/null 2>&1 && fail "host CR accepted"
"$PROXY" set 1 http "$(printf 'bad\001host.example')" 80 >/dev/null 2>&1 && fail "host control character accepted"
"$PROXY" set 1 socks5 '[2001:db8::1]' 1080
"$PROXY" curl-args | grep -Fqx 'socks5h://[2001:db8::1]:1080' || fail "bracketed IPv6 URL"
printf '%s\n' 'enabled=1' 'protocol=ftp' 'host=a' 'port=1' > "$ZLYME_PROXY_CONF"
"$PROXY" env | grep -q '://' && fail "malformed config emitted a proxy URL"
"$PROXY" get | grep -qx 'enabled=0'
"$PROXY" get | grep -qx 'valid=0'
# A newline inside a stored value splits into another line. It must not
# become an extra curl argument or a second proxy URL.
printf '%s\n' 'enabled=1' 'protocol=http' 'host=ok.example' '--proxy' 'http://evil.example' 'port=80' > "$ZLYME_PROXY_CONF"
"$PROXY" curl-args > "$work/split.args"
grep -q 'evil.example' "$work/split.args" && fail "split line became a proxy URL"
grep -qx 'http://ok.example:80' "$work/split.args"
printf 'enabled=1\nprotocol=http\nhost=bad host\nport=80\n' > "$ZLYME_PROXY_CONF"
"$PROXY" env | grep -q '://' && fail "spaced host emitted a proxy URL"
printf 'enabled=1\nprotocol=http\nhost=proxy.example\r\nport=80\n' > "$ZLYME_PROXY_CONF"
"$PROXY" env | grep -q '://' && fail "CR host emitted a proxy URL"
# /storage is exFAT. A POSIX mode is not the confidentiality contract.
"$PROXY" set 0 http proxy.example 8080
grep -q 'not a confidentiality control' "$PROXY" || fail "mode comment missing"
grep -n '\beval\b' "$PROXY" && fail "proxy helper uses eval"
grep -q '2>/dev/null' "$PROXY" || fail "proxy test can print the address"

grep -q 'pak-launch.sh' "$ROOT/package/system/zlyme-session/zlyme-session"
grep -q 'zlyme-proxy get' "$ROOT/package/system/zlyme-session/pak-launch.sh"

# zlyme-proxy is the only parser. Reset deletes the file. The session
# comment names it and does not open it.
if grep -rIn 'proxy\.conf' "$ROOT/package" "$ROOT/board" >/dev/null 2>&1; then
	hits=$(grep -rIn 'proxy\.conf' "$ROOT/package" "$ROOT/board" || true)
	extra=$(printf '%s\n' "$hits" \
		| grep -v '/usr/sbin/zlyme-proxy:' \
		| grep -v 'zlyme-reset:' \
		| grep -v 'The helper reads proxy.conf' || true)
	[ -z "$extra" ] || fail "another component parses proxy.conf: $extra"
fi

echo "$suite ok"
