#!/bin/sh
# Isolated checks for zlyme-wifi forget-id. Duplicate SSIDs must not
# remove another saved profile. No host radio is used.
set -eu
ROOT=$(CDPATH='' cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
WIFI="$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi"
fail() { echo "wifi-forget: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
bin=$work/bin
mkdir -p "$bin"
store=$work/networks
log=$work/wpa.log
: >"$log"

write_store() {
	cat >"$store" <<'EOF'
network id / ssid / bssid / flags
3	dup	any	
7	dup	any	
9	solo	any	
11		any	[P2P-PERSISTENT]
EOF
}

cat >"$bin/wpa_cli" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
	case "$1" in
		-p|-i) shift 2 ;;
		*) break ;;
	esac
done
printf 'argv:%s\n' "$*" >> "$ZLYME_WPA_LOG"
case "$1" in
	list_networks)
		cat "$ZLYME_WPA_STORE"
		;;
	remove_network)
		id=$2
		awk -F '\t' -v id="$id" 'NR == 1 { print; next } $1 != id { print }' \
			"$ZLYME_WPA_STORE" > "$ZLYME_WPA_STORE.next"
		mv "$ZLYME_WPA_STORE.next" "$ZLYME_WPA_STORE"
		printf 'OK\n'
		;;
	save_config)
		printf 'OK\n'
		;;
	log_level)
		if [ $# -ge 2 ]; then
			printf '%s\n' "$2" > "$ZLYME_WPA_STORE.level"
			printf 'OK\n'
		elif [ -f "$ZLYME_WPA_STORE.level" ]; then
			printf 'Current log level: %s\n' "$(cat "$ZLYME_WPA_STORE.level")"
		else
			printf 'Current log level: INFO\n'
		fi
		;;
	*)
		printf 'OK\n'
		;;
esac
EOF
chmod 0755 "$bin/wpa_cli"

run_wifi() {
	PATH="$bin:$PATH" IFACE=lo ZLYME_WPA_LOG="$log" ZLYME_WPA_STORE="$store" \
		"$WIFI" "$@"
}

write_store
if run_wifi forget-id 7 other; then
	fail "forget-id accepted a mismatched SSID"
fi
grep -q "$(printf '7\tdup\t')" "$store" || fail "mismatched SSID removed the saved profile"

write_store
run_wifi forget-id 7 dup || fail "forget-id refused the selected duplicate SSID"
grep -q "$(printf '7\tdup\t')" "$store" && fail "selected profile remained after forget-id"
grep -q "$(printf '3\tdup\t')" "$store" || fail "duplicate SSID removed the other profile"
grep -q "$(printf '9\tsolo\t')" "$store" || fail "unrelated profile was removed"

write_store
if run_wifi forget-id 11 ''; then
	fail "forget-id accepted an empty SSID"
fi
if run_wifi forget-id 11 p2p; then
	fail "forget-id removed a P2P-persistent profile"
fi
grep -q "$(printf '11\t')" "$store" || fail "P2P-persistent profile disappeared"

write_store
if run_wifi forget-id 99 dup; then
	fail "forget-id accepted a missing profile id"
fi

[ "$(run_wifi log-level)" = warning ] || fail "default diagnostics level was not warning"
run_wifi log-level debug || fail "debug diagnostics were refused"
[ "$(run_wifi log-level)" = debug ] || fail "debug diagnostics were not read back"
run_wifi log-level warning || fail "warning diagnostics were refused"
[ "$(run_wifi log-level)" = warning ] || fail "warning diagnostics were not read back"
if run_wifi log-level info; then
	fail "obsolete info diagnostics level was accepted"
fi
echo "wifi-forget ok"
