#!/bin/sh
# Legacy NextUI visual contracts. A missing checkout fails this test.
# It does not skip, and it does not gate the shared checks in test_phase9n.sh.
# Discovery matches test_pak_launch.sh. Require the selected pin and
# unmodified input files, not just a checkout with matching filenames.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
if [ -n "${NEXTUI_ROOT:-}" ]; then
	NROOT=$NEXTUI_ROOT
elif NROOT=$(CDPATH= cd -- "$ROOT/../NextUI" && pwd); then
	:
else
	echo "phase9n legacy: NextUI checkout not found. Set NEXTUI_ROOT." >&2
	exit 1
fi
pin=$(sed -n 's/^NEXTUI_VERSION = //p' "$ROOT/package/system/nextui/nextui.mk")
if [ -z "$pin" ] || [ "$(git -C "$NROOT" rev-parse HEAD)" != "$pin" ]; then
	echo "phase9n legacy: checkout does not match NEXTUI_VERSION ($pin)" >&2
	exit 1
fi
if ! git -C "$NROOT" diff --quiet "$pin" -- workspace/all/nextui/nextui.c \
	workspace/my355/platform/platform.h workspace/all/common/utils.c; then
	echo "phase9n legacy: tested files differ from the selected pin" >&2
	exit 1
fi
ui=$NROOT/workspace/all/nextui/nextui.c
plat=$NROOT/workspace/my355/platform/platform.h
utils=$NROOT/workspace/all/common/utils.c
for f in "$ui" "$plat" "$utils"; do
	if [ ! -f "$f" ]; then
		echo "phase9n legacy: missing $f" >&2
		exit 1
	fi
done
awk '
	/currentScreen == SCREEN_EDITPREFS/ { on = 1 }
	on && /THEME_COLOR7/ { bg = 1 }
	on && /editprefs_blit_row/ { if (!bg) bad = 1 }
	on && /currentScreen == SCREEN_QUICKMENU/ { on = 0 }
	END { exit bad ? 1 : 0 }
' "$ui"
awk '/define JOY_A/ { print $3 }' "$plat" | grep -qx 0
awk '/define JOY_B/ { print $3 }' "$plat" | grep -qx 1
if grep -q '"Delete game", "A"' "$ui"; then
	echo "delete row still draws an inline A" >&2
	exit 1
fi
grep -q 'GFX_blitPillDark' "$ui"
grep -F -q 'currentScreen == SCREEN_GAMELIST && (getAnimationDraw()' "$ui"
grep -F -q 'PADDING + PILL_SIZE + BUTTON_MARGIN' "$ui"
grep -F -q 'GFX_getTextWidth(font.large, editprefs.title' "$ui"
grep -F -q 'strstr(in_name, "/Pico-8-native/bbs/")' "$utils"
echo "phase9n legacy ok"
