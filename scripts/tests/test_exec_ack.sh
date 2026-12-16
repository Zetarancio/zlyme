#!/bin/sh
# Synthetic execution acknowledgement. Not a gameplay or device test.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "exec-ack: $*" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cc=${CC:-cc}
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-pak-spawn" \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c"
"$cc" -std=gnu99 -Wall -Wextra -Werror -o "$work/zlyme-exec-ack" \
	"$ROOT/package/system/zlyme-session/zlyme-exec-ack.c"
mkdir -p "$work/bin"
cp "$work/zlyme-exec-ack" "$work/bin/zlyme-exec-ack"
cat > "$work/bin/emu-ok" << 'EOF'
#!/bin/sh
exit 0
EOF
cat > "$work/bin/emu-crash" << 'EOF'
#!/bin/sh
exit 9
EOF
chmod 0755 "$work/bin/emu-ok" "$work/bin/emu-crash"
export PATH="$work/bin:$PATH"

pending() {
	printf 'zlyme-exec 1\nattempt=%s\nvolume=%s\nrelative=%s\ntag=%s\nemulator=%s\nend\n' \
		"$1" "$2" "$3" GB gambatte > "$work/pending"
}

run_spawn() {
	name=$1
	shift
	rm -f "$work/leader"
	ZLYME_EXEC_ACK=1 ZLYME_EXEC_PENDING="$work/pending" ZLYME_EXEC_CONFIRMED="$work/confirmed" \
		"$work/zlyme-pak-spawn" "$work/leader" "$@" >"$work/$name.out" 2>"$work/$name.err" || true
}

rm -f "$work/confirmed"
pending aa uuid-a "Roms/GB/Alpha.gb"
run_spawn rejected sh -c 'exit 3'
[ ! -e "$work/confirmed" ] || fail "a shell that never exec'd the emulator was confirmed"
[ -f "$work/pending" ] || fail "a rejected launch removed the pending receipt"

pending bb uuid-a "Roms/GB/Alpha.gb"
run_spawn missing "$work/bin/zlyme-exec-ack" "$work/missing-emulator"
[ ! -e "$work/confirmed" ] || fail "a missing emulator was confirmed"

pending cc uuid-a "Roms/GB/Alpha.gb"
run_spawn wrapper sh -c 'printf W >&"$ZLYME_EXEC_ACK_FD"; exit 0'
[ ! -e "$work/confirmed" ] || fail "a wrapper exit was confirmed"

pending dd uuid-a "Roms/GB/Alpha.gb"
run_spawn started "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
[ -f "$work/confirmed" ] || fail "a started emulator was not confirmed"
grep -F 'attempt=dd' "$work/confirmed" >/dev/null || fail "the confirmed receipt is not the attempt"
grep -F 'volume=uuid-a' "$work/confirmed" >/dev/null || fail "the confirmed receipt lost the volume"
[ ! -e "$work/pending" ] || fail "the pending file survived confirmation"

pending ee uuid-a "Roms/GB/Alpha.gb"
run_spawn crashed "$work/bin/zlyme-exec-ack" "$work/bin/emu-crash"
[ -f "$work/confirmed" ] || fail "an emulator that exited non-zero was not confirmed"

cp "$work/confirmed" "$work/stale"
rm -f "$work/pending"
run_spawn stale "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
cmp "$work/stale" "$work/confirmed" >/dev/null || fail "a launch without a pending receipt replaced the confirmed file"

pending ff uuid-a "Roms/GB/Alpha.gb"
run_spawn first "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
cp "$work/confirmed" "$work/first"
rm -f "$work/pending"
run_spawn reload "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
cmp "$work/first" "$work/confirmed" >/dev/null || fail "a sink relaunch wrote another receipt"

ln -s "$work/elsewhere" "$work/pending"
run_spawn link "$work/bin/zlyme-exec-ack" "$work/bin/emu-ok"
[ -L "$work/pending" ] || fail "a symlink pending file was replaced"

echo "exec-ack ok"
