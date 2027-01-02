# shellcheck shell=sh
# The host build of zlyme-ui, shared by every suite that runs the shell.
# A suite sources lib/test.sh first, then calls ui_binary "$work/zlyme-ui".
#
# The binary is compiled once for one state of the sources. Every suite that
# asks for the same state copies that build.

# shellcheck disable=SC1091
. "$ROOT/scripts/dev/zlyme-ui-host-libs.sh"

ui_prerequisites() {
	for _ui_tool in timeout cmake c++ pkg-config flock; do
		command -v "$_ui_tool" >/dev/null 2>&1 || missing "$_ui_tool"
	done
	for _ui_pc in sdl3 freetype2 glib-2.0; do
		pkg-config --exists "$_ui_pc" || missing "the $_ui_pc headers"
	done
	zlyme_ui_host_apply_runtime_path >/dev/null 2>&1 || missing "SDL3_image; build the selected source into a host prefix"
	set -- "$ROOT"/output/build/rmlui-*/Include/RmlUi/Core/Core.h
	[ -f "$1" ] || missing "the RmlUi source in output/build"
}

# ui_binary FILE: the shell with the test interpreter.
ui_binary() {
	_ui_cache=$ROOT/.cache/zlyme-ui-host/tests
	mkdir -p "$_ui_cache"
	_ui_key=$({
		c++ --version
		pkg-config --modversion sdl3 "$ZLYME_UI_HOST_IMAGE_PC" freetype2 glib-2.0
		cd "$ROOT" || exit 1
		find package/system/zlyme-ui/src scripts/dev/build-zlyme-ui-host.sh \
			scripts/dev/zlyme-ui-host-libs.sh -type f -exec sha256sum {} + | sort -k 2
	} | sha256sum | cut -c 1-24)
	_ui_built=$_ui_cache/zlyme-ui.$_ui_key
	(
		flock 9
		if [ ! -x "$_ui_built" ]; then
			find "$_ui_cache" -maxdepth 1 -type f -name 'zlyme-ui.*' -mtime +7 -delete
			sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" --host-test "$_ui_built.tmp" &&
				mv "$_ui_built.tmp" "$_ui_built"
		fi
	) 9> "$_ui_cache/lock" || fail "the host shell does not build"
	cp "$_ui_built" "$1"
}

ui_prerequisites
