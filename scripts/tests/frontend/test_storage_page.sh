#!/bin/sh
# Settings > Storage.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

# Storage Settings reads the published library snapshot.
mkdir -p "$work/store-card/Roms/Game Boy (GB)" "$work/store-other/Roms/Game Boy (GB)"
printf 'rom\n' > "$work/store-card/Roms/Game Boy (GB)/a.gb"
printf 'rom\n' > "$work/store-other/Roms/Game Boy (GB)/b.gb"
printf '%s\n' "$work/store-card" > "$work/store-libs"
printf '%s\n' 1 > "$work/store-gen"
printf '%s\t%s\n' "$work/store-card" uuid-store > "$work/store-vol"
cat > "$work/store.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Storage
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store
shot $visual_dir/storage-present.png
boxes $visual_dir/storage-present.boxes
key menu
wait screen=quick
key back
wait screen=storage
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-present "$work/store-card" "$work/store-libs" "$work/store-gen" "$work/store-vol" "$work/store.txt" key
[ -s "$visual_dir/storage-present.png" ] || fail "the present storage screenshot was not written"

printf '%s\n' "$work/store-card" "$work/store-gone" > "$work/store-miss-libs"
printf '%s\n' 1 > "$work/store-miss-gen"
printf '%s\t%s\n%s\t%s\n' "$work/store-card" uuid-store "$work/store-gone" uuid-gone > "$work/store-miss-vol"
cat > "$work/store-miss.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Storage
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store|$work/store-gone:missing:uuid-gone
shot $visual_dir/storage-missing.png
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-missing "$work/store-card" "$work/store-miss-libs" "$work/store-miss-gen" "$work/store-miss-vol" "$work/store-miss.txt" key
[ -s "$visual_dir/storage-missing.png" ] || fail "the missing storage screenshot was not written"

printf '%s\n' "$work/store-card" "$work/store-other" > "$work/store-amb-libs"
printf '%s\n' 1 > "$work/store-amb-gen"
printf '%s\t%s\n%s\t%s\n' "$work/store-card" uuid-same "$work/store-other" uuid-same > "$work/store-amb-vol"
cat > "$work/store-amb.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Storage
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:ambiguous|$work/store-other:ok:ambiguous
shot $visual_dir/storage-ambiguous.png
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-ambiguous "$work/store-card" "$work/store-amb-libs" "$work/store-amb-gen" "$work/store-amb-vol" "$work/store-amb.txt" key
[ -s "$visual_dir/storage-ambiguous.png" ] || fail "the ambiguous storage screenshot was not written"

printf '%s\n' "$work/store-card" > "$work/store-chg-libs"
printf '%s\n' 1 > "$work/store-chg-gen"
printf '%s\t%s\n' "$work/store-card" uuid-store > "$work/store-chg-vol"
cat > "$work/store-chg.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Storage
key confirm
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store
shell printf '%s\n' "\$CARD" "$work/store-other" > "\$LIBS" && printf '%s\t%s\n%s\t%s\n' "\$CARD" uuid-store "$work/store-other" uuid-other > "\$VOL" && printf '%s\n' 2 > "\$GEN"
wait screen=storage ready=1 storage=$work/store-card:ok:uuid-store|$work/store-other:ok:uuid-other
shot $visual_dir/storage-changed.png
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-changed "$work/store-card" "$work/store-chg-libs" "$work/store-chg-gen" "$work/store-chg-vol" "$work/store-chg.txt" key
[ -s "$visual_dir/storage-changed.png" ] || fail "the changed storage screenshot was not written"

mkdir -p "$work/store-empty-sys"
cat > "$work/store-catalog.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
key down
key down
key down
key confirm
wait screen=settings-page settings=System
goto Storage
key confirm
wait screen=storage ready=1 storage=-
shot $visual_dir/storage-catalog.png
key back
wait screen=settings-page settings=System
quit
EOF
ZLYME_UI_SYSTEMS="$work/store-empty-sys" \
	run_script storage-catalog "$work/store-card" "$work/store-libs" "$work/store-gen" "$work/store-vol" "$work/store-catalog.txt" key
[ -s "$visual_dir/storage-catalog.png" ] || fail "the catalog-failure storage screenshot was not written"
echo "zlyme-ui storage: $visual_dir/storage-present.png"

game_card parity uuid-parity a.gb

cat > "$work/zlyme-portmaster-root" << EOF
#!/bin/sh
flag="$work/pm-root"
case "\$1" in
list)
	printf '%s\n' /storage
	printf '%s\n' "$work/parity-card"
	;;
get)
	if [ -s "\$flag" ]; then
		cat "\$flag"
	else
		printf '%s\n' /storage
	fi
	;;
set)
	printf '%s\n' "\$2" > "\$flag"
	;;
*) exit 2 ;;
esac
EOF
chmod 0755 "$work/zlyme-portmaster-root"
rm -f "$work/pm-root"
cat > "$work/zlyme-library-populate" << EOF
#!/bin/sh
printf '%s\n' "\$*" >> "$work/zlyme-library-populate.calls"
sleep 2
exit 0
EOF
chmod 0755 "$work/zlyme-library-populate"
: > "$work/zlyme-library-populate.calls"

cat > "$work/storage-actions.txt" << EOF
wait screen=library ready=1
key left
key down
key down
key right
wait screen=settings focus=content
goto System
key confirm
wait settings=System
goto Storage
key confirm
wait screen=storage ready=1 storage=$work/parity-card:ok:uuid-parity
goto PortMaster location
key right
key confirm
wait screen=storage storejob=idle
goto Create game folders
key confirm
wait screen=storage
key confirm
wait ask=Create game folders? choice=Cancel
key right
key confirm
wait storejob=pending
wait storejob=idle
key back
wait screen=storage at=Create game folders
key back
wait screen=settings-page settings=System
quit
EOF
run_script storage-actions "$work/parity-card" "$work/parity-libs" "$work/parity-gen" "$work/parity-vol" "$work/storage-actions.txt" key
grep -qx "$work/parity-card" "$work/pm-root" || fail "PortMaster location was not saved"
grep -q "$work/parity-card" "$work/zlyme-library-populate.calls" || fail "Create game folders did not call populate"

echo "$suite ok"
