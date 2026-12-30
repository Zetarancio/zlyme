# Zlyme development guide

## Target

Zlyme supports only:

```text
Miyoo Flip
device id: my355
SoC: RK3566
```

Future-device structure is documented in `DEVICE_PORTING.md`.

## Build system

Zlyme is a Buildroot external tree.

Buildroot is pinned by `build.sh`. Do not develop against Buildroot master unless a task explicitly changes the project baseline.

The build runs inside the Docker container built from `Dockerfile`. Its base image is pinned by digest. Its apt packages are not version-pinned. The list includes ShellCheck. That binary stays in the build container. It is not installed into the target root filesystem.

ZcrapeGoat may embed ScreenScraper developer credentials. Local builds read `package/system/zcrapegoat/credentials.local` (gitignored). The official GitHub build reads the Actions secrets `SCREENSCRAPER_DEV_ID` and `SCREENSCRAPER_DEV_PASSWORD`. `build.sh` forwards those environment names into Docker and does not put the values on the command line. Do not commit or log the values. The credential-bearing compile sets `CCACHE_DISABLE=1` so the persistent CI ccache cannot store them. A build with neither source still compiles; the official GitHub build fails closed if either secret is missing.

Buildroot builds the target cross-toolchain. Target software is cross-compiled. The AArch64 image uses the AArch64 toolchain. The ARMHF runtime uses `configs/zlyme_my355_armhf_defconfig` and `arm-buildroot-linux-gnueabihf-gcc`. qemu-user runs only the small probe in `scripts/tests/test_armhf_qemu.sh`, inside a disposable image named `zlyme-qemu-armhf`. That image is not `zlyme-build`, it is not a package dependency, and nothing from it is installed on the target. Package builds do not start qemu-user or qemu-system.

## Pinned baseline

The source column is authoritative. Update this table when a pin changes.

| Component | Version | Source |
| --- | --- | --- |
| Buildroot | `2026.08.2` | `tag` and `commit` in `board/my355/buildroot-pins/selection` |
| Mesa | `26.1.8` | Mesa package in the pinned Buildroot release. The product defconfig selects `BR2_PACKAGE_MESA3D_VULKAN_DRIVER_PANFROST`. The minimal defconfig keeps Panfrost GLES and does not select PanVK |
| SDL3 | `d106d0adf6cec2849368d9cf1c786c23802a4e25` | `board/my355/buildroot-pins/phase-20d6-platforms.patch`. GitHub archive of `release-3.4.x`. The sources declare `3.4.23`. This is not an SDL `3.4.23` release tarball. Vulkan is built when the loader and headers are selected. SDL2 stays `2.32.10` with its three KMSDRM patches |
| PipeWire | `1.6.12` | Same pin patch |
| WirePlumber | `0.5.19` | Same pin patch. `zlyme-policy.lua` still chooses the sink after the stock default-node finder |
| BlueZ | `5.88` | Same pin patch, plus `board/my355/product-patches/bluez5_utils/0001-keep-runtime-state-link.patch`. That directory is on the product and minimal patch paths. ARMHF stays on `board/my355/patches`, which holds the SDL2 patches. |
| Linux | `7.3.7` | `BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE` in `configs/zlyme_my355_defconfig` |
| U-Boot | `2026.10`, board defconfig `quartz64-a-rk3566` | `BR2_TARGET_UBOOT_CUSTOM_VERSION_VALUE` in the defconfig |
| BL31 | `rk3568_bl31_v1.44.elf` | `BR2_PACKAGE_ROCKCHIP_RKBIN_BL31_FILENAME` in the defconfig |
| TPL | `rk3566_ddr_1056MHz_v1.23.bin` | `BR2_PACKAGE_ROCKCHIP_RKBIN_TPL_FILENAME` in the defconfig |

`board/my355/buildroot-pins/selection` names the tag, the peeled commit, and one optional patch. `build.sh` reads that file and runs `scripts/apply-buildroot-pins.sh` after the tag checkout. The current selection is tag `2026.08.2`, commit `cd8011d7c9965e1bcfc9c18d4272943f9c333b68`, and `phase-20d6-platforms.patch`. A future base can keep that patch, name a different patch, or set `patch none` when the base needs no override. A named patch has to exist. Deleting it makes the script fail before it changes the checkout. `patch none` reverses a previously recorded pin when the managed files still match it.

The expected contents of a managed file are that commit's bytes plus the selected patch. The script compares those bytes before it accepts a recorded pin and before it reverses one. `git apply --reverse --check` is not that comparison: it can succeed when a line outside a hunk was edited. A version string is not enough. A partial apply, a changed hash, or any other byte change of a managed file stops the script and leaves those files in place. A file the patch does not name is left alone, including an unrelated edit. The clone is gitignored. The applied patch is copied to `buildroot/.zlyme-pin.patch` and its hash to `buildroot/.zlyme-pin-stamp`. The script does not reset or clean the checkout. A dirty checkout is still refused when the tag has to change. Its lock covers that check and apply. It does not cover the rest of the build. The Phase 20F candidate was built from a separate Buildroot checkout so the default `./buildroot` could not change that build. That checkout was removed after the image was copied into `output/images`. An ordinary product build is `./build.sh --config zlyme_my355_defconfig` from the repository root. It uses `./buildroot` and `./output`. An older `build.sh` that only looked for the four version strings cannot undo a pin this script applied. From that older source, restore the managed files with `git -C buildroot checkout HEAD -- package/sdl3 package/pipewire package/wireplumber package/bluez5_utils package/bluez5_utils-headers` and remove `buildroot/.zlyme-pin-stamp` and `buildroot/.zlyme-pin.patch`. Do that only when those paths have no other edits you intend to keep.

A later authorized base change uses this order. Confirm the old managed files still match the recorded stamp. Set `patch none` and run the script so the saved patch is reversed. Unrelated edits stay. Move to the new tag only on a clean checkout, or use a new `ZLYME_BUILDROOT` when the old tree still has edits you intend to keep. Review each override against the new base, delete one the base already contains, and name the new patch or `none`. Run the script again. Rebuild the outputs whose packages or headers changed. The current pin changes SDL3, PipeWire, WirePlumber, and BlueZ. The ARMHF defconfig does not select those packages. Its manifests record the Buildroot tag and still match while that tag and the ARMHF defconfig stay the same. The GitHub ARMHF cache key hashes `build.sh` and `board/my355/patches/sdl2`. It does not hash `board/my355/buildroot-pins`. A future patch that changes a package or input those manifests cover has to join that cache key, and the ARMHF tree has to be rebuilt, before the old runtime is reused. This selection does not require that rebuild.

U-Boot 2026.10 is downloaded from `https://git.u-boot-project.org/u-boot/u-boot/-/releases/v2026.10/downloads`. Buildroot 2026.08.2 still names `ftp.denx.de`. `board/my355/board.mk` replaces that site only when the resolved version is 2026.10, and the archive name stays `u-boot-2026.10.tar.bz2`.

Both defconfigs carry the same kernel, U-Boot, and rkbin lines. The kernel pin moved in Phase 12D and to Linux 7.3.7 in Phase 20D. The 7.2.10 preflight is `docs/research/phase-12d-linux-7.2.10-preflight.md` and that host validation is `docs/research/phase-12d-linux-7.2.10-migration.md`. The defconfigs do not pin GCC or binutils, so those stay on the Buildroot 2026.08.2 defaults: GCC 15.3.0 and binutils 2.45.1. glibc is `2.44-57-g34106fee698c83eb0af71d4d0381e66b399be746`. Kernel headers use Buildroot's `7.1.x or later` series because that release has no 7.3 series symbol. `BR2_KERNEL_HEADERS_AS_KERNEL` makes the linux-headers package follow the kernel pin. An earlier 7.3.7 kernel build installed those headers into an AArch64 sysroot whose GCC and glibc had already been built, so that tree was not a consistent userspace baseline. The `zlyme44.6` candidate of 2026-12-05 was configured with `BR2_KERNEL_HEADERS_AS_KERNEL` before GCC final. Its cross compiler was built in the previous container, and the later packages were built after the Dockerfile change. The Phase 20 plan records that split. A later image whose headers move after GCC and glibc starts from a clean output. The ARMHF defconfig keeps `BR2_KERNEL_HEADERS_7_1` and does not follow this pin. The rkbin commit itself comes from the Buildroot version. TPL and BL31 must be a matching pair. On a normal card boot only BL31 from that pair runs, because the Miyoo SPI-NAND preloader has already done DDR init. The product version is the `ZLYME_VERSION` file. The NextUI pin is `NEXTUI_VERSION` (`docs/MAINTENANCE.md`).

## Defconfigs

The Miyoo Flip configurations are device-qualified:

```text
configs/zlyme_my355_minimal_defconfig
configs/zlyme_my355_defconfig
configs/zlyme_my355_native_defconfig
configs/zlyme_my355_coexist_defconfig
```

`./build.sh` with no `--config` builds the minimal image unless `ZLYME_DEFCONFIG` is set. That is the bring-up/debug base: the kernel, Wi-Fi, SSH, audio, and Mesa Panfrost, without the frontend, the gamepad module, `zlyme-keylidmon`, or the Mali stack. `post-build.sh` checks a package only when the active config selects it. `storage.sh.example` sets `ZLYME_DEFCONFIG=zlyme_my355_defconfig`.

A product image build fails if `make-update-tar.sh` fails. `ZLYME_SKIP_OTA=1` is the only way to finish an image without an update tar, and neither defconfig sets it.

The output tree records the defconfig that configured it in `.zlyme-defconfig`. A later run reapplies the requested defconfig when that record is missing or different, when `.config` is missing, or when the defconfig file is newer than `.config`. A `menuconfig` change is not wiped when the recorded selection already matches and the defconfig file is older than `.config`.

To change configuration, edit `configs/*_defconfig` directly, then run `build.sh` again. The edited file is newer than `.config`, so `build.sh` reapplies it. Use `menuconfig` to explore a symbol and its dependencies, then copy the line into the defconfig by hand. Do not use `savedefconfig`. `build.sh` mounts the repository read-only at `/zlyme/src`, and `BR2_DEFCONFIG` points into that mount, so it cannot write the file. Buildroot's minimal output would also drop the defconfig comments.

`./build.sh --config zlyme_my355_defconfig` is the product image: frontend, emulators, PortMaster, Wine/Box64, and the other services.

`./build.sh --config zlyme_my355_native_defconfig` is the native-only development image. It is not the product image and not a GitHub Build default. A configure-only check is `./build.sh --config zlyme_my355_native_defconfig zlyme_my355_native_defconfig` with a separate `ZLYME_OUTPUT`. A clean native-only candidate uses a dedicated output tree:

```bash
ZLYME_OUTPUT=/home/ale/zlyme-native-clean-output \
./build.sh --config zlyme_my355_native_defconfig
```

That image stamps `ZLYME_DEV_VERSION` (`zlyme21-dev`) in `/usr/share/zlyme/version`. `ZLYME_VERSION` stays the product name. The archived OTA packs `post-update-dev.sh`, which does not arm the zlyme44.6 bootloader write and does not repeat the product persistent-state cleanup. Release tooling rejects `zlyme21-dev`. A disagreeing configured tree and defconfig name fails the pack. Do not treat a retained incremental target as that candidate. The existing GitHub Build workflow is manual, but it hardcodes `zlyme_my355_defconfig` and does not inspect this native squashfs. Flip acceptance remains a separate authorization.

`./build.sh --config zlyme_my355_coexist_defconfig` is the dev-only coexistence candidate for Phase 21 Flip testing. It enables `BR2_ZLYME_DEV_COEXIST_ZLYME_UI=y`, keeps both `zlyme-ui` and `nextui.elf` installed, stamps `ZLYME_DEV_VERSION` (`zlyme21-dev`), packs `post-update-dev.sh`, omits `zlyme-migrate-45` from boot/OTA, writes `/usr/share/zlyme/coexist-dev` alongside `/usr/share/zlyme/frontend`, and defaults boot to `zlyme-ui` while honoring a verified offline `/storage/.config/zlyme/dev-frontend` override (`nextui.elf` or `zlyme-ui`). Build it only in an isolated output tree:

```bash
ZLYME_OUTPUT=$PWD/output-coexist \
./build.sh --config zlyme_my355_coexist_defconfig
```

Keep shared configuration decisions synchronized deliberately. Do not blindly copy the entire full defconfig over the minimal one.

A later authorized coexistence candidate is inspected from the packed root, not from an incremental `output/target`. The checklist is: `/usr/bin/zlyme-ui`, `/usr/sbin/zlyme-config-check`, `/usr/sbin/zlyme-tar-inspect`, `/usr/sbin/zlyme-config-backup`, no automatic `zlyme-migrate-45` boot or OTA hook, native Music/Moonlight/scraper engines, and `/usr/bin/nextui.elf` for recovery. The isolated archive fixture is `scripts/tests/test_target_archive_fixture.sh`. Flip acceptance, when authorized, is: boot and image identity; native rendering and input; representative emulator launch and return; Quick Menu power, audio and brightness; idle blank, wake and held-input suppression; Wi-Fi and Bluetooth; native Tools; isolated target archive validation; recovery frontend availability.

## Build commands

Canonical entry point:

```bash
./build.sh
```

Typical operations:

```bash
./build.sh --minimal
./build.sh --config <defconfig>
./build.sh menuconfig
./build.sh linux-rebuild
./build.sh <pkg>-dirclean
./build.sh --check
./build.sh --loops
./build.sh --shell
./build.sh --clean
./build.sh --rebuild-image
```

Any other make target is passed through to Buildroot. `--clean` deletes the build tree and keeps downloads and ccache. It refuses a directory that is not named `output`. `--shell` opens a shell in the build container. `--rebuild-image` rebuilds the container. A build with no make target, and every passed-through target except `*config`, writes `output/build.log`. The file is overwritten at the start of each run.

Paths come from the environment: `ZLYME_BUILDROOT`, `ZLYME_OUTPUT`, `ZLYME_DL`, `ZLYME_CCACHE`, and `ZLYME_DEFCONFIG`. The defaults are `./buildroot`, `./output`, `./dl`, `./.ccache`, and the minimal defconfig.

`scripts/build-armhf-sysroot.sh` builds `configs/zlyme_my355_armhf_defconfig` into `output-armhf` and writes `zlyme-armhf-runtime.manifest` and `zlyme-box86.manifest`. That tree is not the Flip image. After an option change, dirclean only the affected ARMHF package and run the script again. A library that installs again replaces its private copy. Staging rejects a private ELF with a non-empty RPATH or RUNPATH. A product build that selects `zlyme-armhf-runtime` and `zlyme-box86` reads it at `/zlyme/armhf` and fails if either selected manifest is missing or does not match the tree. It does not start the ARMHF build. Each package version is its manifest hash, so changed bytes install again without coupling the Box86 artifact list to the library list. A recipe or install-script edit is the local-package fingerprint below, and that dirclean does not rebuild the ARMHF glibc. `ZLYME_FINGERPRINT_CHECK=1` records that dirclean and exits before Docker and before defconfig. A product build leaves it unset. The GitHub `Build` workflow builds that sysroot in an `armhf` job, checks the manifests, and passes the runtime tree to the image stages. A cache hit still has to pass both checks. The image job downloads one tar, extracts it, and checks it. The tar keeps the loader mode, relative symlinks, nested Mesa driver directories, and the hidden `.config` and `.zlyme-defconfig`. A loose artifact upload does not. The directory cache can still skip a glibc rebuild. The image job does not skip the check. `--clean` still refuses a directory whose name is not `output`, so it does not delete `output-armhf`; the Buildroot `clean` target can reset that derived tree when a toolchain-language option changed.

Do not run two builds against the same output tree simultaneously.

## Incremental package file lists

Buildroot 2026.08.2, commit `cd8011d7c9965e1bcfc9c18d4272943f9c333b68`, records a package's installed paths from the generic package makefile in the pinned checkout. `pkg_size_before` runs in the configure step and writes `.files-list.before`, `.files-list-staging.before`, `.files-list-images.before`, and `.files-list-host.before`. `pkg_size_after` runs when the install stamp is written. It diffs those snapshots, writes `.files-list.txt` and the three suffixed lists, then deletes the snapshots. `check-bin-arch` reads the target list.

A later `<pkg>-rebuild` does not configure again when `.stamp_configured` already exists, so the snapshots are not taken. `comm` then fails because the `.before` file is missing, and the shell redirect leaves a zero-byte list. On 2026-12-15 the lists under `output/build/zlyme-ui-local` and `output/build/zlyme-session-local` were empty after successful installs. `output/build/packages-file-list.txt` still named `zlyme-ui,./usr/bin/zlyme-ui` from an earlier accounting pass. The package target did not rebuild that aggregate. An empty list makes `check-bin-arch` inspect no ELF from that package. `scripts/reconcile-rootfs-paths.py` compares a target `packages-file-list.txt` with a squashfs path list. It does not repair a list a rebuild emptied, and this tree has no new packed rootfs from these rebuilds.

Keeping the previous `.files-list.txt` when the snapshot is missing would omit a path the package added and would keep a path it removed. That is not a valid install record. The report from November 2020 (`https://lists.buildroot.org/pipermail/buildroot/2020-November/283841.html`) and the patch proposal of 2026-11-13 (`https://lists.busybox.net/pipermail/buildroot/2026-November/816674.html`) are not applied to this pin. A correction that takes the snapshot at the start of each install belongs in a later pin change, with a regression test. It is not part of this tree. Do not hide the `comm` error, and do not write an empty snapshot by hand. Confirm an installed ELF with `readelf` or `file` on `output/target`. A package rebuild does not refresh a rootfs overlay such as `zlyme-storage` or `zlyme-audio`.

## Configured graph export

`scripts/inventory-configured.py` reads show-info from the pinned Buildroot. `scripts/export-cyclonedx.py` writes one configuration as CycloneDX 1.6 data:

```bash
python3 scripts/export-cyclonedx.py \
  --configuration product \
  --show-info product-show-info.json \
  --output product-configured.cdx.json
```

`--configuration` is `product` or `armhf`. The output path must be a different regular file from the show-info input. The document is configuration data, not a firmware SBOM. Package records are not CycloneDX software components and have no runtime scope. `direct-dependency` repeats the show-info dependency list: Buildroot's direct build, download, extract, and patch dependencies. It is not a runtime edge. `image_membership` is `not-established`. Source-archive hashes stay in `scripts/inventory-packages.py`. The scopes on the document and the exporter describe those two host-side objects, not the configured packages.

## Rootfs path reconciliation

`scripts/reconcile-rootfs-paths.py` compares one target `packages-file-list.txt` with a finished squashfs path list. The path list is text that already exists. The tool does not open a squashfs, mount an image, run Buildroot, or download sources.

```bash
python3 scripts/reconcile-rootfs-paths.py \
  --namespace target \
  --file-list packages-file-list.txt \
  --rootfs-list rootfs-paths.txt \
  --output reconciliation.json
```

`--namespace` must be `target`. A host list, a staging list, and a `.files-list-images.txt` describe other trees and are rejected. `--file-list-build` and `--rootfs-build` are opaque strings. `supplied_build_relation` records whether those strings were absent, equal, or different. Equal strings are not evidence that the files came from the same build. `build_observed` and `release_specific_claim` stay false. An optional configured inventory is joined by package name for one configuration. When the artifact strings differ, or a configured-inventory identifier differs from them, license and role text are withheld. When the identifiers are absent, a name match may repeat the inventory's license text as an unverified annotation. That text is not a license of the shipped bytes. A source-archive hash is not copied out as a shipped-file hash.

A path present in both inputs was named by Buildroot's installation diff and is present in the path list. The diff has no content hash, and later strip, overlay, post-build, and rootfs steps can change bytes, so the row is not final-byte provenance. `one-listed-name` and `several-listed-names` count distinct installation-list names. They do not assign an owner. A configured host-build role does not decide whether a path is present or reachable. A `zlyme-armhf-runtime` path does not name an upstream package. Squashfs membership is not membership in the OTA archive or the SD-card image.

## Squashfs path list

`scripts/list-squashfs-paths.py` reads one SquashFS image and writes `zlyme-rootfs-path-list/1` plus a companion `zlyme-squashfs-path-list-metadata/1` document. The operator names the `unsquashfs` binary with `--unsquashfs`. A relative path is resolved from the caller's working directory before the command runs, because the command's working directory is `/`. The command is `-strict-errors -no-xattrs -quiet -no-progress -processors 1 -dest <temporary>`. It does not pass `-ignore-errors`, `-no-exit-code`, `-follow-symlinks`, `-missing-symlinks`, or `-force`. Help text must describe those selected options. Any non-zero status, including exit 2, publishes nothing.

```bash
python3 scripts/list-squashfs-paths.py \
  --image rootfs.squashfs \
  --unsquashfs /path/to/unsquashfs \
  --output rootfs-paths.txt \
  --metadata rootfs-paths.json
```

Extraction uses a new temporary directory and removes it afterward. The tool refuses to run as root. It refuses a temporary directory inside this repository, inside the image directory, or inside a Buildroot output tree that has `images`, `build`, and `host`. The walk uses `lstat` and `readlink`. It does not follow symlinks and it does not parse `unsquashfs -lls`.

The path list records regular files (`f`) and symbolic links (`l`) only. Directories, sockets, and FIFOs are counted in the metadata and are not records. The image root is one of those directories. Character and block devices are not records either. `unsquashfs` cannot create them unless it is root, and `-strict-errors` makes that failure fatal. This tool refuses root, so an image that contains either device is not listed and the device counts are not a result from that image. The list is not an inventory of every inode type. Link targets are text, including absolute targets and dangling links.

A regular-file path or symlink record that this text cannot represent fails the run. That includes a tab, a newline, a carriage return, any other byte below 32, invalid UTF-8, an empty or unsafe path component, and a link target longer than 4096 characters. The image is left unchanged and neither output remains. The error gives the reason, the byte length, and the SHA-256 of those bytes. It does not print the bytes. An unrepresentable name on a directory or special file that is not part of a regular-file or symlink path is recorded in the metadata and does not become a record.

The metadata holds the image SHA-256 and size, the producer version, the path-list SHA-256, the counts, and `completeness` `representable-regular-files-and-symlinks`. The image digest is SHA-256 of the input file, read in 1 MiB chunks. The tool hashes the image again after extraction and refuses to publish if the bytes changed. `exhaustive_inode_inventory`, `release_specific_claim`, and `build_observed` stay false. There is no build-label argument. Extended attributes are not recorded. A consumer checks `path_list_sha256` against the path list. The tool is for a locally trusted image and a locally trusted `unsquashfs`. It is not a sandbox for a hostile image in a privileged service.

Both output paths must be new. A symlink, a directory, an existing file, the image, the other output, or another name for the same inode is rejected. The files are created with exclusive, non-following opens. The path list is created first and the metadata second. If the metadata creation fails, only a file this run created is removed. A file that was already there is left byte for byte. The optional image round trip in `scripts/tests/test_squashfs_path_list.py` runs when `ZLYME_UNSQUASHFS` and `ZLYME_MKSQUASHFS` name the two local binaries. Without those variables the round trip is skipped.

## Source fingerprints

Buildroot copies a local package's source once and does not notice a later edit. A build with no make target runs `refresh_compiled_package` in `build.sh` for each of these packages when it is enabled:

| Package | Fingerprinted paths |
| --- | --- |
| `nextui` | `package/system/nextui`, `package/system/zlyme-input/virtpad.h`, `package/system/zlyme-input/ff_gain.c`, `package/system/zlyme-input/ff_gain.h`, `package/system/zlyme-systems/rom-dirs.txt`, `package/system/zlyme-systems/rom-exts.txt`, `package/system/zlyme-systems/emu-alts.txt`, `package/system/zlyme-systems/emu-defaults.txt`, `package/system/zlyme-hdmi` |
| `minui-list` | `package/system/minui-list`, `package/system/nextui/nextui.mk` |
| `minui-presenter` | `package/system/minui-presenter`, `package/system/minui-list`, `package/system/nextui/nextui.mk` |
| `zcrapegoat` | `package/system/zcrapegoat` |
| `zlyme-keylidmon` | `package/system/zlyme-keylidmon`, `package/system/zlyme-input/virtpad.h`, `package/system/nextui/nextui.mk` |
| `openbor` | `package/emulators/openbor` |
| `ppsspp` | `package/emulators/ppsspp` |
| `zlyme-input` | `package/system/zlyme-input` |
| `zlyme-systems` | `package/system/zlyme-systems` |
| `zlyme-emu-paks` | `package/system/zlyme-emu-paks` |
| `zlyme-jackd` | `package/system/zlyme-jackd` |
| `miyoo-flip-gamepad` | `package/drivers/miyoo-flip-gamepad` |
| `rk3568-dmc` | `package/drivers/rk3568-dmc` |
| `rtl8733bu-power` | `package/drivers/rtl8733bu-power` |
| `gpudriver` | `package/system/gpudriver` |
| `pico8` | `package/emulators/pico8` |
| `rtl8723fu-firmware` | `package/drivers/rtl8723fu-firmware` |
| `zlyme-preloader` | `package/system/zlyme-preloader` |
| `zlyme-usb-transfer` | `package/system/zlyme-usb-transfer` |
| `zlyme-initramfs` | `package/boot/zlyme-initramfs` |
| `vtree` | `package/system/vtree` |
| `zlyme-armhf-runtime` | `package/system/zlyme-armhf-runtime` |
| `zlyme-armhf-probe` | `package/system/zlyme-armhf-probe` |
| `zlyme-box86` | `package/system/zlyme-box86` |
| `zlyme-hdmi` | `package/system/zlyme-hdmi` |
| `zlyme-session` | `package/system/zlyme-session`, `package/system/zlyme-input/virtpad.h`, `package/system/nextui/zlyme/github-release.py`, `package/system/nextui/zlyme/zlyme-game-cleanup.sh`, `package/system/nextui/paks/Tools` |
| `zlyme-ui` | `package/system/zlyme-ui`, `package/system/rmlui/rmlui.mk`, `package/system/rmlui/rmlui.hash`, `package/system/rmlui/Config.in` |
| `zlyme-config` | `package/system/zlyme-config` |
| `zlyme-migrate-45` | `package/system/zlyme-migrate-45` |

When the hash of a package's listed paths changes, `build.sh` runs that package's `-dirclean` before the image build. The downloaded NextUI tree is not fingerprinted. Package-only targets do not run this refresh. A missing fingerprint file also dircleans that package once, so the first image build after the entry is added installs the current files.

Every package with `SITE_METHOD = local` is in this table. A local package that must stay out of it is named in `scripts/tests/fingerprint-exceptions.txt` with a rationale. There are no such exceptions. `<pkg>-reinstall` copies the source again but can keep a previously compiled binary.

Other files that a downloaded package installs from its own package directory are not fingerprinted, such as the InputPlumber YAML and init script or the PortMaster wrappers. `<pkg>-reinstall` copies them again. `zlyme-initramfs` is fingerprinted because `splash.rgb565`, `progress.rgb565`, `splash.anim`, and `progress.anim` live in that package directory and the install copies them into the initramfs directory, `/usr/share/zlyme`, and `output/images`. `board/my355/board.mk` makes `$(LINUX_DIR)/.stamp_built` depend on the initramfs install stamp. After the dirclean, the image build recreates that stamp, rebuilds the kernel so `Image` embeds the new stills, and packs `Image.gz`, the rootfs copies, and the update archive from those outputs. It does not dirclean the toolchain or the kernel sources. Linux rebuilds `initramfs_data.cpio` when an included file is newer than the cpio. `vtree` is fingerprinted at the recipe directory so an install-command change, including `lang/`, is picked up. The downloaded VTree tree is not hashed. `zlyme-ui` fingerprints its package directory and the RmlUi recipe files that choose the downloaded commit. It does not hash that extracted tree or `output/build`.

PortMaster's Buildroot package installs `PortMaster.zip` and the Zlyme integration files. It does not unpack a live tree into the rootfs. The pin is `PORTMASTER_VERSION` in `package/system/portmaster/portmaster.mk`, with the zip hash in `portmaster.hash`. The current pin is the upstream stable release `2026.06.23-0015`. Do not point the package at GitHub `latest`. A newer tag whose release text says beta or alpha is not the stable channel. Review a newer stable release when one is published. A compatibility fix from a beta or alpha tag needs a named benefit and a named regression risk, and it does not move the pin by itself. `zlyme-portmaster-prepare` unpacks the seed on the selected library at first use. `portmaster-theora-compat` is libtheora 1.1.1's decoder, installed under `/usr/lib/compat` for PortMaster. It does not replace the system libtheora. `portmaster-rocknix-compat` installs the pinned allowlist in that directory and does not install the archive's SDL2 objects.

Some inputs sit outside every package fingerprint and are reapplied on every image build: `ZLYME_VERSION`, the `board/my355/*.sh` scripts, and `board/my355/fsoverlay`. Buildroot's `target-finalize` copies the overlay and reruns post-build on every build. The overlay copy does not delete. A file removed from `board/my355/fsoverlay` stays in `output/target` until `post-build.sh` removes it explicitly or the output tree is rebuilt.

The my355 post-image hook extracts the application input path from the newly
packed squashfs and compares scripts, configuration seeds, and the controller
database with source. It also rejects a hotkey or keylidmon binary with the
old physical-controller identity. A successful package build or a populated
`output/target` alone does not establish the contents of an OTA.

## Build output and caches

Keep:
- Buildroot source;
- output tree;
- download cache;
- compiler cache

as separate paths.

For machine-local paths, copy `storage.sh.example` to `storage.sh` (gitignored) and run that instead of `build.sh`. It must not contain repository-wide assumptions.

## Reproducibility

For packages:

- pin versions;
- prefer immutable commits/tags;
- declare dependencies;
- declare license and license files;
- provide hashes where Buildroot can verify them;
- avoid network access from build/install steps.

Most downloaded packages, including the emulators and libretro cores, have no `.hash` file. Add one when changing a package's version.

Do not silently upgrade dependencies.

## Package sourcing policy

The package's own upstream is the version authority. KNULLI and ROCKNIX are packaging references, not the source of truth. Compare version, dependencies, options, patches, and license before adopting anything. `docs/UPSTREAMS.md` and `docs/MAINTENANCE.md` own that procedure.

Hardware facts do not come from KNULLI merely because it has a similar SoC. For Miyoo Flip hardware the device wiki comes first. Current ROCKNIX is comparison evidence, and the archived Zetarancio/distribution fork is historical evidence. `docs/UPSTREAMS.md` owns that authority model.

## Image date

`build.sh` sets `ZLYME_IMAGE_DATE` once, at the start of a real build, to UTC `YYYY-MM-DD` when the variable is unset. The displayed OS string and the OTA stamp both come from that value. The NextUI package date in `/usr/share/nextui/build-date.txt` is package metadata and is not the OS date. An explicit override must round-trip through `board/my355/image-date.sh` as a real calendar date. `ZLYME_VERSION` stays the product name, such as `zlyme44`, with no date attached. A native-only development image stamps `ZLYME_DEV_VERSION` instead.

## Release artifacts

A local `./build.sh` writes a full OTA only. It does not write `release-manifest.json` or a delta. A local OTA is not a release artifact. The release and delta policy and the accepted runtime SHA are in `docs/MAINTENANCE.md`.

The GitHub `Build` workflow is manual. A dispatch builds the product image and uploads the stage artifacts. It publishes a GitHub release only when `publish_release` is true. That input defaults to false, so a normal dispatch is a candidate build and does not change `/releases/latest`. A clean build candidate is not hardware acceptance. Publication is an explicit action. With `publish_release` true, the release job writes `release-manifest.json` and any deltas, checks the OTA, card image, preloader helpers, manifest, and release notes, then publishes a stable release (`prerelease: false`, `make_latest: true`). A failed check does not publish. Only that explicitly published, validated release is the public stable/latest release.

The product image is three jobs, `stage-a`, `stage-b`, and `stage-c`. Each one compiles for at most 310 minutes, then saves `.ccache`, because the runner kills the job at 360 minutes. A stage whose compile window closes exits 0 and does not count as an image, even if some files were already written. The next stage runs only when the previous stage succeeded and did not already have an image. A compiler or configure failure still fails that stage. A stage that exits 0 without the OTA, `zlyme.img`, their checksums, and the preloader helper images also fails. `scripts/ci/require-product-image.sh` runs after the last stage and fails the workflow unless one stage reported an image. The release job requires that result. `publish_release` false has the same image requirement. A green workflow is not an image. The stage uploads the OTA and preloader helpers separately from the card image, retries each failed transfer once on the same runner, and reports `have_image=true` only after both uploads return finalized artifact IDs. The OTA upload uses no additional ZIP compression; the card image retains the default compression. Build-log delivery is diagnostic. The terminal check accepts only a successful stage with delivered artifacts, and the release downloads exactly that stage's two artifact IDs, not a wildcard over previous attempts. The downloaded set and the existing release checks must pass before publication.

Each stage starts an empty Buildroot output directory. The restored `.ccache` can replay a compiler invocation. It does not keep `output/build`, so Buildroot configures, links, and installs those packages again. A warm compiler cache is not a resumed build.

Run `44429282687` showed why a 1.5G cap does not carry that replay. The pack step ran `ccache -M 1.5G -c`, and that limit is stored in the cache directory, so the next restore kept it. The cache was 99.95–99.98% full. The printed hit rates, 72.20%, 70.16%, and 68.85%, were the counters stored in the cache, not the calls added by that stage. Stage B added 9,101 hits and 59,625 misses. Stage C added 9,750 hits and 41,957 misses. Packages that took at least five seconds in stage A took more than 80% of that time again in stage B. The historical detail is in [docs/phases/phase-18.md](phases/phase-18.md).

The primary store is the GitHub Actions cache. Its included allowance is 10 GB for the repository, separate from the 2 GiB limit on one release file. After the cache is restored, and before compilation, the stage sets the cache maximum to `8GiB` with `ccache -M` and without cleanup. `8GiB` is 8,589,934,592 bytes. One cache of that size plus the ARMHF caches fits in 10 GB. A second 8GiB product cache does not. GitHub then deletes caches from the oldest access to the newest, so the cache just saved is the one the next stage restores through `ccache-my355-<run id>-`. The cross-run prefix remains `ccache-my355-`. The ARMHF keys are unchanged. 8GiB is not a measured optimum. One production build finishing in one stage does not show that every later build will.

Run `44857224770` is that production build. Stage A restored `ccache-my355-44429282687-c`, raised the limit, and finished the image in 16,179 seconds with status 0. Stages B and C did not run. Host `ccache -p` and the container's `ccache -p` both named `ccache.conf` and showed `max_size = 8.0 GiB`. The config file itself says `max_size = 8GiB`. The raw `ccache -s` unit is GiB: 1.4 GiB of 8.0 GiB restored, and 2.3 GiB of 8.0 GiB at the end. After the counters were zeroed, the stage recorded 46,641 direct hits, 4,843 preprocessed hits, 38,502 misses, 89,986 cacheable calls, 30,190 uncacheable calls, and a 57.21% hit rate. The end-of-stage text has no Cleanups line. The restored text, before the reset, had 11,341. The saved Actions cache is `ccache-my355-44857224770-a`, 2,110,432,806 bytes.

The `ccache` release asset in the cache repository is only a fallback seed for a run that finds no Actions cache. The stage packs it only when the directory and the zstd archive are both under 2 GiB. A larger cache skips that upload and leaves the existing asset in place. It does not prune the Actions cache to produce the archive. On run `44857224770`, ccache reported 2.3 GiB of an 8.0 GiB maximum. The zstd line `2.07 GiB => 1.95 GiB` is the tar it compressed and the archive it wrote. It is not a `du -sb` reading of `.ccache`, and that apparent size was not printed. The archive was under 2 GiB, so the upload ran and replaced the previous `ccache-my355.tar.zst`. The saved Actions cache archive was 2,110,432,806 bytes. The build container reads the same cache directory: Debian `ccache` through `CCACHE_DIR`, and Buildroot's host ccache through `BR_CACHE_DIR`. Both honor `ccache.conf` in that directory. The stage log records the maximum, the size, hits, misses, and the longest timestamped build steps. End-of-stage counters are reset at the start of the stage and do not include the restored lifetime totals. Resetting counters does not delete cached objects. A missing Cleanups line is not a count of zero.

`ZLYME_IMAGE_DATE` is part of the OS metadata inside the squashfs. Two builds of the same source on different dates therefore produce different root hashes. The `zlyme44` hardware candidate was built on 2026-10-03 and the clean release on 2026-10-04, from the same SHA. Byte-identical roots across build dates are not the reproducibility requirement. The release gate is a clean build that succeeds from the accepted source SHA under this date contract. A delta applies only to the exact root SHA-256 its manifest names. A device still running a local build gets the full OTA, and the version string never selects a delta.

## Build container

The `Docker image` workflow publishes `ghcr.io/<owner>/zlyme-build:latest`. GHCR requires a lowercase repository name, so that workflow lowercases `GITHUB_REPOSITORY_OWNER` before building the image path. For this repository the published tag is `ghcr.io/zetarancio/zlyme-build:latest`. Login uses `github.actor`. The workflow runs when `Dockerfile` or `.github/workflows/docker-image.yml` changes. A new publication under that tag does not change the image a firmware Build uses.

A hosted Build pulls the digest in `scripts/ci/build-container.digest` through `scripts/ci/pull-approved-build-container.sh`. The image reference is `ghcr.io/<owner>/zlyme-build@<digest>`, and the script tags it `zlyme-build`. A pull failure ends the ARMHF job or the product stage. The reference is the digest, and the job stops there. The digest file is also an input of both ARMHF export cache keys, with `Dockerfile` and `board/my355/patches/sdl2`. A changed digest misses that export cache. The ARMHF compiler cache and the product ccache keys stay separate.

`build.sh` and the Docker image workflow both take the Dockerfile digest as the first field of `sha256sum` on `Dockerfile`. The workflow sets the image label `zlyme.dockerfile` to that digest and checks the label before the push. The label identifies the Dockerfile text. It does not identify every package installed into the image. `build.sh` reuses a local image when its label equals the Dockerfile digest in the tree. A missing label or a different digest makes `build.sh` build the container from that Dockerfile and set the same label. Hosted Builds call `scripts/ci/pull-approved-build-container.sh` instead of that local fallback.

Advancing `scripts/ci/build-container.digest` is a reviewed change. Build and publish the candidate container, verify its registry digest and `zlyme.dockerfile` label, and verify the required build tools. Update the digest file in a pull request and validate that pull request. Run one separately authorized candidate firmware Build with `publish_release` false. Merge only after that Build is accepted. The new digest misses the ARMHF export cache. The Docker publication workflow does not write the digest file.

The 2026-12-09 nonpublishing product Build validated the replacement container in PR #59, including the rebuilt ARMHF runtime and stage B image. Its evidence is in the [Phase 20 candidate record](research/phase-20-plan.md#hosted-product-candidate-2026-12-09). A candidate artifact can expire before hardware testing; download and retain the image, OTA and their checksum files before the run's artifact expiry. Do not treat the ZIP digest as the checksum of its individual payloads.

## Package layout

Top-level package categories:

```text
package/
├── boot/
├── drivers/
├── emulators/
└── system/
```

Do not reorganize hundreds of packages just to prepare for hypothetical devices.

Device-specific packages may stay where they are, but should declare their device dependency when that prevents accidental use on a future board.

## Global vs board make logic

`external.mk` should contain only:

- package include/discovery;
- selected-board dispatch;
- genuinely global Buildroot workarounds.

Miyoo Flip U-Boot/Linux hooks live in:

```text
board/my355/board.mk
```

`external.mk` includes it only when `BR2_ZLYME_DEVICE_MY355=y`.

## Compiler policy

Both defconfigs build userspace at `-O3` (`BR2_OPTIMIZE_3=y`) with `BR2_TARGET_OPTIMIZATION="-pipe -fsigned-char -mcpu=cortex-a55+crc+crypto+fp+simd+rcpc"`. The kernel keeps its own `-O2`.

These packages are pinned back to `-O2` in their own `.mk` with `$(filter-out -O3,…) -O2`:

- `package/emulators/libretro-genesisplusgx/libretro-genesisplusgx.mk`;
- `package/emulators/libretro-dosbox-pure/libretro-dosbox-pure.mk`.

A new pin goes in the package `.mk` with a comment that says why.

Do not change global optimization policy as cleanup.

Performance flags must be treated as behavior, not formatting.

When changing flags:
- benchmark;
- test representative emulators;
- check binary compatibility;
- document exceptions.

## Kernel and U-Boot

Board kernel/U-Boot content belongs under the board tree.

For my355:

```text
board/my355/linux/
board/my355/uboot/
```

Keep patch ordering explicit.

Do not move board-specific kernel/U-Boot mutation back into global code after it has been isolated.

When reconfiguring the kernel, remember that out-of-tree modules may require rebuild/dirclean if the module ABI changes.

The my355 fragment is the override. A symbol can stay `=y` in `linux.config` and still be off in the generated `.config`. `board/my355/board.mk` checks both the required `=y` lines and three symbols that must stay unset after `olddefconfig`: `CONFIG_MMC_TEST`, `CONFIG_SND_TEST_COMPONENT`, and `CONFIG_SND_AUDIO_GRAPH_CARD2_CUSTOM_SAMPLE`. The first is the MMC debugfs card test. The other two are ASoC samples for `test-cpu`, `test-codec`, and `audio-graph-card2-custom-sample`, which the Flip DTS does not contain. On the host rebuild, uncompressed `Image` went from 25909256 bytes to 25843720 and `Image.gz` from 12096085 to 12080450. The squashfs stayed 672518144 bytes and `zlyme.img` stayed 1409306624. The 272 module files stayed 19640992 bytes. That is a host size measurement. It is not a boot-time result.

A change that touches only the board DTS, and does not change kernel source, kernel config, modules, or the root filesystem, does not need a full image or a new OTA for the experiment. The boot volume is `/dev/mmcblk0p2`, the primary card's FAT, and its label is `ZLYMEBOOT`. Initramfs mounts that node read-only at `/boot` after the label matches. `S12bootfs` checks the same identity and keeps the volume read-only. `zlyme-boot-write` refuses a different source. Extlinux loads `FDT /rk3566-miyoo-flip.dtb` from that volume, so the live file is `/boot/rk3566-miyoo-flip.dtb`. Every runtime write to `/boot` goes through `zlyme-boot-write`, which remounts it read-write for one command and then back to read-only.

1. Rebuild only that DTB in the existing Buildroot kernel tree.
2. Decompile it and confirm the intended property change, and that nothing outside the intended node moved.
3. Copy it to `/tmp` on the Flip.
4. Through `zlyme-boot-write`, keep the previous file as `/boot/rk3566-miyoo-flip.dtb.bak` and copy the new one over `/boot/rk3566-miyoo-flip.dtb`.
5. Compare SHA-256 of the built file and `/boot/rk3566-miyoo-flip.dtb`.
6. Reboot.
7. Test.

```sh
./build.sh --config zlyme_my355_defconfig linux-rebuild
sha256sum output/images/rk3566-miyoo-flip.dtb
scp output/images/rk3566-miyoo-flip.dtb root@<flip-ip>:/tmp/rk3566-miyoo-flip.dtb
ssh root@<flip-ip> 'zlyme-boot-write sh -c "cp -a /boot/rk3566-miyoo-flip.dtb /boot/rk3566-miyoo-flip.dtb.bak && cp -a /tmp/rk3566-miyoo-flip.dtb /boot/rk3566-miyoo-flip.dtb" && sha256sum /boot/rk3566-miyoo-flip.dtb && reboot'
```

To undo the experiment, copy the `.bak` file back the same way.

`linux-rebuild` is the supported entry that recompiles this DTB in the existing tree and installs it to `output/images/`. It can also relink `Image`. If `Image` was not part of the experiment, do not copy it. A release still ships a full image. The DTB-only copy is an experiment, not a release.

## Image safety

Image-generation code may manipulate image files and loop devices.

Never infer that a path is safe merely because it is non-empty.

Validate destructive paths.

Do not write host `/dev/sd*`, `/dev/mmcblk*`, `/dev/nvme*`, or similar raw devices from normal build code.

Preserve the existing build safety checks.

## Shell

Target scripts should be POSIX `sh` unless Bash is necessary.

Host scripts may use Bash and should normally use:

```bash
set -euo pipefail
```

Avoid:
- `eval`;
- unquoted paths;
- arbitrary sleeps for readiness;
- backgrounding dependent work;
- silently ignoring critical failures.

## Hardware services

Prefer small daemons or scripts with narrow responsibilities.

Interface pattern:

```text
frontend / PAK / generic service
        |
        v
zlyme-* semantic command
        |
        v
board-specific sysfs / ALSA / PulseAudio / GPIO / DRM implementation
```

Keep hardware details on the bottom side of that boundary.

`zlyme-usb-transfer` is the MTP command. The lower USB-C controller name is `ZLYME_USB_GADGET_UDC` in the board `device.conf` (`fcc00000.usb` on my355). The product defconfig selects Buildroot's `umtprd` 1.8.1. fstab does not mount configfs. The helper mounts it when a transfer starts, and only if that path is not already some other filesystem. Shares are the mounted roots `/storage`, `/mnt/sd2`, and `/mnt/media/<name>` when the filesystem is kernel exFAT, VFAT, or ext4. The responder runs inside the mount namespace built by `/usr/sbin/zlyme-usb-enter` (`package/system/zlyme-usb-transfer/zlyme-usb-enter.c`). The helper and the Tools PAK are exercised by `scripts/tests/test_usb_transfer.sh`, which substitutes configfs, the UDC class, the mount table, and the responder. `scripts/tests/test_usb_link.sh` substitutes the PHY extcon and `soft_connect` file and does not open a host UDC. `scripts/tests/usb_transfer_confined.sh` runs that jail in a user namespace and checks symlink, sibling, and nested-mount confinement. Those tests leave the host USB controllers untouched and run without a loop-mounted ext4 image. On the host product rebuild that added MTP, `Image` stayed 25843720 bytes and `Image.gz` stayed 12080450. The squashfs file went from 672518144 bytes to 672563200, and the OTA file from 735191040 bytes to 735232000. `zlyme.img` stayed 1409306624. The 272 modules stayed 19640992 bytes. The hardening rebuild kept those file sizes. The packed helper and Tools PAK changed. The ext4 jail rebuild kept `Image`, `Image.gz`, `zlyme.img`, and the 272 modules at those sizes. The squashfs file went from 672563200 bytes to 672571392, and the OTA file from 735232000 bytes to 735242240. That is a host size measurement. It is not a USB enumeration result.

## Boot-time development

Optimize for first frontend frame, not for every service becoming ready.

Classify work as:
- required before frontend;
- safe after first frame;
- on demand.

Do not add optional work to `rcS` without a demonstrated dependency.

## Host UI rendering

The interactive workstation preview is retired. Automated host rendering stays. `scripts/dev/build-zlyme-ui-host.sh` builds the native shell from the same pinned RmlUi source and C++ sources as `scripts/tests/test_zlyme_ui_host.sh`. The host-test binary defines `ZLYME_UI_HOST_TEST`. The product recipe does not.

Prerequisites are host SDL 3, SDL3_image, FreeType, GLib, cmake, a C++17 compiler, Python 3, and the pinned RmlUi tree under `output/build`. The persistent RmlUi build lives in `.cache/zlyme-ui-host`, which Git ignores. `scripts/dev/zlyme-ui-host-libs.sh` finds the `sdl3-image` pkg-config module, including a private `$HOME/.local/zlyme-sdl3-image-*` prefix, and checks that `libSDL3_image.so.0` is an x86-64 library. The host binary records that directory as RUNPATH. A missing SONAME, module, or directory is reported before the host binary starts.

`scripts/tests/test_zlyme_ui_host.sh` drives the compiled frontend with `ZLYME_UI_SCRIPT` and writes PNG screenshots. `scripts/tests/test_zlyme_ui_settings_tree.sh` walks every Settings page and checks row order, choices and Back focus. `ZLYME_UI_TREE_OUT=<dir>` keeps its captures, and `ZLYME_UI_TREE_APPEARANCE=<file>` renders them with another font, weight or palette. `scripts/dev/contact-sheet.py <dir> <prefix>` tiles a capture directory. `scripts/dev/capture-zlyme-ui-review.sh` writes a review archive from that same host-test binary, but its Settings and Controllers tours predate the current page order. `scripts/dev/capture-zlyme-ui-review-supplement.sh` adds later missing workflow frames without overwriting an earlier archive. `scripts/dev/capture-zlyme-ui-review-corrective.sh` writes a focused corrective archive with semantic waits. `scripts/dev/capture-zlyme-ui-review-focused.sh` writes the later focused correction archive and does not overwrite an earlier archive. The isolated archive fixture does not set `ZLYME_RESTORE_ALLOW_LIVE`. `zlyme-config-check` compiles from the Appearance persistence sources and does not need RmlUi, SDL3, or `.cache/zlyme-ui-host`. `ZLYME_UI_RENDER_DRIVER=opengl` selects the accelerated renderer. `software` selects the software renderer. Production rendering policy is unchanged. Dummy commands refuse device writes and are not Miyoo Flip acceptance. Contact sheets need Python Pillow.

## Validation

Before committing a Buildroot/package change, run the narrowest relevant validation.

Recommended gates:

```text
Buildroot external package/style checks
ShellCheck
affected package build
kernel/U-Boot final config assertions
full image build when relevant
real-device test when hardware behavior changed
```

Host-side tests live in `scripts/tests/`. Run one directly, for example `sh scripts/tests/test_delta_stage.sh` or `python3 scripts/tests/test_doc_links.py`. The image build also asserts on its own: `build.sh` fails when a defconfig `=y` line does not survive kconfig, `post-build.sh` checks the radio and gamepad modules and the NextUI platform, and `assert-input-rootfs.sh` checks the packed squashfs.

Host radio lifecycle tests must not change the development machine's real radios, network, Bluetooth store, or module state. A temporary directory and a modified `PATH` are not enough: production helpers call absolute paths, `rfkill`, sysfs, module tools, and the system bus. `scripts/tests/zlyme-radio-test-env.sh` runs those tests in the already installed unprivileged `bwrap` binary. The wrapper builds a minimal synthetic root. It does not bind the host root filesystem or the host executable trees under `/usr`, `/bin`, `/sbin`, `/opt`, or their aliases. It copies only the required test tools, binds the required dynamic loader and runtime libraries, and mounts the repository read-only. Writable state stays in an isolated temporary directory. The sandbox has a private network namespace, an empty capability bounding set, a synthetic `/dev`, empty `/sys` and `/run`, and no host D-Bus, home directory, or radio store. Production radio command paths are fail-closed sentinels. Session-bus and home-credential checks use the current uid, `XDG_RUNTIME_DIR`, `HOME`, and `/home/*` or `/root` credential directories. They do not hardcode one workstation uid or home path. An environment marker alone is not that boundary. A missing wrapper, a missing `bwrap`, a missing library, or a missing fixture fails closed. There is no host fallback.

These tests require that isolated environment because they call a production radio helper that can enable, disable, scan, connect, change country, start or stop an init script, or otherwise reach host radio tools: `scripts/tests/test_zlyme_radio_lifecycle.sh`, `scripts/tests/test_bluetooth_status_states.sh`, `scripts/tests/test_zlyme_bluetooth_scan.sh`, `scripts/tests/test_net_services.sh`, `scripts/tests/test_zlyme_wifi_connect.sh`, `scripts/tests/test_wifi_country.sh`, `scripts/tests/test_wifi_scan_states.sh`, `scripts/tests/test_zlyme_wifi_reconnect.sh`, `scripts/tests/test_zlyme_wifi_forget.sh`, and `scripts/tests/test_zlyme_bluetooth_forget.sh`. Those scripts source `scripts/tests/zlyme-radio-require-isolation.sh` and re-exec through the wrapper. `scripts/tests/test_zlyme_ui_host.sh` keeps the rest of the UI suite on the host and does not call production `zlyme-wifi reconnect`. `scripts/tests/test_zlyme_bluetooth_settings_cancel.sh` compiles with the host toolchain, then re-executes through the wrapper. The wrapper copies only the compiled fixture and its runtime libraries. The sandbox does not receive the host compiler.

`scripts/tests/test_zlyme_radio_status.sh` stays a GitHub Validation test. It calls only `zlyme-wifi link` and `zlyme-bluetooth status` against fixture sysfs or hci paths and mock `wpa_cli` or `dbus-send` helpers. Those verbs read association or adapter state. They do not enable, disable, scan, or change a radio. Tests that only grep radio source, or that call a mock helper on `PATH`, do not need the isolation guard.

Host radio tests that need BusyBox ash, `timeout`, `flock`, or `setsid` use a BusyBox 1.38 fixture. The fixture path is `ZLYME_TEST_BUSYBOX`, or `/tmp/zlyme-bb-host/busybox` when that variable is unset. A missing fixture fails closed. Workstation-specific fixture hashes stay in the active phase plan. The fixture is a multicall binary and still contains radio and module applets. Isolation does not depend on hiding those applets. The product BusyBox configuration is not changed for host test isolation. `scripts/tests/test_zlyme_radio_isolation.sh` inspects namespaces, mounts, capabilities, devices, sockets, environment, descriptors, and path substitution. It does not write under `/sys`, block a radio, load a module, or change host networking. Do not run a radio mutation test on the host outside that environment. Do not use the Miyoo Flip as a substitute fixture.

Do not claim hardware validation based on compilation.

### Test organization

[Engineering principles](ENGINEERING_PRINCIPLES.md#26-validate-contracts-not-just-compilation) decide what a test is for. These are the working rules:

- Name a new suite after its subsystem and contract, for example `test_zlyme_reset.sh`. Do not name it after a phase. Extend the suite that owns the contract before adding one.
- A suite is one kind: unit, component, integration, packed image, security or hardware. A packed-image check reads the squashfs, not `output/target`.
- A host suite uses its own temporary directory, removes it on exit, and does not read `/storage`, a real account or a public server. A loopback server is allowed.
- A suite that can reach a radio runs in the isolated environment above.
- A test of a destructive command uses a mock command or a scratch file. It never takes a real device path.
- A hardware script lives in `scripts/device/`. It needs `ZLYME_HARDWARE_ACCEPT=1` and the expected root hash, and it stops when either is wrong.
- A missing tool or fixture fails the suite or prints what did not run. It does not print the success line for that part.
- A behavior change and its test are in one commit. Delete an assertion only when its behavior was retired or a named test still fails for the same reason, and say which in the commit.
- A wait has an observable condition and a bound. A fixed delay is only for proving that something did not happen.

Existing suites move to this arrangement after NextUI is removed. The [Phase 21 plan](research/phase-21-plan.md#test-grouping-for-gate-3) has the inventory and the order.

An AI-assisted search for a defect follows `docs/AUDITING.md`. The gates above are the ordinary pre-commit checks.

## Hardware payload transfer

Do not transfer OTAs, images, runtime archives, libraries, emulator binaries, large logs, or other bulk payloads to or from the Miyoo Flip over Wi-Fi, SSH, SCP, or rsync. Mount the card on the development host and copy there. SSH over Wi-Fi is for commands, inspection, and small text diagnostics. If the required card is not mounted, stop and say which card and path are needed. Do not fall back to a network copy. PortMaster may still download its catalogue and runtimes when someone uses it on the device.

## Documentation workflow

Use:
- `ARCHITECTURE.md` for stable system design;
- `DEVICE_PORTING.md` for extension contracts;
- `OPERATIONS.md` for durable live-device/recovery facts;
- `UPSTREAMS.md` for source selection and provenance;
- `MAINTENANCE.md` for the maintainer index and release policy;
- `ROADMAP.md` for which phase is active. Phase outcomes are `docs/phases/`. The roadmap text through 2026-11-17 is `docs/archive/roadmap-2026-11-17.md`;
- `LOGBOOK.md` for chronological engineering history;
- `research/` for alternatives and experiments;
- ADRs in `docs/decisions/` for major choices that future maintainers might otherwise "simplify" away. Diagnostic logging ownership is `docs/decisions/0012-diagnostic-logging.md`;
- `USER_GUIDE.md` for detailed end-user operation;
- `../CHANGELOG.md` for user-visible changes per release;
- `WRITING.md` for how all of the above is written. It owns the README and changelog rules.
- `AUDITING.md` for an AI-assisted defect investigation. The ordinary pre-commit review stays in `../AGENTS.md`.

Research records alternatives.

Architecture records decisions.

Operations records procedures and known physical-device behavior.

Logbook records history.

## Agent environments

Cursor and OpenCode V2 both follow `AGENTS.md`. This repository does not pin a model, and it does not require either environment. Personal model, provider, and GPU settings stay outside the tree.

Cursor loads `.cursor/rules/` with this repository. Its post-change reviewer is the `zlyme-code-reviewer` subagent in `.cursor/agents/zlyme-code-reviewer.md`. Invoke that subagent from a fresh context. Pass the baseline SHA, the worktree state, and the scope. Do not pass a verdict, a rationale, a suggested fix, or an earlier reviewer's conclusion.

OpenCode V2 loads the root `AGENTS.md`. It does not read `CLAUDE.md`. Its reviewer is `.opencode/agents/zlyme-code-reviewer.md`, agent id `zlyme-code-reviewer`, `mode: subagent`. The file does not set `model`, so the reviewer uses the model selected for that session. A personal agent named `reviewer` is a different agent and does not merge with this one.

Start a new OpenCode session and run the reviewer directly:

```text
opencode run --agent zlyme-code-reviewer
```

The message carries the baseline SHA, the worktree state, and the scope, and nothing else about the author's conclusion. A primary session can launch the same subagent. That launch is a fresh reviewer context only when the launch prompt does not already contain the conclusion. The same model in a new context is a separate context, not a second model.

OpenCode permissions are an ordered list. The last matching rule wins. Agent rules are appended after global rules. `opencode debug agents` prints the effective list for `zlyme-code-reviewer`. The project reviewer denies edits, writes, patches, network research, SSH, and directories outside the project, and it allows `read`, `glob`, `grep`, and a short list of read-only git commands. Run each git command by itself. A joined command is checked as every part, and one denied part rejects the line. A sentence in the prompt does not enforce those limits. Inspect the effective rules.

`opencode debug config` lists the configuration sources that were loaded. This repository does not add a global allow. An action whose effective rule is `ask` waits for an explicit decision. Commit, push, and any change to the tree still require a task that authorizes that change. The reviewer does not commit or push.

A read-only investigation, including the post-change review and the discovery stage in `docs/AUDITING.md`, does not edit the tree. Implementation is a separate authorized change. Remediation starts only when a fix is authorized.

`opencode session export <session-id>` writes the session JSON, including the tool calls and their results. Add `--sanitize` before sharing it. The useful record is the baseline, the scope, the commands that actually ran, and the output those commands returned. A prose summary without that record is not verification.

A larger context window or a different model does not supply a missing diff, a test that was not run, or a device observation that was not made. `docs/AUDITING.md` keeps those claims apart.
