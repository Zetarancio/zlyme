#!/bin/sh
# The product build carries no script interpreter, and the test build does.
# CI: no. The runner has no SDL 3 and no RmlUi source.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"
# shellcheck source=scripts/tests/lib/ui.sh
. "$TESTS/lib/ui.sh"

command -v strings >/dev/null 2>&1 || missing "strings"
strings "$work/zlyme-ui" > "$work/test.strings"
grep -Fq 'ZLYME_UI_SCRIPT' "$work/test.strings" || fail "host build omitted the script interpreter"
grep -Fq 'script shell failed' "$work/test.strings" || fail "host build omitted script shell execution"
sh "$ROOT/scripts/dev/build-zlyme-ui-host.sh" "$work/product"
strings "$work/product" > "$work/product.strings"
grep -Fq 'ZLYME_SYSTEMS_DIR' "$work/product.strings" || fail "the product build has no readable strings"
if grep -Fq -e 'ZLYME_UI_SCRIPT' -e 'script shell failed' "$work/product.strings"; then
	fail "the product build carries the script interpreter"
fi

echo "$suite ok"
