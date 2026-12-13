#!/bin/sh
# The session starts a pak with the working directory on /storage.
# Mode selection has to use the pak directory anyway.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
src=$ROOT/package/system/zlyme-ui/dev/ZlymeUI-tracer.pak
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pak=$work/pak
cp -a "$src" "$pak"
chmod +x "$pak/launch.sh"
fake=$work/zlyme-ui
cat > "$fake" <<'EOF'
#!/bin/sh
printf '%s\n' "$*" > "$ZLYME_UI_ARGS"
exit 0
EOF
chmod +x "$fake"

run() {
	mode=$1
	printf '%s\n' "$mode" > "$pak/mode"
	: > "$work/args"
	(
		cd /tmp
		ZLYME_UI_TRACER=$fake ZLYME_UI_ARGS=$work/args "$pak/launch.sh"
	)
	if [ -r /tmp/zlyme-ui-tracer-latest ]; then
		rm -rf "$(cat /tmp/zlyme-ui-tracer-latest)"
		rm -f /tmp/zlyme-ui-tracer-latest
	fi
	echo "$mode $(cat "$work/args")"
}

got=$(run interactive)
case "$got" in
	"interactive --screenshot "*) ;;
	*) echo "interactive args: $got" >&2; exit 1 ;;
esac
case "$got" in
	*"--frames"*) echo "interactive mode passed --frames: $got" >&2; exit 1 ;;
esac

got=$(run screenshot)
case "$got" in
	"screenshot --frames 1 --screenshot "*) ;;
	*) echo "screenshot args: $got" >&2; exit 1 ;;
esac

printf '%s\n' 'nope' > "$pak/mode"
if (cd / && ZLYME_UI_TRACER=$fake ZLYME_UI_ARGS=$work/args "$pak/launch.sh"); then
	echo "invalid mode was accepted" >&2
	exit 1
fi
if [ -r /tmp/zlyme-ui-tracer-latest ]; then
	rm -rf "$(cat /tmp/zlyme-ui-tracer-latest)"
	rm -f /tmp/zlyme-ui-tracer-latest
fi
echo "zlyme-ui tracer pak ok"
