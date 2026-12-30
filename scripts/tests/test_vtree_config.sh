#!/bin/sh
# Host checks for Files.pak VTree seeding. Does not touch /storage.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
LAUNCH="$ROOT/package/system/zlyme-session/paks/Tools/Files.pak/launch.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
share=$work/share
run=$work/run
mkdir -p "$share/theme" "$share/fonts" "$share/res" "$share/lang"
cat > "$share/lang/English.ini" <<'EOF'
FileOp_Copy=Copy
FileOp_Cut=Cut
Footer_Pane=P%d [%d/%d] %s | %s
EOF
printf '#!/bin/sh\nexit 0\n' > "$share/vtree"
chmod 755 "$share/vtree"
cat > "$share/config.ini" <<'EOF'
[General]
ShowHidden=false
FontFile=

[ActiveTheme]
ActiveTheme=Dark
EOF
printf 'theme\n' > "$share/theme/Zlyme.ini"
printf 'dark\n' > "$share/theme/Dark.ini"
printf 'themeini\n' > "$share/theme.ini"

run_seed() {
	ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$run" "$LAUNCH"
}

run_seed
grep -q '^ShowHidden=true$' "$run/config.ini"
grep -q '^ActiveTheme=Zlyme$' "$run/config.ini"
test -f "$run/.zlyme-vtree-v1"
test -f "$run/theme/Zlyme.ini"
# The program lists only this folder, so every bundled theme has to be here.
grep -qx dark "$run/theme/Dark.ini"

sed -i 's|^FontFile=.*|FontFile=custom.ttf|' "$run/config.ini"
sed -i 's|^ShowHidden=.*|ShowHidden=false|' "$run/config.ini"
sed -i 's|^ActiveTheme=.*|ActiveTheme=User|' "$run/config.ini"
printf 'user-theme\n' > "$run/theme/Zlyme.ini"
run_seed
grep -q '^FontFile=custom.ttf$' "$run/config.ini"
grep -q '^ShowHidden=false$' "$run/config.ini"
grep -q '^ActiveTheme=User$' "$run/config.ini"
grep -q '^user-theme$' "$run/theme/Zlyme.ini"
test -L "$run/lang"
grep -F -qx 'FileOp_Copy=Copy' "$run/lang/English.ini"

# A pre-migration card (config, no marker) gets ShowHidden=true once.
rm -rf "$run"
mkdir -p "$run"
cp "$share/config.ini" "$run/config.ini"
sed -i 's|^FontFile=.*|FontFile=old.ttf|' "$run/config.ini"
sed -i 's|^ActiveTheme=.*|ActiveTheme=Dark|' "$run/config.ini"
run_seed
grep -q '^ShowHidden=true$' "$run/config.ini"
grep -q '^FontFile=old.ttf$' "$run/config.ini"
grep -q '^ActiveTheme=Dark$' "$run/config.ini"
test -f "$run/.zlyme-vtree-v1"

# The binary loads lang beside itself. Files.pak links that directory
# into the runtime folder, so the same English strings resolve there.
test -L "$run/lang"
test "$(readlink "$run/lang")" = "$share/lang"
exe_dir=$(CDPATH= cd -- "$(dirname "$share/vtree")" && pwd)
grep -F -qx 'FileOp_Copy=Copy' "$exe_dir/lang/English.ini"
grep -F -qx 'FileOp_Cut=Cut' "$run/lang/English.ini"
grep -F -qx 'Footer_Pane=P%d [%d/%d] %s | %s' "$run/lang/English.ini"
run_seed
test "$(readlink "$run/lang")" = "$share/lang"
grep -q '^FontFile=old.ttf$' "$run/config.ini"
grep -q '^ActiveTheme=Dark$' "$run/config.ini"

# A symlink runtime path is refused.
mkdir "$work/elsewhere"
ln -s "$work/elsewhere" "$work/linked"
if ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$work/linked" "$LAUNCH" >/dev/null 2>&1; then
	exit 1
fi
test -z "$(ls -A "$work/elsewhere")"

# The program reads and saves in the prepared folder, not beside itself.
cat > "$share/vtree" <<'EOF'
#!/bin/sh
printf '%s\n' "$VTREE_CONFIG_DIR" > "$VTREE_CONFIG_DIR/seen"
EOF
ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$run" "$LAUNCH"
grep -qx "$run" "$run/seen" || { echo "vtree config: settings folder was not passed" >&2; exit 1; }
grep -q 'getenv("VTREE_CONFIG_DIR")' "$ROOT/package/system/vtree/0001-config-directory.patch"

echo "vtree config ok"
