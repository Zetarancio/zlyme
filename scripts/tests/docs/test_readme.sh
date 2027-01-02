#!/bin/sh
# What the README, the user guide and the changelog have to keep.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# README lockup is centered and the GIF bytes are unchanged.
readme=$(head -n 3 "$ROOT/README.md")
expected=$(cat << 'EOF'
<p align="center">
  <img src="tools/branding/source/zlyme_slime_loop.gif" alt="Zlyme" width="333">
</p>
EOF
)
[ "$readme" = "$expected" ] || fail "README lockup is not centered"
gif=$ROOT/tools/branding/source/zlyme_slime_loop.gif
sum=$(sha256sum "$gif" | awk '{print $1}')
[ "$sum" = "7d6e7534f4ee965ab266ec6e04bf7be3b5bb4dd175e03b6745c6a8c2cc7f960c" ] \
	|| fail "README GIF hash changed"

if grep -q 'Icy_Mammoth1805' "$ROOT/README.md"; then
	fail "the suggestion credit landed in the README"
fi
grep -q 'Icy_Mammoth1805' "$ROOT/CHANGELOG.md" \
	|| fail "the suggestion credit left the changelog"

readme=$(grep 'zlyme_slime_loop.gif' "$ROOT/README.md")
printf '%s\n' "$readme" | grep -q 'width="333"' || fail "README width is not 333: $readme"
printf '%s\n' "$readme" | grep -q 'width="887"' && fail "README still uses 887"
gif=$ROOT/tools/branding/source/zlyme_slime_loop.gif
head -c 6 "$gif" | grep -q '^GIF8' || fail "README GIF is not a GIF"

unreleased=$(awk '
	/^## \[Unreleased\]/ { on = 1; next }
	on && /^## \[/ { exit }
	on { print }
' "$ROOT/CHANGELOG.md")
# Phase 13A moved two transcripts out of Unreleased. The heading that
# held them may be used again. Those transcripts may not return.
printf '%s\n' "$unreleased" | grep -q '7951a37668e3' \
	&& fail "Unreleased still has the MTP chronology"
printf '%s\n' "$unreleased" | grep -q 'Panfrost'"'"'s experimental Vulkan driver showed one frame' \
	&& fail "Unreleased still has the PanVK chronology"
rel43=$(awk '
	/^## \[zlyme44\.3\]/ { on = 1; next }
	on && /^## \[/ { exit }
	on { print }
' "$ROOT/CHANGELOG.md")
printf '%s\n' "$rel43" | grep -q 'SDCARD1' || fail "zlyme44.3 omits the MTP names"
printf '%s\n' "$rel43" | grep -q 'basic-data' || fail "zlyme44.3 omits the partition type"
printf '%s\n' "$rel43" | grep -q '](docs/' && fail "zlyme44.3 uses a relative guide link"

grep -q 'one orange frame' "$ROOT/docs/LOGBOOK.md" \
	|| fail "logbook lost the PanVK frame"
grep -q '7951a37668e3' "$ROOT/docs/research/phase-12d-usb-mtp.md" \
	|| fail "research lost the MTP archive"

# Credits
thanks=$(awk '/^## Thanks$/{f=1; next} /^## License$/{f=0} f' "$ROOT/README.md")
printf '%s\n' "$thanks" | grep -q 'https://github.com/lazydogP' || fail "lazydog credit"
printf '%s\n' "$thanks" | grep -q 'https://github.com/bair82' || fail "bair82 credit"

# Advice that keeps a user safe
grep -q 'source you trust' "$ROOT/docs/USER_GUIDE.md" \
	|| fail "the user guide does not say a user core must be trusted"
grep -q 'source you trust' "$ROOT/CHANGELOG.md" \
	|| fail "the changelog does not say a user core must be trusted"

# The archived roadmap is a record. It is not edited, only retired as a whole.
[ "$(sha256sum < "$ROOT/docs/archive/roadmap-2026-11-17.md" | cut -d ' ' -f 1)" = 3e23892c295ed4ad3f4f8c3c7f8b4314c337d606d73a0ed4a9f5da34437aa26c ] ||
	fail "the archived roadmap was edited"

echo "$suite ok"
