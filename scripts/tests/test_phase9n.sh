#!/bin/sh
# Shared runtime contracts from phase 9N.
# Legacy NextUI visual checks are test_phase9n_legacy.sh.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
grep -q 'workspace/$(MINUI_LIST_PLATFORM)/platform' "$ROOT/package/system/minui-list/minui-list.mk"
grep -q 'workspace/$(MINUI_PRESENTER_PLATFORM)/platform' "$ROOT/package/system/minui-presenter/minui-presenter.mk"
grep -q 'USE_WAYLAND_WSI=OFF' "$ROOT/package/emulators/ppsspp/ppsspp.mk"
grep -q 'USE_VULKAN_DISPLAY_KHR=ON' "$ROOT/package/emulators/ppsspp/ppsspp.mk"
grep -q 'enable-video-vulkan' "$ROOT/external.mk"
if grep -q 'zlyme-weston-run' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"; then
	echo "PPSSPP launch still wraps Weston" >&2
	exit 1
fi
grep -F -q 'GraphicsBackend *= *3' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"
grep -q 'exec PPSSPPSDL' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"
grep -q 'VK_KHR_display' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PSP.pak/launch.sh"
grep -q 'export CFW_NAME=Zlyme' "$ROOT/package/system/portmaster/control.txt"
grep -q 'zlyme-drm-release' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/PORTS.pak/launch.sh"
echo "phase9n ok"
