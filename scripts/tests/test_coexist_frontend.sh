#!/bin/sh
# Host tests for dev coexistence defconfig and fail-closed frontend selection.
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
fail() { echo "coexist-frontend: $*" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 1. Defconfig boundary checks: product untouched, coexist has dev flag, migrate-45 off.
grep -qx 'BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y' "$ROOT/configs/zlyme_my355_coexist_defconfig" \
	|| fail "coexist defconfig missing BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y"
if grep -q 'BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y' "$ROOT/configs/zlyme_my355_defconfig"; then
	fail "product defconfig must never enable BR2_ZLYME_DEV_COEXIST_ZLYME_UI"
fi
if grep -q 'BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y' "$ROOT/configs/zlyme_my355_native_defconfig"; then
	fail "native-only defconfig must never enable BR2_ZLYME_DEV_COEXIST_ZLYME_UI"
fi
if grep -q 'BR2_PACKAGE_ZLYME_MIGRATE_45=y' "$ROOT/configs/zlyme_my355_coexist_defconfig"; then
	fail "coexist defconfig must not enable zlyme-migrate-45"
fi

# 2. Frontend selection boundary tests via /etc/zlyme.conf.
mkdir -p "$work/markers" "$work/storage/.config/zlyme"
printf 'name=zlyme-ui\n' > "$work/markers/frontend"
printf 'mode=dev-coexist-zlyme-ui\n' > "$work/markers/coexist"

select_fe() {
	env -u ZLYME_FRONTEND \
		ZLYME_STORAGE="$work/storage" \
		ZLYME_FRONTEND_MARKER="$1" \
		ZLYME_COEXIST_MARKER="$2" \
		sh -c '. "$0"; zlyme_selected_frontend' "$ROOT/board/my355/fsoverlay/etc/zlyme.conf"
}

# Product image (no markers): always nextui.elf, even if dev-frontend file says zlyme-ui!
printf 'zlyme-ui\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/absent" "$work/markers/absent")
[ "$got" = "/usr/bin/nextui.elf" ] || fail "product image honored dev-frontend ($got)"

# Native-only image (frontend marker, no coexist marker): always zlyme-ui, ignores nextui.elf override!
printf 'nextui.elf\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/absent")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "native-only image honored dev-frontend ($got)"

# Coexist image: default (file absent) -> zlyme-ui.
rm -f "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "coexist default was $got instead of zlyme-ui"

# Coexist image: valid nextui.elf (LF and CRLF) -> /usr/bin/nextui.elf.
printf 'nextui.elf\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/nextui.elf" ] || fail "coexist nextui.elf override failed ($got)"

printf 'nextui.elf\r\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/nextui.elf" ] || fail "coexist CRLF nextui.elf override failed ($got)"

# Coexist image: valid zlyme-ui -> /usr/bin/zlyme-ui.
printf 'zlyme-ui\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "coexist zlyme-ui override failed ($got)"

# Coexist image: malformed / multi-line / command injection -> fail closed to zlyme-ui.
printf 'nextui.elf\nextra\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "multi-line dev-frontend did not fail closed ($got)"

printf '/bin/sh\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "arbitrary path dev-frontend did not fail closed ($got)"

: > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "empty dev-frontend did not fail closed ($got)"

# Coexist image: symlinked dev-frontend -> fail closed to zlyme-ui.
printf 'nextui.elf\n' > "$work/outside"
ln -sf "$work/outside" "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "symlinked dev-frontend did not fail closed ($got)"
rm -f "$work/storage/.config/zlyme/dev-frontend"

# Coexist image: symlinked parent directory -> fail closed to zlyme-ui.
mkdir -p "$work/real-zlyme" "$work/symstor/.config"
printf 'nextui.elf\n' > "$work/real-zlyme/dev-frontend"
ln -s "$work/real-zlyme" "$work/symstor/.config/zlyme"
got=$(env -u ZLYME_FRONTEND \
	ZLYME_STORAGE="$work/symstor" \
	ZLYME_FRONTEND_MARKER="$work/markers/frontend" \
	ZLYME_COEXIST_MARKER="$work/markers/coexist" \
	sh -c '. "$0"; zlyme_selected_frontend' "$ROOT/board/my355/fsoverlay/etc/zlyme.conf")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "symlinked parent dir did not fail closed ($got)"

# Coexist image: malformed coexist marker -> fail closed (ignores override).
printf 'mode=bogus\n' > "$work/markers/bad-coexist"
printf 'nextui.elf\n' > "$work/storage/.config/zlyme/dev-frontend"
got=$(select_fe "$work/markers/frontend" "$work/markers/bad-coexist")
[ "$got" = "/usr/bin/zlyme-ui" ] || fail "malformed coexist marker honored override ($got)"

echo "coexist-frontend ok"
