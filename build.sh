#!/usr/bin/env bash
#
# Zlyme build driver. Paths come from the environment (see storage.sh.example).
#
#   ZLYME_BUILDROOT   Buildroot source          (default ./buildroot)
#   ZLYME_OUTPUT      build tree and images     (default ./output)
#   ZLYME_DL          download cache            (default ./dl)
#   ZLYME_CCACHE      compiler cache             (default ./.ccache)
#   ZLYME_DEFCONFIG   defconfig name            (default zlyme_my355_minimal_defconfig)

set -euo pipefail

readonly REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly BUILDROOT_URL="https://gitlab.com/buildroot.org/buildroot.git"
readonly IMAGE="zlyme-build"

ZLYME_BUILDROOT="${ZLYME_BUILDROOT:-${REPO}/buildroot}"
ZLYME_OUTPUT="${ZLYME_OUTPUT:-${REPO}/output}"
ZLYME_DL="${ZLYME_DL:-${REPO}/dl}"
ZLYME_CCACHE="${ZLYME_CCACHE:-${REPO}/.ccache}"
# Default is the my355 bring-up image. The product image is
# zlyme_my355_defconfig (--config).
ZLYME_DEFCONFIG="${ZLYME_DEFCONFIG:-zlyme_my355_minimal_defconfig}"

say()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m==>\033[0m %s\n' "$*" >&2; }
die()  { printf '\033[1;31m==>\033[0m %s\n' "$*" >&2; exit 1; }

# The tag, commit, and optional patch are board/my355/buildroot-pins/selection.
# shellcheck source=scripts/read-buildroot-selection.sh
. "${REPO}/scripts/read-buildroot-selection.sh"
read_buildroot_selection "${REPO}/board/my355/buildroot-pins/selection" \
    || die "Buildroot selection is incomplete"
readonly BUILDROOT_VERSION="${BUILDROOT_TAG}"
readonly BUILDROOT_COMMIT

usage() {
    cat <<'EOF'
usage: build.sh [options] [make-target ...]

  --minimal        build zlyme_my355_minimal_defconfig (bootable, no emulators)
  --config NAME    build a named defconfig
  --shell          interactive shell in the build container
  --check          report where everything is and change nothing
  --loops          detach loop devices this build leaked
  --clean          delete the build tree (keeps downloads and ccache)
  --rebuild-image  rebuild the container even if it exists
  -h, --help       this

With no make-target, builds the image. Any make target is passed through, so
`build.sh menuconfig`, `build.sh linux-rebuild` and `build.sh savedefconfig`
all work.

A full image build writes output/build.log (overwritten each run). Watch it
with `less +F output/build.log`.
EOF
}

# Safety: never write a real disk. Image assembly uses loop devices.
assert_no_raw_device_writes() {
    local hits
    hits="$(grep -rInE \
        '(dd[[:space:]]+[^|;]*of=|mkfs[.a-z]*[[:space:]]|parted[[:space:]]|sgdisk[[:space:]]|wipefs[[:space:]])[^|;]*/dev/(sd[a-z]|mmcblk[0-9]|nvme[0-9]|vd[a-z])' \
        "${REPO}/board" "${REPO}/package" "${REPO}/scripts" "${REPO}"/*.sh 2>/dev/null || true)"
    [ -z "${hits}" ] || die "refusing to start: something writes to a real disk

${hits}"
}

# Detach loop devices this build leaked (filename match, not host path).
sweep_loops() {
    local dev back found=0
    while read -r dev back; do
        [ -n "${dev}" ] || continue
        case "${back}" in
            "${ZLYME_OUTPUT}"/*|/zlyme/output/*|*/zlyme-*.img)
                say "detaching ${dev} (${back})"
                losetup -d "${dev}" 2>/dev/null || sudo losetup -d "${dev}"
                found=1
                ;;
        esac
    done < <(losetup -ln -O NAME,BACK-FILE 2>/dev/null || true)
    [ "${found}" = 1 ] || say "no leaked loop devices"
}

# rm dir/* leaves dotfiles (.config, .stamp). Delete every child of a
# directory that is actually a build output, and nothing else.
clean_output() {
    local out base
    [ -n "${ZLYME_OUTPUT}" ] || die "ZLYME_OUTPUT is empty"
    out="$(realpath -m "${ZLYME_OUTPUT}")"
    case "${out}" in
        /|""|.) die "refusing to clean '${out}'" ;;
    esac
    [ "${out}" != "$(realpath -m "${REPO}")" ] || die "refusing to clean the repository"
    base="$(basename "${out}")"
    [ "${base}" = "output" ] || die "refusing to clean ${out} (directory must be named output)"
    if [ ! -d "${out}" ]; then
        say "no output at ${out}"
        return 0
    fi
    say "deleting ${out} (downloads and ccache kept)"
    find "${out}" -mindepth 1 -delete
}

fetch_buildroot() {
    if [ ! -d "${ZLYME_BUILDROOT}/.git" ]; then
        say "cloning Buildroot ${BUILDROOT_VERSION}"
        git clone --depth 1 --branch "${BUILDROOT_VERSION}" \
            "${BUILDROOT_URL}" "${ZLYME_BUILDROOT}"
        return
    fi
    local have
    have="$(git -C "${ZLYME_BUILDROOT}" describe --tags --exact-match 2>/dev/null || echo none)"
    if [ "${have}" != "${BUILDROOT_VERSION}" ]; then
        if [ -n "$(git -C "${ZLYME_BUILDROOT}" status --porcelain)" ]; then
            die "Buildroot ${have} has local changes. Refusing to check out ${BUILDROOT_VERSION}."
        fi
        say "moving Buildroot ${have} -> ${BUILDROOT_VERSION}"
        git -C "${ZLYME_BUILDROOT}" fetch --depth 1 origin "refs/tags/${BUILDROOT_VERSION}:refs/tags/${BUILDROOT_VERSION}"
        git -C "${ZLYME_BUILDROOT}" checkout -q "${BUILDROOT_VERSION}"
    fi
}

# The pin script checks the base commit and the bytes of every file
# the selected patch names. patch none reverses a recorded pin when
# that is safe. Its lock does not cover the compile. A candidate
# build sets ZLYME_BUILDROOT to its own checkout. The recovery is in
# docs/DEVELOPMENT.md.
apply_buildroot_pins() {
    "${REPO}/scripts/apply-buildroot-pins.sh" \
        --buildroot "${ZLYME_BUILDROOT}" \
        --selection "${REPO}/board/my355/buildroot-pins/selection"
}

# Cursor and other non-TTY hosts cannot prompt on the docker socket.
# If this user cannot talk to the daemon, pkexec pops a graphical polkit
# password. docker-group users never see it.
declare -a DOCKER=(docker)

ensure_docker() {
    if docker info >/dev/null 2>&1; then
        DOCKER=(docker)
        return 0
    fi
    if command -v pkexec >/dev/null 2>&1; then
        say "docker needs a password"
        DOCKER=(pkexec docker)
        "${DOCKER[@]}" info >/dev/null 2>&1 || die "docker is not usable (polkit password failed)"
        return 0
    fi
    die "docker is not usable. Add your user to the docker group, or install polkit so pkexec can ask for a password."
}

dockerfile_id() {
    sha256sum "${REPO}/Dockerfile" | awk '{print $1}'
}

build_container() {
    local id have=""
    id="$(dockerfile_id)"
    if [ "${REBUILD_IMAGE}" != 1 ] && "${DOCKER[@]}" image inspect "${IMAGE}" >/dev/null 2>&1; then
        have="$("${DOCKER[@]}" image inspect -f '{{ index .Config.Labels "zlyme.dockerfile" }}' "${IMAGE}" 2>/dev/null || true)"
        if [ "${have}" = "${id}" ]; then
            return
        fi
        say "Dockerfile changed; rebuilding the ${IMAGE} container"
    else
        say "building the ${IMAGE} container"
    fi
    # Fed on stdin deliberately: with a directory context and no COPY, docker
    # would ship the whole repo to the daemon before doing anything.
    # The label is the Dockerfile digest so a later edit cannot reuse this image.
    "${DOCKER[@]}" build --label "zlyme.dockerfile=${id}" -t "${IMAGE}" - < "${REPO}/Dockerfile"
}

# Host gcc is still --prefix=/flip/output/host, so the same output tree is
# also mounted at /flip/output. Do not byte-replace those paths in ELFs.
#
# The product build reads the ARMHF runtime from /zlyme/armhf. That mount
# is the repository's output-armhf directory, and it is read-only. It is
# not added while this command is itself building that directory.
in_container() {
    local -a armhf_mount=()
    local armhf_src armhf_real out_real
    armhf_src="${ZLYME_ARMHF_OUTPUT:-${REPO}/output-armhf}"
    if [ -d "${armhf_src}" ]; then
        armhf_real="$(realpath -m "${armhf_src}")"
        out_real="$(realpath -m "${ZLYME_OUTPUT}")"
        if [ "${armhf_real}" != "${out_real}" ]; then
            armhf_mount+=(-v "${armhf_real}:/zlyme/armhf:ro")
        fi
    fi
    "${DOCKER[@]}" run --rm -i ${TTY_FLAG} --privileged \
        --user "$(id -u):$(id -g)" \
        -e HOME=/tmp \
        -e BR2_DL_DIR=/zlyme/dl \
        -e BR2_CCACHE_DIR=/zlyme/ccache \
        -e SCREENSCRAPER_DEV_ID \
        -e SCREENSCRAPER_DEV_PASSWORD \
        -e ZLYME_REQUIRE_SCRAPEGOAT_CREDENTIALS \
        -e ZLYME_IMAGE_DATE \
        -e ZLYME_DEFCONFIG \
        -v "${REPO}:/zlyme/src:ro" \
        -v "${ZLYME_BUILDROOT}:/zlyme/buildroot" \
        -v "${ZLYME_OUTPUT}:/zlyme/output" \
        -v "${ZLYME_OUTPUT}:/flip/output" \
        -v "${ZLYME_DL}:/zlyme/dl" \
        -v "${ZLYME_CCACHE}:/zlyme/ccache" \
        "${armhf_mount[@]}" \
        -w /zlyme/buildroot \
        "${IMAGE}" "$@"
}

# Full builds (and non-menuconfig make targets) also land in output/build.log
# so they can be watched with `less +F` while the container is running.
# docker -t is dropped here because a pipe would steal the tty anyway.
logged_make() {
    local log="${ZLYME_OUTPUT}/build.log"
    say "logging to ${log}"
    TTY_FLAG="" in_container "${MAKE[@]}" "$@" 2>&1 | tee -a "${log}"
}

report() {
    printf '%-16s %s\n' \
        "repo"      "${REPO}" \
        "buildroot" "${ZLYME_BUILDROOT}  (${BUILDROOT_VERSION})" \
        "output"    "${ZLYME_OUTPUT}" \
        "downloads" "${ZLYME_DL}" \
        "ccache"    "${ZLYME_CCACHE}" \
        "defconfig" "${ZLYME_DEFCONFIG}"
    echo
    local p
    for p in "${ZLYME_BUILDROOT}" "${ZLYME_OUTPUT}" "${ZLYME_DL}" "${ZLYME_CCACHE}"; do
        printf '%-10s %s\n' "$([ -d "${p}" ] && du -sh "${p}" 2>/dev/null | cut -f1 || echo '-')" "${p}"
    done
}

# ---------------------------------------------------------------------------

REBUILD_IMAGE=0
ACTION=build
declare -a MAKE_ARGS=()

while [ $# -gt 0 ]; do
    case "$1" in
        --minimal)       ZLYME_DEFCONFIG=zlyme_my355_minimal_defconfig ;;
        --config)        ZLYME_DEFCONFIG="${2:?--config needs a name}"; shift ;;
        --shell)         ACTION=shell ;;
        --check)         ACTION=check ;;
        --loops)         ACTION=loops ;;
        --clean)         ACTION=clean ;;
        --rebuild-image) REBUILD_IMAGE=1 ;;
        -h|--help)       usage; exit 0 ;;
        -*)              die "unknown option $1" ;;
        *)               MAKE_ARGS+=("$1") ;;
    esac
    shift
done

TTY_FLAG=""
[ -t 0 ] && TTY_FLAG="-t"

case "${ACTION}" in
    check) report; exit 0 ;;
    loops) sweep_loops; exit 0 ;;
    clean)
        clean_output
        exit 0
        ;;
esac

if [ "${ZLYME_FINGERPRINT_CHECK:-}" != 1 ]; then
    assert_no_raw_device_writes
    mkdir -p "${ZLYME_OUTPUT}" "${ZLYME_DL}" "${ZLYME_CCACHE}"
    fetch_buildroot
    apply_buildroot_pins
    ensure_docker
    build_container
fi

# One UTC date for this invocation. An explicit override must already be
# YYYY-MM-DD; a bad value stops the build instead of writing a partial stamp.
if [ -z "${ZLYME_IMAGE_DATE:-}" ]; then
    ZLYME_IMAGE_DATE=$(date -u +%Y-%m-%d)
fi
# shellcheck disable=SC1091
. "${REPO}/board/my355/image-date.sh"
zlyme_require_image_date || die "ZLYME_IMAGE_DATE must be YYYY-MM-DD (got ${ZLYME_IMAGE_DATE})"
export ZLYME_IMAGE_DATE
export ZLYME_DEFCONFIG
say "image date ${ZLYME_IMAGE_DATE}"

if [ "${ACTION}" = shell ]; then
    exec in_container bash
fi

# Buildroot keeps output out of the source tree with O=.
declare -a MAKE=(make "O=/zlyme/output" "BR2_EXTERNAL=/zlyme/src")

# Which defconfig last configured this output tree. mtime alone is not
# enough: switching --minimal and --config on one tree must reapply even
# when the other defconfig file is older than .config.
CONFIG_SRC="${REPO}/configs/${ZLYME_DEFCONFIG}"
DEFCONFIG_STATE="${ZLYME_OUTPUT}/.zlyme-defconfig"

# A missing defconfig is a typo, not a licence to reuse the last .config.
if [ ! -f "${CONFIG_SRC}" ]; then
    die "there is no configs/${ZLYME_DEFCONFIG}

available:
$(cd "${REPO}/configs" && printf '  %s\n' *)

Pass --minimal, or --config <name>."
fi

LOG_STARTED=0
start_build_log() {
    if [ "${LOG_STARTED}" = 0 ]; then
        : > "${ZLYME_OUTPUT}/build.log"
        LOG_STARTED=1
    fi
}

if [ "${ZLYME_FINGERPRINT_CHECK:-}" != 1 ]; then
    recorded_defconfig=""
    if [ -f "${DEFCONFIG_STATE}" ]; then
        recorded_defconfig="$(tr -d '[:space:]' < "${DEFCONFIG_STATE}")"
    fi
    need_defconfig=0
    if [ ! -f "${ZLYME_OUTPUT}/.config" ] || [ ! -f "${DEFCONFIG_STATE}" ]; then
        need_defconfig=1
    elif [ "${recorded_defconfig}" != "${ZLYME_DEFCONFIG}" ]; then
        need_defconfig=1
    elif [ "${CONFIG_SRC}" -nt "${ZLYME_OUTPUT}/.config" ]; then
        need_defconfig=1
    fi
    if [ "${need_defconfig}" = 1 ]; then
        say "configuring ${ZLYME_DEFCONFIG}"
        start_build_log
        logged_make "${ZLYME_DEFCONFIG}"
        printf '%s\n' "${ZLYME_DEFCONFIG}" > "${DEFCONFIG_STATE}"
    fi
fi

# Every =y in the defconfig must survive kconfig. Buildroot drops unmet
# deps silently. Skip this for explicit make targets (menuconfig).
assert_defconfig_survived() {
    [ -f "${CONFIG_SRC}" ] && [ -f "${ZLYME_OUTPUT}/.config" ] || return 0

    local opt missing=""
    while read -r opt; do
        grep -qx "${opt}=y" "${ZLYME_OUTPUT}/.config" || missing="${missing}  ${opt}
"
    done < <(sed -n 's/^\(BR2_[A-Z0-9_]*\)=y$/\1/p' "${CONFIG_SRC}")

    [ -z "${missing}" ] || die "these ${ZLYME_DEFCONFIG} options did not survive kconfig
${missing}
Each was dropped because a dependency is unmet. Run 'build.sh menuconfig' and
search for one with '/' to see what it needs."
}

# Buildroot snapshots local packages and applies external patches only once.
# A later source edit otherwise leaves a compiled helper or patched emulator
# stale while a full build still succeeds. Refresh only packages whose source
# inputs changed; downloads, toolchain, and unrelated package builds stay.
refresh_compiled_package() {
    local package=$1 option=$2 fingerprint state old=""
    shift 2
    grep -qx "${option}=y" "${ZLYME_OUTPUT}/.config" || return 0
    fingerprint=$(
        cd "${REPO}"
        for path in "$@"; do
            find "${path}" -type f -print0
        done | LC_ALL=C sort -z | xargs -0 -r sha256sum | sha256sum | cut -d' ' -f1
    )
    state="${ZLYME_OUTPUT}/.zlyme-source-${package}"
    [ ! -f "${state}" ] || old=$(cat "${state}")
    [ "${old}" != "${fingerprint}" ] || return 0
    say "source changed: refreshing ${package}"
    if [ "${ZLYME_FINGERPRINT_CHECK:-}" = 1 ]; then
        printf '%s\n' "${package}-dirclean" >> "${ZLYME_FINGERPRINT_RECORD:?}"
    else
        logged_make "${package}-dirclean"
    fi
    printf '%s\n' "${fingerprint}" > "${state}"
}

# Every SITE_METHOD=local package. A full image build is the only caller.
# Package-only targets do not refresh. dirclean is that package alone.
refresh_local_packages() {
    # settings.elf compiles ff_gain.c from zlyme-input; its source and
    # header must invalidate NextUI even when NextUI's own tree is unchanged.
    # NextUI install copies the system tables through symlinks. find
    # does not follow those links, so the real table files are inputs.
    refresh_compiled_package nextui BR2_PACKAGE_NEXTUI \
        package/system/nextui package/system/zlyme-input/virtpad.h \
        package/system/zlyme-input/ff_gain.c \
        package/system/zlyme-input/ff_gain.h \
        package/system/zlyme-systems/rom-dirs.txt \
        package/system/zlyme-systems/rom-exts.txt \
        package/system/zlyme-systems/emu-alts.txt \
        package/system/zlyme-systems/emu-defaults.txt \
        package/system/zlyme-hdmi
    # Helpers link objects built from the NextUI pin in nextui.mk.
    # Presenter also compiles minui-list's vendored parson.c.
    # Do not fingerprint output/build or the downloaded NextUI tree.
    refresh_compiled_package minui-list BR2_PACKAGE_MINUI_LIST \
        package/system/minui-list \
        package/system/nextui/nextui.mk
    refresh_compiled_package minui-presenter BR2_PACKAGE_MINUI_PRESENTER \
        package/system/minui-presenter \
        package/system/minui-list \
        package/system/nextui/nextui.mk
    # keylidmon compiles the msettings.h that the nextui package
    # installs into staging. The pin lives in nextui.mk. Do not
    # fingerprint the downloaded NextUI tree.
    refresh_compiled_package zcrapegoat BR2_PACKAGE_ZCRAPEGOAT \
        package/system/zcrapegoat
    refresh_compiled_package zlyme-keylidmon BR2_PACKAGE_ZLYME_KEYLIDMON \
        package/system/zlyme-keylidmon package/system/zlyme-input/virtpad.h \
        package/system/nextui/nextui.mk
    refresh_compiled_package openbor BR2_PACKAGE_OPENBOR package/emulators/openbor
    refresh_compiled_package ppsspp BR2_PACKAGE_PPSSPP package/emulators/ppsspp
    # Local patches apply once. A later edit of 0001/0002 must rebuild.
    refresh_compiled_package retroarch BR2_PACKAGE_RETROARCH \
        package/emulators/retroarch
    # KMSDRM patches live outside the Buildroot package.
    refresh_compiled_package sdl2 BR2_PACKAGE_SDL2 \
        board/my355/patches/sdl2
    # Every SITE_METHOD=local package. The package directory includes the
    # recipe, so a .mk change dircleans too. Firmware blobs in these
    # directories are the installed bytes, so they count.
    refresh_compiled_package zlyme-input BR2_PACKAGE_ZLYME_INPUT \
        package/system/zlyme-input
    refresh_compiled_package zlyme-systems BR2_PACKAGE_ZLYME_SYSTEMS \
        package/system/zlyme-systems
    refresh_compiled_package zlyme-emu-paks BR2_PACKAGE_ZLYME_EMU_PAKS \
        package/system/zlyme-emu-paks
    refresh_compiled_package zlyme-jackd BR2_PACKAGE_ZLYME_JACKD \
        package/system/zlyme-jackd
    refresh_compiled_package zlyme-preloader BR2_PACKAGE_ZLYME_PRELOADER \
        package/system/zlyme-preloader
    refresh_compiled_package zlyme-usb-transfer BR2_PACKAGE_ZLYME_USB_TRANSFER \
        package/system/zlyme-usb-transfer
    refresh_compiled_package miyoo-flip-gamepad BR2_PACKAGE_MIYOO_FLIP_GAMEPAD \
        package/drivers/miyoo-flip-gamepad
    refresh_compiled_package rk3568-dmc BR2_PACKAGE_RK3568_DMC \
        package/drivers/rk3568-dmc
    refresh_compiled_package rtl8733bu-power BR2_PACKAGE_RTL8733BU_POWER \
        package/drivers/rtl8733bu-power
    refresh_compiled_package gpudriver BR2_PACKAGE_GPUDRIVER \
        package/system/gpudriver
    refresh_compiled_package pico8 BR2_PACKAGE_PICO8 \
        package/emulators/pico8
    refresh_compiled_package rtl8723fu-firmware BR2_PACKAGE_RTL8723FU_FIRMWARE \
        package/drivers/rtl8723fu-firmware
    # Splash and progress bytes live in this package directory and are
    # copied at install. dirclean recreates the initramfs install stamp.
    # board.mk makes the linux build stamp depend on that stamp, so the
    # same image build embeds the new files. The kernel sources stay.
    refresh_compiled_package zlyme-initramfs BR2_PACKAGE_ZLYME_INITRAMFS \
        package/boot/zlyme-initramfs
    # The VTree tree is downloaded. The recipe directory is what changes
    # when the install commands change, including lang/.
    refresh_compiled_package vtree BR2_PACKAGE_VTREE \
        package/system/vtree
    # The manifest hash is the package version. This fingerprint is the
    # recipe and the install scripts. It does not hash output-armhf, so
    # a recipe edit does not rebuild the ARMHF glibc.
    refresh_compiled_package zlyme-armhf-runtime BR2_PACKAGE_ZLYME_ARMHF_RUNTIME \
        package/system/zlyme-armhf-runtime
    refresh_compiled_package zlyme-armhf-probe BR2_PACKAGE_ZLYME_ARMHF_PROBE \
        package/system/zlyme-armhf-probe
    # The imported executable is versioned by its ARMHF manifest; the
    # wrappers and install contract are local source inputs.
    refresh_compiled_package zlyme-box86 BR2_PACKAGE_ZLYME_BOX86 \
        package/system/zlyme-box86
    refresh_compiled_package zlyme-hdmi BR2_PACKAGE_ZLYME_HDMI \
        package/system/zlyme-hdmi
    # The session installs the shared release resolver, the cleanup helper
    # and the Tools paks from the NextUI package directory.
    refresh_compiled_package zlyme-session BR2_PACKAGE_ZLYME_SESSION \
        package/system/zlyme-session package/system/zlyme-input/virtpad.h \
        package/system/nextui/zlyme/github-release.py \
        package/system/nextui/zlyme/zlyme-game-cleanup.sh \
        package/system/nextui/paks/Tools
    refresh_compiled_package zlyme-moonlight-ui BR2_PACKAGE_ZLYME_MOONLIGHT_UI \
        package/system/zlyme-moonlight-ui
    refresh_compiled_package zlyme-migrate-45 BR2_PACKAGE_ZLYME_MIGRATE_45 \
        package/system/zlyme-migrate-45
    refresh_compiled_package zlyme-config BR2_PACKAGE_ZLYME_CONFIG \
        package/system/zlyme-config
    refresh_compiled_package music-player BR2_PACKAGE_MUSIC_PLAYER \
        package/system/music-player
    # The tracer compiles RmlUi's SDL backend from the downloaded tree.
    # Fingerprint the recipe that selects that tree, not output/build
    # and not the extracted sources.
    refresh_compiled_package zlyme-ui BR2_PACKAGE_ZLYME_UI \
        package/system/zlyme-ui \
        package/system/rmlui/rmlui.mk \
        package/system/rmlui/rmlui.hash \
        package/system/rmlui/Config.in
}

# Host test: record which packages would be dircleaned. No Docker,
# no image, no toolchain.
if [ "${ZLYME_FINGERPRINT_CHECK:-}" = 1 ]; then
    [ -n "${ZLYME_FINGERPRINT_RECORD:-}" ] || die "ZLYME_FINGERPRINT_RECORD is required"
    : > "${ZLYME_FINGERPRINT_RECORD}"
    refresh_local_packages
    exit 0
fi

if [ ${#MAKE_ARGS[@]} -eq 0 ]; then
    assert_defconfig_survived
    start_build_log
    refresh_local_packages
    say "building ${ZLYME_DEFCONFIG}"
    logged_make
    say "images in ${ZLYME_OUTPUT}/images"
else
    case "${MAKE_ARGS[0]}" in
        *config)
            in_container "${MAKE[@]}" "${MAKE_ARGS[@]}"
            ;;
        *)
            start_build_log
            logged_make "${MAKE_ARGS[@]}"
            ;;
    esac
fi
