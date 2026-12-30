# Zlyme architecture

## 1. Scope

Zlyme is a Buildroot-based gaming appliance operating system.

The only supported device is the Miyoo Flip, identified inside the project as `my355`, using Rockchip RK3566 / Cortex-A55 hardware.

The repository is structured so other hardware can be added later, but code must not pretend that other devices are already supported.

The portability rule is:

> isolate Miyoo Flip implementation details; do not invent generic hardware implementations.

This document describes the current design and who owns each subsystem. Operator procedures are in `docs/OPERATIONS.md`. Build commands are in `docs/DEVELOPMENT.md`. Release, patch, and upstream-intake policy is in `docs/MAINTENANCE.md`. `docs/ROADMAP.md` is the current sequence. `docs/phases/`, `docs/archive/`, and `docs/LOGBOOK.md` record history. None of them is the current design.

## 2. Major layers

```text
Buildroot 2026.08.2
  +
Zlyme BR2_EXTERNAL
  |
  +-- configs/                  product configuration
  +-- package/                  reusable software packages
  +-- board/my355/              Miyoo Flip implementation
  +-- scripts/                  host/developer tools
  |
  v
BootROM / Miyoo SPI-NAND preloader
  v
BL31 + U-Boot (u-boot.itb)
  v
Linux
  v
embedded initramfs
  v
read-only Zlyme squashfs
  v
BusyBox init
  v
NextUI
  v
PAK / RetroArch / standalone / PortMaster application
```

## 3. Buildroot boundary

Zlyme is a `BR2_EXTERNAL` tree named `ZLYME` (`external.desc`).

Upstream Buildroot is not modified. `build.sh` clones the Buildroot tag named in `board/my355/buildroot-pins/selection` and can apply the optional patch named there. The selected tag is `2026.08.2`. The build runs inside the `zlyme-build` Docker image built from `Dockerfile`. Zlyme adds packages through `Config.in` and `external.mk`, target configurations through `configs/`, and board integration through `board/`.

`Config.in` offers one device choice, `BR2_ZLYME_DEVICE_MY355`. That choice sets `BR2_PACKAGE_NEXTUI_PLATFORM="my355"`.

There are three Miyoo Flip defconfigs. `zlyme_my355_defconfig` is the product image. `zlyme_my355_minimal_defconfig` leaves out the frontend, emulators, and Mali stack, and is the `build.sh` default. `zlyme_my355_native_defconfig` is a development-only image: it keeps the product runtime selections and omits NextUI, `minui-list`, `minui-presenter`, and `music-player`. It is not the product image.

The global `external.mk` stays small. It includes every `package/*/*/*.mk`, includes `board/my355/board.mk` only when `BR2_ZLYME_DEVICE_MY355=y`, and holds cross-package workarounds that are not board-specific (Mesa without LLVM draw, SDL2 Vulkan, libclc's unwrapped clang, the Python sysconfigdata fix).

Miyoo Flip-only Linux and U-Boot hooks live in `board/my355/board.mk`, not in the global file.

Kernel and U-Boot patches come from `BR2_GLOBAL_PATCH_DIR` in a fixed order: `board/my355/linux/patches/10-mainline`, `20-rk3566`, `30-default`, then `board/my355/uboot/patches`. The order is load-bearing. The same directories carry `linux.hash` and `uboot.hash`. `40-kernel-7.0` held the DualSense Edge paddle patch until the Phase 12D kernel, which already reports those buttons. That directory is no longer in the patch path.

## 4. Device boundary

### Supported device

```text
device id:       my355
product:         Miyoo Flip
SoC:             Rockchip RK3566
CPU:             4x Cortex-A55
kernel DTB:      rk3566-miyoo-flip.dtb
NextUI platform: my355
```

### Build-time device contract

A board directory provides:

```text
board/<device>/
├── board.mk                 Linux and U-Boot Buildroot hooks, including the U-Boot .config hook
├── fsoverlay/               hardware/runtime policy for the device
│   └── usr/share/zlyme/device.conf   stable device metadata
├── linux/                   kernel config and fragment, DTS, patches, overlays, out-of-Kconfig sources
├── uboot/                   U-Boot control DTS and patches
├── extlinux.conf            U-Boot boot entry
├── genimage.cfg             boot/storage image layout
├── post-build.sh            board-specific target validation/finalization
├── post-image.sh            board image assembly
└── make-update-tar.sh       device update artifact
```

`board/my355` provides all of these. It also holds `zlyme-boot.conf` (boot flags on ZLYMEBOOT), the OTA hooks `pre-update.sh` and `post-update.sh`, and build helpers (`image-date.sh`, `assert-input-rootfs.sh`). SDL3 is Buildroot's package. `post-build.sh` checks that `libSDL3.so.0` exports `SDL_Init` and does not replace that library.

Not every future board must have every file, but the board owns these responsibilities.

### Runtime device metadata

The board installs a shell-readable file from its overlay:

```text
/usr/share/zlyme/device.conf
```

For `my355` it describes stable identity rather than dynamic state:

```sh
ZLYME_DEVICE_ID=my355
ZLYME_DEVICE_NAME='Miyoo Flip'
ZLYME_SOC=rk3566
ZLYME_DTB=rk3566-miyoo-flip.dtb
ZLYME_NEXTUI_PLATFORM=my355
ZLYME_PORTMASTER_HW_DEVICE=miyoo-flip
ZLYME_UPDATE_PREFIX=zlyme-my355
ZLYME_OS_DISK=/dev/mmcblk0
ZLYME_BOOT_DEVICE=/dev/mmcblk0p2
ZLYME_STORAGE_DEVICE=/dev/mmcblk0p3
ZLYME_BOOT_LABEL=ZLYMEBOOT
ZLYME_STORAGE_LABEL=ZLYME
ZLYME_USB_GADGET_UDC=fcc00000.usb
```

`post-build.sh`, `post-image.sh`, `make-update-tar.sh`, `zlyme-update`, and the Settings release lookup read it. The initramfs carries the same file.

`ZLYME_OS_DISK`, `ZLYME_BOOT_DEVICE`, and `ZLYME_STORAGE_DEVICE` are the current my355 OS card. They are not a requirement that another board use MMC or these names. The right-hand slot is `sdmmc0`. The my355 DTS aliases `mmc0` to `&sdmmc0` and `mmc1` to `&sdmmc1`. Linux 7.3.7 uses that `mmc` alias as the MMC host index, and the MMC block driver names the disk `mmcblkN` from that index, so this tree makes the right slot `/dev/mmcblk0`. Pinned U-Boot `arch/arm/dts/rk356x-u-boot.dtsi` aliases `mmc0` to `&sdhci` and `mmc1` to `&sdmmc0`, so that same slot is U-Boot `mmc 1`. The SPL boot order stays `&sdmmc0`. `genimage.cfg` then places GPT partition 1 as `uboot`, partition 2 as `boot` (`ZLYMEBOOT`), and partition 3 as `storage` (`ZLYME`). The paths select those nodes. The labels confirm them. A cloned card repeats the labels, so boot, storage, resize, and raw bootloader writes do not search by label.

Only put values here that generic code genuinely needs.

Do not turn every hardware property into configuration data. If two devices need fundamentally different behavior, give each board its own implementation behind the same command interface.

### Known hardcoded `my355`

`nextui.mk` builds the NextUI workspace named by `BR2_PACKAGE_NEXTUI_PLATFORM`. Some code still names `my355` directly instead of reading `device.conf`:

- `zlyme-session` is the session program. `nextui-session` and `minui-session` are compatibility names for that program. The NextUI environment and stock-PAK copy retire at 21J1. The script exports `PLATFORM=my355` and `DEVICE=my355`, and copies stock PAKs to `/storage/Emus/my355` and `/storage/Tools/my355`;
- `S26keylidmon` and `rc.late` use `/storage/.config/nextui/my355`;
- `zlyme-update` requires the literal `DEVICE=my355` in a delta manifest, and the initramfs and `S18zlymeupdate` match `zlyme-my355-*` tar names;
- the release scripts (`scripts/zlyme_release.py`, `scripts/make-release-deltas.py`) write and check `my355`.

These are known exceptions to the device boundary. A second device must parameterize them.

### Runtime device command contract

Generic Zlyme and frontend code call stable commands when the feature exists:

```text
command             role                                   installed by
zlyme-audio         sink choice and volume CLI             board overlay
zlyme-governor      CPU, GPU, and DMC profiles, hotplug    zlyme-session (governor.sh)
zlyme-led           status LED policy and 0% shutdown      board overlay
zlyme-halt          shutdown and reboot                    board overlay
zlyme-ssh-auth      root SSH password and shadow bind      board overlay
zlyme-storage       library mounts and library list        board overlay
zlyme-usb-transfer  MTP session on the lower USB-C         zlyme-usb-transfer package
zlyme-update        OTA verify, stage, apply               board overlay
zlyme-boot-write    one write transaction on /boot         board overlay
zlyme-ctl           Settings and system flags, apply-*     board overlay
zlyme-proxy         application HTTP/SOCKS proxy           board overlay
zlyme-reset         Reset Settings, Factory Reset, and Reset PortMaster  board overlay
zlyme-portmaster-root  selected PortMaster library          board overlay
zlyme-portmaster-prepare  live PortMaster tree for this boot  portmaster package
zlyme-radios        radio stop and start around sleep      board overlay
zlyme-input         InputPlumber ownership and order       zlyme-input package
zlyme-drm-release   drop DRM master before a pak           nextui package
zlyme-weston-run    per-launch Weston for one client       board overlay
zlyme-wine-prefix   Wine prefix and dosdevices tmpfs    wine-amd64 package
gpudriver           GPU stack selection at boot            gpudriver package
```

Settings in the NextUI fork calls `zlyme-ctl`, `zlyme-proxy`, `zlyme-reset`, `zlyme-led`, and `zlyme-ssh-auth`. NextUI's sleep path and `zlyme-keylidmon` call `zlyme-radios`. `nextui-session` calls `zlyme-input ensure`, `zlyme-drm-release`, and `zlyme-halt`. `S15gpudriver` calls `gpudriver`.

Speaker/headphone routing is not a command. The `zlyme-jackd` daemon owns it. `zlyme-audio` reports and selects the sink.

`zlyme-governor` holds my355 knowledge: the RK3566 CPU OPP list, the DMC rates, and core hotplug. `zlyme-session` installs that script as `/usr/sbin/zlyme-governor`. The script remains my355 policy. The minimal image does not select `zlyme-session`, so this move does not add it there. There is no second copy at `/usr/share/nextui/bin/governor.sh`. The pinned NextUI platform, `zlyme-session`, and `zlyme-ctl` still fall back to that old path only when the sbin command is absent. `zlyme-session` applies `smart` before each `nextui.elf` start, which is the list and the return from a pak. Emulator PAKs call `zlyme-governor emu <tag>`. NextUI's my355 platform code sets `idle` on the way into sleep and `smart` in `PWR_exitSleep` when the frontend resumes. In a pak, `zlyme-keylidmon` sets `idle` around mem and then `resume`, which reapplies the pak profile in that same invocation. Applies are serialized with an exclusive `flock` on an empty file under `/run`. The kernel drops the lock when the process exits. `S27led` runs `zlyme-led watch`. That is the LED policy and the only battery monitor. It samples every 10 seconds. At 10% or below the red LED stays on and flashes about once a minute. Two consecutive numeric 0% readings call `zlyme-halt poweroff` when no non-battery supply has `online` of 1. On 2026-10-19 the maintainer observed one automatic shutdown when the Flip reached 0%. The individual samples and the charger reading were not captured. That is one shutdown, not a cycle count and not a test that the charger suppresses it. A missing or non-numeric capacity does not count. LED Off still runs that check. Charging colour still treats battery status `Charging` or `Full` as charging, including when `online` and status disagree. A late DMC probe and `zlyme-update reapply` call `resume`, which reapplies the profile already recorded. `zlyme-ctl apply-gov` still means frontend `smart`. It is a manual or reset action; no boot service calls it.

For the Miyoo Flip, these implementations may know about RK817, DMC, VOP2, GPIOs, regulator overlays, and the RTL8733BU.

Generic callers should not.

A future device can provide another implementation of the same command where the semantics are truly shared. `docs/DEVICE_PORTING.md` states the semantics of each command.

## 5. Boot architecture

### Boot chain

```text
RK3566 BootROM
  v
Miyoo SPI-NAND preloader: DDR init and SPL
(a card booted by the BootROM alone uses Zlyme idbloader.img at 32 KiB:
 TPL rk3566_ddr_1056MHz_v1.23 + SPL)
  v
u-boot.itb at 8 MiB: BL31 rk3568_bl31_v1.44 + U-Boot 2026.10
  v
extlinux/extlinux.conf on ZLYMEBOOT
  v
Image.gz + rk3566-miyoo-flip.dtb + FDTOVERLAYS
  v
Linux 7.3.7 with the embedded Zlyme initramfs
  v
mount /dev/mmcblk0p2 read-only when its label is ZLYMEBOOT, then /dev/mmcblk0p3 when its label is ZLYME
  v
if ZLYME/.update/pending/zlyme exists: open /boot read-write,
copy it over /boot/zlyme, run pending/post-update.sh, close /boot read-only
  v
refuse to continue unless /boot is read-only
  v
loop-mount /boot/zlyme read-only, refuse to continue unless the loop is read-only
  v
switch_root
  v
BusyBox init
  v
rcS: Class A boot work
  v
NextUI first frame
  v
rc.late: Class B services in background
```

The TPL and BL31 come from rkbin and must be a matching pair. On a normal boot the Miyoo preloader has already done DDR init and SPL, so only BL31 from that pair runs. No OP-TEE is built.

U-Boot is mainline 2026.10 from the `quartz64-a-rk3566` defconfig. The `board.mk` hook switches it to the local Flip control DTS, sets `BOOTDELAY=-2`, and sets preboot to `blkcache configure 32 32; my355 cpu 1104; my355 fg` (U-Boot patch `006`). A missing or unread RK8600 makes `my355 cpu` fail and leave the cores at 816 MHz. The semicolon still runs the fuel gauge. It does not set 1104 MHz without a voltage check, and it does not use 1800 MHz. The hook strips PCI, SATA, NVMe, Ethernet, SDHCI, and USB. U-Boot patch `002` sets the SPL boot order to `sdmmc0`. Patch `007` adds `rbrom` and does not change `BOOTDELAY`. The boot-FAT MASKROM request and its preboot hook were removed. They are not a product path.

The kernel command line is `earlycon quiet console=ttyS2,1500000n8`, with `console=` last so serial is `/dev/console`. It does not carry a `label=` key. The initramfs selects `/dev/mmcblk0p2` from device metadata and checks the filesystem label. `zlyme-ctl apply-overlays` composes the `FDTOVERLAYS` line from Settings flags: the HDMI, OTG, and SD2 disable overlays and the CPU undervolt level. A missing boot configuration or FDT directive, a failed temporary file, a failed composition, or a missing required `zlyme-boot-write` is a failed preparation. Publication goes through `zlyme-boot-write`; success requires matching readback of the prepared file. A matching configuration is left unwritten. A failed or uncertain publication is not reported as rolled back. Native Settings calls that command only after a verified HDMI, undervolt, OTG or second SD save, or as an explicit retry of an already saved overlay flag. Ordinary reboot does not prepare those overlays. GPU is a saved preference consumed by `S15gpudriver` on the next boot.

The initramfs is a static BusyBox `1.36.1` `/init` that `board.mk` embeds through `CONFIG_INITRAMFS_SOURCE`. It also starts the framebuffer splash, and writes a boot dmesg when `/boot/zlyme-logs` is present and the saved System logs value on the primary storage volume is on. A stale marker does not open `/boot` read-write. An update is the other reason it does.

A later OTA does not rewrite `idbloader.img` or `u-boot.itb`, and no OTA copies `miyoo355_fw.img` onto the boot FAT. zlyme44.6 is the exception in section 7: it writes its own pair once. `zlyme-update uboot` remains the manual command.

A fresh `zlyme.img` places `miyoo355_fw.img` at the root of `ZLYMEBOOT`. That file is apommel's stock installer, generated by `tools/preloader-installer/mkfwimg.py` from pinned `apommel/FlipBase` commit `e09d37bb0f03c34e564d61bd02164f332d8515a8` (`package/boot/my355-fw-installer`). The repository was previously named `apommel/baseos-my355`. It is not a preloader binary. Stock firmware, not Zlyme, reads it, backs up that unit's own preloader as `mtd5-original-<sha256>.img`, patches `/pinctrl` in the SPL device tree, and writes the result back. Flashing `zlyme.img` does not modify NAND by itself.

The same package also writes three standalone images next to the card image: `miyoo355_fw-multiboot.img` (byte-identical to `miyoo355_fw.img`), `miyoo355_fw-maskrom.img`, and `miyoo355_fw-restore.img`, each with a `.sha256`. Stock's `runmiyoo.sh` looks for the literal name `miyoo355_fw.img`, so a downloaded helper has to be renamed to that before it is placed on a card stock can read. `board/my355/genimage.cfg` puts only `miyoo355_fw.img` on `ZLYMEBOOT`. The OTA tar does not contain any of them, and they are not roots in `release-manifest.json`. The MASKROM helper derives a right-slot-only preloader from the unit it is running on. The restore helper writes the one `mtd5-original-<sha256>.img` that helper, or the multiboot installer, saved on that card. It runs only while stock itself is running. It is the undo for the normal repaired preloader, not the way out of an armed recovery preloader. Neither image contains a preloader binary. After a verified write, each helper removes `miyoo355_fw.img`, writes `/tmp/fwupdate_done`, and leaves the stock updater running. It does not reboot. `CARDDEV` only locates the FAT volume the helper is already using. A stock `/dev/mmcblkN` name is not a physical slot. On stock `20250527210639`, one ordinary boot with only the physical left card inserted mounted that card as `/dev/mmcblk2p1` at `/media/sdcard1`. An earlier helper the same day, also from the physical left slot, classified its node as matching `/dev/mmcblk1p*`. A later Zlyme boot of the right-hand OS card showed only `/dev/mmcblk0`, with `/boot` on `/dev/mmcblk0p2` and `/storage` on `/dev/mmcblk0p3`. Those are separate runtime observations. None of them is a physical-slot map. The 2026-10-08 hardware acceptance of the helper paths, the recovery image, and `disarm-recovery` for one unit is in `docs/OPERATIONS.md` and the hardware wiki. It does not cover every vendor SPL revision, another unit's backup, or erase-preloader as MASKROM.

On Zlyme, the kernel exports only that 2 MiB region, DTS label `preloader`, so it is `mtd0`. The wiki's SPI NAND is ESMT, 128 KiB erase, 2 KiB pages, 64 B OOB. `zlyme-preloader` refuses any other identity. Settings → System → Advanced → Recovery shows preloader status, arms or disarms MASKROM recovery, or restores the stock backup. Status is read-only. Arm installs a recovery preloader derived from the image already in NAND. With that image installed, a bootable card in the right slot still boots. With no bootable card in that slot, the vendor SPL tries only `/dwmmc@fe2b0000`, fails, and resets into the boot ROM. Disarm writes back the exact source saved when recovery was prepared, and only when that source still derives the live image. The preloader commands themselves do not reboot. After a verified arm, disarm, or stock restore, Settings offers shut down or a normal restart. Restart does not enter MASKROM. Restore is the separate stock-preloader write. A failed NAND write rolls back and does not report success. `erase-preloader` stays CLI-only. It removes the SPI preloader. A finished erase is not USB MASKROM while another loader can boot, and it is not this recovery path. `CONFIG_BOOTDELAY=-2` is unchanged. On 2026-10-07 a direct Linux restart, which stored the download flag and wrote the CRU first reset from the kernel, reached `kernel_restart` on a Flip and then went silent: no DDR, no SPL, no U-Boot, and no USB `2207:350a`. A physical reset was required. That driver was removed and is not a fallback. A later boot-file request for U-Boot `rbrom` was removed as well. Stock U-Boot `rbrom` remains a manual command. None of this runs during an ordinary boot or an update. The image build also writes `miyoo355_fw.img.sha256` beside the installer. The OTA does not include either file.

A normal boot is BootROM, then the internal NAND preloader (DDR init and the stock SPL), then Zlyme U-Boot from the right-hand SD card, then Linux. The apommel repair makes that stock SPL read the card and load its U-Boot FIT. `rbrom` stores `BOOT_BROM_DOWNLOAD` and resets. BootROM loads the internal preloader again, and the early Rockchip SPL returns to BootROM download mode when it sees the flag. Zlyme does not replace the internal U-Boot, put a MASKROM loader in NAND, or erase the preloader in order to enter download mode.

The removed boot-file MASKROM request and the 2026-10-07 observation that it was not consumed are in `docs/OPERATIONS.md`. That path is not the recovery preloader.

`status` and `status-machine` read one set of facts in the shell that identified the preloader device. The machine command prints those facts as `key=value` lines. It does not parse the human log. Restore writes the one valid `/boot/mtd5-original-<sha256>.img` when that file exists. That per-device backup wins over the bundled image. If it does not exist, restore may write the shipped `preloader-stock.img` only for the known pair: live image `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d` and stock image `dfdd7d20d6fd3beb18350dcf8fa58740b40b4baaf39467d45076f949053a2922`, after the structure check and a DDR check that runs before erase. Zlyme does not synthesize that stock image. The hardware wiki records it at `preloader-stock-rocknix/App/apommel-multiboot/preloader-stock.img`, commit `c126d3235face9ddca5bf021258a84758dca543c`, as the first 2 MiB of `spi_20241119160817.img`. `package/system/zlyme-preloader/preloader-stock.PROVENANCE` identifies the copy. There is no force switch. A backup whose DDR payload differs from the current preloader is refused. Disarm does not use the bundled file.

`prepare-recovery` reads the installed preloader, keeps that exact file as `preloader-current-<sha256>.img`, and derives the right-slot recovery image under `/storage/.config/zlyme/preloader-recovery/`. The manifest there records the source hash, the recovery hash, the backup file name, the DDR hash, and the Nov 02 SPL banner. It is not a signature. `disarm-recovery` may write the saved source back only after it rebuilds the recovery image from that file and the result matches the live preloader byte for byte. `arm-recovery` takes no image argument. It programs NAND only when the live image is still that source, the saved file matches it byte for byte, regenerating the recovery image matches the prepared file, and the FAT backup, manifest, and note match. `/boot` must already be read-only. It then uses the same write and rollback path as `restore`. `restore` still ignores `preloader-current-*.img`. On 2026-10-08 one Flip completed an arm and disarm cycle, then booted Zlyme from the right slot with the recovery image installed, then reached Rockchip download mode with that card removed. The closure UART logs for both of those boots are in the hardware wiki. Those hashes belong to that unit. `docs/OPERATIONS.md` records them. Phase 11 is closed.

### First-frame gate

The first frontend frame is the meaningful boot-complete target.

Networking, Bluetooth, SSH, Samba, Syncthing, time sync, and similar optional services must not be prerequisites for that first frame.

`rcS` owns frontend-critical work. `rc.late`, started from `inittab` as `::once:` (added by `post-build.sh`), owns non-critical work after the first-frame gate.

`/run/zlyme/frontend-ready` is boot software readiness: the selected frontend has handed its first frame to the display stack during this boot. It is not a physical scanout, and it is not a later health check. The record is three text lines, `frontend=<selected path>`, `signal=software-ready`, and `not-physical-scanout`. `wait_boot_list` accepts the file only when those lines match. It does not source the file. An empty, malformed, or mismatched record is ignored. NextUI still writes `nextui-first-flip` to `/tmp/boot-timing` after its first flip. That marker publishes the record only when the selected frontend is `nextui.elf`. `zlyme-ui` writes the same three-line record itself after the first successful `SDL_RenderPresent` and does not use the timing fallback. `rc.late` waits every 0.5 s for at most 20 s, then starts the late services anyway, so a hung frontend still brings them up. If `zlyme.conf` did not load, that wait is only the same delay. It does not interpret a second copy of the record. SSH starts there only when Wi-Fi is on. It then restores stick calibration and rumble gain, then starts Class B in the background. The first frame therefore comes before calibration and rumble gain are restored. Section 13 lists both classes.

## 6. Image and storage model

The Miyoo Flip image (`board/my355/genimage.cfg`) uses:

- raw `idbloader.img` at 32 KiB, outside the partition table;
- GPT `uboot` partition at 8 MiB, 4 MiB, holding `u-boot.itb`;
- FAT32 `ZLYMEBOOT` at 12 MiB, 1300 MiB, holding `Image.gz`, the DTB, `extlinux/`, `overlays/`, `zlyme-boot.conf`, the splash animations, and the root squashfs;
- exFAT `ZLYME` storage partition, GPT type Microsoft Basic Data (`ebd0a0a2-b9e5-4433-87c0-68b6b72699c7`, genimage alias `F`);
- no rootfs GPT partition;
- root squashfs (zstd, 1 MiB blocks) stored as a file named `zlyme` on `ZLYMEBOOT`.

An update does not rewrite that partition table. A card written before the storage type was Microsoft Basic Data keeps the type it was given.

The flashed `ZLYME` is a 32 MiB exFAT seed. A fresh `zlyme-boot.conf` has `autoresize=true`. On the first boot `S13resize` grows the storage partition (`sgdisk -e`, `parted resizepart 100%`), reformats it with `mkfs.exfat -L` set to `ZLYME_STORAGE_LABEL`, and runs `reboot -f`, but only when `/boot` and `/storage` are already the primary nodes above and the storage label is `ZLYME`. If that is not true, it leaves `autoresize=true` and does not format. The next boot that can prove the identity, and already sees a grown volume, comments out the trigger. `S15bootpart` mounts the primary storage node if the initramfs did not already move it to `/storage`. It does not seed a different card. It ensures the timezone file and seeds `.config`, `.update/`, and the default flags in the background. `docs/OPERATIONS.md` has the operator view.

`/boot` is read-only at runtime. The squashfs loop is backed read-only by `/boot/zlyme`, which lets the vfat be remounted without `EBUSY`. Every runtime write to `/boot` goes through `zlyme-boot-write`. One call is one transaction. It takes an exclusive `flock` on an empty file under `/run`, refuses a mount whose source is not the primary boot partition, and restores read-only before it opens the volume. It then remounts read-write, runs the command in the foreground, syncs, and remounts read-only. Catchable signals during that open transaction do not abort the write. The wrapped command's status is returned when read-only is verified. If read-only cannot be restored, a separate marker under `/run` refuses later transactions until reboot. `S12bootfs` also requires an already-mounted boot volume to be read-only before it reports success. The initramfs remains the normal-boot enforcement point.

The writable persistent filesystem is `/storage` (`ZLYME`). Frontend power-off and reboot exec `zlyme-halt`, which leaves `/boot` mounted, moves off `/storage`, and unmounts that exFAT volume with a normal `umount` before `reboot -f` or `poweroff -f`. If that `umount` fails, `zlyme-halt` still syncs and continues to the forced reboot or poweroff. The volume is not cleanly unmounted in that case. Linux 7.3.7 exFAT copies an already-set `VOLUME_DIRTY` bit into `vol_flags_persistent` and writes it back when clearing the flag, so a later unmount does not clear a bit that was set at mount. `sync` does not clear it. The mount warning is that bit. It is not, by itself, proof that the previous unmount failed or that files are damaged. A shell `poweroff` or `reboot` takes BusyBox's `::shutdown:` path (`rcK`, then `umount -a -r`) instead. `rcK` calls `S90minui stop` while `zlyme-session` is still running. That stop removes `/tmp/nextui_exec` and then stops `nextui.elf`, `settings.elf`, `minui.elf`, and `zlyme-ui`, so the session does not start the frontend again. `restart` and `reload` retain the permit and restart the NextUI frontend; they leave the native shell running. A zero native shell exit without a launch record ends its session. A rejected launch record does not start a pak. One rejected launch may restart the shell once, whatever the shell exit status. A second rejected launch stops the session unless a successful authorized launch has cleared that count. One unexpected nonzero exit with no launch record restarts the shell once. A second such failure stops the session. Shutdown removes the relaunch permit first, so that exit does not restart the shell.

The root filesystem is read-only squashfs.

Persistent configuration belongs under:

```text
/storage/.config
```

That directory is the OS-card home for application and system configuration. Examples:

- `/storage/.config/zlyme` for Zlyme policy, including Samba's enable state;
- `/storage/.config/syncthing` for Syncthing's persistent home. The first time the service is enabled, `syncthing generate` creates that home with GUI user `zlyme` and a bcrypt hash of the password `zlyme`. The password is not stored as plaintext and is not a program argument. A later start does not run `generate` again. A home that already has GUI authentication is left unchanged. `zlyme-syncthing-gui` parses `config.xml` with Python's ElementTree (`BR2_PACKAGE_PYTHON3` and `BR2_PACKAGE_PYTHON3_PYEXPAT`). Authentication matches Syncthing 2.0.13 `IsAuthEnabled`: LDAP, or a nonempty user and password. An XML comment is ignored. More than one `gui`, `user`, `password`, or `authMode` element is refused. A home that fails that check does not start the listener on `0.0.0.0:8384`;
- `/storage/.config/<application>` for an emulator or tool, or a NextUI subtree that NextUI itself owns.

`zlyme-config-backup` preserves that tree. It is not a whole-card copy. Backup walks `/storage/.config` on the same filesystem, keeps empty directories, hidden files, spaces and non-ASCII names, and excludes `zlyme/backup`, `zlyme/restore-stage`, `zlyme/restore-meta`, `zlyme-ui/.staging`, and the live Wine `dosdevices` mount. A filename containing two dots is kept. A `.` or `..` path component is refused. `zlyme-config` installs `zlyme-tar-inspect`, which reads ustar and GNU long-name headers before restore extraction and refuses links, special entries, truncated payloads, and control-character names. Inspection follows BusyBox 1.38.0 termination: the first empty header is skippable, and the second consecutive empty header ends the archive. Restore copies the archive to a sealed candidate, then inspects and extracts that candidate. Payload stays under `zlyme/restore-stage` and transaction records under `zlyme/restore-meta`. Critical files are checked by `zlyme-config-check`, which uses the permanent readers. Appearance persistence and theme identifier and color validation live apart from RmlUi rendering. The checker compiles those readers without RmlUi or SDL3. Commit refuses a running frontend, refuses to replace an existing `restore.partial` or quarantine, and copies overwritten files into a unique quarantine directory that keeps the relative hierarchy. `ZLYME_RESTORE_ALLOW_LIVE` cannot bypass that guard when the configuration root is `/storage/.config`. Files absent from the archive stay. An interrupted commit leaves `restore.partial`. This is not atomic multi-file durability and not lossless rollback. Production Settings restore stays unavailable.

Mounted libraries are the lines in `/run/zlyme/libraries`. A USB library is `/mnt/media/<name>`, one directory under `/mnt/media`. Spaces in the label stay. `/` and control characters are replaced with `-`. `.`, `..`, and an empty result use the kernel device name. Two devices that sanitize to the same name do not share a mountpoint: the second is `/mnt/media/<name>-<device>`. The library list stores the decoded path, including a space that `/proc/mounts` wrote as `\040`. Content stays on the library that holds it:

- `$library/Roms` for games;
- `$library/Saves` for saves. Existing saves are searched on every mounted library. The game card wins a duplicate, and a new save is created on the game card;
- `$library/Bios` for BIOS files. The running game sees a union of those folders. A duplicate path uses the copy on the game card.

The curated system names, ROM extensions and emulator mappings belong to `package/system/zlyme-systems`, installed at `/usr/share/zlyme/systems/`. The native shell reads these tables. The compatibility copies used by NextUI are described in section 11.

`zlyme-library-populate` adds the standard `Roms`, `Bios`, and `Saves` folders on one listed library root. Its default manifest is `/usr/share/zlyme/systems/rom-dirs.txt`. `ZLYME_ROM_DIRS` overrides that path. Existing files stay. An unlisted or missing root is rejected.

`zlyme-storage` publishes `/run/zlyme/libraries` (one decoded root per line) and `/run/zlyme/library-volumes` under the library generation lock. The sidecar associates each root with a filesystem UUID; `-` means unread, and a repeated UUID is ambiguous. Readers take the same lock only to copy the path list, sidecar and generation, without waiting for it. Failure to acquire the lock is not a snapshot. `publish_libraries` is the membership and rollback owner, including the `libraries` command. The two renames are not one atomic write. A failed generation bump restores both prior files; failed restoration invalidates the generation rather than certifying an inconsistent publication. The generation lock does not prevent physical card removal. See section 11 for the consumers and durable identity.

User media is not configuration. Music and podcasts stay `/storage/Music` and `/storage/Podcasts`. Installed cheats stay `/storage/Cheats`. ZcrapeGoat state stays `/storage/.config/ZcrapeGoat`.

Transient POSIX-only data belongs under `/run` or `/tmp`. Samba's live private database stays `/tmp/samba-lib` because exFAT cannot store the mode bits that database needs. The NT hash export is `/storage/.config/zlyme/samba.account`. That file is not the live database. Samba 4.24.6 writes uid 0 into the smbpasswd export. `zlyme-samba-auth` rewrites that field to the unix uid before the file is kept and before import. `S70samba` creates `/var/run/samba` before `smbd`, because `smbd` does not create that parent, and it reports failure if `smbd` does not stay running. SSH, Samba, and Syncthing also stay down while the Wi-Fi flag is off. Their own enable flags stay.

Diagnostic logs are off by default. The ownership rule is `docs/decisions/0012-diagnostic-logging.md`. Settings → System → Advanced → System logs is the saved request for the next boot. `S15bootpart` latches `/run/zlyme/logs-effective` after storage is mounted and before the background seed. Producers read that file. `zlyme-ctl apply-logs` updates `/boot/zlyme-logs` through `zlyme-boot-write`, re-reading the saved value under that lock, and does not start or stop a capture interval. With the effective state on, `zlyme-logs` keeps five boot generations under `/storage/.logs`, `pak-log.sh` keeps three launches per PAK, and the initramfs writes a boot dmesg when `/boot/zlyme-logs` exists and the saved System logs value is on. A stale marker does not. The background seed removes that marker once, through `zlyme-boot-write`, only after re-reading a saved value of off under the boot-write lock. `S15bootpart` calls `zlyme-logs start boot` from the background seed. `S28minui` leaves that off the first-frame path. A `flock` on the generation marker makes overlapping `start` calls rotate once. `S28minui` leaves `nextui-session` stdout on `/tmp/nextui-session.log` for the life of that process. `nextui-session` writes its own lines to `/tmp/nextui-session.txt`. Zlyme-owned event lines carry the UTC wall clock and the monotonic seconds since boot. The wall clock can be wrong until NTP. While the effective state is on, `zlyme-logs` appends the new bytes of those files to `system-0/session.txt` and `system-0/next.txt`. `start boot` copies session bytes that exist at that moment. The session process does not hold a descriptor on `/storage`. The watermark, unread, incomplete, and Weston stale markers stay for a failed size read, a failed lock, and a Weston file that is replaced during a logged boot. Settings does not use them to toggle capture.

A launch that already opened a PAK log keeps that descriptor until the process exits. The next launch trims that completed file to its last 1 MiB, then rotates. A launch that starts while the effective state is off creates no PAK file. OpenBOR's native logs are `paks/OPENBOR/` while the effective state is on and `/tmp/zlyme-openbor/Logs` while it is off. The next launch trims regular files in that log directory to 1 MiB. Saves stay in `OPENBOR_SAVES_DIR` and screenshots in `OPENBOR_SCREENSHOTS_DIR`. Ruffle saves stay in `RUFFLE_DATA_DIR`. Its auxiliary log is `/storage/.config/ruffle/logs` while the effective state is on and `/tmp/zlyme-ruffle/logs` while it is off. The launcher still creates `/storage/.config/ruffle/logs`, because the image symlinks the runtime's `logs` directory there and the runtime exits if that symlink is dangling. PortMaster writes `paks/portmaster.txt` while the effective state is on. If that file cannot be opened, pugwash still runs and the wrapper returns pugwash's status. After pugwash returns, including when the restart loop exits early, that file is trimmed to 1 MiB. The on-screen error is the last matching line of the transcript from before the trim. The exit status is pugwash's, or the prepare failure's when prepare exits. A Weston log uses the same byte offset as the session files. `/boot/zlyme-logs` is created or removed when Settings changes, through `zlyme-boot-write`, so the next boot's initramfs matches the saved request. Snapshots do not remount the boot volume.

Service text stays on tmpfs. Each `zlyme-logs start`, including the snapshots `nextui-session` takes after the frontend, after a PAK, and before `zlyme-halt`, appends only the bytes those files gained while the effective state was on. The saved copy is kept to 64 KiB. The files are `/tmp/inputplumber.log`, `/tmp/zlyme-input.log`, the late input, PipeWire, and Bluetooth startup transcripts, `/tmp/zlyme-storage.log`, `/tmp/zlyme-led.log`, `/tmp/zlyme-net-async.log`, `/tmp/boot-timing`, and `/tmp/nextui.txt`. The Wi-Fi line in the async file is the word `reconcile`. A failed copy leaves the previous saved tail in place and does not advance the cursor. A failed size read does the same: it is not treated as an empty or replaced file, and it does not pull in bytes from before the effective state was on. The next readable snapshot records the size and copies only what is new after that, for the session files as well as the service tails. If `stop` cannot take the lock, it leaves an incomplete marker and does not copy. The next locked `start` watermarks again and does not rotate a second generation. If `weston-closed` cannot take the lock while logging stays on, the next Weston log in that interval is copied from its beginning onto the tail already saved. A later `start` in the same boot records its own Weston watermark and drops that stale marker, so text already in the file is not copied. Settings does not open that interval. If `flock` is not available, `zlyme-logs` does not rotate or copy. The product image's BusyBox has the applet. `dmesg` remains a snapshot of the kernel ring at that moment. `zlyme-weston-run` requests the same snapshot before it deletes `/run/zlyme-weston/weston.log`, and clears the Weston cursor after the file is gone. syslogd and klogd are left alone: Zlyme does not own a file for them. PipeWire and `bluetoothd` have no Zlyme log of their own after the startup transcript.

The known files in one system generation are trimmed toward 2 MiB by shortening the session copies. A session copy is also kept to 1 MiB. When the known diagnostic files under `/storage/.logs` exceed 32 MiB, `zlyme-logs` removes its own files in `system-4`, then `system-3`, then `paks/*.log.2` and `paks/*.log.1`. The current `paks/*.log`, `portmaster.txt`, OpenBOR's log directory, and any other name stay. An open writer can grow past these figures until the next completed-file trim. One current log for every shipped PAK, at 1 MiB each, is already more than 32 MiB, so that total is not a hard ceiling. OpenBOR can also keep a separate native file for each name it creates, each trimmed to 1 MiB only on the next launch. Ruffle's native launcher tees one log per SWF under its auxiliary directory. That file can grow for the whole launch. The next logs-on launch trims regular files there to 1 MiB. Neither program is stopped because a log reached a size. `rc.late` copies `/tmp/boot-timing` to `/storage/.config/zlyme/boot-timing` on every boot regardless of the flag. When the selected frontend is NextUI it also copies `/tmp/nextui.txt` to `/storage/.config/nextui/my355/logs/nextui.txt`. A native shell writes that temporary file and the copy is skipped. Each copy is attempted six times, 5 s apart, so a hung panel still leaves the boot-timing file after the card is pulled.

`/storage` remains exFAT. Wine's prefix is the directory `/storage/.config/nextui/<platform>/wine-prefix/`. `dosdevices` is a 1 MiB tmpfs (`size=1024k`): `c:` points at `../drive_c` and `z:` points at `/`. Those two links have to be symlinks, and exFAT does not keep them. `zlyme-wine-prefix prepare` creates `drive_c` before that link. The same filesystem drops the DLL symlinks wineboot would place in `syswow64` and `winsxs`, so `prepare` copies any missing PE builtin from the Wine 11.6 `i386-windows` and `x86_64-windows` trees, and the x86 common-controls `comctl32.dll` next to its manifest. The rest of the prefix is ordinary files on the card. An update deletes the exact file `/storage/.config/nextui/my355/wine-prefix.ext4` and does not open it. The kernel config already has `CONFIG_NTSYNC=y`. Wine 11.6 does not require NTSYNC. A dirty-unmount message from an earlier boot is not a reason to change shutdown: `zlyme-halt` already syncs and unmounts `/storage` with a normal `umount` before `reboot -f` or `poweroff -f`. Checking the volume is an offline maintenance step.

Image layout is a board concern. A future device may use another boot layout while preserving the higher-level Zlyme runtime contracts.

## 7. Update architecture

A published release may include `release-manifest.json` beside the full OTA. Settings (`github-release.py`) checks the manifest schema and fields, and rejects a manifest whose `device` is not `ZLYME_DEVICE_ID`. The SHA-256 of the installed `/boot/zlyme` selects the smallest delta whose `from_sha256` matches. No match means the full OTA. The displayed version string is not the selector. A baseline version publishes no deltas. Which earlier releases a point release builds deltas from is release policy in `docs/MAINTENANCE.md`.

`zlyme-update` picks up the tar named by a `WANT` pin (Settings writes one), or else the newest `${ZLYME_UPDATE_PREFIX}-*.tar` in `/storage/.update`. `S18zlymeupdate` applies it in Class A before NextUI starts, and `rcS` waits for it.

A delta tar carries `DELTA-MANIFEST` and `zlyme.patch.zst` in place of the squashfs member. Reconstruction runs under `/storage/.update/reconstruct`. The decoder uses the installed squashfs as a file-backed dictionary:

```text
zstd -d --memory=2048MB --mmap-dict --patch-from
```

The reconstructed file is kept only when its SHA-256 and size match the manifest. That match does not establish the SquashFS format. `zlyme-update` then reads the SquashFS 4 little-endian superblock with BusyBox `hexdump` and `awk`, which both images already include, and publishes the file as `/storage/.update/pending/zlyme` only when that check passes. The same check gates a full extract and a `pending/zlyme` reused by `ensure_pending` before boot files are copied. It rejects a symlink even when its target is a valid image, a short file, a file without SquashFS 4 little-endian magic, an unsupported version or compression, a block size that does not match `block_log`, a `bytes_used` value past the end of the file, and a required table start outside that length. It does not decompress blocks or walk inode tables. A rejection quarantines the tar, does not leave the candidate as the pending root, and does not reboot. A `zlyme.new` file is not a pending update. `/boot/zlyme` is not patched in place. The initramfs copy remains one in-place replacement of the only live root. The superblock check does not make that copy atomic. Recovery after a partially overwritten `/boot/zlyme` has not been established on hardware. A missing root can leave the machine unable to apply another OTA. Restoring the boot files is then a copy from external media. `docs/OPERATIONS.md` owns that procedure.

Full and delta staging then share one commit path:

```text
update tar on /storage
  v
verify/stage into /storage/.update/pending
  v
run pending/pre-update.sh
  v
copy kernel/DTB/extlinux/overlays to ZLYMEBOOT through zlyme-boot-write
  v
zlyme-ctl apply-overlays, mark reapply
  v
reboot
  v
initramfs replaces /boot/zlyme and runs pending/post-update.sh
  v
zlyme44.6 post-update.sh writes /storage/.update/uboot-migrate and does not reboot
  v
initramfs removes pending
  v
S19ubootmigrate runs zlyme-update uboot-migrate on the new root
  v
a verified write reboots once through zlyme-halt; a failure is recorded and is not retried
  v
rc.late runs zlyme-update reapply (governor, LED, zram)
```

A later release does not rewrite U-Boot. The tar's `idbloader.img` and `u-boot.itb` are parked in `/storage/.update/bootloader/`. `zlyme-update uboot` writes them only when `/boot` is the primary boot partition on the primary disk, that disk's logical block size is 512 bytes, and the one `uboot` partition on that disk starts at LBA 16384 and can hold the payload. It reads both regions back. Host checks resolve the target and do not write a real disk. The zlyme44.6 image is the exception. `make-update-tar.sh` sets `ZLYME_UBOOT_MIGRATE=zlyme44.6` in the archived `post-update.sh` only while `ZLYME_VERSION` is `zlyme44.6` and the image is not a native development candidate. The published 44.5 updater extracts that hook and not a separate marker file. The hook uses `cp`, `mkdir`, and `printf`, which the initramfs has, and copies that tar's `idbloader.img` and `u-boot.itb` to `/storage/.update/uboot-44.6/`. `S19ubootmigrate` writes that saved pair, not a later tar's parked blobs, and only after initramfs has committed the new root and removed `pending`. For later versions, and for a native development candidate, the packer leaves that hook gate empty, so the hook does not arm a write. The write is skipped when both regions already match. Below 25% battery, with no supply reporting `online` of 1, the request stays and the next boot tries again before any write. Once `/storage/.config/zlyme/uboot-44.6` records a pair, including a failed or partial write, another boot does not write those bytes. A later zlyme44.6 pair with different hashes is not blocked by that record. The staged blobs and that result file remain. `zlyme-update uboot` is still the manual command.

A tar that fails the structural checks is deleted. A tar that fails to apply is moved to `/storage/.update/failed/`, `FAILED` records the reason, and the old root keeps running.

Artifact identity checks are narrow:

- automatic pickup needs the `ZLYME_UPDATE_PREFIX` file name; a `WANT` pin can name any tar;
- staging a full tar needs the `ZLYME_DTB` member, `Image.gz`, `zlyme`, and `VERSION`. A full tar has no device field;
- a delta needs `DELTA-MANIFEST` with `DEVICE=my355` (a literal in `zlyme-update`, not read from `device.conf`) and a `BASE_SHA256` equal to the SHA-256 of the installed `/boot/zlyme`, plus the DTB, `Image.gz`, and `VERSION` members;
- Settings rejects a release manifest for another device, as above.

A full tar is tied to a board only by its file name and its DTB member name. A second device must add a real device check before it shares this update path, so a my355 artifact is never accepted merely because it contains a member named `zlyme`.

## 8. Graphics

The normal graphics path is compositor-free:

```text
application
  v
SDL2 KMSDRM or EGL/GBM
  v
DRM/KMS
  v
Rockchip display hardware
```

Zlyme does not run a permanent X11 server, Wayland compositor, or desktop environment.

`zlyme-hdmi` owns the physical HDMI choice. It runs only when `ZLYME_HDMI_720P` is exactly `1`. A normal boot leaves that unset, the command prints `ZLYME_HDMI_ACTIVE=0`, and it does not open a DRM device. With the gate set, it reads connected connectors on `/dev/dri/card0` and `card1`. A read-only open is tried first. A read-write open drops master only when `drmIsMaster` says this process became master. The choice is an HDMI-A connector, identified by connector id, preferring 1280×720 within 0.5 Hz of 60 Hz from `clock / (htotal * vtotal)`, then a mode with `DRM_MODE_TYPE_PREFERRED`, then the first usable mode. The same width on the DSI connector is not that choice. `hdmi-session.sh` exports those assignments. `eval` alone leaves them in the launching shell, so `nextui.elf` and RetroArch would see the gate and not the connector or the mode. A failed query clears a previous success. The dated HDMI measurements, including the accepted NextUI 720p scanout, are in `docs/OPERATIONS.md` (DRM ownership). The saved `display_mode` value and its sysfs replay stay.

`ra-run` adds a session `--appendconfig` for `video_monitor_index`, `video_fullscreen_x`, `video_fullscreen_y`, and `video_refresh_rate` when the policy is active and the user file does not already set a non-zero `video_fullscreen_x`. It does not write `retroarch.cfg` and it does not set an aspect ratio. RetroArch's KMS driver then matches that size on the connector selected by `video_monitor_index`, using the mode clock for refresh. `zlyme-weston-run` writes a temporary output mode for the named connector. PlayStation 2 and Dolphin launch through RetroArch's KMS driver. The launcher does not write `/var/run/drmMode`. PPSSPP's Vulkan `VK_KHR_display` path uses the first Vulkan display. The SDL patch covers its OpenGL window. PortMaster ports that ship their own DRM or a static SDL are outside this policy. The comparison and the per-backend status are in `docs/research/phase-14-portmaster-capability.md`.

`GetHDMI` in NextUI's msettings reads HDMI status on card0 and card1. RetroArch, PPSSPP, a native SDL port, and PortMaster's WestonPack each take DRM after NextUI releases it and choose their own mode. Return to NextUI creates the KMSDRM window again. HDMI sound is the PipeWire HDMI sink when the display ELD reports audio.

The boot splash runs on fb0. The initramfs starts it, `S12splash` restarts it from the squashfs, and it stops when `nextui-session` stops it or NextUI takes the panel through KMSDRM. Before every pak, `nextui-session` stops the splash, runs `zlyme-drm-release` to drop DRM master, and starts the pak in its own session.

Applications that cannot use direct KMS may launch an isolated compatibility environment for the duration of that application. Two cases exist.

Native Wayland clients use Zlyme's own per-launch Weston through `zlyme-weston-run`. `WINE.pak` is its only user. Wine 11.6 (`amd64-wow64`) runs there under Box64. That Weston build (DRM backend, kiosk shell) does not ship Xwayland and is not a boot service.

```text
NextUI releases DRM
  v
per-launch Zlyme Weston (zlyme-weston-run)
  v
native Wayland application
  v
application exits
  v
Weston exits
  v
NextUI reacquires DRM
```

PortMaster software that needs X11 uses PortMaster's own WestonPack, which brings Xwayland for that launch. WestonPack is application-scoped and stays owned by PortMaster. `PORTS.pak/launch.sh` keeps its shell, calls `zlyme_ports_unbind`, and returns the game's exit status. `pak-launch.sh` still runs `zlyme-portmaster-cleanup` outside that game so WestonPack mounts the launcher does not own are released. The cleanup is not skipped because the shell stayed alive. The cleanup sends TERM to processes holding `/tmp/weston`, sends KILL after 6 s, and unmounts it. A mount through `zlyme-portmaster-exec` is recorded under `/run/zlyme-portmaster/owned-mounts` only when that command adds one new `/proc/self/mountinfo` id at its target. The registry line is that id, a tab, and the path. A remount is not recorded. Cleanup unmounts a line only when that id is the visible mount at the path. That mount is the one at the path which is not the parent of any other mount there, and the top mount of each shorter prefix is its ancestor. The order of mountinfo lines is not that relation. If the id is gone, the table is ambiguous, or the recorded mount is covered or hidden, the current mount stays. A mount id can be reused after unmount, and the check and the path unmount are not one operation. A line with no id is reported and kept. A mount that appears while the port is running stays mounted. A port that calls `mount` directly, bypassing the wrapper, is in that same position. Before the wrapper's `mount` or `umount` runs, an operand that is `//opt/system/Tools/PortMaster` or a file under that directory is passed with one leading slash when that local path exists. That directory is the symlink to the selected library, on the OS card or the second card. Option values are not rewritten. Any other `//` path, including a network share, is left unchanged. BusyBox otherwise reads the extra slash as a host name. The cleanup orders recorded paths deepest first and unbinds `/roms/ports` through `zlyme-library.sh`. It does not unmount `/storage`, `/boot`, `/mnt/sd2`, `/mnt/media`, or a library root listed in `/run/zlyme/libraries`. A busy `umount` stays registered and is not detached with a lazy unmount. The next launch tries those recorded mounts again. USB File Transfer still refuses a nested mount that remains. `/tmp/weston` is the WestonPack directory and is still unmounted by path after its holders exit.

Leaving PortMaster runs `zlyme-portmaster-art` once. It copies a cover, or a screenshot when there is no cover, into that card's Ports `.media` directory, named for the launcher script. A PNG stays a PNG. A JPEG is copied as `.jpg`. NextUI prefers `.png` and reads `.jpg` or `.jpeg` when the PNG is absent. Nothing is converted. Artwork already in `.media` is left alone.

```text
NextUI releases DRM
  v
per-launch PortMaster WestonPack
  v
Xwayland/X11 application as required
  v
application exits
  v
zlyme-portmaster-cleanup (run by nextui-session)
  v
NextUI reacquires DRM
```

### Miyoo Flip GPU stacks

The Flip supports both:

- Mesa/Panfrost (OpenGL ES, plus PanVK in the product image);
- vendor Mali (`mali_kbase` + libmali, GLES and Vulkan).

They cannot own the GPU simultaneously. Selection is reboot-level policy.

The default is libmali. The choice is the flag `/storage/.config/zlyme/gpu`, which the Settings Advanced → GPU option writes and which takes effect on the next boot. A static `blacklist panfrost` in `/etc/modprobe.d/zlyme-gpu.conf` keeps udev from binding Panfrost before the flag is read. Class A `S15gpudriver` runs `gpudriver`, which reads the flag, bind-mounts a runtime blacklist for the other stack over that file, and loads one kernel module. For libmali it also bind-mounts the blob over the files behind Mesa's `libEGL.so.1`, `libGLESv1_CM.so.1`, `libGLESv2.so.2`, and `libgbm.so.1`, so applications link one set of names.

`/etc/zlyme-gpu-env.sh` exports one Vulkan ICD. libmali uses `/usr/share/vulkan/icd.d/mali_icd.json`. Panfrost uses `/usr/share/vulkan/icd.d/panfrost_icd.cortex-a55.json` (`libvulkan_panfrost.so`). Mesa names that manifest for the Buildroot CPU. The product image builds that driver. The minimal image builds Panfrost GLES and does not build PanVK. Mali-G52 is Panfrost architecture v7. Mesa 26.1.8 returns `VK_ERROR_INCOMPATIBLE_DRIVER` for that device unless `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1`. The script exports that variable only when the saved choice is exactly `panvk`. `panfrost` is the OpenGL stack and does not export it. libmali and an unrecognized choice unset it. RetroArch's stock file sets `video_driver` to `gl`. The PPSSPP seed sets `GraphicsBackend` to `0`. Flycast's seed sets `pvr.rend` to `0`. A saved user file is left in place. PortMaster `2026.06.23-0015` does not publish a Vulkan capability bit. `nextui-session`, `ra-run`, and login shells source the script, so a launched program inherits the value. On 2026-10-14 a temporary process, with the opt-in set for that process only, acquired DRM master on `card0`, created a device, surface, and 640×480 swapchain, presented one orange frame, and returned to NextUI. A second launch did the same. No new kernel warning or Panfrost fault appeared. PPSSPP 2.0 selects Vulkan and SDL3. A narrow patch restores the KMSDRM-to-`VK_KHR_display` mapping removed by the SDL3 conversion. The direct-display path still does not call `vkGetDrmDisplayEXT` or `vkAcquireDrmDisplayEXT`, so the earlier orange frame is not a PPSSPP result. The December 12 PPSSPP sessions established Mali Vulkan pipeline creation after game boot and maintainer-accepted Panfrost OpenGL ES play; PanVK direct display remains unaccepted. See the [Phase 20 evidence](research/phase-20-plan.md). GLES applications do not read the ICD variables.

This dual-stack mechanism is a Miyoo Flip/RK3566 implementation detail, not a requirement for every future Zlyme device.

## 9. Audio

The full audio contract is [Audio](architecture/audio.md).

## 10. Input, lid and handheld controls

The Miyoo Flip uses board-specific input integration:

- `miyoo-flip-gamepad` is the physical layer: UART sticks, GPIO buttons, calibration transform, radial deadzone, and `FF_RUMBLE` on PWM5 through ff-memless `FF_GAIN`. `S11modules` loads it from `modules-load.d` before the first frame;
- Settings owns calibration, deadzone, and displayed Rumble Strength. The files live under `/storage/.config/zlyme/miyoo-flip-gamepad/`, and `rc.late` restores them after the first frame. A missing or invalid `rumble.config` uses the displayed product default of 40% (`FF_DEFAULT_GAIN_PERCENT`), which the userspace curve in `package/system/zlyme-input/ff_gain.c` maps to `FF_GAIN`. `zlyme-input` installs `/usr/sbin/zlyme-gamepad-ff`. `settings.elf` compiles that same `ff_gain.c`. A saved `rumble.config` is kept. Fresh Haptic feedback is on. An existing `haptics=` value is kept. Haptic feedback only gates NextUI's own pulses;
- The retired ROCKNIX gamepad package is not part of the product. InputPlumber v0.82.0 starts after the first frame. Its device files `20-zlyme_miyoo_flip.yaml` (built-in pad) and `80-zlyme_external_gamepad.yaml` (external pads) set `auto_manage: false` and target `xb360`. `zlyme-input` then sets `ManageAllDevices` and keeps one composite per player controller. It re-enables management if InputPlumber restarts, and puts external controllers ahead of the built-in pad in player order. The built-in map sends D-pad buttons to hats, digital L2/R2 (`BTN_TL2`/`BTN_TR2`) to binary `ABS_Z`/`ABS_RZ`, and the printed A/B/X/Y buttons to Xbox A/B/X/Y on the `xb360` target. NextUI uses that virtual controller after it appears. Settings → Joysticks releases only the built-in composite, uses the physical pad, then reclaims it. MENU stays on that managed gamepad (`BTN_MODE` physically, Guide on the virtual pad). Volume, power, and the lid switch remain independent system inputs;
- lid switch (`gpio-keys-hall`, `SW_LID`);
- power key (RK817 `rk805 pwrkey`);
- volume keys (`gpio-keys-volume`) and MENU+volume brightness;
- NextUI `my355` platform code;
- `zlyme-keylidmon` while a pak or ZlymeUI owns the screen. It is Class A on the product image because it hosts NextUI's msettings shared memory. Its MENU state comes from the virtual Guide button. Volume, power, and the lid stay on their own devices;
- `zlyme-pak-hotkey` exits a pak on MENU+START from one virtual controller. It does not combine those buttons across two controllers. It reads only InputPlumber `xb360` targets, so the MENU+START exit needs InputPlumber running.

`zlyme-input` installs one SDL mapping file at `/usr/lib/gamecontrollerdb.txt`. Session, RetroArch, PortMaster, Pico-8, VTree, and the pinned NextUI platform read that path through `SDL_GAMECONTROLLERCONFIG_FILE`. There is no second copy. The Miyoo, virtual Xbox, and retrogame lines are Zlyme mappings. The four Switch Pro lines are the SDL_GameControllerDB entries named in the file.

The physical driver leaves Linux `flat` and `fuzz` at 0. A nonzero `flat` would add a second deadzone in a consumer that honors it, and a nonzero `fuzz` filters axis changes in the input core.

These are board/platform responsibilities.

Frontend and emulator launch code should consume normal Linux input/SDL interfaces rather than Miyoo-specific sysfs or GPIO knowledge whenever possible.

### Sleep and suspend

NextUI owns sleep while `nextui.elf` is on screen. `zlyme-keylidmon` owns it while a pak owns the screen, and while ZlymeUI is the foreground shell. Both use the same suspend helper and radio ordering.

- NextUI, power press: `PWR_sleepNow` mutes audio, turns the backlight off, sends `SIGSTOP` to `zlyme-keylidmon`, sets CPU powersave, syncs, runs `zlyme-radios pre`, then runs the suspend helper. Holding power for 1 s powers off instead.
- NextUI, lid close: `PWR_sleepNow`, the same mem path as a short power press. A second close while the lid stays shut does not stack another request. The one-second resume guard drops a lid edge as well as a power edge.
- NextUI, screen timeout: `PWR_sleep` is hybrid sleep, with the screen and radios off while it waits for a wake input. After the suspend timeout it enters the same mem suspend, unless the device is charging or USB keep-awake applies.
- ZlymeUI, screen timeout: the shell blanks through `zlyme-brightness`. After the stored suspend timeout it writes `/run/zlyme/idle-suspend`. `zlyme-keylidmon` consumes that request only while ZlymeUI is the foreground shell, then runs the same governor, radio and `zlyme-suspend` sequence. Charging is `/sys/class/power_supply/charger/online` equal to `1`. USB keep-awake reads `keep_awake_usb` from `/storage/.config/zlyme-ui/shell.conf` and a UDC state other than `not attached`. Either exception leaves the request in place so suspend can retry after unplug. After those checks, `zlyme-keylidmon` unlinks the request, and it does not enter mem when that unlink fails. Lid, power and idle mem also unlink a leftover request so a wake does not immediately suspend again. Wake input, later activity, and shell start unlink the request. This is not a second suspend daemon, and it does not write `mem` directly.
- Pak on screen, power press: `zlyme-keylidmon` runs `zlyme-governor idle`, `zlyme-radios pre`, the suspend helper, then `zlyme-governor resume` and `zlyme-radios resume`, and ignores the wake press for 1 s.
- Pak on screen, lid close: the same mem sequence as the power press. A close while that period is already asleep does not request mem again. Opening the lid clears the period. The hall node is unchanged. On the installed candidate, one lid open woke the device after that close. A long suspend was not part of that check.

The suspend helper is `package/system/zlyme-session/suspend`, installed as `/usr/sbin/zlyme-suspend`. NextUI's `BIN_PATH/suspend` is a symlink to that command and retires with the NextUI adapter. `zlyme-keylidmon` calls `/usr/sbin/zlyme-suspend`. The helper syncs and writes `mem` to `/sys/power/state`. A failed write is the helper's exit status. NextUI's `PWR_deepSleep` returns failure when that status is non-zero. `zlyme-keylidmon` records the status and still consumes the one lid request, so a lid that stays closed does not ask for mem again. It leaves an existing RTC wake alarm in place. Published `zlyme44` clears any RTC wake alarm, then programs a relative alarm of 86400 s before it syncs and writes `mem`. That timer is software policy left over from the 2026-09-13 timed-suspend test (`083e8061c47354325e7356966541642bb3062cfe`). No Miyoo Flip hardware limit of 24 hours is documented, and a full 24-hour suspend was not part of hardware acceptance. Normal wake sources (power button, volume keys, lid open) are separate. Published `zlyme44.2` does not read, clear, or program `/sys/class/rtc/rtc0/wakealarm`. An alarm programmed on purpose is preserved. RTC support stays in the kernel, and an RTC wake remains a valid hardware wake source. That helper was device-accepted in the unpublished `zlyme44.1` source at `6a398b311310246ef6a5515ed72805c6f58d787d` and shipped in `zlyme44.2`. The helper in this tree is that same program. The acceptance record is in `docs/MAINTENANCE.md`.

`zlyme-radios pre` stops Bluetooth before Wi-Fi: it saves the BlueZ store, then stops `bluetoothd` and Wi-Fi. Bluetooth goes first so `rtl8733bu_power` can cut the combo chip in its late suspend phase without hanging `hci_dev_close`. `zlyme-radios resume` starts Wi-Fi first, then `btusb` and `bluetoothd`, and reopens the DMC range once. NextUI runs `zlyme-radios resume` in the background. `/tmp/zlyme-keep-emu` still suppresses a library rescan while a test holds it. The 25-second hold that existed for `zlyme-btsink` is gone.

Kernel patch `9901` disables async suspend/resume by default. On the Flip, mem suspend is BL31 deep suspend (see "Deep suspend" below).

## 11. Frontend and PAK runtime

Zlyme owns OS policy and the application lifecycle independently of the frontend. The product default remains `/usr/bin/nextui.elf`. The product defconfig also builds `/usr/bin/zlyme-ui` (C++17, RmlUi, SDL3); the minimal defconfig does not. A native-only development image installs `/usr/share/zlyme/frontend` containing `name=zlyme-ui`. `S28minui`, `zlyme-session`, and `rc.late` read that marker, and the session runs `/usr/bin/zlyme-ui --shell`. The product image does not install the marker, and a missing `nextui.elf` does not select the native shell. Native startup writes the neutral Flycast and PPSSPP defaults. It does not write Flycast's NextUI compatibility copy or `minuisettings.txt`. NextUI startup still writes those. `S15bootpart` still creates `/storage/.config/nextui/shared` and `/storage/.config/nextui/my355` in its background seed, and `zlyme-session` creates those same directories before a pak starts. If either path is not a directory, `zlyme_before_pak` refuses the pak. A native refusal uses the ordinary pak-failed handoff. Session startup does not exit for that failure, because a non-zero session exit leaves the lock owner record. `zlyme-timezone` may write `localtime` there because `/etc/localtime` points at that file. An explicit `ZLYME_FRONTEND` still overrides the marker. The tracer and standalone shell are not authorized launch frontends. Source and host validation are not acceptance of a native product root or handheld display.

### Native frontend

The native shell uses one parent-relative RML/RCSS hierarchy and the existing SDL event path. C++ owns values, focus, selection, navigation and actions; RmlUi lays out the document. The default logical composition is 640×480: a 64 px rail, a flexible stage with a 32 px footer, a 320 px list column, 54 px game rows, and a centered 480 px launch panel over a viewport shade. Artwork is anchored inside the canvas. List rows take their parent's width. Systems, Games, Collections, collection contents, Recently Played, Tools, Settings, About and the specialist panels reuse one presentation contract; their actions remain distinct. Ordinary navigation and action rows are 54 px high with 30 px primary text. Label-and-value rows normally keep 22 px label and value text. In the packaged Settings family, the primary label uses the ordinary 30 px size and the secondary value stays 22 px; the columns have 320 px and 216 px widths on the wide page. A headed page with help windows six rows. Games, Collections, collection contents, Recently Played, Search, Tools and Overlays window seven rows. The library list windows eight rows. Native Music keeps the 320 px list so the cover stays in the artwork pane. Search keeps a 22 px title and 15 px secondary detail. The default theme loads Atkinson Hyperlegible Regular and Bold, with DejaVu Sans as the fallback face. Appearance can select DejaVu Sans. Selected rows share the same radius, fill, contrast and selected weight. Long labels truncate with an ellipsis. The rail's status group is anchored at the bottom, and unknown and unavailable radio icons preserve their 22 px slots without drawing. Quick Menu uses 52 px sliders and 100 px tile rows separated by 8 px margins; the selected RmlUi pin does not implement the needed column flex gap. Slider fill is relative to the track; the 18 px thumb travels within the track minus its own width. SDL3 owns the future physical-display scaling boundary, not a second RmlUi scale or frontend. Alternate logical contexts are host tests, not HDMI support.

The default theme uses Atkinson Hyperlegible and the approved visual roles, not NextUI's palettes. Standard glyphs use Tabler Icons v3.59.0, commit `c703485ba549bed90bbaae32d87b74f794f97f9f`, as transparent PNG masks tinted by RCSS. The logical sizes are 34, 28 and 22 px. The selected SVGs, MIT notice, conversion and font/color provenance are in `package/system/zlyme-ui/theme/`; SVG sources are not installed. Absolute artwork sources retain their leading slash. The modal shade covers the underlying frame, and the launch action fills the panel content width.

The shell opens the system list. Rail focus is distinct from content focus; entering a section from the rail does not activate a row. The rail stops are Games, Tools, Settings, and Quick. Home remains a development document, not a product navigation stop. Back and Quick Menu restore the originating page and focus. The keyboard, D-pad and left stick dispatch the same typed core actions where applicable. Held Up, Down, Left and Right repeat for the D-pad and the left stick after the original NextUI 300 ms delay and 100 ms interval. The left stick uses press and release hysteresis; the right stick is unused. Held directional input stays suppressed across a screen change until release. Confirm, Back and the other buttons do not repeat. `shell_view` owns the event loop, catalog selection and session handoff. `shell_games` provides the text keyboard, search and alphabet picker; `shell_art` fits covers inside the stylesheet-owned pane. A opens a system, collection or Recently Played list, or immediately launches the selected ROM through the existing `ZLYME1` launch record. Nested ROM directories stay concatenated in that system list. Y opens the single-column Options page for the selected ROM, or for a system when that system belongs to one durable library. When a system spans more than one durable library, Y first asks which library to edit, names each library root, and does not guess or write every library. Confirm opens that library's system Options and stays in the shell. A ROM whose parent directory is not the system directory can open Folder Options from that page. Options keep emulator and governor drafts until Save. Inherit clears that override. An inherited emulator is launched, not replaced by the table default. Favorite and named-collection actions live on that page. Destructive ROM deletion stays unavailable. X opens Search. Inside Search, X opens the alphabet picker. Search folds Unicode case and accents without using the folded text as an identity. Results show the system and source and use the exact game in the applied catalog. A replaced publication invalidates the search results. After a launch from search, a return restores the query and selected result when the catalog identity still matches. Alphabet jump moves to the first match without reordering. Recently Played retains its chronological order. Emulator and governor lookup each walk a ROM override, then the nearest folder override, then the system override, then the default policy. An inherit or empty field does not hide a parent value for that field. A saved governor is written into the launch metadata and exported as `ZLYME_GOVERNOR`. Favorites use `<library>/Collections/Favorites.txt` in the existing one-path-per-line collection format. Adding a favorite writes that file only when the live owner and game volumes are still the durable identities from the scan. Removing a favorite or a collection row asks for confirmation, rechecks the stored line, owner volume and resolved game volume at confirm time, and never deletes the ROM or saves. A changed selected row, an unrelated collection-file edit, or a replaced volume fails closed. Volume identity is rechecked immediately before publication. A publication that returns `Uncertain` stays visible and is not reported as success. Card removal between that recheck and rename remains an exFAT race. A failed publication stays on the confirmation and does not claim success. Duplicate filenames on separate cards stay distinct. Native resume is not a Phase 21 requirement. Shutdown and Reboot are Quick Menu actions; the shell publishes the existing power flag and does not call `poweroff` or `reboot`. `--demo` exposes diagnostic Status; the tracer remains the default without `--shell`.

The theme loader reads API 1 `theme.manifest` and bounded `tokens.rcss` from `/usr/share/zlyme/ui` or `/storage/.config/zlyme-ui/themes/<id>`. The packaged default also supplies `shell.rml` and `shell.rcss` through that same loader. The default theme keeps the approved rail, Settings, Tools, Quick Menu, status, dialogs and recovery. A later bundled variant may change Games presentation only. An installed third-party theme may still replace the whole shell. Harbor is a full-shell API fixture, not a bundled product layout. Palettes stay separate from layout. The core binds a fixed set of semantic element IDs; a theme may move those elements. Required IDs are taken from parsed start tags, not from comments or duplicate attributes. An installed package may replace `shell.rml` and `shell.rcss` when the document keeps every required ID once, names only relative theme assets, and contains no script or event handler. Theme files resolve inside the active theme root, then the packaged default. Absolute image paths set by C++ stay readable when they are regular files outside `.config`. Installed packages can also select bundled layouts and a bundled badge and override validated semantic colors and radii. They cannot supply executable events, arbitrary resource paths or scripts. Partial tokens inherit the bundled default. An invalid or incompatible package falls back without rewriting the saved preference. Appearance stores theme, font, selected weight, palette, Recently Played visibility, folder backgrounds and prompt style in `/storage/.config/zlyme-ui/appearance.tsv`, through the bounded text-store writer. Palettes are Theme, Zlyme, Night, Paper and Custom. Night reuses published Tokyo Night colors under that theme's MIT notice in `theme/TOKYO-NIGHT-LICENSE`. Paper is an original Zlyme palette. Both are recorded in `theme/PALETTE-PROVENANCE`. Custom colors keep a candidate only when the contrast checks still pass. The nineteen NextUI palette files stay in the NextUI package and are not imported. Themes do not own navigation, credentials, or privileged actions. System artwork, folder backgrounds, ROM covers and overlay previews are aspect-fitted inside the stylesheet-owned pane. A later paint reads that pane from the stylesheet again. A failed dimension read hides the cover and does not stretch it to the pane. Folder backgrounds honor a local `bglist.png` or `bg.png` beside the selected ROM when enabled.

The Tools menu lists RetroArch, PortMaster, USB Transfer, Overlays, ZcrapeGoat, Moonlight, Music Player and Files. Files keeps VTree and stores its configuration in `/storage/.config/vtree`. A missing folder copies `/storage/.config/nextui/shared/vtree` once, under a lock, without following a symlink, publishing a leftover migrating directory, or deleting the legacy source. That launcher copy is temporary and retires when `zlyme-migrate-45` owns the 21H upgrade; `package/system/zlyme-migrate-45` provides the isolated migrator binary and stays dormant (never auto-invoked on boot or OTA) during coexistence. Identity conversion copies `libraries`, `library-volumes` and `/run/zlyme/bios-generation` under the generation lock, then releases that lock. Duplicate roots, repeated UUIDs and a changed publication refuse native prefs and recents. `--resume-identity` merges recoverable legacy rows through the permanent prefs and recents parsers. Native keys win. Recents identity is volume plus relative path. A malformed or newer live table is refused. Music Player compiles against Zlyme's standalone SDL2 adapter (`package/system/music-player/zlyme_shim/`) without NextUI SDK objects or `libmsettings`. Moonlight requires both `/usr/bin/moonlight` and `/usr/lib/zlyme/moonlight/zlyme-moonlight-ui` for native sessions (`ui.conf` under `/storage/.config/moonlight/`, pairing keys untouched in `keydir`), while retained NextUI sessions keep `moonlight-pak`. A missing PAK or backend stays unavailable. Native Overlays is available when `zlyme-overlays` and `zlyme-overlay` are executable; it does not require the card Overlays PAK. Native ZcrapeGoat opens a queue page when the installed binary or the host tool-root helper is executable. That page reads `--queue-status`, can prepare and start the existing queue, and asks `--queue-stop` only after confirmation. Prepare, start, stop and standalone handoff take `daemon.op`. Prepare constructs pending items and does not start workers. Only an approved Start begins native execution. Inspection, restoration and execution use one queue decoder. The digest is taken from the same bounded snapshot. Prepare publishes `queue.json`, `queue.volume` and `queue.commit` as separate files. Start and standalone restoration require a matching commit. Execution binds that volume identity for the session. Restoration does not delete `queue.volume` before that bind. `--libraries` reads roots and volumes under the generation lock. Prepare and start carry the library volume from `library-volumes`. A replaced card is refused at prepare, start, download and publication. Publication rechecks the volume after transfer and before rename. A temporary file is not removed from a replacement card. A pre-publication check does not close every physical-removal race between that check and the write. A stop request is not reported as a completed stop. The standalone SDL2 scraper remains a temporary fallback until the retained scrape workflows and the Flip data-safety gates are accepted. Native Moonlight lists saved servers from `ui.conf` off the frame thread, can discover `_nvstream._tcp` through `avahi-browse`, and can add a typed host. Confirm on a server reads the existing `list` application output. Pairing uses the existing `pair` client and shows the PIN. A saved server can be forgotten without touching `keydir`. Stream resolution, frame rate and bitrate write `ui.conf`. Streaming writes a one-shot request and launches the existing supervised Moonlight session, which execs `--stream`. The standalone Moonlight UI remains available. Native Music Player starts `zlyme-music` against `/storage/Music` or `/storage/Podcasts`. The helper scans with the existing playlist engine, publishes a complete status record, and accepts one command at a time. Embedded MP3 APIC and M4A cover art come from that same player. The player rejects a cover larger than 2 MiB or 1024×1024 before decoding. The M4A parser keeps the remaining cover payload after the data-atom header. The helper publishes `art-<generation>.png` only when the loaded track or cover changes, and the status record names that generation. Playback-position updates do not rewrite the artwork. A missing, failed or rejected cover clears the published file. The helper writes that status before it acknowledges a command, so a status read after the acknowledgement cannot restore the previous track or cover. Decode and publication stay in the helper, off the render thread. The native page lists actual folder and track names, shows a relative folder path and elapsed/total time from the millisecond player values, paints the current cover when one is present, and releases the previous texture when the published file changes. Previous and next use that playlist. Back leaves a child folder before it leaves the page. Command delivery waits off the frame thread. Each visit owns a session directory, and status from another session is ignored. A delayed status read cannot restore artwork after the page has changed track. After a play, stop, previous or next command, the page ignores a status poll until that command finishes. A later poll still updates time and state when the file and artwork generation stay the same. The helper acknowledges `ok`, `failed` or `rejected`. A timeout leaves the outcome unknown and does not retry a non-idempotent command. The helper lives only while that page is open. Leaving the page sends SIGTERM, waits a bounded interval, then SIGKILL if needed, reaps the child, and removes the session directory, including artwork and temporary files. Failed startup and helper death take the same cleanup. The helper also exits on SIGTERM and when its parent dies. A status poll does not drop Confirm. Volume stays in Quick Menu. Network artwork fallback stays with the original Music Player settings and is not started by the native helper stubs. The standalone Music Player remains available. Confirm on Music Player, Moonlight and ZcrapeGoat tries the supervised standalone pak first. The native panel stays as the recovery path when that launch cannot start. After a started Tool fails, Confirm opens that same native page from the remembered tool identity. Library publication may consume `/run/zlyme/ui-return` before that Confirm. `tool_menu` writes the existing native launch record; the supervisor returns to the launched row. The product shell writes that record to `/tmp/next`. A host test may override the path. Native Overlays stays in the shell and uses `zlyme-overlays` for catalogue, preview, folder choice and install. That command writes the existing overlay files and `zlyme-overlay` assignment. It does not call `minui-list` or `minui-presenter`. A missing assignment backend, a truncated or malformed catalogue, a path outside the listed libraries, a non-durable volume, a failed preview, or a failed publication is not reported as success. A catalogue or preview request keeps already listed rows movable. Back or Menu cancels that helper and can leave the screen without waiting for the download bound. A cancelled result does not replace the list. The catalogue is a JSON tree. Folder search covers every published library. The destination library is taken from the published library list and is not replaced with `/storage`. Volume identity is read at the start of install and again immediately before assignment. Catalogue and folder labels are escaped before they enter RML. The catalogue list windows seven rows and can move past the first seven. Installation stays disabled until the preview file decodes as a PNG or JPEG no larger than 4096×4096. A failed install image check does not leave the rejected payload on the library. Overlay images remain attributed to their original creators and are not bundled. During native sessions (`ZLYME_SESSION_FRONTEND=zlyme-ui`, or `/usr/share/zlyme/frontend` when unset), the USB PAK execs the native USB screen as its session leader, and `portmaster-launch`, `ra-run`, and standalone emulator launchers skip `show.elf` and `zlyme-bcsh`. `zlyme-usb-transfer` owns attachment, export policy and the detached reaper. Its native Start and Stop check the group leader identity under the lifecycle lock. A native Start cannot adopt an existing session, and native Stop cannot stop another owner. The screen distinguishes waiting, bound and host configured and does not leave an owned transfer on normal Back until Stop is verified. Its native page keeps Port, State and Host as label-and-value rows, and Start, Stop or Refresh as ordinary navigation rows. NextUI keeps its existing presenter path. The native screen does not restore `minui-presenter`. On a dev-only coexistence image (`configs/zlyme_my355_coexist_defconfig`, stamping `/usr/share/zlyme/coexist-dev` with `mode=dev-coexist-zlyme-ui`), `zlyme_selected_frontend` in `/etc/zlyme.conf` defaults to `zlyme-ui` and honors a verified non-symlink regular `/storage/.config/zlyme/dev-frontend` file (`nextui.elf` or `zlyme-ui`); product and native-only images ignore that file.

Ordinary Settings navigation uses the same 54 px, 30 px row as Games and Tools. A label-and-value row keeps the label on the left and only the current value on the right, for example HDMI and On. Appearance uses that label-and-value row. Left and Right change an Appearance draft. Confirm saves it. Back restores the saved value. Left and Right change a draft. The draft is marked unsaved until Confirm. Confirm saves a changed value or opens the submenu. Confirm on an unchanged value does not write. Confirm on an unchanged HDMI, undervolt, OTG or second SD value retries overlay preparation without rewriting the preference. Back restores the saved value. The other choices are not listed at the same time. A saved Wi-Fi country outside the short list stays visible and is not rewritten until a listed code is chosen. Confirm uses the C++ action, not the label text. Secondary detail stays in the footer unless the row itself needs a live value. Moonlight Forget server names the selected host. ZcrapeGoat Replace queue warns that unfinished work will be replaced. The 2026-12-22 two-list layout is superseded. Quick Menu still owns Wi-Fi, Bluetooth, SSH, Samba, Syncthing, volume and brightness. Calibration capture stays off until pad release and reclaim fail closed. Shutdown and Reboot still ask, then publish `/tmp/poweroff` or `/tmp/reboot` through an unpredictable temporary file before `zlyme-session` runs `zlyme-halt`. Power-button and lid sleep stay with `zlyme-keylidmon`. Native idle suspend uses that same owner after the screen blanks.

`settings_panel` maintains the Settings stack and serializes OS operations from `shell_settings` on its worker. Ordinary reads and actions are bounded. Accepted `apply-overlays` and `apply-logs` calls wait for the boot writer to finish instead of killing its calling process at a frontend deadline. Normal frontend exit joins the Settings worker; a stalled boot write can delay that exit. This is not a guarantee against process death, power loss or stuck storage. Network also reads proxy state from `zlyme-proxy get`, SSH password presence from `zlyme-ssh-auth status`, and Samba password presence from `zlyme-samba-auth status`. Proxy enable, protocol, host, port and test call `zlyme-proxy` and confirm with a later `get`. SSH and Samba passwords are typed on the Settings page and sent on stdin to `zlyme-ssh-auth set` or `zlyme-samba-auth set`. SSH clear uses `zlyme-ssh-auth clear`. Those reads and writes do not display the secret. Syncthing GUI user and password-set state come from `zlyme-syncthing-gui about`. The Syncthing password is not shown. Quick Menu remains the exclusive owner of the Wi-Fi, Bluetooth, SSH, Samba and Syncthing toggles. Wi-Fi uses `zlyme-wifi` for link, scan snapshots, saved profiles, reconnect by saved ID with the expected SSID, disconnect, forget by saved ID with the expected SSID, Wi-Fi diagnostics through `wpa_cli log_level`, and country readback. Forget asks first, rechecks that ID and SSID, and refuses a different profile that shares the SSID. `scan-details` reports radio off, a missing adapter, a service that did not answer, a missing `timeout` helper, a refused or timed-out scan request, a malformed snapshot, or a completed snapshot that names no access points. A country apply also requires `timeout` and does not run an unbounded `iw reg set`. Quick Menu remains the only Wi-Fi and Bluetooth power control. A new secured network is joined with `zlyme-wifi connect-psk`, which reads the passphrase from stdin. The secret is not placed in argv, logs, theme models or saved UI state. `set_network`, profile selection and `save_config` must succeed before association is confirmed, `connect-psk` returns that connect result, and confirmation requires the live SSID to match the selected network. The keyboard Case key cycles lowercase, uppercase and WPA symbols. Bluetooth reports live connection, paired devices, bounded discovery candidates and the active audio route separately. Forget removes the confirmed paired address through `zlyme-bluetooth forget` and then reads the paired list again. Bluetooth diagnostics and the old maximum sample-rate control have no current PipeWire or BlueZ owner; native Settings does not expose them. `zlyme-bluetooth scan` keeps the initiating `bluetoothctl --timeout 8 scan on` client alive for that window, with an outer 10 s bound. BlueZ 5.88 native `--timeout` completion exits 1. BusyBox `timeout` returns that client status. The helper accepts 0 or 1 and rejects the outer bound, a signal, and any other unexpected status. A `SetDiscoveryFilter` success or a zero client exit is not discovery. The helper requires `Discovery started`. Settings distinguishes a cancelled scan, a timed-out scan, a discovery start failure, a completed scan with no devices, and unavailable device enumeration. Discovery stops by ending the owned client. A Settings cancel or timeout kills the helper, so a watchdog and `zlyme-bluetooth scan-off` stop that owned client. A later `bluetoothctl` process is not assumed to stop another client's discovery session. Pairing starts only from a discovered address. A started pair is not described as cancellable. Quick Menu remains the exclusive Bluetooth radio toggle. Both frontends use the OS-level radio operations described in [Wi-Fi and Bluetooth](#wi-fi-and-bluetooth). Quick Menu presents the saved and effective state separately and keeps an accepted helper pending until the bounded worker finishes. Audio separates the saved sink preference from the active output and requires a valid `zlyme-audio get` before writing and on readback; volume stays in Quick Menu. System uses `zlyme-timezone` for zone changes and `zlyme-ctl` for HDMI, LED, ZRAM, panel refresh, HDMI display resolution, GPU, undervolt, OTG, second SD and requested boot logs. Each write is confirmed with a later `get`. GPU, undervolt, OTG, HDMI and second SD accept only `libmali` or `panfrost`, `off`/`l1`/`l2`/`l3`, and `on`/`off`. A supported value is saved through `zlyme-ctl`, the command must finish, and the saved value must read back exactly. Only then does Settings invoke the matching apply. A failed preference write or a failed readback does not call `apply-overlays` or another runtime apply. GPU is saved and takes effect on the next boot. HDMI, undervolt, OTG and second SD then call `zlyme-ctl apply-overlays`. Confirm on an already saved overlay flag retries that preparation without rewriting the preference. A saved flag is not live hardware state. Those saves report `Saved. Restart to apply.` Overlay preparation failure is partial. Native Settings captures a `zlyme-bootcfg` snapshot when the Settings family opens. Leaving that family while `zlyme-bootcfg dirty` reports a change asks `Restart to apply changes?`. Restart arms `/tmp/reboot`. Later leaves Settings. LED, ZRAM, logs, panel refresh and HDMI display resolution call the matching `apply-*` command after the same verified save. A saved flag whose runtime apply failed is not reported as complete success. `apply-refresh` and `apply-hdmi-mode` fail when no matching connector accepts the write. An empty saved HDMI mode is shown as the first listed mode; Confirm saves that shown mode. System Backup now calls `zlyme-config-backup backup` on the Settings worker, requires `backup=staged` from that operation, and then confirms `backup=present`. A pre-existing archive is not success for a new backup. The archive includes configuration and credentials. It is not a full-card or ROM-library backup. Restore stays unavailable. Update reads `zlyme-update status`. Cancel takes `update.lock` and refuses a staged pending root. A queued tar is renamed to `.tar.cancelled` so boot apply no longer treats it as queued. Cancel refuses to overwrite an existing cancelled archive. The Settings root is Network, Games, Appearance, System, Update and About. Games opens RetroAchievements first, then the original cleanup and reset actions in their retained order. Native empty-system visibility, game notifications and game-notification duration follow those actions, with Games defaults at the end. Cleanup and reset dry-run or ask first, then apply through `zlyme-game-cleanup` or `zlyme-reset`. Reset Games defaults restores empty-system visibility and the save, load, screenshot and game-notification defaults. It does not delete a configuration directory. System opens Display, Joysticks, Storage and Advanced first, then Audio, Status LED, suspend timeout, clock, time zone, haptics, USB keep-awake and configuration backup. Display holds panel refresh, screen timeout, HDMI display resolution and its scoped Reset to defaults. Restore backup is an unavailable status row, not an enabled action. Reset Display defaults restores screen timeout and panel refresh. HDMI mode stays. Reset System defaults restores clock, 24-hour time, haptics, suspend timeout, USB keep-awake and LED battery. Screen timeout belongs to Display defaults. Both timeout selectors retain the pinned NextUI 5–600 s choices, with Never as the native disabled state and other valid saved values preserved. Haptic feedback is stored and shown as having no runtime owner. Volume stays in Quick Menu. Time zone stays on the Time zone page. Panel refresh saves `zlyme-ctl` `refresh` and then calls `apply-refresh`. Display resolution lists `zlyme-ctl hdmi-modes`, saves `display_mode`, and then calls `apply-hdmi-mode`. Advanced holds GPU, CPU undervolt, ZRAM swap, USB OTG, HDMI port, second SD slot, second SD listing, system logs, Recovery, Reset Settings and Factory Reset. Reset Settings and Factory Reset stay unavailable. About reads version, hardware, OS, kernel, IP address, BusyBox, and SSH, Samba and Syncthing account and password-presence when that page opens. It does not show secrets. Those helper reads run on a bounded worker. The first About paint shows Loading for unread helper fields. A failed helper is Unavailable. Those helper reads stay off the first-present path and off the frame thread. About and Storage use the same label-and-value list as the other Settings pages. About windows six rows and scrolls so every field remains reachable. Back from About restores Settings and the six Settings rows. RetroAchievements user name and password rows show `Not set`, the stored user name, `Set` or `Empty`. They do not show a credential or claim authentication. An inherited Options emulator shows the inherited name and does not repeat `default`. System settings store clock, haptics and timeouts, and Games settings store empty-system visibility, in `/storage/.config/zlyme-ui/shell.conf`. That file uses schema 1, rejects duplicate or malformed fields, keeps unknown keys, and refuses a higher schema. A Settings write locks the file, rereads it, applies one field, and publishes. Save, load and screenshot notifications write `/storage/.config/zlyme/ra-policy`. RetroAchievements writes that same policy file under a lock. A first write imports only the intended RetroAchievements keys from `minuisettings.txt`. Changing the user name or password clears the stored token. A present token is not authentication. Challenge indicators write `raChallengeIndicators`, which `zlyme-ra-policy` maps to RetroArch `cheevos_challenge_indicators`. Progress notifications are on or off; RetroArch reads `cheevos_visibility_progress_tracker`. Game notification duration writes `notifyDuration`, which the policy maps to screenshot duration. Unlock timing stays with RetroArch. Authenticate and Sync offline unlocks call `/usr/sbin/zlyme-ra-account`. Production account paths and the RetroAchievements API URL are fixed. Host tests patch those module paths. That helper reads the policy file, or the inherited `minuisettings.txt` credentials when that policy file is absent, posts login and award requests through curl `--config` so secrets stay out of argv, and writes a 0600 token only after a verified login. A first token write imports the intended RetroAchievements keys into `ra-policy`. Changing the user name or password still clears the stored token. Sync submits inherited softcore ledger unlocks, treats `User already has` as success, appends a SYNC_ACK, and keeps hardcore, unknown and malformed records. Ledger records have no username, so ownership is `/storage/.config/zlyme/ra-ledger-owner`. Sync fails closed when that owner is missing or belongs to another account. The first successful Authenticate binds an unbound ledger to the authenticated user name. A later Authenticate of a different account stores that account's token and does not rebind the ledger. Sync then fails closed. Sync reports success only when no inherited softcore unlock remains pending. RetroArch 1.22.2 and its bundled rcheevos retry an award while the client is alive; they do not keep a durable offline unlock ledger. Inherited-ledger sync does not generate new offline unlocks. Reset RetroAchievements defaults restores enable, notices, challenge indicators and progress. Game-notification duration belongs to Games defaults. Account credentials stay. Screen timeout blanks the panel through `zlyme-brightness` off the frame thread. Blank and unblank complete separately. Wake input is consumed while the display is blanked, blanking, waking, or in a failed transition. A failed unblank keeps the display uncertain and retries unblank. Held wake input stays suppressed until release. After that blank, a non-zero suspend timeout asks `zlyme-keylidmon` to enter the existing suspend sequence. Recovery reads `zlyme-preloader status-machine`. Arm and restore stay unavailable. Storage lists published library roots with scan and volume-identity state, PortMaster location through `zlyme-portmaster-root`, and Create game folders through `zlyme-library-populate`. Folder creation runs off the frame thread. Format and eject stay unavailable. A cached row is not proof of a mounted or writable card. Native Settings does not format, eject, restore configuration, write a preloader, or run Reset Settings or Factory Reset.

Native Update saves the release channel through `zlyme-ctl` with readback. An explicit check runs `/usr/sbin/zlyme-release-preview --native-check` on the Settings worker. `zlyme-session` installs that link and the one shared `/usr/share/zlyme/github-release.py` resolver; the retained NextUI still uses the original path. Native check reads public HTTPS metadata into a private temporary directory, chooses full or matching-base delta using the existing manifest resolver, writes a bound selection, and returns bounded display records for release, comparison, transport size and notes. It does not expose a URL or authentication token. Native check also downloads the checksum sidecar and binds `TAR_SHA256` to that selection. Download uses the bound selection, verified HTTPS, exact size and the bound digest, then `zlyme-update queue`. A later checksum file that does not match the bound digest is rejected. Resume keeps a matching `.part`. Cancellation is observed through checksum download, hashing, archive inspection and the recheck immediately before queue publication. Queue publication is the commit. A cancel after that commit reports the queued state. Battery capacity must be an integer from 1 to 100. Missing, malformed, zero or out-of-range capacity fails closed. Charging is only `/sys/class/power_supply/charger/online`. A delta is refused unless the selected base hash, bound installed hash and current installed root are the same 64-hex digest, and that check is repeated immediately before commit. `zlyme-update` independently refuses a delta whose base does not match `/boot/zlyme`. Production download uses the fixed stage, selection, battery and helper paths. Host tests patch those module paths and the update helper. A later latest release does not replace a confirmed selection. Development and coexistence images refuse to queue a production transition. Reboot now arms `/tmp/reboot`. Later leaves the queued archive. Missing or invalid metadata fails the check. A successful queue cancellation requires a subsequent successful status read with `queued=no`; a staged pending root is not cancellable here. Appearance Reset to defaults stages `ShellAppearance{}` in the existing draft. Confirm saves through the same bounded store and Back restores the active appearance; it does not reset other preferences.

Quick Menu level adjustments keep their row result and do not open the HUD. Shutdown and Reboot ask for a second confirmation, then write `/tmp/poweroff` or `/tmp/reboot` and leave the frontend. `zlyme-session` consumes that flag and execs `zlyme-halt`. The shell does not call `poweroff` or `reboot`. Sleep stays with `zlyme-keylidmon` and the power button or lid; Quick Menu does not start a second suspend. Native idle suspend also goes through `zlyme-keylidmon`. `zlyme-keylidmon` owns hardware volume and MENU+volume brightness. A key action and readback share a 1.5 s command budget; timeout kills the helper group. Lid and power remain on the same thread, and suspend itself is unbounded. While the native shell is foreground, it watches `/run/zlyme/osd` and shows the latest notice for 1400 ms, or `failed` when action/readback fails. Entering Quick Menu clears the HUD without replay on return. No HUD appears over an emulator holding DRM.

Controllers Values runs `zlyme-input status`, `zlyme-gamepad-cal sticks` and `zlyme-gamepad-cal show` on a bounded worker. Deadzone writes, rumble operations and reclaim use that same off-thread completion path. Leaving a controller page does not join that worker on the frame thread. A confirmed deadzone write is not cancelled by Back, and Back does not claim that the write was rolled back. `unavailable` means status could not be read; `manage=0` is management off, and `builtin=released` is a released composite, not a disconnected pad. An empty devices field reports no composites. Malformed, duplicate, multiline, truncated and failed records are not valid. Calibration-file validity follows the restore grammar; it does not prove a saved file was applied. Values lists management, the built-in pad, devices, raw left and right, final axes, saved files, and each active minimum, saved center, runtime center, maximum, source and deadzone on its own row, and scrolls when the rows exceed the page. Test sticks draws two live plots from the InputPlumber virtual pad. The source is the open gamepad whose device path resolves under `/devices/virtual/` and whose identity is the InputPlumber `Microsoft X-Box 360 pad` (`045e:028e`, version `0001`). That name and topology identify the virtual pad contract used here. They are not a separate InputPlumber ownership proof. A missing or ambiguous match is unavailable. Values lists virtual left and right axes separately from the raw UART sample. The page does not fall back to another controller. `zlyme-gamepad-cal sticks` remains the raw UART sample used by calibration. A missing, malformed, failed or stale sample is shown as that state, and the plots stay empty. Deadzone reads `zlyme-gamepad-cal deadzone`, which fails closed on a malformed, duplicate or out-of-range file, shows a preview, and writes `set-deadzone` only after Confirm. It distinguishes a saved file from the active sysfs value. Calibration opens a range and center preview from the raw stick samples. Save does not write a calibration file. Rumble reads `zlyme-gamepad-ff show`, which fails closed on a malformed `rumble.config`, then `save` and distinguishes a saved preference from a hardware apply. Interactive Release is unavailable: `zlyme-input release` stops the InputPlumber composite that can be driving the shell, and a confirmation dialog is not a recovery path. Reclaim remains available. Calibration capture still needs the built-in pad.

### Native library and launch identity

Browsing uses a library root and relative ROM path. A durable game key is the unique filesystem UUID plus that relative path (section 6). A cue or m3u is one library row, and its companion files stay hidden. Options for an m3u lists only validated members of that playlist on the same library. A cue does not list its tracks as discs. Absolute paths, traversal, symlinks, missing targets, and a non-durable volume are omitted. The playlist read is bounded to 64 KiB, 1024-byte lines, and 256 examined entries. Options shows at most four members and says when more cannot be shown. An oversized, unreadable, or malformed playlist shows that state. The read runs off the frame thread. The cached member list belongs to the playlist path, volume identity, and the applied library serial and generation. A later publication of the same path and UUID reads the playlist again. A finished read for another selection or publication is discarded. One obsolete playlist read may remain in flight while the current selection starts its own read. A blocked playlist read cannot be cancelled. Launch and Back stay on the 640×480 panel. Launch uses the playlist path unless Options has selected a validated member disc. That disc path is the ZLYME1 ROM and relative identity, still bound to the same library and volume. A missing or ambiguous UUID is not a durable identity; do not resolve another card's file at the same mount path. The current published catalog owns game lookup, artwork and the shared Options selection. Collections preserve the owner path and UUID, collection name, entry key and repeat count; the entry key includes the resolved game's unique volume. A generation change without the necessary UUID does not restore a replacement card's entry. An unavailable row remains unavailable, not the first game. A scan completed while Quick Menu is open reconciles the saved identity before the next game action. Launch requires the applied publication and current selection.

For a native launch, `zlyme-session` supplies a one-session token and checks the `ZLYME1` record with `/tmp/next.meta`. The companion binds the token, pak, ROM, library, relative path, volume, generation and emulator. A Tools launch binds the token and pak, with no ROM. The supervisor reads the publication under the lock, checks the mounted source with `blkid` after release, and rejects stale or ambiguous identity. The token is removed before the pak starts and is not inherited by the emulator. Each launch and sink relaunch revalidates the native identity. A zero exit without a launch record ends the native session. A rejected launch record never starts a pak. One rejected launch may restart the shell once, whatever the shell exit status. A second rejected launch stops the session unless a successful authorized launch has cleared that count. One unexpected nonzero exit with no launch record restarts the shell once in that session. A second such failure stops the session and records the status. A removed relaunch permit does not restart the shell. The return record can restore selection after an attempted launch; it is not proof of emulator execution. A Tools return restores the Tools list and the launched row. A native session does not call `show.elf`. FLASH and first-party Tools report a missing ROM, runtime or binary through the session `pak-failed` record when `ZLYME_SESSION_FRONTEND` is `zlyme-ui`, and keep the `show.elf` toast when that session frontend is NextUI. The image marker is the fallback only when the session variable is unset. A rejected native launch writes `/run/zlyme/ui-error` with `kind=launch-rejected`. An ordinary failed pak writes `kind=pak-failed`. The shell reads that path as a bounded regular file without following a final symlink, shows `Launch rejected` or `Game could not start` from a valid record, and removes the record only when the parent directory is owned by the shell user and is not group-writable or other-writable. A symlink, special file, oversized body, or untrusted parent produces no message. A successful authorized launch removes a previous error record. Status 125 does not start the shell again.

Backend choices use the installed system cores and the same writable-core precedence as `ra-run`: `ZLYME_RA_USER_CORES`, otherwise `$XDG_CONFIG_HOME/retroarch/cores` with `/storage/.config` as the default configuration root. The mupen64plus-next filename pair is the alias. A standalone pak does not execute `ra-run`; mentioning it in a comment is not a libretro launch. Native PICO requires both `pico8_64` and `pico8.dat`. The asynchronous probe distinguishes present, confirmed absent, pending and failed; a missing helper, malformed result, timeout or other process failure is not absence and cannot authorize `fake08` or `emulator=-`. Launch requires fresh evidence tied to the game, backend and publication. A compatible running display probe can become the launch probe; leaving Options other than for Quick Menu abandons the request and its result. A new confirm does not join that worker on the frame thread. Completion uses the existing SDL wake and pending result, not permanent polling.

### Native persistent state

The frontend owns two separate bounded game tables under `/storage/.config/zlyme-ui/` on the OS card, alongside the Appearance file described above. Each schema-1 game table has its named header (`zlyme-prefs 1` or `zlyme-recents 1`), tab-separated rows, and a final `end` line. The codec is UTF-8, LF, no NUL or raw CR, with `\\`, `\t`, `\n` and `\r` escaping. Maximum line length is 1024 bytes excluding LF; maximum file size is 64 KiB. Duplicate durable keys, invalid fields or incomplete files are rejected. Supported trailing fields survive updates. Newer schemas that parse are read-only; invalid, unreadable and newer files are not overwritten. A missing file differs from an unreadable one. Options says `preferences unreadable` when the preference file is invalid or unreadable, and that file also replaces a `default` or `not saved` suffix with `unreadable`. A newer schema is not rewritten. A stored row shows `saved` on schema 1 and `read only` on a newer schema when that backend is ready. A save in progress shows `saving`, and a rename whose directory sync failed shows `uncertain`; those two stay even when the backend is not ready. A durable game with no stored row shows `default`. A refused change shows `not saved`, except on an invalid or unreadable file, which shows `unreadable`. `saved`, `read only`, and `not saved` become `unavailable` when that explicit backend is not ready. An unsettled or failed PICO probe replaces the emulator line with the check text. Reads use bounded regular files without following a final symlink. Temporary files are not loaded; `.ready` is reserved for the committed migration generation.

The reader and candidate validator share each table's grammar. `text_store` owns the shared codec, bounded read and same-directory atomic publication. A candidate is validated and synchronized before rename. Failure before rename leaves the previous file. `Published` means rename succeeded and directory synchronization succeeded or was unsupported; `Uncertain` means the new file is live but directory open or sync failed. Neither establishes power-loss durability on exFAT.

- `prefs.tsv`: volume, relative path, emulator ID, optional trailing fields. Only an intentional Save on the Options page saves. Options Save and Orphan game preferences share `.zlyme-prefs.lock` beside that table for the whole read-modify-write. Orphan game preferences may remove a row whose ROM file is missing from a uniquely identified present library through `zlyme-game-cleanup`. A folder or system preference stays while that directory is present. That helper takes the legacy prefs lock first when the legacy file exists, then the native lock. A failed lock leaves both tables unchanged. An absent card, an unread volume, or an ambiguous volume stays. Invalid, unreadable and newer tables stay. Left and Right change a draft. Opening Options, scanning, displaying a default and launching do not save. Non-durable identity or stale publication is not written. A non-durable session choice is bound to the captured library, path and publication, not a persistent key. Display, cycling and launch use one synchronized preference snapshot. An unavailable explicit choice remains visible and cannot fall back to another backend. A save is off the frame thread, with an immutable game/publication request and a bounded queue of eight including executing work; same-key pending successors coalesce, different keys stay independent, and older completions cannot certify newer choices. Queue refusal or failed publication is not saved. Completed per-key results are bounded. The worker checks identity before and after reading, before calling the publication helper; this is not an atomic card-removal guard. The preference worker performs file I/O outside the shared UI/cache locks. Completion wakes SDL. Shutdown drains accepted requests to their outcomes before stopping the library worker.
- `recents.tsv`: volume, relative path, launch attempt, optional trailing fields. The native session alone consumes a valid `/run/zlyme/exec-confirmed` receipt. The frontend is the persistent writer for launch accounting. Clear Recents may replace a valid schema-1 table with an empty one through `zlyme-game-cleanup`. The helper checks that the NextUI recent list is writable before it empties the native table. A failed empty-table write leaves the previous native table. After that apply, the native session discards a leftover `/run/zlyme/exec-confirmed` receipt so it cannot restore the list. Invalid, unreadable and newer tables stay. Twenty entries at most, newest first, no timestamp or playtime. A confirmed launch moves the matching key to the front, preserving trailing fields. A receipt whose attempt is already present is consumed without moving it again. Publication failure or an invalid/unreadable/read-only table retains the receipt. Successful or uncertain publication consumes it. Recently Played appears when rows exist and Show Recents is enabled; hiding it does not stop recording. Main-thread insertion preserves the selected system in the unchanged library publication. Unresolved rows remain unavailable, with the basename shown; no substitute ROM is opened.

### Native launch accounting

`zlyme-session` owns the runtime receipt slot: `exec-pending` is armed for a validated native attempt with durable identity. The receipt is `zlyme-exec 1`, one each of attempt (32 lowercase hexadecimal digits), volume, relative, tag and emulator, then `end`. Duplicate, missing or malformed fields are not consumed. `zlyme-pak-spawn` owns the acknowledgement pipe and duplicates that write end onto a free descriptor of 10 or higher before the pak starts, so a launch script that reopens descriptors 0–9 cannot replace it. `zlyme-library.sh` takes the BIOS publish lock on descriptor 9 and closes that descriptor after the publish. If acknowledgement allocation, descriptor flags or environment publication fails, accounting is disabled and the authorized exec still runs. `zlyme-exec-ack` writes only to a FIFO, announces the absolute executable path, closes the acknowledgement on exec and reports failure. A regular file named by `ZLYME_EXEC_ACK_FD` is not written. The waiter confirms only when the complete valid path matches the still-running child image in `/proc/<pid>/exe`, then renames pending to confirmed. Pipe setup/read/write failure, malformed evidence or an unobserved image is not confirmation. Accounting failure does not stop an otherwise authorized exec; a failed nonblocking setup disables accounting rather than blocking cleanup. The helper restores the previous SIGPIPE disposition before exec. Confirmation is process start, not a rendered frame or gameplay. `native_started` only marks the attempted launch for return positioning. Sink relaunch uses the same attempt and cannot create a second receipt. RetroArch via `ra-run` and a standalone launcher that execs the named emulator through `/usr/share/zlyme/exec-emulator.sh` can confirm. P8 native execs the `pico8` wrapper, and that wrapper names `pico8_64`. Native `PICO.pak` execs the `pico8` wrapper, and that wrapper names `pico8_64`. BBS indexing runs after the pak returns. PORTS, FLASH and WINE keep their supervisor shells. For those launches `pak-launch.sh` sets `ZLYME_EXEC_EXPECT`. The waiter then confirms a session member whose start time still matches and whose executable is an ELF in that family: a PORTS ROM whose realpath equals the launched ROM, `ruffle-native.aarch64` or `ruffle-native-multifile.aarch64`, `wine`, `wine64`, `wine-preloader` or `wine64-preloader`, or `box64` whose command line names `/usr/lib/wine-amd64/bin/wine`. Product `/usr/bin/wine` execs that loader through box64. `wineserver` is also box64 and is not confirmation. A script port, a wrapper-only start, Weston alone, or an unrelated descendant is not confirmation. A process that exits before observation remains unaccounted. Naming a wrapper script still does not close the leader acknowledgement. A later confirmed launch can replace an unconsumed receipt. This is a bounded single-slot protocol, not lossless history.

### Native system controls and status

Quick Menu uses existing OS commands: `zlyme-audio`, `zlyme-brightness`, `zlyme-wifi`, `zlyme-bluetooth`, `zlyme-ctl` and `zlyme-net-services`. Opening it reads without changing settings. Volume is the saved active-route percent (not measured gain); brightness is the saved panel step displayed as step × 10. Wi-Fi and Bluetooth enable or disable run on a bounded worker. The row stays pending until that worker finishes. Closing Quick Menu does not cancel an accepted helper. Reopening Quick Menu reads the live saved flag and effective radio state. A hung helper still has a 30 s safety bound. That bound is not descendant containment. Helper diagnostics are captured up to 2048 bytes, because a normal init transcript can exceed 64 bytes and truncation is not success. Volume, brightness and saved-flag commands stay at 1.5 s. A press during opening read is deferred to its command, and pending replaces the settled value. A second radio transition does not start while the previous helper is still running. Each row owns its result; failed, unavailable, pending and completed reads stay distinct, and a failed or unavailable read does not display a stale verified meter or a successful tile. Refresh supersedes an obsolete result only for the rows actually read. The saved service/radio flag is distinct from live association, adapter or connection state. A blocked service is not running just because it is enabled. Radio readback uses the same exact `parse_link_line` as status; connected, disconnected, off, unavailable, pending and unknown differ. Power tiles are not active. Footer hints describe actual controls.

`zlyme-led status` reads Battery capacity and charging without LED discovery; unknown is not the LED watcher's fallback. Charging is confirmed by online 1 or Charging/Full. With no positive observation, an unreadable or malformed supply field or no negative observation gives unknown; otherwise Discharging, Not charging or online 0 gives noncharging. `zlyme-wifi link` accepts one known supplicant state: COMPLETED is connected, INTERFACE_DISABLED is off, other known states disconnected; failed read with a live supplicant is unknown. A bare interface without a supplicant is off; absent hardware is unavailable. `zlyme-bluetooth status` reads adapter Powered and Device1 Connected under that adapter, rejects non-boolean or malformed values, and does not infer a connection from power. Status commands are bounded (wpa_cli/dbus-send one second). The status worker reads at start and on its interruptible ten-second wait, independently of other fields. The clock uses localtime and the existing next-minute deadline. An unchanged reading does not rebuild lists or reset selection animation. Host fixtures and script interpreter are compiled out of the product. Host tests use real SDL3_image; the observed SDL software rasterizer corruption is not a reason to alter geometry or production graphics pins. Accelerated host acceptance does not establish exact prototype equivalence, physical scanout or HDMI. Remaining validation belongs to [Maintenance](MAINTENANCE.md) and the [Phase 21 plan](research/phase-21-plan.md).

### Shared PAK lifecycle

ZcrapeGoat is the built-in artwork, manual, and cheat tool. Its tree is a vendored upstream import plus ordinary Zlyme commits (including Zlyme's standalone SDL2 UI layer without NextUI Apostrophe headers), not a patch stack. It reads `/run/zlyme/libraries`. Artwork stays beside the ROM. Cheats stay on `/storage/Cheats`. `--queue-status` distinguishes a valid empty queue from an absent, unreadable, malformed or oversized snapshot. A status read does not remove daemon identity files. The native Tools page can prepare a queue and start the existing daemon. The SDL2 program remains a temporary fallback.

The selected frontend writes `/tmp/next` and exits to the session supervisor. The file is text, not a shell command:

```text
ZLYME1
1 or 2
/absolute/path/launch.sh
/optional/rom
```

The count is 1 for a Tool, Settings, or an assigned function button, and 2 when a ROM is passed. A newline or other ASCII control except a tab is not queued. `zlyme-session` rejects a file that is truncated, has the wrong marker, has a count other than 1 or 2, has any bytes after the last field, contains a NUL, contains an ASCII control other than a tab, or names an executable that is not an absolute `launch.sh`. The executable and the ROM are arguments of one fixed shell program. `PORTS.pak` and `WINE.pak` cleanup looks at that executable path. A ROM whose name contains those strings does not select the cleanup. The input filter is sourced inside the pak process. Settings does not get it. The proxy URL is taken from `zlyme-proxy get` inside that same process and exported only when the host and port match the helper's checks.

The launcher lifecycle is approximately:

```text
Selected frontend exits with a launch record
  v
zlyme-session validates the record, stops the splash,
and runs zlyme-drm-release to drop DRM master
  v
zlyme-pak-spawn creates the pak session and waits for that session
while zlyme-pak-hotkey watches MENU+START
  v
RetroArch / standalone / PortMaster / native application
  v
application exits
  v
session runs per-pak cleanup and restores runtime policy
  v
Selected frontend restarts/resumes
```

`zlyme-pak-spawn` publishes the leader only after `setsid()` succeeds and records both the leader's and its own `/proc` start times. `zlyme-pak-hotkey` opens and retains a pidfd for that exact spawn waiter before reading input. MENU+START signals only the waiter through the pidfd; the helper never targets the frontend or a numeric process group. The waiter owns bounded TERM/KILL cleanup of the recorded pak session. When the leader exits, it enumerates the original session. Zombies do not count as owners. A member is signaled only while its PID, start time, session, and process group still match, using a pidfd; it never falls back to an unchecked numeric PID. Enumeration errors, allocation failures, identity changes, and members that remain after bounded TERM and KILL waits return status 125. A pak's own status 125 is remapped to an ordinary launch failure so it cannot imitate that ownership result. PortMaster cleanup and Wine prefix cleanup still run. PSP, Flycast, and Dolphin keep their recorded mounts. `zlyme-session` writes `/run/zlyme/pak-cleanup-failed`, removes the relaunch permit, and leaves its loop before it reads `/tmp/poweroff` or `/tmp/reboot`. It does not start another direct-KMS frontend and does not run `zlyme-halt`. `zlyme-led watch` does not read that marker. A power cycle that does not depend on this session is the recovery path.

That ownership boundary is the session created for the launch. A process that deliberately creates a new session leaves it. PortMaster's known detached Wine and compatibility resources have separate recorded cleanup owners. Zlyme does not add a subreaper, global process-name killer, or launcher watchdog without runtime evidence that a supported port needs a broader boundary.

PAK and emulator behavior should be portable across devices where possible.

### Transitional NextUI adapter

The compatibility adapter remains while NextUI is the boot frontend. Its device-specific platform implementation belongs in a NextUI platform directory such as:

```text
workspace/my355/
```

`nextui.mk` builds the platform named by `BR2_PACKAGE_NEXTUI_PLATFORM`, so platform selection is part of the selected device configuration. `zlyme-session` still hardcodes `my355` (section 4).

NextUI selects `zlyme-artbook`. That package runs only on the build host. It installs the finished system and Tool PNGs, `special/recent.png`, and `special/tools.png` for the Tools root, at `/usr/share/nextui/artbook` in the root squashfs. The full card image stores that squashfs as `zlyme` on the boot partition, and the normal OTA carries the same `zlyme` member. The Flip does not download an artwork pack. User `.media` images and `/storage/bg.png` stay on the card. The minimal image does not build NextUI, so it does not install these files. `board/my355/assert-input-rootfs.sh` checks the packed squashfs when `BR2_PACKAGE_ZLYME_SESSION` is selected. A selected package with no session executable fails the image. The minimal image does not select that package. The native marker selects the shell checks. `nextui.elf` selects the NextUI path checks. The `nextui-session` compatibility name is not that choice. NextUI resolves Recently Played in this order: `/storage/.config/nextui/shared/artbook/special/recent.png`, then `/storage/bg.png`, then `/usr/share/nextui/artbook/special/recent.png`. A file left at `/storage/Recently Played/.media/bg.png` is not used. The folder can be absent. Only the firmware file reserves the name column. `zlyme-stock-seed` does not copy, delete, or rewrite that picture. `board/my355/post-update.sh` copies a regular file from the zlyme44.3 folder path into the shared override when the override is absent and the file is not one of the two built-in renders. It leaves the old file and the history list in place.

### Frontend source and Settings

Legacy frontend behavior comes from the `Zetarancio/NextUI` fork at the exact commit pinned by `NEXTUI_VERSION` in `package/system/nextui/nextui.mk`. The fork records its LoveRetro base in `UPSTREAM`. `nextui.elf`, `settings.elf`, the `PWR_*` sleep path, the my355 platform code, and the Settings menus (GPU, Joysticks, update, reset) live in that fork, not in this repository. The session is `package/system/zlyme-session/zlyme-session`. The NextUI package keeps the `zlyme/` helpers. `zlyme-session` installs the Tools seed at `/usr/share/nextui/paks/Tools`. `zlyme-emu-paks` installs the one Emus tree at `/usr/share/nextui/paks/Emus`, including `FLASH.pak`. Most of that tree is PolyForm Noncommercial. `PICO.pak` and `FLASH.pak` are MIT. The Ruffle runtime license stays with `ruffle-handheld`. `zlyme-session` installs `/usr/share/zlyme/ppsspp-binds.sh` and `/usr/share/zlyme/flycast-binds.sh`. `PSP.pak`, `DC.pak`, and `pak-launch` source those paths. There is no NextUI path for them. A NextUI change is a fork commit plus a pin change; native UI changes are local to `package/system/zlyme-ui`. `docs/MAINTENANCE.md` describes the fork workflow. The legacy copies of `rom-dirs.txt`, `rom-exts.txt`, `emu-defaults.txt` and `emu-alts.txt` under `/usr/share/nextui/` are installed from the neutral system tables. `zlyme-session` installs the one path `/usr/bin/ra-run`. The script was written in this repository and is not a NextUI upstream file. It calls the OS-owned `zlyme-ra-policy` and does not parse the settings file. If `MINUI_SETTINGS` is non-empty in the helper's environment, that path is the file it reads. If the variable is unset, the helper reads `/storage/.config/zlyme/ra-policy` when that path is a regular file and not a symlink, and otherwise uses the legacy `minuisettings.txt` path. When the selected path is not a regular file, the helper writes its built-in defaults and does not read either file. `ra-run` assigns the legacy path in its own shell and does not export that assignment, so an unset variable still lets the helper choose. An already exported `MINUI_SETTINGS` is replaced by that assignment before the helper runs. The launcher supplies RetroArch `--appendconfig` for achievements and notifications, save/BIOS directories, joypad routing and the content overlay. The launcher installation is frontend-independent. Its legacy settings fallback and the Emus tree installed by `zlyme-emu-paks` remain transitional dependencies of native RetroArch launches. During coexistence `emulator=-` allows the legacy `zlyme-prefs.txt` lookup; an explicit native backend exports `ZLYME_LAUNCH_EMU` and overrides it. The native shell neither reads nor writes the legacy file. Compatibility paths and adapters retire only after their consumers and migration requirements are resolved (21J1). The Settings interactions below describe the released NextUI frontend, not implemented native Settings screens.

Settings stores Zlyme policy as one file per flag, `/storage/.config/zlyme/<name>`, through `zlyme-ctl get` and `set`. Init scripts read the same flags with `zlyme-ctl want`. An empty or missing file means the default in `zlyme-ctl`, which matches the `S15bootpart` seed. The application proxy is one exception: one file, `/storage/.config/zlyme/proxy.conf`, read and written by `zlyme-proxy`. The updater asks that helper on each request. `zlyme-session` applies it inside the pak process at launch, from `zlyme-proxy get`, not by evaluating shell text. It is not a transparent tunnel. The helper creates that file with a restrictive mode when the filesystem can store one. `/storage` is exFAT, so the mode is not stored and is not a confidentiality control. The file has no credentials.

The SSH password is the other exception. `zlyme-ssh-auth` stores it as plaintext in `/storage/.config/zlyme/ssh.password`. A missing file is an empty password, and SSH stays enabled. OpenSSH accepts that empty password only when the shadow field is empty as well as `PermitEmptyPasswords`. A set password becomes a SHA-512 hash in a shadow built under `/run` and bind-mounted over `/etc/shadow`. The hash comes from `openssl passwd -6 -stdin`. `BR2_PACKAGE_LIBOPENSSL_BIN` installs that command; without it libopenssl is built with `no-apps`. The squashfs copy is not written. Only the root field changes. Settings → Network sets, changes, and clears it without a reboot. About shows the live value. About reads that SSH password and the Samba account file when the page opens, and again if you leave and come back. It does not read them on every redraw. The Samba account row is `zlyme`. The Samba password row is `zlyme` only when the stored NT hash is still MD4 of the UTF-16LE initial password, `(changed)` for another valid hash, and `(unavailable)` when the file is missing or damaged. The Syncthing rows come from `zlyme-syncthing-gui about`, once per opening. That is the same parse the init script uses. The account row is the GUI user. The password row is `(set)` when the parsed value is a bcrypt hash, and `(unavailable)` otherwise. An XML comment is not a username or a password. About does not display the hash, does not keep a second copy of either password, and does not start Syncthing. It does not edit Samba or Syncthing passwords. Clearing removes the password file only after the empty shadow field is written. If that write fails, the previous file and hash stay. Reset Settings and Factory Reset delete the file and restore the empty field. The exFAT mode is not a confidentiality control.

The updater's download confirmation and queued-reboot screen say that installing may reboot more than once. The displayed rate is about two seconds of newly received bytes. A resumed prefix is not part of that rate. Byte progress and the total size stay as they were.

Reset Settings runs `zlyme-reset settings`. It deletes an explicit list of Zlyme flags, `proxy.conf`, the SSH password file, the NextUI settings file, the timezone, and the Files (VTree) config. It then recreates the timezone and card defaults and asks the owning scripts to apply the restored defaults. A failed boot-log update does not skip the governor or the overlay line, and the reset command still fails. Factory Reset writes `factory-reset` only after that reset succeeds. A failed deletion or apply does not arm it. Games, saves, Wi-Fi networks, and paired Bluetooth devices stay. Factory Reset runs `zlyme-reset factory`: the same reset plus a `factory-reset` marker, which makes the next `nextui-session` start overwrite the stock Tools and Emus PAKs on the card. Personal content stays. Reset PortMaster is on the Game page. It runs `zlyme-reset portmaster`. It deletes the selected live PortMaster tree and PortMaster's own config. Installed ports stay. The next PortMaster or port launch unpacks the seed again. Settings lists use the standard button hints. The list area ends at the top of those hint pills, so the selected description is not drawn on them. A custom page that draws its own controls owns that area: the keyboard, the color picker, release notes, and the full-screen joystick tools. After a verified Recovery arm, disarm, or stock restore, Settings offers Shut down or Restart. Those write `/tmp/poweroff` or `/tmp/reboot`, and `nextui-session` runs `zlyme-halt`. That verified action does not write NAND again in the same Settings process: Back returns to the confirmation, and A reopens the power choice. A failed write, a verified rollback, a refusal, or a CRITICAL result stays on the diagnostic text and can be tried again. Restart is a normal reboot. MASKROM entry is still shut down, the right-hand bootable card removed, then a cold power-on.

### PortMaster installation

`/usr/share/portmaster/PortMaster.zip` in the squashfs is the immutable seed. `<root>/Roms/.portmaster/PortMaster` on the selected library is the active installation. Font archives in that tree are decompressed with xz and then unpacked with tar. The system tar does not open an `.xz` file by itself. `zlyme-portmaster-prepare` owns that lifecycle. Tools → PortMaster and `PORTS.pak` both call it, so a port started after reboot does not depend on the PortMaster GUI having run earlier in the boot. PortMaster-GUI has one ports directory, the library selected for installs. The same setting selects the active PortMaster tree and new game destination. NextUI still lists each card's Ports folder. A union of those folders is not used. At game launch, prepare uses the selected tree and the PAK binds `/roms/ports` to the library containing the launched script, then exports that actual game directory as both `HM_PORTS_DIR` and `HM_SCRIPTS_DIR`; `HM_TOOLS_DIR` stays selected. A missing game library or failed bind aborts the launch. This uses the existing upstream directory interfaces, not an additional HarbourMaster patch.

`<root>` is the library from `zlyme-portmaster-root`. An empty choice is `/storage`. An explicit non-primary choice is mounted only when that exact path is a line in `/run/zlyme/libraries` and the same path is a current mount. A library-list line without that mount, or a mountpoint directory that remains after the card is gone, is not a mounted volume. `/storage` is the built-in primary. A non-primary choice that fails either check reports `PortMaster disk is not inserted`. Prepare does not switch to another disk. Switching the setting does not copy, merge or delete an earlier installation or its runtimes; only the selected tree is active. A valid tree already at the new location is reused, otherwise the seed is installed. Other game libraries need the selected engine's required runtimes to be present.

`/opt/system/Tools/PortMaster` links to `/run/portmaster/PortMaster`. Prepare points that runtime path at the live tree. `libs/` and `runtimes/` are directories in that tree. They are not separate links.

A valid live tree is left in place when a later Zlyme update ships a different seed. The seed is used only when no valid live tree exists, or after Reset PortMaster. Replacing an invalid tree moves the old directory aside first. If the new tree cannot be published and the old directory cannot be moved back, prepare leaves that old directory at the backup path it prints. Zlyme integration (`control.txt`, `mod_Zlyme.txt`, the hardware identification patch, and the Zlyme scheme) is applied from `/usr/share/portmaster/zlyme/` at prepare time. An upstream PortMaster update may replace upstream files. The next prepare puts the Zlyme files back. The proposed files are checked before any of them replace the live copies, and a file whose bytes did not change is not rewritten. Miyoo Flip's device identity, `PlatformZlyme` as a subclass of `PlatformBase`, the Zlyme colour scheme, and the control and mod files all have to be present. A live tree that still maps `zlyme` to `PlatformROCKNIX` is rewritten to that class. The class does not copy JELOS PortMaster files. If the upstream tree no longer accepts that patch, prepare fails and does not publish a half-applied tree.

The launcher does not pass `pugwash --no-check`. That flag only skips the startup version offer. Update PortMaster in the GUI still installs `PortMaster.zip` into the live tree and creates `.pugwash-reboot`. The launcher treats that file as a restart: it prepares again, then starts the new GUI.

`/storage/PortMaster` and `<root>/Roms/Ports (PORTS)/PortMaster` are obsolete PortMaster engines. Prepare does not read them, copy them, or delete them. Installed games stay in `Roms/Ports (PORTS)`. A new live tree does not contain downloaded runtimes. PortMaster refreshes its own catalogue, and a port downloads the runtime it needs.

A missing live path, or a path that is not a real PortMaster directory, is installed from the seed. Prepare moves the previous path aside only while that publish is in progress. After the new tree is in place, that temporary copy is removed. A failed publish puts the previous path back. The seed is not merged with the previous tree.

PortMaster `control.txt` sets `clibs=/usr/lib/compat` and `get_controls` prepends that directory to `LD_LIBRARY_PATH`. Runtime wrappers then prepend their own library directory. The system dynamic linker does not search `/usr/lib/compat`. `portmaster-theora-compat` installs the libtheora 1.1.1 decoder there (`libtheoradec.so.1`) because LÖVE 11.5 was built against that SONAME. The system libtheora remains 1.2 (`libtheoradec.so.2`). `portmaster-xml2-compat` installs libxml2 2.13.9 as `libxml2.so.2` in that directory. `portmaster-rocknix-compat` installs the allowlisted legacy SONAMEs from pinned `ROCKNIX/packages` `691f24bceb72228f20d41ddb4a1e76ed76a1b0b8` there as well. It does not install the archive's SDL2 objects. NextUI's session path does not include `/usr/lib/compat`. Port scripts that prepend their own library directory after `get_controls` keep that directory ahead of the compat path.

`zlyme-session` exports `LD_LIBRARY_PATH=/storage/.config/zlyme/lib:/usr/lib`. `portmaster-launch` starts the PortMaster GUI and prepends `/usr/share/nextui/lib:/usr/lib`. `PORTS.pak/launch.sh` starts one port and does not set `LD_LIBRARY_PATH`, so the port inherits the session value. A port that calls `get_controls` then has `/usr/lib/compat` in front of that. `zlyme-portmaster-exec` does not change the variable. The Weston wrapper it can install prepends that runtime's `lib_aarch64` for the AArch64 Weston path.

`zlyme-armhf-runtime` installs `/lib/ld-linux-armhf.so.3` and `/usr/lib/zlyme-armhf/` into the product rootfs. The bytes come from `output-armhf`, built by `scripts/build-armhf-sysroot.sh` from `configs/zlyme_my355_armhf_defconfig`. glibc's `libdir` and `slibdir` are the private directory, and `rtlddir` is `/lib`, so the loader's built-in search path is `/usr/lib/zlyme-armhf/`. AArch64 `libc.so.6` and `ld-linux-aarch64.so.1` stay where they are. The recipe reads `/zlyme/armhf/zlyme-armhf-runtime.manifest`, checks the hashes and the defconfig, and fails if the tree is missing, stale, or AArch64. It does not start a second Buildroot. The minimal image does not select the package. Kernel `CONFIG_COMPAT` and `CONFIG_COMPAT_BINFMT_ELF` are already enabled. `control.txt` exports `DEVICE_HAS_ARMHF=Y` after `device_info.txt`. On a Flip, `xdelta3.armhf` printed `Xdelta version 3.1.1` through `/lib/ld-linux-armhf.so.3`, with `libc.so.6` from `/usr/lib/zlyme-armhf`. The bit is that ABI. It does not mean every ARMHF port runs. `DEVICE_ARCH` stays `aarch64`.

Box86 is built natively by that ARMHF target and imported through its own manifest. `zlyme-box86-run` accepts only ELF32 little-endian i386 input, replaces the inherited AArch64 native library search with the private ARMHF search, and then starts Box86. A port can name additional verified ARMHF directories through `ZLYME_BOX86_NATIVE_LIBRARY_PATH`; x86 guest paths remain Box86's own contract. There is no binfmt registration or service. Box64 remains the AArch64 x86-64 runtime, `BOX32` stays off, and Wine remains the amd64 WOW64 build.

The ARMHF target's supported graphics provider is Mesa/Panfrost. Zlyme has no licensed matching ARMHF build of the proprietary libmali stack. ARMHF EGL, GLES, GBM, the Panfrost DRI driver, and their libraries stay under `/usr/lib/zlyme-armhf/`; they are not copied into the AArch64 library directories. ARMHF `libgbm` looks for its backend in `/usr/lib/zlyme-armhf/gbm`, not in the AArch64 `/usr/lib/gbm`.

Native ARMHF PortMaster programs, such as GameMaker's 32-bit `gmloader`, find SDL2 2.32.10 (KMSDRM and OpenGL ES, with the board SDL2 patches), OpenAL Soft, FreeType, and bzip2 in that same directory. A port launcher may put AArch64 directories on `LD_LIBRARY_PATH`. The ARMHF loader skips an AArch64 object of the same name and continues to the private directory. Launch scripts and the global library path are unchanged. ARMHF audio does not use ALSA, because the default ALSA PCM is the AArch64 PipeWire plugin. SDL2 and OpenAL load the PulseAudio client library, which reads `/etc/pulse/client.conf` and connects to `pipewire-pulse`. The ARMHF build has no PulseAudio daemon and no second audio graph. GLib, libsndfile, and libltdl come in because Buildroot's PulseAudio recipe selects them. Native ARMHF graphics need a Panfrost boot. ARMHF GL4ES is under `/usr/lib/zlyme-armhf/gl4es`, outside the global linker search path. Box86 ports opt in through `ZLYME_BOX86_GL4ES_RUN`, after any explicitly named port-bundled native library path. System EGL/GLES/GL links are unchanged. Port-bundled AArch64 GL4ES also stays private to its game. Zlyme's unused AArch64 fallback and its acceptance probes were removed during Phase 14P after the installed fallback produced a black screen and the consumer audit found no installed port using it.

## 12. Emulator model

Zlyme deliberately ships a curated set.

Prefer one default backend per system. Multiple backends are justified only when they provide real compatibility/performance value.

The emulator packages themselves should remain device-agnostic when upstream allows it.

Device-specific tuning belongs in:

- launch/runtime profiles;
- board governor implementation;
- device-specific core/build flags only when measured.

PICO-8 runs the user-supplied native runtime pair `pico8_64` + `pico8.dat`. `pico-runtime.sh` looks in the ROM library's BIOS first, then in every active library. `PICO.pak` runs that runtime, or the `fake08` core when that core is selected. `zlyme-pico-splore`, called by `zlyme-storage`, shows one synthetic Splore entry only while a runtime pair exists, in the Pico-8 folder of the library that holds it.

`zlyme-session` installs `/usr/sbin/zlyme-stock-seed` and `/usr/sbin/zlyme-core-sync`. RetroArch's stock configuration is `/usr/share/zlyme/retroarch/retroarch.cfg`. `zlyme-stock-seed` copies it to `/storage/.config/retroarch/retroarch.cfg` when that file is missing or empty, and when Reset RetroArch configuration runs. `ra-run` does not write that file. Session values go through `--appendconfig`. RetroArch 1.22.2 installs a file at `/etc/retroarch.cfg` and uses it as the skeleton only when it creates a missing user file. The overlay at that path has no settings. The stock file sets `config_save_on_exit` to false. Saving the configuration from RetroArch's own menu still writes the running settings.

The general input driver stays SDL2. The joypad driver is udev only when the only pad named `Microsoft X-Box 360 pad` is one InputPlumber virtual target and that target's event node is in the udev joystick list. The kernel puts the target at `/sys/devices/virtual/input/inputN` and does not create a `device` symlink on that node. eudev 3.2.14 sorts those syspaths with `memcmp`. RetroArch 1.22.2 opens `ID_INPUT_JOYSTICK` devnodes in that order and keeps a slot only when the node has `EV_KEY`, so `js` nodes do not take a slot. `ra-run` uses that same list and writes player 1's index. If the slot cannot be named, or one syspath is a prefix of another, the session stays on the SDL2 joypad driver and index 0. The physical `Miyoo Flip Gamepad` is a different name. A second pad with the Xbox name does the same. The udev profile is `/usr/share/retroarch/autoconfig/udev/Microsoft X-Box 360 pad.cfg`. Its button numbers are evdev indexes: east A is 0, south B is 1, north X is 2, west Y is 3, and Guide is 8. The SDL2 profile stays for the fallback and uses SDL controller indexes. An update does not replace a RetroArch configuration that is already present.

`zlyme-core-sync` copies `/usr/lib/libretro/*_libretro.so` to `/storage/.config/retroarch/cores/`. A reboot without an update leaves a file you replaced. An update restores each included filename. A core the image does not include stays. The online core installer is not built.

FinalBurn Neo and MAME 2003-Plus look up BIOS archives themselves. The order is in `docs/USER_GUIDE.md`. `zlyme-arcade-stage` is not in the tree.

RetroArch 1.22.2 draws RGUI into a 320×240 buffer and scales that buffer. The scale options in that version do not enlarge the glyphs. That limit stays open.

PlayStation 2 is the ARMSX2 3.0.2 libretro core. `start_armsx2` launches it through RetroArch. Firmware resources stay in `/usr/share/armsx2/resources`. Configuration and cache stay in `/storage/.config/armsx2` on the OS card. BIOS is the runtime union of every mounted library, with the ROM library winning a duplicate path, and the core reads `Bios/PS2` inside that view. Memory cards follow the existing save-root policy under `Saves/PS2`. ARMSX2's own savestates and RetroArch's serialized states both use `Saves/PS2/armsx2`, so an older AetherSX2 state in `Saves/PS2` is not loaded. The launcher does not copy memory cards, create a BIOS, or copy a patch archive. A content overlay is still applied after that session file, and for PlayStation 2 the session file is applied again so the overlay cannot move the BIOS, memory-card, or savestate directories. Other overlay settings stay. The user RetroArch configuration is not rewritten. A saved choice of the retired PlayStation 2 program does not replace the new core. Another libretro core chosen for that system still does.

## 13. Services

Services fall into three classes:

### Boot critical

Needed before frontend operation, such as essential display/input/storage policy.

`rcS` first sets the `performance` CPU governor, then runs only this whitelist, in order. It skips every other script in `/etc/init.d`.

```text
S10udevd         udevd without coldplug
S11modules       modules-load.d: miyoo-flip-gamepad (Buildroot initscripts)
S12bootfs        confirm /boot is the primary boot partition and keep it read-only
S12splash        restart the splash from the squashfs
S13resize        first-boot storage grow (skipped unless autoresize=true)
S15bootpart      mount /storage, timezone file, background seed
S15gpudriver     GPU stack from the gpu flag
S16display       saved panel refresh rate
S17sd2           SD2/USB library mounts (forked, not waited for)
S18zlymeupdate   apply a queued OTA (blocks, reboots on success)
S19ubootmigrate  one-shot zlyme44.6 bootloader write after that root is committed
S20alsa          restore the RK817 hardware mixer
S25jackd         zlyme-jackd
S26keylidmon     zlyme-keylidmon
S28minui         start zlyme-session in the background
```

### Deferred

Can start after first frame, such as networking, Bluetooth, SSH, time sync, Samba, Syncthing, noncritical udev triggering, and similar services.

After the first-frame gate (section 5), `rc.late` starts these in the background: seedrng, syslogd, klogd, sysctl, Avahi setup, zram, LEDs and the `smart` governor profile (`S27led`), udev coldplug for everything except block devices (`S29udevtrigger`), IRQ affinity, network, Avahi, crond, `zlyme-net-services`, Samba's init script, Wi-Fi, and `S49ntp`. `zlyme-net-services` starts SSH, Samba, and Syncthing only when Wi-Fi is on and that service is enabled. Turning Wi-Fi off stops all three. Settings and the quick menu call that same helper without waiting for it. One short-lived worker serializes those passes and rereads the saved flag after it takes the lock. `rc.late` still starts the helper in the background after the first frame. The quick menu treats the saved Wi-Fi flag as enabled, whether or not the radio has associated. A separate background chain starts D-Bus, then InputPlumber, `zlyme-input`, `S35btusb` and `S40bluetoothd`, beside `S33pipewire`. `rc.late` starts `S30wifi` before that chain. PipeWire does not wait for Bluetooth, and input does not wait for a codec node. There is no `S21pulse`, `zlyme-btsink`, or BlueALSA in that chain. After an OTA it also runs `zlyme-update reapply`.

Because udev coldplug is deferred, modules that load from a Device Tree modalias, such as `rk3568_dmc.ko`, load after the first frame.

### On demand

Should not run persistently unless enabled or requested.

The BusyBox `rcS` / `rc.late` split is intentional.

### USB file transfer

USB file transfer stays off through boot. A cable on the lower USB-C port does not start it. Tools → USB Transfer calls `zlyme-usb-transfer start` after the confirmation screen. There is no init script. fstab and the initramfs do not mount configfs. The initramfs mounts sysfs.

`zlyme-usb-transfer` (`package/system/zlyme-usb-transfer/zlyme-usb-transfer`) owns one configfs gadget, `zlyme-mtp`. On start it mounts configfs at `/sys/kernel/config` when that path is not already a configfs mount, and it refuses to mount over a different filesystem. An existing configfs mount is reused. It then mounts FunctionFS and starts Buildroot's `umtprd` through `/usr/sbin/zlyme-usb-enter` (`package/system/zlyme-usb-transfer/zlyme-usb-enter.c`). That program creates a private mount namespace, bind-mounts only the export directories and the FunctionFS mount, and `pivot_root`s onto that tree before exec. The configuration stays under `/run/zlyme/usb-transfer`. The helper waits until `ep1`, `ep2`, and `ep3` exist. It writes the UDC name only when the lower PHY extcon reports SDP or CDP. That name is `ZLYME_USB_GADGET_UDC` from `device.conf`. On my355 it is `fcc00000.usb`, the DWC3 at `usb@fcc00000`. The helper binds that directory only. DCP, no cable, and a classification that is still all zeros leave the responder and FunctionFS up and the UDC unbound. A missing or unreadable extcon fails the start. It is not treated as DCP. Writing the UDC name starts DWC3 and enables EP0, so that write waits for a data-capable reading. The watcher stays up while the gadget directory exists. When SDP or CDP appears, it binds once and does not also write `soft_connect`. That bind is the connection attempt. `ep0out/transfer_type` is the descriptor class of an enabled endpoint. It is not an input. After the bind, `configured` and `suspended` are left alone, including when a later reading says DCP. If the host state leaves those two values, the watcher does not write `soft_connect`. A returning data cable does not write it either. The disconnect event leaves `DCTL.RUN_STOP` set. The sysfs `disconnect` path is what clears that bit, and the matching `connect` path sets it again after a core soft reset. This helper does not take that path. A bound UDC whose kernel state is not `configured` or `suspended` stays latch `pending`. That latch is not a reconnected host. A physical replug inside one session was not measured. The dated enumeration and file-copy results are in `docs/research/phase-12d-usb-mtp.md`. An empty UDC class, any other controller, or a gadget that already holds `fcc00000.usb` is a failed start. The other gadget's UDC file is left as it was. The helper does not write a USB role, a VBUS supply, or a regulator. The Settings OTG overlay disables the upper host (`usb@fd800000` and `usb@fd840000`) and is not a switch for this gadget. A missing `fcc00000.usb` is reported as-is.

The export list is the roots of mounted data filesystems, snapshotted when the session starts. `/storage` is the MTP storage `SDCARD1`. `/mnt/sd2` is `SDCARD2` when `/run/zlyme/libraries` lists it and that path is the mount. Each `/mnt/media/<name>` line in that file is one USB volume, shown as `OTG`, then `OTG 2`, and so on. The directory name is the mountpoint, not the MTP label. A second label that matches an earlier one gets a ` 2` suffix. A missing second card or USB stick is skipped and does not fail the SDCARD1 share. A stick that appears after `start` is not added. uMTP accepts 16 storage entries. Further volumes are skipped, and `status` names them.

A share does not require a `Roms` or `Bios` directory. The filesystem has to be kernel `exfat`, `vfat`, or `ext4`. ext4 is included only while `zlyme-usb-enter` confines the responder. A read-only mount is included with uMTP's `ro` option and is not remounted read-write. NTFS, FUSE, and the other types stay mounted and are not shared. A nested mount under `/storage` refuses the session, because the clone is not recursive and would hide that content. A nested mount under another volume skips that volume.

`/boot` is not a share, and the session does not unmount it. A mount whose source is the filesystem mounted at `/boot`, or `ZLYME_BOOT_DEVICE` when that is set, is the boot volume even if its path is `/mnt/sd2` or a USB directory. A filesystem label, including another `ZLYMEBOOT`, does not decide that. `/dev`, `/sys`, and `/proc` are not shares. The configuration does not name a block device.

Exporting `/storage` includes `.config`, `.logs`, and `.update`. They live on that filesystem. They are not separate MTP entries, and a path that names one of them is refused. uMTP-Responder 1.8.1 follows symlinks (`stat64` in `fs_entry_stat`, and `open` in `entry_open`), including a link created while the session is up. The private namespace is the confinement: each export is opened with `O_NOFOLLOW` and cloned with `open_tree` without `AT_RECURSIVE`. A link can reach a directory inside the cloned filesystem, including `.config`. It cannot name `/boot`, `/dev`, `/proc`, `/sys`, or a path that was not cloned. A nested mount is not copied in. The unreleased uMTP `realpath` prefix check was not adopted. `start` returns before creating the gadget when `/storage/.update/reconstruct` or `/storage/.update/pending/zlyme` exists. The session uses the mounted filesystem. It does not unmount `/storage` and it does not remount a read-only volume.

`stop` clears this gadget's UDC file, signals the recorded pid only when `/proc/<pid>/cmdline` is this `umtprd` and this configuration file, unmounts the FunctionFS mount, and removes the `zlyme-mtp` configfs directory. If this session mounted configfs and no other gadget, nested mount, or second configfs mount is using it, `stop` unmounts that configfs too. Otherwise the configfs filesystem stays mounted. That is not an active gadget. If the owned responder cannot be killed, the pid file and configuration path stay, and `stop` fails. A later `start` or `stop` can try again. It does not signal a pid whose command line is some other process.

MENU+START keeps the same user behavior: `zlyme-pak-hotkey` signals the identity-pinned spawn waiter, which performs bounded TERM/KILL cleanup of the PAK session. Before the gadget exists, `start` runs `setsid` on a reaper that is not in that session. The rootfs BusyBox provides `setsid`. The initramfs BusyBox does not, and this helper does not run there. The reaper calls `stop` once when the group leader's `/proc` start time is gone, then it exits. It is not a boot service. A normal exit from the tool calls `stop` in the PAK and shows the failure when teardown did not finish. After reboot the `/run` directory is gone, so transfer is off.

The USB identity is the Linux Foundation PTP gadget id used by the uMTP sample, `1d6b:0100`. It is a shared sample id. The serial string is the constant `zlyme`. `max_speed` is `high-speed` because the uMTP 1.8.1 FunctionFS descriptors have no SuperSpeed configuration. The configuration is self-powered (`bmAttributes` `0xC0`) with `MaxPower` 2, which is 2 mA. Charging stays on the RK817 path.

`status` reports `off` when this session owns nothing, `waiting` when the responder and FunctionFS are ready and the UDC is not bound, `bound` when this gadget holds the controller, and `partial` when the session is incomplete. `host=configured` is the kernel UDC state. The waiting screen says it is waiting for a USB data connection and shows B to stop. The bound screen says the session is open, names the storages that were exported, and shows B to stop. Neither screen says the computer is connected, and `state=bound` is not host enumeration. The enumeration history is `docs/research/phase-12d-usb-mtp.md`.

### Wi-Fi and Bluetooth

Wi-Fi and Bluetooth share one RTL8733BU USB combo chip:

- `rtl8733bu_power` (package `rtl8733bu-power`) owns the chip's enable GPIO. It registers one WLAN and one Bluetooth rfkill and cuts power when both are blocked. It also cuts power in its late suspend phase;
- `8733bu` (package `rtl8733bu`) is the Wi-Fi driver. `/etc/modprobe.d/8733bu.conf` keeps IPS and radio power save off, because the Bluetooth half needs the shared firmware alive;
- `btusb` is blacklisted against modalias loading and has `softdep btusb pre: 8733bu`. `S35btusb` loads it by name after Wi-Fi.

There is no unconditional early-boot combo-chip load. `zlyme-combo` loads `rtl8733bu_power` and `8733bu` on demand and toggles rfkill. `rc.late` runs `S30wifi`, `S35btusb`, and `S40bluetoothd`, and each does nothing unless its `wifi` or `bluetooth` flag is on (both default on). `zlyme-wifi enable` and `disable` save that Wi-Fi flag, start or stop `S30wifi`, reconcile network services, and treat interface presence separately from association. A missing preference helper, a failed preference write, or a missing `S30wifi` is a failed transition. The helper does not fall back to the NextUI `wifi_init.sh` wrapper. `zlyme-bluetooth enable` takes `/run/zlyme/bluetooth-enable.lock` with BusyBox `flock -n`, saves the Bluetooth flag, starts `S35btusb`, requires `hci0`, then starts `S40bluetoothd`. Missing `S35btusb` or `S40bluetoothd` fails closed. Missing `flock` fails closed. An overlapping request fails immediately. The helper owns the lock and closes its descriptor for init-script and D-Bus children. It serializes explicit Bluetooth enable and disable operations, not Wi-Fi, boot, resume or direct adapter commands. `zlyme-bluetooth disable` stops discovery when an adapter is present, powers the adapter off, saves the BlueZ store, stops `S40bluetoothd` and `S35btusb`, and clears the flag. A missing adapter does not have to answer D-Bus. A failed adapter request does not skip the remaining shutdown. `adapter-on` configures a present adapter and fails when `hci0` is absent. Adapter-on has a 4 s configuration budget; adapter-off uses an 11 s budget for its D-Bus power-off work. Each D-Bus call is limited to 1 s or the remaining budget. Neither budget covers the whole init-script lifecycle. Missing HCI, failed btusb loading, failed daemon start or failed adapter configuration causes enable to fail. The saved flag records the request, not proof of successful hardware application. Native Quick Menu and retained NextUI wrappers call those same enable and disable helpers. Init-script starts consult the saved flags; stops must remain available when a flag is off. Saved flags stay distinct from live association or adapter state. The BlueZ store lives on tmpfs (`/run/bluetooth`) because exFAT cannot hold its file names. `zlyme-bluetooth` saves and restores it as `/storage/.config/bluetooth.tar`. The Wi-Fi regulatory country is the global `country=` line in `/storage/.config/wpa_supplicant.conf`, written by `zlyme-wifi`. No line means world (`00`).

### Time

The RTC and the system clock are UTC. `S49ntp` starts in the background from `rc.late`, after the first frame. If the clock year is before 2024 it reads the HTTP `Date` header from `http://1.1.1.1`, sets the system clock as UTC, and writes the RTC with `hwclock -u -w`. It then starts one BusyBox `ntpd` client against `time.cloudflare.com` and `pool.ntp.org`. The initramfs busybox does not include `ntpd`. BusyBox passes the callback an action argument (`step`, `stratum`, `periodic`, or `unsync`) and puts the offset in the environment. A `step` whose absolute integer seconds are 30 or more writes the RTC, again with `hwclock -u -w`. Smaller steps, and the other actions, do not. `start`, `kick`, and `reopen` share a lock so only one client runs. Wi-Fi association and resume ask `S49ntp` to run again. A start, kick, or reopen with Wi-Fi left off, or with no default route, does not leave a client polling. `/etc/localtime` is a squashfs symlink to `/storage/.config/nextui/shared/localtime`, which `zlyme-timezone` maintains. The pinned NextUI platform still hardcodes `CUR_ZONE_PATH` to that same file. The replacement destination is `/storage/.config/zlyme/localtime`. That switch waits until native-only cutover can move `/etc/localtime`, `zlyme-timezone`, and the NextUI recovery reader together. `S15bootpart` ensures that file exists before the frontend starts. The product image still lets NextUI overwrite `/usr/share/zoneinfo/zone.tab` with the tracked fixture. NextUI depends on `tzdata`, so that overwrite is the last install of the shared path. A native-only development image does not select NextUI, so Buildroot timezone data remains the owner of that shared path. Stock Emus launchers source `/usr/share/zlyme/pak-log.sh`. The NextUI compatibility symlink remains for Tools and other callers. The frontend clock reads the system time when it draws, so a correction shows on the next frame.

## 14. Package boundary

`package/` should contain reusable software packages.

A package may be used only by `my355` today without being moved under a fake generic framework.

When a package is inherently board-specific, express that dependency explicitly in Kconfig or keep the hardware implementation in the board overlay.

Examples:

- `zlyme-jackd`, `zlyme-keylidmon`, `zlyme-input`, `zlyme-usb-transfer`, `miyoo-flip-gamepad`, `rk3568-dmc`, and `rtl8733bu-power` depend on `BR2_ZLYME_DEVICE_MY355` in Kconfig, even where the package directory is under `package/system`. `zlyme-usb-transfer` reads the controller name from `device.conf`.
- `gpudriver`, `libmali`, and `mali-kbase` describe the RK3566 dual-Mali-stack implementation and should not be assumed universal. Their Kconfig does not depend on `BR2_ZLYME_DEVICE_MY355`: `gpudriver` and `libmali` depend only on `mali-kbase`, which depends only on the kernel.
- `zlyme-governor` and `zlyme-suspend` are my355 policy installed by `zlyme-session` (section 4). The minimal image does not select that package.
- emulator recipes are generally reusable.

## 15. Sources of truth

For Zlyme userspace/build behavior, this repository is authoritative.

For retained NextUI behavior, the pinned `Zetarancio/NextUI` commit in `nextui.mk` is authoritative. For native frontend behavior, `package/system/zlyme-ui` in this repository is authoritative. Section 11 describes their current integration and coexistence boundaries.

For Miyoo Flip hardware/kernel research, use `Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering` as the distribution-independent device reference. Its hardware/firmware conclusions are authoritative for device facts; follow its evidence and uncertainty labels.

For current OS behavior, this Zlyme repository is authoritative. `Zetarancio/distribution` is an archived historical ROCKNIX implementation/evidence source only. Official `ROCKNIX/distribution`, KNULLI, and other distributions are external comparison references.

Do not embed developer-local clone paths in canonical documentation.

## Hardware source of truth

Zlyme does not attempt to duplicate the full Miyoo Flip hardware wiki.

For hardware facts, electrical constraints, DTS history, suspend research, DDR/DMC protocol, USB topology, PMIC behavior, and stock-firmware comparison, the canonical reference is:

```text
Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering
```

`Zetarancio/distribution` is the archived historical Miyoo Flip ROCKNIX implementation/evidence. It is not a maintained or current tree.

Zlyme remains authoritative for Zlyme-specific build, runtime, frontend, storage, update, and service behavior.

Hardware facts that affect architecture:

- standard suspend is known working;
- deep suspend is a separate BL31/SIP feature under the standard suspend path. Mem suspend on the Flip uses it, with `vdd_logic` off (below);
- DMC runtime scaling and deep-suspend configuration are independent drivers/features;
- the RK3568 DMC driver uses Rockchip's V2 SIP shared-memory/MCU/IRQ protocol;
- the upper USB host requires EHCI + OHCI and the PHY clock used by OHCI;
- both SD slots share the I/O-voltage rail;
- RK817 `SYS_CAN_SD` handling is required for correct off-state current;
- Miyoo Flip retail units use RK8600 for VDD_CPU.

These facts must not be "cleaned up" based on assumptions from another RK3566 board.

### Deep suspend

The hardware wiki owns the BL31 suspend interface, the meaning of each mask bit, and the electrical evidence. Zlyme owns the DTS node, the kernel patches, and the runtime ordering around suspend (section 10).

- The DTS node `rockchip-suspend` has `compatible = "rockchip,pm-rk3568"`. Its `rockchip,sleep-mode-config` is `CENTER_OFF | ARMOFF_LOGOFF | PMIC_LP | HW_PLLS_OFF | PMUALIVE_32K | OSC_DIS | 32K_PVTM` (0x5ec), and its `rockchip,wakeup-config` is `GPIO_WKUP_EN` (0x10).
- Patches `1011a` (binding header) and `1011b` (driver) add `rockchip-pm-config`, enabled as `CONFIG_ROCKCHIP_PM_CONFIG=y`. It is a `bool` option, so the driver is always built in. It sends the mode and wake masks to BL31 through the `ROCKCHIP_SIP_SUSPEND_MODE` SMC at probe. Before each suspend, `.prepare` sends the Linux sleep state, the mode, and the wake mask again. A rejected call fails that suspend.
- BL31 is rkbin `rk3568_bl31_v1.44.elf` inside `u-boot.itb`.
- In mem suspend the DTS turns off `vdd_logic` (RK817 DCDC1), `vdd_gpu`, `vcc_3v3`, `vdda_0v9`, `vccio_acodec`, `vcc_1v8`, `vcc1v8_dvp`, `vcc2v8_dvp`, BOOST, `otg_switch`, `vdd_cpu` (RK8600), `vcc5v0_host`, and `vcc3v3_lcd0_n`. `vcc_ddr`, `vcca1v8_pmu`, `vdda0v9_pmu`, `vccio_sd` (at 3.3 V), and `vcc3v3_pmu` stay on. The SD card power switches have no suspend state.
- Wake sources are the RK817 power key, the volume keys, and lid open. Lid close does not wake.

The Phase 6 hardware acceptance record is in `docs/research/phase-06-deep-suspend.md`.

### DDR frequency scaling (DMC)

DDR devfreq is the out-of-tree module `rk3568_dmc.ko` from `package/drivers/rk3568-dmc`, installed by Buildroot's kernel-module package under `/lib/modules/<running release>/updates/`. The release follows the Linux pin in `docs/DEVELOPMENT.md`; the file is `updates/rk3568_dmc.ko` in that directory. It is not a kernel patch. Its Device Tree contract is that package's `README.md`. It needs BL31's DDR SIP API version `0x101` or newer, the in-tree Rockchip DFI devfreq-event driver for load, and `center-supply = <&vdd_logic>`. Kernel patch `1010` adds suspend/resume to that DFI driver. The Flip OPPs are 324, 528, 780, and 1056 MHz, all at 900 mV. The driver's default governor is `simple_ondemand`.

There is no `modules-load.d` entry or init script for it. It loads from the `rockchip,rk3568-dmc` modalias during the deferred udev coldplug in `rc.late`. Before suspend it returns DDR to the boot rate.

Runtime policy belongs to `zlyme-governor`. The `smart` and `idle` profiles hold DMC at `powersave` 324 MHz. The `play` and `heavy` profiles use `simple_ondemand` from 528 to 1056 MHz. After resume, `zlyme-radios resume` reopens the DMC range once and restores the previous profile.

The Phase 7 outcome is in `docs/phases/phase-07.md`. The detailed hardware acceptance, including the accepted image and module identities and the later host-only correction, is in `docs/LOGBOOK.md`.

## Kernel extension policy

Classify non-upstream kernel work by scope:

```text
board-specific
SoC-family reusable
PMIC/device-family reusable
modification to existing in-tree kernel code
debug-only/historical
```

Prefer an out-of-tree Buildroot kernel-module package for a self-contained driver when:

- the kernel API supports modular operation;
- no required functionality depends on very early boot;
- the module can be self-contained;
- load ordering is explicit and testable.

Keep a kernel patch when the functionality must modify existing in-tree kernel code, bindings, core headers, or boot-critical behavior and an external module would be artificial.

For example, the RK3568 DMC driver is self-contained, so it ships as the out-of-tree module package `package/drivers/rk3568-dmc` and autoloads from its DT compatible. The DFI PM fix (`1010`) modifies the existing in-tree Rockchip DFI driver and stays a kernel patch. The deep-suspend driver (`1011b`) also stays a kernel patch: it adds SIP constants to the in-tree `rockchip_sip.h` header, and its Kconfig option is `bool`, so it is always built in.

Functionality validation and modularization should be separate experiments.

## 16. Architectural invariants

- only Miyoo Flip is supported today;
- future-device readiness must not add unused second-device code;
- upstream Buildroot is not modified;
- board-specific Linux/U-Boot/image policy stays with the board;
- direct DRM/KMS is the default graphics architecture;
- no permanent compositor;
- BusyBox init remains the default;
- optional networking/services do not block first frame;
- root is read-only;
- persistent state is explicit;
- update artifacts are device-specific;
- generic runtime callers use stable interfaces rather than hardware details;
- performance changes are measured;
- hardware protection is never disabled for benchmark numbers;
- sections 5–7 are one boot, storage, and update failure path and stay in this file;
- section 11 is the frontend and PAK session that graphics and audio return to, and it stays with them;
- those boundaries stay until a separate contract migration is authorized and reviewed;
- the audio body already lives in `docs/architecture/audio.md`; that move left the heading here and did not change the contract;
- `docs/OPERATIONS.md` stays the runbook for that boot, storage, and shutdown behavior, not a second architecture.
