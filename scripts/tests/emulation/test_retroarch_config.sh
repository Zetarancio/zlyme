#!/bin/sh
# RetroArch as shipped: buttons, theme, the tool that opens it, and what a
# launch leaves alone.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
RA=$ROOT/package/system/zlyme-session/ra-run.sh
RUN=$(scratch_copy "$RA")
export ZLYME_RA_POLICY=$ROOT/board/my355/fsoverlay/usr/sbin/zlyme-ra-policy
LAUNCH=$ROOT/package/system/zlyme-session/paks/Tools/RetroArch.pak/launch.sh
ETC=$ROOT/board/my355/fsoverlay/etc/retroarch.cfg
SEED=$ROOT/board/my355/fsoverlay/usr/share/zlyme/retroarch/retroarch.cfg
PAD=$ROOT/package/emulators/retroarch/zlyme/autoconfig/sdl2/Microsoft\ X-Box\ 360\ pad.cfg
MK=$ROOT/package/emulators/retroarch/retroarch.mk

grep -q 'input_a_btn = "0"' "$PAD" || fail "RetroPad A is not SDL button 0"
grep -q 'input_b_btn = "1"' "$PAD" || fail "RetroPad B is not SDL button 1"
if grep -q 'input_a_btn = "1"' "$PAD" || grep -q 'input_b_btn = "0"' "$PAD"; then
	fail "autoconfig swaps A and B"
fi
grep -q 'menu_swap_ok_cancel_buttons = "false"' "$SEED" \
	|| fail "menu swap is not false in the stock configuration"
if grep -v '^[[:space:]]*#' "$SEED" | grep -q 'input_menu_swap_ok_cancel_buttons'; then
	fail "stock configuration still uses the unregistered input_ menu key"
fi
if grep -q 'menu_swap_ok_cancel_buttons = "true"' "$SEED"; then
	fail "menu swap is true in the stock configuration"
fi
if grep -q 'menu_swap_ok_cancel_buttons\|input_menu_swap_ok_cancel_buttons\|savestate_auto_\|quit_on_close_content\|rgui_menu_color_theme' \
	"$ETC"; then
	fail "the system skeleton still sets a user preference"
fi

if grep -q '^rgui_menu_color_theme ' "$ETC"; then
	fail "the system skeleton still sets the theme"
fi
seed_theme=$(grep '^rgui_menu_color_theme ' "$SEED")
[ "$seed_theme" = 'rgui_menu_color_theme = "2"' ] || fail "seed theme is $seed_theme"
if grep -q 'rgui_menu_color_theme = "Classic Orange"' "$ETC" "$SEED" "$RA"; then
	fail "Classic Orange was written as a config value"
fi
if grep -q 'rgui_menu_color_theme = "custom"' "$ETC" "$SEED"; then
	fail "shipped config still forces the Zlyme theme"
fi
if grep -q 'rgui-theme.cfg' "$RA" "$MK"; then
	fail "rgui-theme.cfg is still referenced"
fi
if grep -q 'assets-rgui-zlyme' "$MK"; then
	fail "retroarch.mk still installs the Zlyme palette"
fi
for gone in \
	"$ROOT/package/emulators/retroarch/zlyme/rgui-theme.cfg" \
	"$ROOT/package/emulators/retroarch/zlyme/assets-rgui-zlyme.cfg" \
	"$ROOT/board/my355/fsoverlay/usr/share/zlyme/retroarch/rgui-theme.cfg" \
	"$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/ra-perf.cfg"
do
	[ ! -e "$gone" ] || fail "theme file still exists: $gone"
done
if grep -r -q 'menu_rgui_internal_upscale_level\|menu_scale_factor' \
	"$ETC" "$SEED" "$RA"; then
	fail "an unsupported RGUI scale key was added"
fi

run_ra() {
	xdg=$1
	etc=$2
	fault=${3:-}
	if [ $# -ge 3 ]; then
		shift 3
	else
		shift 2
	fi
	mkdir -p "$xdg" "$work/bios" "$work/shared" "$work/sys-cores"
	: > "$work/bios/.zlyme-ready"
	# A missing TMPDIR proves the cfg rewrite does not use mktemp's default.
	XDG_CONFIG_HOME=$xdg \
		ZLYME_RA_ETC=$etc \
		BIOS_PATH=$work/bios \
		SHARED_USERDATA_PATH=$work/shared \
		ZLYME_RA_DRY_RUN=1 \
		ZLYME_RA_MIGRATE_FAULT=$fault \
		ZLYME_RA_CORES_CFG=${ZLYME_RA_CORES_CFG:-$work/ra-cores.cfg} \
		ZLYME_RA_SYSTEM_CORES=${ZLYME_RA_SYSTEM_CORES:-$work/sys-cores} \
		ZLYME_RA_USER_CORES=${ZLYME_RA_USER_CORES:-$xdg/retroarch/cores} \
		ZLYME_RA_POLICY_CFG=${ZLYME_RA_POLICY_CFG:-$work/policy.cfg} \
		ZLYME_RA_SAVES=${ZLYME_RA_SAVES:-$work/ra-saves.cfg} \
		SAVES_PATH="${SAVES_PATH:-}" \
		EMU_TAG="${EMU_TAG:-}" \
		ZLYME_RESOLVED_ROM="${ZLYME_RESOLVED_ROM:-}" \
		ZLYME_EMU_CORE="${ZLYME_EMU_CORE:-}" \
		TMPDIR=$work/missing-tmp \
		sh "$RUN" "$@"
}

# The tool execs ra-run and passes no content.
stub=$work/bin
mkdir -p "$stub"
cat > "$stub/ra-run" << 'EOF'
#!/bin/sh
printf '%s\n' "$#" > "$OUT/argc"
i=1
for a in "$@"; do
	printf '%s\n' "$a" > "$OUT/arg-$i"
	i=$((i + 1))
done
EOF
chmod 0755 "$stub/ra-run"
OUT=$work/launch
export OUT
mkdir -p "$OUT"
PATH=$stub:/usr/bin:/bin sh "$LAUNCH"
[ "$(cat "$OUT/argc")" = 0 ] || fail "RetroArch tool passed arguments"
[ ! -e "$OUT/arg-1" ] || fail "RetroArch tool passed a ROM"
grep -q 'exec ra-run$' "$LAUNCH" || fail "tool does not exec ra-run"
if grep -q 'retroarch' "$LAUNCH"; then
	fail "tool launches retroarch on its own"
fi
grep -q 'paks/Tools' "$ROOT/package/system/zlyme-session/zlyme-session.mk" \
	|| fail "Tools paks are not installed from the session package"

# Close Content is CLI mode. A game passes -L and a ROM. The tool does not.
# Quit from the menu is RetroArch's own exit. MENU+START asks the
# identity-pinned spawn waiter to perform bounded TERM/KILL cleanup.
grep -q 'zlyme_exec_emulator retroarch --appendconfig' "$RA" || fail "ra-run no longer execs retroarch"
if grep -q 'retroarch' "$ROOT/package/system/zlyme-session/zlyme-pak-hotkey.c"; then
	fail "the emergency hotkey special-cases RetroArch"
fi
grep -q 'SYS_pidfd_send_signal, waiter_fd, SIGTERM' \
	"$ROOT/package/system/zlyme-session/zlyme-pak-hotkey.c" ||
	fail "emergency exit no longer signals the owned waiter"
grep -q 'signal_session(leader, starttime, SIGTERM)' \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c" ||
	fail "spawn waiter no longer sends session TERM"
grep -q 'signal_session(leader, starttime, SIGKILL)' \
	"$ROOT/package/system/zlyme-session/zlyme-pak-spawn.c" ||
	fail "spawn waiter no longer sends session KILL"
grep -q 'exec ra-run -L' "$ROOT/package/system/zlyme-emu-paks/paks/Emus/GB.pak/launch.sh" \
	|| fail "a game launcher no longer passes a core and ROM"
out=$(run_ra "$work/xdg-quit" "$work/etc-stock" '' -L "$work/sys-cores/mgba_libretro.so" "$work/same.gb")
printf '%s\n' "$out" | grep -q '^CORE=' || fail "game launch did not report a core"
grep -qx 'quit_on_close_content = "2"' "$SEED" \
	|| fail "stock configuration lost CLI close behavior"
[ ! -e "$work/xdg-quit/retroarch/retroarch.cfg" ] \
	|| fail "ra-run created a user configuration"

# Retired theme files are removed from an existing target tree.
# post-build.sh does more than this cleanup, so run only those rm lines.
fake=$work/target
mkdir -p "$fake/usr/share/retroarch/assets/rgui" \
	"$fake/usr/share/zlyme/retroarch" \
	"$fake/usr/share/retroarch/autoconfig"
printf '%s\n' old > "$fake/usr/share/retroarch/rgui-theme.cfg"
printf '%s\n' old > "$fake/usr/share/retroarch/assets/rgui/zlyme.cfg"
printf '%s\n' old > "$fake/usr/share/zlyme/retroarch/rgui-theme.cfg"
printf '%s\n' keep > "$fake/usr/share/retroarch/assets/rgui/font.png"
printf '%s\n' keep > "$fake/usr/share/retroarch/retroarch.cfg"
printf '%s\n' keep > "$fake/usr/share/retroarch/autoconfig/keep.cfg"
rms=$(awk '/^rm -f "\$\{TARGET_DIR\}\/usr\/share\/(retroarch\/rgui-theme\.cfg|retroarch\/assets\/rgui\/zlyme\.cfg|zlyme\/retroarch\/rgui-theme\.cfg)"$/ { print }' \
	"$ROOT/board/my355/post-build.sh")
[ "$(printf '%s\n' "$rms" | wc -l)" = 3 ] || fail "post-build theme cleanup is not three files"
TARGET_DIR=$fake bash -c "$rms"
[ ! -e "$fake/usr/share/retroarch/rgui-theme.cfg" ] || fail "target kept rgui-theme.cfg"
[ ! -e "$fake/usr/share/retroarch/assets/rgui/zlyme.cfg" ] || fail "target kept zlyme.cfg"
[ ! -e "$fake/usr/share/zlyme/retroarch/rgui-theme.cfg" ] || fail "target kept the zlyme theme copy"
[ -f "$fake/usr/share/retroarch/assets/rgui/font.png" ] || fail "cleanup removed an upstream asset"
[ -f "$fake/usr/share/retroarch/retroarch.cfg" ] || fail "cleanup removed retroarch.cfg"
[ -f "$fake/usr/share/retroarch/autoconfig/keep.cfg" ] || fail "cleanup removed an autoconfig"
if grep -q 'rm -rf .*retroarch/assets' "$ROOT/board/my355/post-build.sh"; then
	fail "post-build wipes the RetroArch asset tree"
fi

echo "$suite ok"
