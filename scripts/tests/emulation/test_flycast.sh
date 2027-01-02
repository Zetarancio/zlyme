#!/bin/sh
# Flycast: the stock save-state keys, and a configuration that is left alone.
# Mount identity of its save folder is test_save_binds.sh.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
grep -q '^Dreamcast.AutoSaveState = yes$' \
	"$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/flycast/emu.cfg" \
	|| fail "flycast seed missed auto save"
grep -q '^Dreamcast.AutoLoadState = yes$' \
	"$ROOT/board/my355/fsoverlay/usr/share/zlyme/emu-defaults/flycast/emu.cfg" \
	|| fail "flycast seed missed auto load"
fly=$ROOT/package/system/zlyme-emu-paks/paks/Emus/DC.pak/launch.sh
pak_launch=$ROOT/package/system/zlyme-session/pak-launch.sh
mkdir -p "$work/fly-bin" "$work/fly-home" "$work/fly-xdg/flycast" \
	"$work/fly-bios" "$work/fly-saves" "$work/fly-roms"
: > "$work/fly-roms/game.cdi"
cat > "$work/fly-bin/flycast" << 'EOF'
#!/bin/sh
exit 0
EOF
cat > "$work/fly-bin/mount" << 'EOF'
#!/bin/sh
exit 1
EOF
chmod 0755 "$work/fly-bin/flycast" "$work/fly-bin/mount"
cat > "$work/fly-xdg/flycast/emu.cfg" << 'EOF'
[input]
device1 = 0
[config]
Dynarec.Enabled = yes
Dreamcast.AutoSaveState = no
EOF
cp "$work/fly-xdg/flycast/emu.cfg" "$work/fly-before"
set +e
PATH=$work/fly-bin:/usr/bin:/bin \
	XDG_CONFIG_HOME=$work/fly-xdg \
	USERDATA_PATH=$work/fly-home \
	BIOS_PATH=$work/fly-bios \
	SAVES_PATH=$work/fly-saves \
	sh "$fly" "$work/fly-roms/game.cdi" >/dev/null 2>&1
set -e
cmp -s "$work/fly-before" "$work/fly-xdg/flycast/emu.cfg" \
	|| fail "flycast rewrote an existing configuration"
if grep -q '^Dreamcast.AutoLoadState =' "$work/fly-xdg/flycast/emu.cfg"; then
	fail "flycast added a missing auto load"
fi
touch -d '2020-01-01 00:00:00' "$work/fly-xdg/flycast/emu.cfg"
before=$(stat -c %Y "$work/fly-xdg/flycast/emu.cfg")
set +e
PATH=$work/fly-bin:/usr/bin:/bin \
	XDG_CONFIG_HOME=$work/fly-xdg \
	USERDATA_PATH=$work/fly-home \
	BIOS_PATH=$work/fly-bios \
	SAVES_PATH=$work/fly-saves \
	sh "$fly" "$work/fly-roms/game.cdi" >/dev/null 2>&1
set -e
after=$(stat -c %Y "$work/fly-xdg/flycast/emu.cfg")
[ "$before" = "$after" ] || fail "flycast rewrote a cfg that already had both keys"
if grep -E '^[[:space:]]*trap[[:space:]]' "$fly"; then
	fail "DC.pak still unmounts from an EXIT trap"
fi
grep -q 'exec flycast' "$fly" || fail "DC.pak no longer execs flycast"
if grep -q '/tmp/zlyme-flycast-bind' "$fly"; then
	fail "DC.pak still records a path instead of a mount id"
fi
awk '
	/^run_pak_cmd\(\)/ { on = 1 }
	on && $1 == "wait" { saw_wait = 1 }
	on && /flycast_bind_release/ && saw_wait { saw_release = 1 }
	on && /^}/ { exit }
	END { exit saw_release ? 0 : 1 }
' "$pak_launch" || fail "the session does not release the Flycast bind after wait"

echo "$suite ok"
