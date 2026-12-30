#!/bin/sh
# Helper bootstrap against the patched Music Player downloader.
# Temporary /storage, synthetic GitHub/curl responses, blocked ICMP.
# Reconstructs the pinned v1.17.0 tree and applies the Zlyme patches.
# CI: no. It needs the Music Player source that Buildroot unpacks.
set -eu
# shellcheck source=scripts/tests/lib/test.sh
. "$(dirname "$0")/../lib/test.sh"

HASH=764028db350f3fd047b6ebe791ec6c4d7615e7b0fef6f7c92bdc265b6881f59f
TAR=
for candidate in \
	"${MUSIC_PLAYER_TARBALL:-}" \
	"$ROOT/dl/music-player/v1.17.0.tar.gz" \
	"$ROOT/dl/v1.17.0.tar.gz" \
	/tmp/zlyme-music-src/v1.17.0.tar.gz
do
	[ -n "$candidate" ] && [ -f "$candidate" ] || continue
	TAR=$candidate
	break
done
[ -n "$TAR" ] || missing "pinned Music Player tarball is missing"
got=$(sha256sum "$TAR" | awk '{print $1}')
[ "$got" = "$HASH" ] || fail "Music Player tarball hash mismatch"

command -v bwrap >/dev/null 2>&1 || missing "bwrap is required"
pkg-config --exists sdl2 || missing "host SDL2 is required"
pkg-config --exists libzip || missing "host libzip is required"
SDL2_IMAGE_INC=${ZLYME_SDL2_IMAGE_INC:-$ROOT/.cache/zlyme-sdl2-image-host/include}
SDL2_TTF_INC=${ZLYME_SDL2_TTF_INC:-$ROOT/.cache/zlyme-sdl2-ttf-host/include}
[ -f "$SDL2_IMAGE_INC/SDL2/SDL_image.h" ] || [ -f /usr/include/SDL2/SDL_image.h ] \
	|| missing "host SDL2_image headers are missing"
[ -f "$SDL2_TTF_INC/SDL2/SDL_ttf.h" ] || [ -f /usr/include/SDL2/SDL_ttf.h ] \
	|| missing "host SDL2_ttf headers are missing"

trap 'chmod -R u+w "$work" 2>/dev/null || true; rm -rf "$work" || true' EXIT
mkdir -p "$work/src" "$work/storage/.config" "$work/bin" "$work/log"
tar -xzf "$TAR" -C "$work/src"
src=$(find "$work/src" -mindepth 1 -maxdepth 1 -type d | head -n 1)
[ -d "$src/src" ] || fail "Music Player source tree is incomplete"
for patch in 0001-zlyme-state-and-ca.patch 0002-audio-fallback-and-silent-cfg.patch \
	0003-embedded-art-bounds.patch 0004-downloader-use-transport-errors.patch
do
	patch -d "$src" -p1 --no-backup-if-mismatch < "$ROOT/package/system/music-player/$patch" >/dev/null \
		|| fail "patch $patch did not apply"
done
grep -q 'Downloader_checkNetwork' "$src/src/downloader.c" || fail "queue-resume ICMP helper disappeared"
if grep -n 'ping -c 1' "$src/src/downloader.c" | grep -v checkNetwork >/dev/null; then
	:
fi
# Explicit search and helper check must not keep the ICMP prerequisite.
awk '
	/search_thread_func|check_thread_func/ { in_fn=1 }
	in_fn && /ping -c 1/ { bad=1 }
	in_fn && /^}/ { in_fn=0 }
	END { exit bad ? 1 : 0 }
' "$src/src/downloader.c" || fail "explicit search or helper check still requires ICMP"

cc=${CC:-cc}
SDL_CFLAGS=$(pkg-config --cflags sdl2)
ZIP_CFLAGS=$(pkg-config --cflags libzip)
IMAGE_INC=
TTF_INC=
[ -f "$SDL2_IMAGE_INC/SDL2/SDL_image.h" ] && IMAGE_INC="-I$SDL2_IMAGE_INC"
[ -f "$SDL2_TTF_INC/SDL2/SDL_ttf.h" ] && TTF_INC="-I$SDL2_TTF_INC"
"$cc" -std=gnu99 -Wall -Wextra -O2 -D_GNU_SOURCE \
	-I"$src/src" -I"$ROOT/package/system/music-player/zlyme_shim" \
	-I/usr/include/SDL2 $IMAGE_INC $TTF_INC \
	$SDL_CFLAGS $ZIP_CFLAGS \
	-o "$work/harness" \
	"$ROOT/scripts/tests/tools/music_helper_harness.c" \
	"$ROOT/scripts/tests/tools/music_helper_stubs.c" \
	"$src/src/downloader.c" \
	"$src/src/wget_fetch.c" \
	"$src/src/file_utils.c" \
	"$src/src/include/parson/parson.c" \
	$(pkg-config --libs libzip) -pthread \
	|| fail "helper harness did not compile"

HARNESS=$work/harness
: > "$work/log/curl"
: > "$work/log/ping"
: > "$work/log/ytdlp"

cat > "$work/bin/ping" << EOF
#!/bin/sh
echo ping >> "$work/log/ping"
exit 1
EOF

cat > "$work/bin/ffmpeg" << 'EOF'
#!/bin/sh
exit 0
EOF

cat > "$work/bin/curl" << EOF
#!/bin/sh
echo "curl \$*" >> "$work/log/curl"
out=
url=
prev=
for arg in "\$@"; do
	if [ "\$prev" = "-o" ]; then
		out=\$arg
	fi
	case "\$arg" in
		http://*|https://*) url=\$arg ;;
	esac
	prev=\$arg
done
case " \$* " in
	*" -I "*|*" -sIL "*)
		printf 'HTTP/1.1 200 OK\r\nContent-Length: 2000000\r\n\r\n'
		exit 0
		;;
esac
[ -n "\$out" ] || exit 1
case "\$url" in
	*api.github.com/repos/yt-dlp/yt-dlp-nightly-builds/releases/latest)
		if [ -f "$work/slow-check" ]; then
			sleep 2
		fi
		if [ -f "$work/missing-asset" ]; then
			printf '%s\n' '{"tag_name":"2026.12.29","assets":[{"name":"yt-dlp_linux","browser_download_url":"https://example.invalid/yt-dlp_linux"}]}' > "\$out"
		else
			printf '%s\n' '{"tag_name":"2026.12.29","assets":[{"name":"yt-dlp_linux_aarch64","browser_download_url":"https://example.invalid/yt-dlp_linux_aarch64"}]}' > "\$out"
		fi
		;;
	*yt-dlp_linux_aarch64)
		if [ -f "$work/fail-download" ]; then
			exit 22
		fi
		dd if=/dev/zero of="\$out" bs=1024 count=1100 status=none
		;;
	*qjs-linux-aarch64)
		dd if=/dev/zero of="\$out" bs=1024 count=120 status=none
		;;
	*ffmpeg-linux-arm64.gz)
		exit 22
		;;
	*)
		exit 22
		;;
esac
exit 0
EOF

cat > "$work/helpers-yt-dlp" << 'EOF'
#!/bin/sh
if [ "${1:-}" = "--version" ]; then
	echo 2026.12.29
	exit 0
fi
echo "search $*" >> "${ZLYME_YTDLP_LOG:-/dev/null}"
printf 'abc123\tSong Title\n'
exit 0
EOF
chmod 755 "$work/bin/ping" "$work/bin/ffmpeg" "$work/bin/curl" "$work/helpers-yt-dlp"

run() {
	bwrap --unshare-user --uid 0 --gid 0 \
		--tmpfs / \
		--ro-bind /usr /usr \
		--ro-bind /lib /lib \
		--ro-bind /lib64 /lib64 \
		--ro-bind /bin /bin \
		--ro-bind /etc /etc \
		--dev /dev --proc /proc \
		--tmpfs /tmp \
		--dir /storage --bind "$work/storage" /storage \
		--bind "$work" "$work" \
		--ro-bind "$HARNESS" /harness \
		--setenv PATH "$work/bin:/usr/bin:/bin" \
		--setenv ZLYME_YTDLP_LOG "$work/log/ytdlp" \
		--chdir /tmp \
		/harness "$@"
}

out=$(run check)
printf '%s\n' "$out" > "$work/fresh.check"
grep -qx 'check_complete=1' "$work/fresh.check" || fail "fresh check did not complete: $out"
grep -qx 'fresh_install=1' "$work/fresh.check" || fail "fresh install was not reported"
grep -q 'yt-dlp' "$work/fresh.check" || fail "fresh plan omitted yt-dlp: $out"
grep -q 'qjs' "$work/fresh.check" || fail "fresh plan omitted qjs: $out"
if grep -q 'ffmpeg' "$work/fresh.check"; then
	fail "firmware ffmpeg was not reused: $out"
fi
[ -d "$work/storage/.config/music-player/helpers" ] || fail "helpers directory was not created"
[ ! -s "$work/log/ping" ] || fail "explicit helper check still required ICMP"

mkdir -p "$work/storage/.config/music-player/helpers"
printf 'partial\n' > "$work/storage/.config/music-player/helpers/yt-dlp.new"
chmod 644 "$work/storage/.config/music-player/helpers/yt-dlp.new"
out=$(run status)
printf '%s\n' "$out" > "$work/interrupted.status"
grep -qx 'available=0' "$work/interrupted.status" || fail "interrupted leftover counted as installed"
grep -qx 'version=Not installed' "$work/interrupted.status" || fail "interrupted leftover reported a version"

cp "$work/helpers-yt-dlp" "$work/storage/.config/music-player/helpers/yt-dlp"
chmod 644 "$work/storage/.config/music-player/helpers/yt-dlp"
out=$(run status)
printf '%s\n' "$out" > "$work/nonexec.status"
grep -qx 'available=0' "$work/nonexec.status" || fail "non-executable yt-dlp counted as installed"

printf '1999.01.01\n' > "$work/storage/.config/music-player/yt-dlp_version.txt"
rm -f "$work/storage/.config/music-player/helpers/yt-dlp"
out=$(run status)
printf '%s\n' "$out" > "$work/stale.status"
grep -qx 'version=Not installed' "$work/stale.status" || fail "stale metadata survived a missing binary"
[ ! -e "$work/storage/.config/music-player/yt-dlp_version.txt" ] || fail "stale version file was kept"

: > "$work/missing-asset"
out=$(run install) || true
printf '%s\n' "$out" > "$work/noarch.install"
grep -q 'No ARM64 binary found' "$work/noarch.install" || fail "missing aarch64 asset was accepted: $out"
[ ! -x "$work/storage/.config/music-player/helpers/yt-dlp" ] || fail "missing aarch64 asset published yt-dlp"
rm -f "$work/missing-asset"

: > "$work/fail-download"
out=$(run install) || true
printf '%s\n' "$out" > "$work/fail.install"
[ ! -x "$work/storage/.config/music-player/helpers/yt-dlp" ] || fail "failed download published yt-dlp"
rm -f "$work/fail-download"
out=$(run install)
printf '%s\n' "$out" > "$work/retry.install"
[ -x "$work/storage/.config/music-player/helpers/yt-dlp" ] || fail "retry did not install yt-dlp"
[ -x "$work/storage/.config/music-player/helpers/qjs" ] || fail "retry did not install qjs"
[ ! -e "$work/storage/.config/music-player/helpers/ffmpeg" ] || fail "retry duplicated firmware ffmpeg"
grep -qx 'available=1' "$work/retry.install" || fail "helpers were not available after retry: $out"
grep -q -- '--cacert /etc/ssl/certs/ca-certificates.crt' "$work/log/curl" || fail "curl omitted the CA bundle"

cp "$work/helpers-yt-dlp" "$work/storage/.config/music-player/helpers/yt-dlp"
chmod 755 "$work/storage/.config/music-player/helpers/yt-dlp"
: > "$work/log/ping"
: > "$work/log/ytdlp"
out=$(run search song)
printf '%s\n' "$out" > "$work/search.out"
[ ! -s "$work/log/ping" ] || fail "explicit search still required ICMP"
grep -q 'search' "$work/log/ytdlp" || fail "search did not invoke yt-dlp: $out"
grep -qx 'result_count=1' "$work/search.out" || fail "search did not return the synthetic result: $out"

: > "$work/slow-check"
out=$(run cancel-check)
printf '%s\n' "$out" > "$work/cancel.check"
grep -q 'Check cancelled' "$work/cancel.check" || fail "cancellation did not stop the helper check: $out"
[ ! -s "$work/log/ping" ] || fail "cancelled check still required ICMP"
rm -f "$work/slow-check"

chmod 755 "$work/storage/.config/music-player/helpers"
rm -f "$work/storage/.config/music-player/helpers/qjs"
chmod 555 "$work/storage/.config/music-player/helpers"
out=$(run install) || true
printf '%s\n' "$out" > "$work/readonly.install"
[ ! -x "$work/storage/.config/music-player/helpers/qjs" ] || fail "read-only helpers path still installed qjs"
chmod 755 "$work/storage/.config/music-player/helpers"

echo "music helper bootstrap ok"
