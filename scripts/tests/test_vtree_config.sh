#!/bin/sh
# Host checks for Files.pak VTree seeding. Does not touch /storage.
# shellcheck disable=SC1007
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
LAUNCH="$ROOT/package/system/nextui/paks/Tools/Files.pak/launch.sh"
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
	ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$run" \
		ZLYME_VTREE_LEGACY_RUN="$work/no-legacy" "$LAUNCH"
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

# A legacy NextUI runtime folder is copied to the neutral owner once.
legacy=$work/legacy
neutral=$work/neutral
rm -rf "$run"
mkdir -p "$legacy"
printf 'legacy\n' > "$legacy/config.ini"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH"
grep -q '^legacy$' "$neutral/config.ini" || exit 1
test -f "$legacy/config.ini"

# An existing neutral folder is not overwritten by a later legacy copy.
printf 'keep-neutral\n' > "$neutral/config.ini"
printf 'legacy-again\n' > "$legacy/config.ini"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH"
grep -q '^keep-neutral$' "$neutral/config.ini" || exit 1

# A failed copy does not publish a partial neutral folder.
rm -rf "$neutral"
printf 'not-a-dir\n' > "$work/blocked-parent"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$work/blocked-parent/vtree" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH" >/dev/null 2>&1 || true
test ! -e "$work/blocked-parent/vtree"

# A symlink legacy folder is not copied.
rm -rf "$neutral"
ln -s "$legacy" "$work/legacy-link"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$work/legacy-link" "$LAUNCH"
grep -q '^ShowHidden=true$' "$neutral/config.ini" || exit 1
grep -q '^legacy-again$' "$neutral/config.ini" && exit 1

# A leftover migrating directory is not published as the runtime folder.
rm -rf "$neutral"
mkdir -p "$neutral.migrating"
printf 'partial\n' > "$neutral.migrating/config.ini"
printf 'legacy-final\n' > "$legacy/config.ini"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH"
grep -q '^legacy-final$' "$neutral/config.ini" || exit 1
test ! -e "$neutral.migrating"
test -f "$legacy/config.ini"

# A symlink runtime path is refused.
rm -rf "$neutral"
ln -s "$legacy" "$neutral"
if ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH" >/dev/null 2>&1; then
	exit 1
fi
test -L "$neutral"

# A failed migration does not seed defaults over a usable legacy folder.
rm -rf "$neutral" "$neutral.migrate-lock"
printf 'legacy-retry\n' > "$legacy/config.ini"
ln -s "$work/missing-lock" "$neutral.migrate-lock"
if ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH" >/dev/null 2>&1; then
	exit 1
fi
test ! -e "$neutral"
test -f "$legacy/config.ini"
rm -f "$neutral.migrate-lock"

# Simultaneous launches publish one complete neutral folder.
rm -rf "$neutral" "$neutral.migrate-lock"
printf 'legacy-concurrent\n' > "$legacy/config.ini"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH" &
first=$!
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH" &
second=$!
wait "$first"
wait "$second"
test -d "$neutral"
test ! -L "$neutral"
grep -q '^legacy-concurrent$' "$neutral/config.ini" || exit 1
test ! -d "$neutral/vtree"
test ! -d "$neutral/neutral.migrating"
test -f "$legacy/config.ini"

# A stale lock whose PID was reused by another process (mismatched starttime) is reaped.
rm -rf "$neutral" "$neutral.migrate-lock"
mkdir -p "$neutral.migrate-lock"
printf '%s %s\n' "$$" "999999999999" > "$neutral.migrate-lock/pid"
printf 'legacy-reaped\n' > "$legacy/config.ini"
ZLYME_VTREE_TEST=1 ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH"
grep -q '^legacy-reaped$' "$neutral/config.ini" || exit 1
test ! -e "$neutral.migrate-lock"
test -f "$legacy/config.ini"

# The program reads and saves in the prepared folder, not beside itself.
cat > "$share/vtree" <<'EOF'
#!/bin/sh
printf '%s\n' "$VTREE_CONFIG_DIR" > "$VTREE_CONFIG_DIR/seen"
EOF
ZLYME_VTREE_SHARE="$share" ZLYME_VTREE_RUN="$neutral" \
	ZLYME_VTREE_LEGACY_RUN="$legacy" "$LAUNCH"
grep -qx "$neutral" "$neutral/seen" || { echo "vtree config: settings folder was not passed" >&2; exit 1; }
grep -q 'getenv("VTREE_CONFIG_DIR")' "$ROOT/package/system/vtree/0001-config-directory.patch"

echo "vtree config ok"
