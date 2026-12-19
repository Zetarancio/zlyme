#!/bin/sh
# PORTS library helper selection. Scratch libraries only. No real mounts.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "ports-library: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

storage=$work/storage
sd2=$work/sd2
mkdir -p "$storage/Roms/Ports (PORTS)" "$sd2/Roms/Ports (PORTS)" "$work/bin"
printf '%s\n' "$storage" "$sd2" > "$work/libs"
printf '#!/bin/sh\nexit 0\n' > "$storage/Roms/Ports (PORTS)/os.sh"
printf '#!/bin/sh\nexit 0\n' > "$sd2/Roms/Ports (PORTS)/sd2.sh"
chmod +x "$storage/Roms/Ports (PORTS)/os.sh" "$sd2/Roms/Ports (PORTS)/sd2.sh"

cat > "$work/library.sh" << EOF
. "$ROOT/package/system/zlyme-session/zlyme-library.sh"
zlyme_ports_bind() {
	library=\$(zlyme_library_root "\$1") || return 1
	printf '%s\n' "\$library" > "$work/bound"
	export HM_PORTS_DIR="\$library/Roms/Ports (PORTS)"
}
zlyme_ports_unbind() { : > "$work/unbound"; }
EOF

cat > "$work/prepare" << 'EOF'
#!/bin/sh
exit 0
EOF
cat > "$work/rootbin" << 'EOF'
#!/bin/sh
printf '%s\n' 'HM_TOOLS_DIR=/engine'
EOF
chmod +x "$work/prepare" "$work/rootbin"

pak=$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh
run_pak() {
	ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
	ZLYME_LIBRARY_SH=$work/library.sh \
	ZLYME_LIBRARIES_FILE=$work/libs \
	ZLYME_RUN_DIR=$work/run \
	ZLYME_BIOS_PY=$ROOT/board/my355/fsoverlay/usr/share/zlyme/bios-union.py \
	ZLYME_PM_PREPARE=$work/prepare \
	ZLYME_PM_ROOT_BIN=$work/rootbin \
		sh "$pak" "$1"
}

rm -f "$work/bound" "$work/unbound"
run_pak "$storage/Roms/Ports (PORTS)/os.sh" || fail "an OS-card port did not launch"
grep -qx "$storage" "$work/bound" || fail "the OS-card port bound another library ($(cat "$work/bound" 2>/dev/null))"
[ -e "$work/unbound" ] || fail "the OS-card port did not unbind"

rm -f "$work/bound" "$work/unbound"
run_pak "$sd2/Roms/Ports (PORTS)/sd2.sh" || fail "an SD2 port did not launch"
grep -qx "$sd2" "$work/bound" || fail "the SD2 port bound another library ($(cat "$work/bound" 2>/dev/null))"
[ -e "$work/unbound" ] || fail "the SD2 port did not unbind"

mkdir -p "$work/unknown"
printf '#!/bin/sh\nexit 0\n' > "$work/unknown/port.sh"
chmod +x "$work/unknown/port.sh"
rm -f "$work/bound" "$work/unbound"
rc=0
run_pak "$work/unknown/port.sh" >/dev/null 2>"$work/unknown.err" || rc=$?
[ "$rc" -ne 0 ] || fail "a port outside the listed libraries launched"
[ ! -e "$work/bound" ] || fail "an unknown port bound a library"
grep -q 'library is unknown' "$work/unknown.err" || fail "PORTS did not reject the unknown library ($(cat "$work/unknown.err"))"

rc=0
ZLYME_LAUNCH_PREP_SH=$ROOT/package/system/zlyme-session/launch-prep.sh \
ZLYME_LIBRARY_SH=$work/missing-lib \
ZLYME_LIBRARIES_FILE=$work/libs \
ZLYME_PM_PREPARE=$work/prepare \
ZLYME_PM_ROOT_BIN=$work/rootbin \
	sh "$pak" "$storage/Roms/Ports (PORTS)/os.sh" >/dev/null 2>"$work/missing.err" || rc=$?
[ "$rc" -ne 0 ] || fail "PORTS continued without a library helper"

echo "ports library ok"
