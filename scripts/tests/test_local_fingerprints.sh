#!/bin/sh
# Every SITE_METHOD=local package is fingerprinted, or explicitly excepted.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
build=$ROOT/build.sh
exc=$ROOT/scripts/tests/fingerprint-exceptions.txt
missing=0

while IFS= read -r mk; do
	if ! grep -Eq '^[[:space:]]*[A-Za-z0-9_]*SITE_METHOD[[:space:]]*=[[:space:]]*local[[:space:]]*$' "$mk"; then
		continue
	fi
	dir=$(basename "$(dirname "$mk")")
	if grep -Eq "^[[:space:]]*refresh_compiled_package[[:space:]]+${dir}([[:space:]]|$)" "$build"; then
		continue
	fi
	if awk -F '\t' -v pkg="$dir" '
		/^[[:space:]]*#/ || NF == 0 { next }
		$1 == pkg && $2 ~ /[^[:space:]]/ { found = 1 }
		END { exit found ? 0 : 1 }
	' "$exc"; then
		continue
	fi
	echo "local package ${dir} has no fingerprint and no exception rationale" >&2
	missing=1
done <<EOF
$(find "$ROOT/package" -name '*.mk' -print)
EOF

if [ "$missing" -ne 0 ]; then
	exit 1
fi

# The eight packages that used to be omitted must be calls, not exceptions.
for dir in zlyme-input zlyme-jackd miyoo-flip-gamepad rk3568-dmc \
	rtl8733bu-power gpudriver pico8 rtl8723fu-firmware
do
	grep -Eq "^[[:space:]]*refresh_compiled_package[[:space:]]+${dir}([[:space:]]|$)" "$build" || {
		echo "expected fingerprint for ${dir}" >&2
		exit 1
	}
done

# NextUI Settings compiles this neutral source directly. Package selection
# does not imply Buildroot will rebuild a previously compiled settings.elf.
# Full-image source fingerprinting must invalidate the NextUI package when
# either the source or its header changes.
nextui_inputs=$(sed -n '/^[[:space:]]*refresh_compiled_package nextui /,/^[[:space:]]*refresh_compiled_package minui-list /p' "$build")
for src in package/system/zlyme-input/ff_gain.c package/system/zlyme-input/ff_gain.h; do
	printf '%s\n' "$nextui_inputs" | grep -Fq "$src" || {
		echo "NextUI fingerprint misses directly compiled source $src" >&2
		exit 1
	}
done
# NextUI installs these through symlinks. The fingerprint must name the
# regular files, because find does not follow the links.
for src in package/system/zlyme-systems/rom-dirs.txt \
	package/system/zlyme-systems/rom-exts.txt \
	package/system/zlyme-systems/emu-alts.txt \
	package/system/zlyme-systems/emu-defaults.txt
do
	printf '%s\n' "$nextui_inputs" | grep -Fq "$src" || {
		echo "NextUI fingerprint misses copied system table $src" >&2
		exit 1
	}
done

# The session installs files that live in another package directory.
session_inputs=$(sed -n '/^[[:space:]]*refresh_compiled_package zlyme-session /,/^[[:space:]]*refresh_compiled_package zlyme-moonlight-ui /p' "$build")
sed -n 's|.*$(BR2_EXTERNAL_ZLYME_PATH)/\(package/system/nextui/[^ ]*\).*|\1|p' \
	"$ROOT/package/system/zlyme-session/zlyme-session.mk" > "${TMPDIR:-/tmp}/session-inputs.$$"
trap 'rm -f "${TMPDIR:-/tmp}/session-inputs.$$"' EXIT
[ -s "${TMPDIR:-/tmp}/session-inputs.$$" ] || { echo "no session inputs were found" >&2; exit 1; }
while IFS= read -r src; do
	printf '%s\n' "$session_inputs" | grep -Fq "$src" || {
		echo "zlyme-session fingerprint misses installed file $src" >&2
		exit 1
	}
done < "${TMPDIR:-/tmp}/session-inputs.$$"

echo "local fingerprints ok"
