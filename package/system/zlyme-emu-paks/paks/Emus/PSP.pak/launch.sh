#!/bin/sh
# PPSSPP 2.0 still defaults to $XDG_CONFIG_HOME/ppsspp. Keep the
# existing memory-stick and save-bind contract across the upgrade.
EMU_TAG=$(basename "$(dirname "$0")" .pak)
ROM="$1"
# Comment out to skip this pak's log (About → System logs).
# Library preparation is not logging. A missing log script must not skip it.
if [ -n "${ROM:-}" ]; then
	_prep=${ZLYME_LAUNCH_PREP_SH:-/usr/share/zlyme/launch-prep.sh}
	# shellcheck disable=SC1090
	. "$_prep" || exit 1
fi
[ -r /usr/share/zlyme/pak-log.sh ] && . /usr/share/zlyme/pak-log.sh
[ -r /usr/share/zlyme/pak-input.sh ] && . /usr/share/zlyme/pak-input.sh
SDCARD_PATH="${SDCARD_PATH:-/storage}"
USERDATA_PATH="${USERDATA_PATH:-$SDCARD_PATH/.config/nextui/${PLATFORM:-my355}}"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$SDCARD_PATH/.config}"
export USERDATA_PATH XDG_CONFIG_HOME
# SDL3 names the video-driver hint SDL_VIDEO_DRIVER. Direct KMS only.
export SDL_VIDEO_DRIVER=kmsdrm
mkdir -p "$BIOS_PATH/$EMU_TAG" "$SAVES_PATH/$EMU_TAG"
HOME="$USERDATA_PATH"
export HOME
# The stock ini and controls.ini are also copied by zlyme-stock-seed.
# An existing file stays. controls.ini is the controller map.
SEED=/usr/share/zlyme/emu-defaults/ppsspp.ini
CTRL=/usr/share/zlyme/emu-defaults/controls.ini
INI="$XDG_CONFIG_HOME/ppsspp/PSP/SYSTEM/ppsspp.ini"
CONTROLS="$XDG_CONFIG_HOME/ppsspp/PSP/SYSTEM/controls.ini"
mkdir -p "$XDG_CONFIG_HOME/ppsspp/PSP/SYSTEM" \
	"$SAVES_PATH/PSP/SAVEDATA" "$SAVES_PATH/PSP/PPSSPP_STATE" \
	"$XDG_CONFIG_HOME/ppsspp/PSP/SAVEDATA" "$XDG_CONFIG_HOME/ppsspp/PSP/PPSSPP_STATE"
if [ -f "$SEED" ] && [ ! -s "$INI" ]; then
	cp "$SEED" "$INI"
fi
if [ -f "$CTRL" ] && [ ! -s "$CONTROLS" ]; then
	cp "$CTRL" "$CONTROLS"
fi
# exec replaces this shell, so an EXIT trap would not run. pak-launch
# releases the recorded mount ids outside this process group. A
# destination that is already mounted refuses the session. It is not adopted.
_ppsspp_binds=${ZLYME_PPSSPP_BINDS_SH:-/usr/share/zlyme/ppsspp-binds.sh}
if [ ! -r "$_ppsspp_binds" ]; then
	echo "ppsspp: bind helper is missing" >&2
	exit 1
fi
# shellcheck disable=SC1090
. "$_ppsspp_binds"
if ! ppsspp_prepare \
	"$SAVES_PATH/PSP/SAVEDATA" \
	"$SAVES_PATH/PSP/PPSSPP_STATE" \
	"$XDG_CONFIG_HOME/ppsspp/PSP/SAVEDATA" \
	"$XDG_CONFIG_HOME/ppsspp/PSP/PPSSPP_STATE"
then
	echo "ppsspp: save binds are not ready" >&2
	exit 1
fi
unset _ppsspp_binds
command -v zlyme-governor >/dev/null 2>&1 && zlyme-governor emu "$EMU_TAG" >/dev/null 2>&1 || true
[ "${ZLYME_SESSION_FRONTEND:-}" != zlyme-ui ] && command -v zlyme-bcsh >/dev/null 2>&1 && zlyme-bcsh >/dev/null 2>&1 || true
# Assets live next to this prefix; cwd USERDATA_PATH has none.
if [ -d /usr/share/ppsspp/assets ]; then
	cd /usr/share/ppsspp || true
fi
# 0 is OpenGL. 3 is Vulkan. Both use the SDL KMSDRM window.
# Vulkan then creates a VK_KHR_display surface. The ini stays the
# user's; this only records which path was selected.
ppsspp_vk=0
if [ -f "$INI" ] && grep -q '^GraphicsBackend *= *3' "$INI"; then
	ppsspp_vk=1
fi
if [ "$ppsspp_vk" -eq 1 ]; then
	if [ -e /usr/share/vulkan/icd.d/mali_icd.json ] || \
		[ -n "${VK_ICD_FILENAMES:-}" ]; then
		echo "ppsspp: Vulkan via VK_KHR_display" >&2
	else
		echo "ppsspp: Vulkan selected but no ICD; OpenGL display path" >&2
	fi
fi
_zlyme_exec=${ZLYME_EXEC_EMULATOR_SH:-/usr/share/zlyme/exec-emulator.sh}
# shellcheck disable=SC1090
[ -r "$_zlyme_exec" ] && . "$_zlyme_exec"
unset _zlyme_exec
if command -v zlyme_exec_emulator >/dev/null 2>&1; then
	zlyme_exec_emulator PPSSPPSDL --fullscreen --dpi 0.5 "$ROM"
fi
exec PPSSPPSDL --fullscreen --dpi 0.5 "$ROM"
