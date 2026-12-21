#!/bin/sh
# Host checks for the workstation preview launcher. Does not open a window.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
PREVIEW="$ROOT/scripts/dev/run-zlyme-ui-host.sh"
fail() { echo "preview: $*" >&2; exit 1; }

[ "$("$PREVIEW" --print-renderer --renderer software)" = software ] ||
	fail "software renderer was remapped"
[ "$("$PREVIEW" --print-renderer --renderer accelerated)" = opengl ] ||
	fail "accelerated renderer was not mapped to opengl"
if "$PREVIEW" --print-renderer --renderer accelerated | grep -qx accelerated; then
	fail "accelerated was passed through as an SDL driver name"
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ln -s "$work/elsewhere" "$ROOT/.cache/zlyme-ui-host-link-test" 2>/dev/null || true
if ZLYME_UI_HOST_CACHE="$work/outside" "$PREVIEW" --reset --print-renderer >/dev/null 2>&1; then
	fail "preview accepted a cache root outside the allowed directory"
fi
if ZLYME_UI_HOST_CACHE="/tmp/zlyme-ui-host" "$PREVIEW" --reset --print-renderer >/dev/null 2>&1; then
	fail "preview accepted /tmp as a cache root"
fi

mkdir -p "$ROOT/.cache"
if [ -L "$ROOT/.cache/zlyme-ui-host" ]; then
	fail "the real preview cache is a symlink"
fi

# A normal terminal does not inherit a manually supplied library path.
if env -u LD_LIBRARY_PATH -u PKG_CONFIG_PATH "$PREVIEW" --check-libs >/dev/null; then
	:
else
	fail "preview could not resolve host libraries without LD_LIBRARY_PATH"
fi
bin=$ROOT/.cache/zlyme-ui-host/zlyme-ui
[ -x "$bin" ] || fail "preview binary is missing after --check-libs"
if env -u LD_LIBRARY_PATH ldd "$bin" | grep -q 'not found'; then
	# The existing binary may predate RUNPATH. The launcher must still
	# resolve it; a raw ldd without the helper is allowed to fail.
	env -u LD_LIBRARY_PATH "$PREVIEW" --check-libs >/dev/null ||
		fail "preview binary cannot start because a shared library is unresolved"
fi

# Failure cases use a temporary HOME. The real SDL3_image prefix is not moved.
fake=$(mktemp -d)
mkdir -p "$fake/home/.local/zlyme-sdl3-image-3.4.6/lib/pkgconfig"
sed "s|^prefix=.*|prefix=$fake/home/.local/zlyme-sdl3-image-3.4.6|" \
	"$HOME/.local/zlyme-sdl3-image-3.4.6/lib/pkgconfig/sdl3-image.pc" \
	> "$fake/home/.local/zlyme-sdl3-image-3.4.6/lib/pkgconfig/sdl3-image.pc" 2>/dev/null || true
if [ -f "$fake/home/.local/zlyme-sdl3-image-3.4.6/lib/pkgconfig/sdl3-image.pc" ]; then
	if HOME="$fake/home" env -u LD_LIBRARY_PATH -u PKG_CONFIG_PATH \
		sh -c '. "$0/scripts/dev/zlyme-ui-host-libs.sh"; zlyme_ui_host_resolve_image' "$ROOT" \
		>/dev/null 2>&1; then
		fail "missing SONAME was accepted"
	fi
	cp "$ROOT/output/target/usr/bin/zlyme-ui" \
		"$fake/home/.local/zlyme-sdl3-image-3.4.6/lib/libSDL3_image.so.0" 2>/dev/null || true
	if [ -f "$fake/home/.local/zlyme-sdl3-image-3.4.6/lib/libSDL3_image.so.0" ]; then
		if HOME="$fake/home" env -u LD_LIBRARY_PATH -u PKG_CONFIG_PATH \
			sh -c '. "$0/scripts/dev/zlyme-ui-host-libs.sh"; zlyme_ui_host_resolve_image' "$ROOT" \
			>/dev/null 2>&1; then
			fail "wrong architecture was accepted"
		fi
	fi
fi
if HOME="$fake/empty" env -u LD_LIBRARY_PATH -u PKG_CONFIG_PATH \
	sh -c '. "$0/scripts/dev/zlyme-ui-host-libs.sh"; zlyme_ui_host_resolve_image' "$ROOT" \
	>/dev/null 2>&1; then
	fail "an absent private prefix was accepted"
fi
rm -rf "$fake"
rm -f "$ROOT/.cache/zlyme-ui-host-link-test"

echo "preview launcher ok"
