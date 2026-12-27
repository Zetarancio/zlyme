#!/bin/sh
# Isolated production reconnect assertion. The host UI suite stays on mocks.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
# shellcheck disable=SC1091
. "$ROOT/scripts/tests/zlyme-radio-require-isolation.sh"
fail() { echo "wifi-reconnect: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/owner"
cat > "$work/owner/wpa_cli" <<'EOF'
#!/bin/sh
shift 4
if [ "$1" = list_networks ]; then
	printf 'network id / ssid / bssid / flags\n7\t01\tany\t\n'
else
	printf '%s\n' "$*" > "$0.unexpected"
	exit 1
fi
EOF
chmod +x "$work/owner/wpa_cli"
if PATH="$work/owner:$PATH" "$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-wifi" reconnect 7 1; then
	fail "owner accepted the wrong numeric-looking SSID"
fi
[ ! -e "$work/owner/wpa_cli.unexpected" ] || fail "owner attempted to select the wrong profile"
echo "wifi-reconnect ok"
