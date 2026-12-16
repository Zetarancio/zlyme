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

There are two defconfigs. `zlyme_my355_defconfig` is the product image. `zlyme_my355_minimal_defconfig` leaves out the frontend, emulators, and Mali stack, and is the `build.sh` default.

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
zlyme-governor      CPU, GPU, and DMC profiles, hotplug    nextui package (governor.sh)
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

`zlyme-governor` holds my355 knowledge: the RK3566 CPU OPP list, the DMC rates, and core hotplug. It is installed by the NextUI package from `package/system/nextui/zlyme/governor.sh`, not from `board/my355`. `nextui-session` applies `smart` before each `nextui.elf` start, which is the list and the return from a pak. Emulator PAKs call `zlyme-governor emu <tag>`. NextUI's my355 platform code sets `idle` on the way into sleep and `smart` in `PWR_exitSleep` when the frontend resumes. In a pak, `zlyme-keylidmon` sets `idle` around mem and then `resume`, which reapplies the pak profile in that same invocation. Applies are serialized with an exclusive `flock` on an empty file under `/run`. The kernel drops the lock when the process exits. `S27led` runs `zlyme-led watch`. That is the LED policy and the only battery monitor. It samples every 10 seconds. At 10% or below the red LED stays on and flashes about once a minute. Two consecutive numeric 0% readings call `zlyme-halt poweroff` when no non-battery supply has `online` of 1. On 2026-10-19 the maintainer observed one automatic shutdown when the Flip reached 0%. The individual samples and the charger reading were not captured. That is one shutdown, not a cycle count and not a test that the charger suppresses it. A missing or non-numeric capacity does not count. LED Off still runs that check. Charging colour still treats battery status `Charging` or `Full` as charging, including when `online` and status disagree. A late DMC probe and `zlyme-update reapply` call `resume`, which reapplies the profile already recorded. `zlyme-ctl apply-gov` still means frontend `smart`. It is a manual or reset action; no boot service calls it.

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

The kernel command line is `earlycon quiet console=ttyS2,1500000n8`, with `console=` last so serial is `/dev/console`. It does not carry a `label=` key. The initramfs selects `/dev/mmcblk0p2` from device metadata and checks the filesystem label. `zlyme-ctl apply-overlays` writes the `FDTOVERLAYS` line from Settings flags: the HDMI, OTG, and SD2 disable overlays and the CPU undervolt level.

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

`/run/zlyme/frontend-ready` is boot software readiness: the selected frontend has handed its first frame to the display stack during this boot. It is not a physical scanout, and it is not a later health check. The record is three text lines, `frontend=<selected path>`, `signal=software-ready`, and `not-physical-scanout`. `wait_boot_list` accepts the file only when those lines match. It does not source the file. An empty, malformed, or mismatched record is ignored. NextUI still writes `nextui-first-flip` to `/tmp/boot-timing` after its first flip. That marker publishes the record only when the selected frontend is `nextui.elf`. `rc.late` waits every 0.5 s for at most 20 s, then starts the late services anyway, so a hung frontend still brings them up. If `zlyme.conf` did not load, that wait is only the same delay. It does not interpret a second copy of the record. SSH starts there only when Wi-Fi is on. It then restores stick calibration and rumble gain, then starts Class B in the background. The first frame therefore comes before calibration and rumble gain are restored. Section 13 lists both classes.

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

The writable persistent filesystem is `/storage` (`ZLYME`). Frontend power-off and reboot exec `zlyme-halt`, which leaves `/boot` mounted, moves off `/storage`, and unmounts that exFAT volume with a normal `umount` before `reboot -f` or `poweroff -f`. If that `umount` fails, `zlyme-halt` still syncs and continues to the forced reboot or poweroff. The volume is not cleanly unmounted in that case. Linux 7.3.7 exFAT copies an already-set `VOLUME_DIRTY` bit into `vol_flags_persistent` and writes it back when clearing the flag, so a later unmount does not clear a bit that was set at mount. `sync` does not clear it. The mount warning is that bit. It is not, by itself, proof that the previous unmount failed or that files are damaged. A shell `poweroff` or `reboot` takes BusyBox's `::shutdown:` path (`rcK`, then `umount -a -r`) instead. `rcK` calls `S90minui stop` while `zlyme-session` is still running. That stop removes `/tmp/nextui_exec` and then signals the frontend, so the session does not start `nextui.elf` again. `restart` and `reload` do not remove the permit: the same session starts the frontend again, and `S28minui` sees that session.

The root filesystem is read-only squashfs.

Persistent configuration belongs under:

```text
/storage/.config
```

That directory is the OS-card home for application and system configuration. Examples:

- `/storage/.config/zlyme` for Zlyme policy, including Samba's enable state;
- `/storage/.config/syncthing` for Syncthing's persistent home. The first time the service is enabled, `syncthing generate` creates that home with GUI user `zlyme` and a bcrypt hash of the password `zlyme`. The password is not stored as plaintext and is not a program argument. A later start does not run `generate` again. A home that already has GUI authentication is left unchanged. `zlyme-syncthing-gui` parses `config.xml` with Python's ElementTree (`BR2_PACKAGE_PYTHON3` and `BR2_PACKAGE_PYTHON3_PYEXPAT`). Authentication matches Syncthing 2.0.13 `IsAuthEnabled`: LDAP, or a nonempty user and password. An XML comment is ignored. More than one `gui`, `user`, `password`, or `authMode` element is refused. A home that fails that check does not start the listener on `0.0.0.0:8384`;
- `/storage/.config/<application>` for an emulator or tool, or a NextUI subtree that NextUI itself owns.

Mounted libraries are the lines in `/run/zlyme/libraries`. A USB library is `/mnt/media/<name>`, one directory under `/mnt/media`. Spaces in the label stay. `/` and control characters are replaced with `-`. `.`, `..`, and an empty result use the kernel device name. Two devices that sanitize to the same name do not share a mountpoint: the second is `/mnt/media/<name>-<device>`. The library list stores the decoded path, including a space that `/proc/mounts` wrote as `\040`. Content stays on the library that holds it:

- `$library/Roms` for games;
- `$library/Saves` for saves. Existing saves are searched on every mounted library. The game card wins a duplicate, and a new save is created on the game card;
- `$library/Bios` for BIOS files. The running game sees a union of those folders. A duplicate path uses the copy on the game card.

The curated system names, ROM extensions, and emulator mappings are `package/system/zlyme-systems`, installed at `/usr/share/zlyme/systems/`. NextUI still reads `/usr/share/nextui/rom-dirs.txt`, `rom-exts.txt`, `emu-defaults.txt`, and `emu-alts.txt`. Those copies are installed from the same files. The native shell reads the neutral directory. It writes a `ZLYME1` launch record only when `zlyme-session` has exported a one-session token. The tracer and a standalone shell do not get that token. `zlyme-session` runs `zlyme-ui --shell` when `ZLYME_UI_SESSION=1`. NextUI remains the default and is started with no arguments. A native exit without a launch record ends the session. The supervisor checks `/tmp/next.meta` before a native pak. `zlyme-storage` writes `/run/zlyme/library-volumes` under the same generation lock as the path list and the generation bump. The two renames are separate. `-` means the UUID was not read. A repeated UUID is ambiguous. The path list itself is still one root per line.

Correction, 2026-12-14. Readers take that same lock only while they copy the three publication files, and they do not wait for it. A copy that does not get the lock is not a snapshot. `publish_libraries` is the membership writer, including the `libraries` command. A failed generation bump restores the previous path list and sidecar. If that restore fails, the generation file is no longer a valid counter. The two renames are still not one atomic write. The native companion file names the token, the pak, the ROM, the library, the relative path, the volume id, the generation, and the emulator id. The supervisor reads the publication under the lock, rejects a repeated UUID, and checks the mounted source with `blkid` after releasing the lock. A card removed after that check is not stopped by the lock. The token file is removed before the pak starts. An explicit emulator id is exported as `ZLYME_LAUNCH_EMU` for that launch and is not a second preferences file. The Quick Menu calls `zlyme-audio`, `zlyme-brightness`, `zlyme-wifi`, `zlyme-bluetooth`, `zlyme-ctl`, and `zlyme-net-services`. Wi-Fi enable and disable are allowed 20 seconds. Bluetooth adapter-on and adapter-off are allowed 12 seconds. Volume, brightness, and the saved-flag commands stay at 1.5 seconds. A command result is not a hardware reading. An unavailable details row is not replaced by the first game. A collection entry is restored by its owner, name, key, and repeat count. `emulator=-` means the existing preference lookup still applies. An explicit id is not replaced when it is no longer available. `native` is available when `pico-runtime.sh` finds `pico8_64` and `pico8.dat`. That check is repeated when the launch record is written. Each Quick Menu row keeps its own result. A failed `zlyme-ctl get` does not turn a service on. Closing Quick Menu returns to the screen that opened it. `publish_libraries` is the only rollback owner. None of this is hardware acceptance.

Correction, 2026-12-15. Moving inside Quick Menu does not clear an unavailable game. Closing it restores the screen and row that opened it, including a row that is not a game. A collection is restored by its owner path, the owner's volume UUID, the collection name, the entry key, and the repeat count. The entry key includes the resolved game's volume when that UUID is unique. A generation change without that UUID does not select another card's collection. The Pico runtime check runs off the frame thread. A launch does not write `emulator=-` or another id while that check is unfinished or has failed. `native` is present only when the check finishes and finds `pico8_64` and `pico8.dat`. Writable cores are the directory `ra-run.sh` uses: `ZLYME_RA_USER_CORES` when it is set, otherwise `$XDG_CONFIG_HOME/retroarch/cores`, with `/storage/.config` when `XDG_CONFIG_HOME` is unset. The mupen64plus-next filename pair is the alias. A standalone pak is one whose commands do not run `ra-run`. Opening Quick Menu reads volume, brightness, and the saved service flags without changing them. Wi-Fi can also show association from `zlyme-wifi status`. Bluetooth adapter state and the SSH, Samba, and Syncthing process state have no read-only command here, so those lines stay unread. The home screen can open Settings, then Appearance or About. Appearance states that animations are on and the theme is the default. About reads the device id and name from `device.conf` and the version file when that file can be read. It does not show a secret. Per-game preferences and recents are not written. A scan that finishes while Quick Menu is open does not replace the saved game or collection. Leaving the menu applies that scan to the saved identity before the next press. A collection confirm whose row is not that entry does not open it. A launch is refused while the scan is not applied. A failed `zlyme-ctl get` sets that row's saved and effective lines to `readback failed` instead of keeping the previous value. `getSystemVolume` is the saved percent for the active audio route. The Quick Menu calls that number saved, and it does not present it as a measured gain. A Pico probe is present, confirmed absent, pending, or failed. A missing helper, a failed source, a failed temporary file, a timeout, or any other process failure is failed, not absent, and does not select `fake08`, including an explicit `fake08` choice. The display may reuse its result for that game and scan. A launch does not. That request is bound to the game, the selected backend, and the published scan, and a later confirm can retry a failed one. The status record is the whole line, not a substring. Completion uses the shell's SDL event. If that push does not land, the result stays marked until the frame shows it. The shell does not poll while no probe is outstanding. A press during the opening read is kept and runs after the current read returns. A finished command updates that row's saved and effective lines from its own readback. None of this is hardware acceptance.

Host interaction, 2026-12-15. Leaving Details for any screen other than Quick Menu drops an unconsumed Pico launch result. A completion that belongs to the dropped request is not stored. A confirm while that check is still running does not join it on the frame thread. The replacement check starts when the dropped check returns. A display check already running for the same game and the same published scan becomes that launch check, and the stored result uses the backend the launch asked for. A result for another game or another backend is not used. These rules were exercised by `scripts/tests/test_zlyme_ui_host.sh` through the production input and event path, with temporary libraries and command stand-ins. The host SDL3_image header used by that build returns a null surface. It does not decode artwork. The run is not hardware acceptance.

Host-test isolation, 2026-12-15. `ZLYME_UI_HOST_TEST` is defined only by `scripts/tests/test_zlyme_ui_host.sh`. The product recipe does not define it. The script interpreter, its shell instruction, and the test counters are compiled out of `/usr/bin/zlyme-ui`. Production input, scanning, and launch records stay in that binary. The tracer and the `--demo` frontend stay as well.

Visual foundation, 2026-12-15. The shell theme is the approved default presentation: a 640×480 frame, a 64 px rail, a 320 px list, orange selection, and Atkinson Hyperlegible. The roles and the font notices are `theme/COLOR-PROVENANCE` and `theme/ATKINSON-PROVENANCE`. The nineteen NextUI palettes are not copied. Clock, battery, radio icons, search, and resume are not drawn. The diagnostic Status screen remains. This is not hardware acceptance.

Visual correction, 2026-12-15. The maintainer's native screenshots from `d8a416cac0db47f9e57dbc6e720339a80b28e1c6` did not match the approved prototype: rail padding displaced the slots, the count was misaligned, list geometry was narrower, Details was a diagnostic page, and the captured selection was mid-animation. The layout correction uses 58×76 px rail slots in the 64 px rail, original MIT PNG glyphs, x=72 and 320 px list width, 54 px rows (eight unheaded system rows or seven headed rows), aligned headings and a centered launch modal. Display labels shorten raw filenames and system tags only for presentation. The host visual suite requires real SDL3_image and captures a settled frame before presenting; a synthetic PNG fixture exercises the artwork path, and a few pixel checks distinguish actual selection color, rail glyph, cover and modal rendering. Each visual run writes a new directory under `/tmp/zlyme-ui-visual/` without replacing the earlier evidence. These source changes await local host rendering and target rebuild; no visual or hardware acceptance is claimed. Tools remains unavailable, real rail status, rail focus/navigation, recents and the graphical Quick Menu remain open.

Rendered visual checkpoint, 2026-12-15. The sentence above that the source still awaited a local host render is the record before this run. The host library is SDL3_image 3.4.6, built from `output/build/sdl3_image-3.4.6` into `/home/ale/.local/zlyme-sdl3-image-3.4.6`, against the installed host SDL 3.4.22. Its soname is `libSDL3_image.so.0`. Dynamic `NEEDED` entries are `libSDL3.so.0` and `libc.so.6`. PNG uses the shared libpng 1.6.59 that CMake found, loaded at runtime rather than linked into `NEEDED`. The production SDL3 and SDL3_image pins are unchanged. RmlUi's default path join removes a leading slash, so an absolute artwork source never opened and the image element drew a white rectangle. The shell keeps a source that already starts with `/`. A black shade at opacity 0.68 covers the frame behind the launch panel, because an `rgba` background on the dialog did not darken the list. The settled frames that passed the pixel checks are `/tmp/zlyme-ui-visual/frames.QaxDZtaL/`. Copies are `native-systems.png`, `native-games.png`, and `native-details.png` in that same parent. The equivalent prototype captures, using Game Boy, Super Mario Land, Tetris, Super Nintendo, and the same synthetic PNG, are `reference-match-systems.png`, `reference-match-games.png`, and `reference-match-details.png`. The earlier `reference-*.png` files stay the demo-library captures and are not this comparison. The shared fixture is `/tmp/zlyme-ui-visual/fixture/super-mario-land.png`. The measured native list is x=72, width 320, rows 54 px, selection `#FA7C08`, and the cover is x=400, y=80, 232×320. The prototype still draws a clock, battery, Wi-Fi, Bluetooth, Y Search, and X A–Z. Those are not drawn here. The prototype dialog button in that capture reads Back because the page simulates a finished launch. The shell button reads Launch. Tools stays unavailable. Left and right do not move focus between the rail and the list. This is not hardware acceptance and does not close 21D, 21E, or 21F.

Visual inspection, 2026-12-15. The maintainer supplied the native `frames.QaxDZtaL` PNGs and matching browser references from `2a5f1db1c3acaa5e921d6d1a839d11d6b8faf62b`. The list, rail, cover and dimmed backdrop match the intended geometry closely. The launch action rendered as a text-width inline orange box beside its hints. The RCSS now specifies block layout and full content width for the detail body, title, lines, action and hints; the host pixel test requires an almost full-height orange action at x=400 and x=520 and checks the backdrop shade. The supplied Games frame also has black gaps at y=52–54 inside the selected row. Their renderer-level cause is not established. The modal correction is source-only pending the real host render; it does not claim that the selection artifact is fixed. The native font is Atkinson Hyperlegible, while the supplied browser capture fell back to System UI. No hardware acceptance.

Rendered dialog, 2026-12-15. The host suite against SDL3_image 3.4.6 wrote `/tmp/zlyme-ui-visual/frames.pIgZjpG2`. The launch action was orange for 41 px at both x=400 and x=520, and the list under the shade read about (80, 39, 2). The same software frame still had the black wedge inside the selected row. The identical document with `ZLYME_UI_RENDER_DRIVER=opengl` wrote `frames.rAew7Atc` and that wedge was absent. A later software render, `frames.ewZEw1sw`, also filled the row. The rounded selection is unchanged. The hole is not a stable frontend geometry defect, and the SDL software rasterizer was not replaced. The product hint remains `opengles2`.

Status rail, 2026-12-15. The bottom of the rail draws the clock, battery percentage, charging mark, Wi-Fi, and Bluetooth. The shell does not own those subsystems. `zlyme-led status` prints `capacity` and `charging`. Capacity comes only from a Battery supply, and a missing or non-numeric value is unknown rather than the LED helper's 100 fallback. Charging is a non-battery supply with `online` of 1, or battery status Charging or Full. `zlyme-wifi link` prints one line from `wpa_state` and whether the supplicant and interface exist. It does not read the saved enable flag. `COMPLETED` is connected. Another `wpa_state`, or a live supplicant, is disconnected. An interface with no supplicant is off. Neither is unavailable. `zlyme-bluetooth status` reads BlueZ Powered and Device1 Connected. No `hci` directory is unavailable. A Powered adapter with no connected device is disconnected, not connected. A failed BlueZ reply is unknown. The clock is `localtime_r`, woken by a timer aimed at the next minute. `ZLYME_UI_CLOCK` is a host fixture, not a setting. The other readings reuse the status worker. It reads them once at start and again on a 10 second wait that a status-screen request can interrupt. `ZLYME_UI_STATUS_INTERVAL_MS` is a host fixture bounded from 50 ms to 60 s. A failed command leaves that field unknown and does not clear the others. Unknown and unavailable are not drawn as a percentage or as a connected icon. The percentage is shown whenever it is known. The glyphs are original MIT masks, tinted with the existing orange and unavailable roles. Search, resume, and rail focus are still not implemented. This is not hardware acceptance.

Status reading, 2026-12-15. The sentences above that treat any other `wpa_state` or a live supplicant as disconnected, and that wake the clock with a separate timer, are the first implementation. `zlyme-led status` returns before LED discovery and does not call `wait_sysfs`. `charging=1` is a confirmed online bit or battery status Charging or Full. `charging=0` is a confirmed Discharging or Not charging status, and online 0, with no unreadable field. Anything else, including a missing supply, is `charging=unknown`. `charger_online` and the LED watcher are unchanged. `zlyme-wifi link` accepts only the known wpa_supplicant states. `COMPLETED` is connected. `INTERFACE_DISABLED` is off. The other known states are disconnected. A failed or timed-out status read while the supplicant is alive is unknown. `wpa_cli` and `dbus-send` for these reads are bounded by `timeout 1`. `zlyme-bluetooth status` reads Powered on `/org/bluez/<adapter>` and counts Connected only for `org.bluez.Device1` objects under that adapter. A rail update that does not change the reading does not rebuild the list, restart the selection animation, or rewrite Details. The clock wait is the existing frame deadline, aimed at the next minute, not a second timer. `ZLYME_UI_CLOCK` and `ZLYME_UI_STATUS_INTERVAL_MS` exist only in the host-test build. The shell opens on the system list. Rail focus is separate from the selected row. Left moves to the rail, Up and Down move among Games, Settings, and Quick, and Right or Confirm enters that section without launching a row. Tools stays unavailable and is not a stop. Back from the top of a section returns to the rail. Back from the rail returns to the current Games list with content focus. Another Back walks from a game or collection list to the system list. Quick Menu returns to the page and focus that opened it. Confirm while the rail has focus does not launch. `ZLYME_UI_DEV_STATUS=1` is not required: `--demo` without a library opens the diagnostic Status screen after the system list. The tracer remains `zlyme-ui` without `--shell`. A pending demo or host screenshot still rechecks within 50 ms, so the minute deadline does not stall that capture. Validation runs [49599712683](https://github.com/Zetarancio/zlyme/actions/runs/49599712683) and [49600156375](https://github.com/Zetarancio/zlyme/actions/runs/49600156375) passed on `720e2fc4a31557b89c7e7851e91b46acf243ffd1`. Validation runs [49621272213](https://github.com/Zetarancio/zlyme/actions/runs/49621272213) and [49621286582](https://github.com/Zetarancio/zlyme/actions/runs/49621286582) passed on `484881696cc0362c15a5b539ad2a59b46d135326`. Returning to a game list uses the game identity the last scan reconciled. A saved row number is not put back over that identity. The Quick Menu uses the full width beside the rail: volume and brightness are full-width sliders, Wi-Fi and Bluetooth are a pair of tiles, and SSH, Samba, and Syncthing are three tiles. Sleep, Shutdown, and Reboot are drawn and do not run. Left and right adjust a slider or move between tiles. Confirm toggles the selected service. Unknown readback is not drawn as Off. Volume remains the saved route percent. Brightness remains the panel step, shown as ten times that step. Wi-Fi readback uses `zlyme-wifi link`. A service whose saved flag is on is not described as running when Wi-Fi is off. Bluetooth readback uses `zlyme-bluetooth status`. Confirming either radio reads that same command again. The tile uses `parse_link_line` on that output. Connected, disconnected, off, unavailable, and unknown stay distinct. A disconnected radio is not drawn as off. A failed command or failed read is not drawn as a successful tile. Pending replaces the settled value until the command finishes. The content grid is 560 px wide, from x=72 to x=632: sliders are 52 px tall, and the radio, service, and power rows are 100 px tall with 8 px gaps. Radio tiles are 276 px. The three-column rows split the remaining 544 px. Host frames for the first geometry pass are `/tmp/zlyme-ui-visual/frames.ikONpjkM`. Those frames were rejected: the rows were packed together and the software renderer drew black lines through the tiles. `row-gap` on a column flex box in RmlUi `ba95ffe8` did not separate the rows. `margin-bottom: 8px` does. The same document on the host SDL 3.4.22 OpenGL and OpenGL ES 2 renderers did not show those black lines. The software renderer did. The production SDL3 pin `d106d0adf6cec2849368d9cf1c786c23802a4e25` still declares 3.4.23 and was not changed. The later OpenGL frames are `/tmp/zlyme-ui-visual/frames.Iir6Fz88`. Measured rows are y=8–59, 68–119, 128–227, 236–335, and 344–443. The volume track on that frame runs about x=237–544. Later the track width lives in the stylesheet. The fill and thumb are a percentage of that track. A tile row shares its width. A fresh Quick Menu read replaces the command line for each row it actually read. A radio label keeps the saved flag beside the live link when those differ: `Off · connected`, `On · off`, and `On · disconnected` are examples. C++ owns the values. RML owns the hierarchy. RCSS owns spacing. The 640×480 frame is the logical composition. Physical HDMI scaling is not implemented. The rail, lists, artwork, and dialog are still absolutely placed. Correction, 2026-12-15. The four Validation runs named earlier in this paragraph are not all on `698d6231`. [49634883717](https://github.com/Zetarancio/zlyme/actions/runs/49634883717) and [49634903287](https://github.com/Zetarancio/zlyme/actions/runs/49634903287) passed on `aee7380d`. [49636689201](https://github.com/Zetarancio/zlyme/actions/runs/49636689201) and [49636703456](https://github.com/Zetarancio/zlyme/actions/runs/49636703456) passed on `698d6231`. The maintenance index has the later runs. A slider hint is Left/Right Adjust. A tile hint is A Toggle. The rail hint is A Select. Validation runs [49634883717](https://github.com/Zetarancio/zlyme/actions/runs/49634883717), [49634903287](https://github.com/Zetarancio/zlyme/actions/runs/49634903287), [49636689201](https://github.com/Zetarancio/zlyme/actions/runs/49636689201), and [49636703456](https://github.com/Zetarancio/zlyme/actions/runs/49636703456) passed on `698d623145d96c2fb0d57f9e82c4d0ca90136d76`. Host frames are `/tmp/zlyme-ui-visual/frames.PSmLd35E`. A later run that confirms a radio and reads the link again is `/tmp/zlyme-ui-visual/frames.OdXzvyT8`. The matching prototype frames are `/tmp/zlyme-ui-visual/reference-quick-known.png` and `reference-quick-blocked.png`. `zlyme-wifi link` rejects more than one `wpa_state` line. `charging=0` requires a Discharging, Not charging, or online 0 observation. A type file alone is unknown. Bluetooth clears a pending Connected value at each object and interface boundary and ignores a value that is not a single boolean. The host shell still `_exit`s before `worker.stop()` and `Rml::Shutdown`. That shortcut is not the production teardown. The worker's own `stop()` joins its thread and is what the SDL suite runs. Validation runs [49588034762](https://github.com/Zetarancio/zlyme/actions/runs/49588034762) and [49588054063](https://github.com/Zetarancio/zlyme/actions/runs/49588054063) passed on `d0e523c6af3fd0b5478d09fd5a50d11e82c73463`. This is not hardware acceptance.

Shared layout, 2026-12-15. The sentence above that the rail, lists, artwork, and dialog are still absolutely placed is the layout before this change. It stays as that record. The shell is now one row: a 64 px rail and a stage that takes the remaining width. The stage anchors the page canvas above a 32 px footer and anchors that footer to the bottom of the stage. Each rail control contains its icon and label. The clock, radio icons, and battery sit in one status group anchored to the bottom of the rail. On the 640×480 frame that group still starts at y=392. List rows take the width of their list. The list column stays 320 px, a game row stays 54 px, and the system list stays the unheaded 432 px height. Headed pages stay at y=50. System and game artwork stay absolute layers inside the canvas, at the same offsets as the previous stage. The launch dialog is an overlay of the document: its shade fills that overlay and its panel is centered at 480 px wide. Quick Menu rows take the width of the page. Their vertical separation is still `margin-bottom: 8px`. `row-gap` on a column flex box in RmlUi `ba95ffe8` does not separate those rows, and that pin's `column-gap` relative target is the containing block height. The 8 px length still separated the tiles. The volume thumb sits in a lane whose width is the track minus the 18 px thumb, and its `left` is a percentage of that lane. Host element boxes at 0, 1, 2, 5, 6, 40, 70, 94, 95, 97, 99, and 100 percent moved only forward and stayed inside the track. The 640×480 track was x=238, width 306. A 960×480 context grew that track to 626 px and the footer to 880 px. An 800×600 context grew the track to 466 px, the canvas height to 568 px, and moved the rail status to y=512. The rail stayed 64 px wide and the list stayed 320 px wide. Production initialization is still a 640×480 backend and RmlUi context. The other sizes exist only in the host-test build. The host SDL 3.4.22 header declares `SDL_SetRenderLogicalPresentation` and `SDL_ConvertEventToRenderCoordinates`. The shell does not call them. A later physical scale uses that one renderer boundary and does not also resize the RmlUi context. Home remains in the document and product navigation does not open it. OpenGL frames are `/tmp/zlyme-ui-visual/frames.MlASWiWd` for the shared screens, `frames.bdJHydYc` for Quick Menu states, `frames.tA4vVrt3` for the other logical sizes, and `frames.ggmhGR8K` for collections, appearance, about, status, an empty library, and a long name. A saved radio flag is still shown when the live link is unknown or unavailable. A get that fails after a successful adjustment is `readback failed`, distinct from a get that fails before the adjustment. This is not hardware acceptance. 21D, 21E, and 21F stay open. Validation runs [49658199505](https://github.com/Zetarancio/zlyme/actions/runs/49658199505) and [49658208468](https://github.com/Zetarancio/zlyme/actions/runs/49658208468) passed on `4c23042d`. Validation runs [49660686192](https://github.com/Zetarancio/zlyme/actions/runs/49660686192) and [49660694763](https://github.com/Zetarancio/zlyme/actions/runs/49660694763) passed on `dd0492b3`. Validation runs [49666621740](https://github.com/Zetarancio/zlyme/actions/runs/49666621740) and [49666633575](https://github.com/Zetarancio/zlyme/actions/runs/49666633575) passed on `387e2083`.

Radio slots, 2026-12-16. An unknown or unavailable radio used to take the `hidden` class, and that class is `display: none`. In the flex radio row the other icon then slid into the empty slot. The icon now stays a 22 px flex item and uses `visibility: hidden`, which this RmlUi pin keeps in the layout and does not paint. Host boxes kept Wi-Fi at x=6 and Bluetooth at x=36 for both known, Wi-Fi unknown, Bluetooth unknown, both unavailable, and the restored reading. The blank slot was black. The other icon stayed drawn. Frames are `/tmp/zlyme-ui-visual/frames.Piwrf2Mw`. Battery failure still hides only the battery icon. This is not hardware acceptance. 21D, 21E, and 21F stay open. The radio-slot frames in `/tmp/zlyme-phase21-visual.zip` were checked outside this repository: 35 PNGs, 26 box reports, and a manifest. The blank slots and the x=6 and x=36 boxes matched. `smoke-games.png` in the older shared capture still has a black line and is not clean accelerated evidence. Prototype PNGs were not in that archive. Exact prototype equivalence is not claimed. The accelerated frames are accepted for continued host development only.

Emulator preferences, 2026-12-16. Earlier sentences that say a native preference is not written are the state before this file. Recents are still not written. The only new file is `/storage/.config/zlyme-ui/prefs.tsv`. Its key is the unique filesystem UUID and the relative ROM path. The value is the emulator id chosen with Left or Right on Launch Details. Opening Details, scanning, showing the table default, and launching do not create a row. A missing UUID, an empty UUID, `-`, `ambiguous`, a duplicate UUID, or a stale publication does not write. The same resolved game reached from Games or from a collection uses that game's volume, not the collection owner's volume. The grammar is UTF-8, LF, no NUL, and no raw CR. A line is at most 1024 bytes without the LF. The file is at most 64 KiB. Schema 1 is:

```
zlyme-prefs 1
uuid-a	Roms/GB/One.gb	gambatte
uuid-b	Roms/GB/One.gb	mgba	kept
end
```

Fields escape `\\`, `\t`, `\n`, and `\r`. Extra fields are kept. A duplicate key, a missing `end`, or a broken escape is invalid. The live file is then left unchanged and Details says `preferences unreadable`. An absent file is not that failure. Schema 2 or higher is read when this grammar still parses and is not rewritten. A symlink is not a file and is not replaced. The writer builds a candidate in the same directory, validates it, `fsync`s it, and renames it over the live file. A directory `fsync` of `EINVAL` or `ENOTSUP` is not a failed replace. A failed write before the rename leaves the previous file. This is not a claim about power loss on exFAT. `.tmp` names are never loaded. A `.ready` file belongs to the migration generation and is not used here. The save runs off the frame thread. Details shows `saved`, `saving`, `not saved`, `unavailable`, or `default`. `default` is not an explicit backend: the launch record stays `emulator=-`, and `zlyme-library.sh` may still apply `zlyme-prefs.txt`. A saved or session id is written as that id and is exported as `ZLYME_LAUNCH_EMU`, which overrides the legacy lookup. An unavailable saved id stays on the line, can be replaced when another backend exists, and does not launch and does not become `emulator=-`. The native shell does not read or write `zlyme-prefs.txt`. 21D, 21E, and 21F stay open.

Preference requests, 2026-12-16. The fast path that treated a cached row as already saved was wrong while an older save for that key was still unpublished. A later choice of the cached id was dropped, and the older request could replace it. Accepted choices are now a short queue. The same key keeps only its latest value. Different keys stay separate. The worker copies the game and the publication snapshot under the library lock, then checks the publication and writes the file without holding that lock or the preference cache lock. Disk reads use one `O_NOFOLLOW` descriptor and stop at 64 KiB. Only a missing file is absent. An unreadable file is not overwritten. The candidate is parsed with the same rules as a live file before it can be renamed. `Published` means the rename finished and the directory sync succeeded or is unsupported. `Uncertain` means the rename finished and the directory sync did not. The new bytes are then the live file, and Details says `uncertain` rather than `saved`. A failure before rename leaves the previous file and Details says `not saved`. Completion posts the same SDL user event the other workers use, so the screen updates without another button. Shutdown finishes accepted requests. A newer schema still displays and is not rewritten (`read only`). Host validation on `82da5170` is runs [49677040975](https://github.com/Zetarancio/zlyme/actions/runs/49677040975) and [49677051246](https://github.com/Zetarancio/zlyme/actions/runs/49677051246). 21D, 21E, and 21F stay open.

Preference ownership, 2026-12-16. The worker no longer reads `scan_state`, the live selection, or the main-thread serial counters. The main thread copies the `GameRow` and the `Publication` it accepted. A newer choice for the same volume and relative path replaces that whole snapshot, including while the worker is held and has not renamed yet. The worker compares that snapshot with the live publication before it reads the preference file and again before it renames. A stale snapshot is `not saved` and is not applied to a replacement card. That check does not cover every physical card-removal race. Each key keeps its own emulator, request id, and outcome. Completed entries are capped; pending keys are not dropped to make room. The queue accepts at most eight games at once. A ninth new key is `not saved` and does not discard the others. Display, cycling, and launch use that per-key choice when one exists, otherwise the disk row. Completion of one key does not rewrite another key's outcome. Production stops the preference worker, which finishes accepted requests, before it stops the library worker. The host exit uses that same preference shutdown. A publication check is not a promise that storage will accept the write. Host validation on `694abd9d` is runs [49679190894](https://github.com/Zetarancio/zlyme/actions/runs/49679190894) and [49679203659](https://github.com/Zetarancio/zlyme/actions/runs/49679203659). 21D, 21E, and 21F stay open.

Preference successors, 2026-12-16. The sentence above that a newer choice replaces the snapshot while the worker is still held described the previous queue. The worker now copies the request once, and that copy is not changed. A later choice for the same key replaces a queued successor, or appends one when the key is already executing. An older completion does not mark a newer id saved. The same eight-request bound remains: a successor that does not fit is `not saved`. `publication_snapshot_ok` is the shared publication, file, and unique-volume check used by launch and by the worker. Launch still requires the current selection and the applied publication on the main thread. The worker checks the captured snapshot again after the preference file is read and before the rename. A missing, `-`, or `ambiguous` volume is not a key in the durable map. That game keeps one session choice for its library path, relative path, and publication, and the choice is not written and is not shown for another card. Display, cycling, and launch read one `preference_view` snapshot. `wake_shell` is the SDL wake used by the library scan, Quick Menu, and preference completion. Host validation on `11ad0535` is runs [49683939598](https://github.com/Zetarancio/zlyme/actions/runs/49683939598) and [49683951543](https://github.com/Zetarancio/zlyme/actions/runs/49683951543). 21D, 21E, and 21F stay open.

Interface masks, 2026-12-16. The rail, Quick Menu, and status glyphs are Tabler Icons outline SVGs from release v3.59.0, commit `c703485ba549bed90bbaae32d87b74f794f97f9f`, under the MIT notice in `theme/icons/tabler/LICENSE`. `theme/icons/ICON-PROVENANCE` maps each installed PNG to its source SVG. `rsvg-convert` 2.63.4 rasterizes a white mask. The stored SVG is not edited. The stylesheet still applies the orange, white, and gray tints. The logical boxes stay 34 px, 28 px, and 22 px. The SVG sources are not installed. 21D, 21E, and 21F stay open.

Launch confirmation, 2026-12-16. `native_started` is still set before `run_pak_cmd` and only means the validated launch was attempted. It is why the return record is written, including when the emulator never starts. It is not a recent. The waiter creates a pipe when `ZLYME_EXEC_ACK=1`. `zlyme-exec-ack` writes the absolute path it is about to exec, marks that descriptor close-on-exec, and execs. Exec failure writes `F`. A shell that exits first may write `W`. The waiter renames `exec-pending` to `exec-confirmed` only when the message is exactly that path and `/proc/<pid>/exe` of the still-live process is the same image. A close without that match is not confirmation. A failed acknowledgement does not stop the exec. That is process start, not a rendered frame. `ra-run.sh` is the covered path. A sink relaunch of the same attempt finds no pending file, so it does not write a second receipt. Standalone launchers that do not reach `zlyme-exec-ack` stay unaccounted. The preference publication check still runs in the worker before `publish_bytes`. It is not inside the rename.

Recently played, 2026-12-16. `/storage/.config/zlyme-ui/recents.tsv` is a separate schema-1 table. The same parser accepts a live file and a candidate. A candidate the parser rejects does not replace the live bytes. A row is the unique volume id, the relative path, and the launch attempt. Supported unknown fields stay on that row when a new launch moves it. The first row is the newest. Twenty rows are kept. There is no timestamp. The frontend is the only writer. It applies `exec-confirmed` once, and leaves the receipt in place when the publish fails or the recents file is invalid, newer, or unreadable. The same attempt does not move a row again. A missing or ambiguous volume is not written. The library list shows Recently Played when the table has rows. An entry resolves only when that volume and relative path are in the current catalog. A same filename on another card stays unavailable. Visibility in Settings is not a control yet. 21D, 21E, and 21F stay open.

User media is not configuration. Music and podcasts stay `/storage/Music` and `/storage/Podcasts`. Installed cheats stay `/storage/Cheats`. ZcrapeGoat state stays `/storage/.config/ZcrapeGoat`.

Transient POSIX-only data belongs under `/run` or `/tmp`. Samba's live private database stays `/tmp/samba-lib` because exFAT cannot store the mode bits that database needs. The NT hash export is `/storage/.config/zlyme/samba.account`. That file is not the live database. Samba 4.24.6 writes uid 0 into the smbpasswd export. `zlyme-samba-auth` rewrites that field to the unix uid before the file is kept and before import. `S70samba` creates `/var/run/samba` before `smbd`, because `smbd` does not create that parent, and it reports failure if `smbd` does not stay running. SSH, Samba, and Syncthing also stay down while the Wi-Fi flag is off. Their own enable flags stay.

Diagnostic logs are off by default. The ownership rule is `docs/decisions/0012-diagnostic-logging.md`. Settings → System → Advanced → System logs is the saved request for the next boot. `S15bootpart` latches `/run/zlyme/logs-effective` after storage is mounted and before the background seed. Producers read that file. `zlyme-ctl apply-logs` updates `/boot/zlyme-logs` through `zlyme-boot-write`, re-reading the saved value under that lock, and does not start or stop a capture interval. With the effective state on, `zlyme-logs` keeps five boot generations under `/storage/.logs`, `pak-log.sh` keeps three launches per PAK, and the initramfs writes a boot dmesg when `/boot/zlyme-logs` exists and the saved System logs value is on. A stale marker does not. The background seed removes that marker once, through `zlyme-boot-write`, only after re-reading a saved value of off under the boot-write lock. `S15bootpart` calls `zlyme-logs start boot` from the background seed. `S28minui` leaves that off the first-frame path. A `flock` on the generation marker makes overlapping `start` calls rotate once. `S28minui` leaves `nextui-session` stdout on `/tmp/nextui-session.log` for the life of that process. `nextui-session` writes its own lines to `/tmp/nextui-session.txt`. Zlyme-owned event lines carry the UTC wall clock and the monotonic seconds since boot. The wall clock can be wrong until NTP. While the effective state is on, `zlyme-logs` appends the new bytes of those files to `system-0/session.txt` and `system-0/next.txt`. `start boot` copies session bytes that exist at that moment. The session process does not hold a descriptor on `/storage`. The watermark, unread, incomplete, and Weston stale markers stay for a failed size read, a failed lock, and a Weston file that is replaced during a logged boot. Settings does not use them to toggle capture.

A launch that already opened a PAK log keeps that descriptor until the process exits. The next launch trims that completed file to its last 1 MiB, then rotates. A launch that starts while the effective state is off creates no PAK file. OpenBOR's native logs are `paks/OPENBOR/` while the effective state is on and `/tmp/zlyme-openbor/Logs` while it is off. The next launch trims regular files in that log directory to 1 MiB. Saves stay in `OPENBOR_SAVES_DIR` and screenshots in `OPENBOR_SCREENSHOTS_DIR`. Ruffle saves stay in `RUFFLE_DATA_DIR`. Its auxiliary log is `/storage/.config/ruffle/logs` while the effective state is on and `/tmp/zlyme-ruffle/logs` while it is off. The launcher still creates `/storage/.config/ruffle/logs`, because the image symlinks the runtime's `logs` directory there and the runtime exits if that symlink is dangling. PortMaster writes `paks/portmaster.txt` while the effective state is on. If that file cannot be opened, pugwash still runs and the wrapper returns pugwash's status. After pugwash returns, including when the restart loop exits early, that file is trimmed to 1 MiB. The on-screen error is the last matching line of the transcript from before the trim. The exit status is pugwash's, or the prepare failure's when prepare exits. A Weston log uses the same byte offset as the session files. `/boot/zlyme-logs` is created or removed when Settings changes, through `zlyme-boot-write`, so the next boot's initramfs matches the saved request. Snapshots do not remount the boot volume.

Service text stays on tmpfs. Each `zlyme-logs start`, including the snapshots `nextui-session` takes after the frontend, after a PAK, and before `zlyme-halt`, appends only the bytes those files gained while the effective state was on. The saved copy is kept to 64 KiB. The files are `/tmp/inputplumber.log`, `/tmp/zlyme-input.log`, the late input, PipeWire, and Bluetooth startup transcripts, `/tmp/zlyme-storage.log`, `/tmp/zlyme-led.log`, `/tmp/zlyme-net-async.log`, `/tmp/boot-timing`, and `/tmp/nextui.txt`. The Wi-Fi line in the async file is the word `reconcile`. A failed copy leaves the previous saved tail in place and does not advance the cursor. A failed size read does the same: it is not treated as an empty or replaced file, and it does not pull in bytes from before the effective state was on. The next readable snapshot records the size and copies only what is new after that, for the session files as well as the service tails. If `stop` cannot take the lock, it leaves an incomplete marker and does not copy. The next locked `start` watermarks again and does not rotate a second generation. If `weston-closed` cannot take the lock while logging stays on, the next Weston log in that interval is copied from its beginning onto the tail already saved. A later `start` in the same boot records its own Weston watermark and drops that stale marker, so text already in the file is not copied. Settings does not open that interval. If `flock` is not available, `zlyme-logs` does not rotate or copy. The product image's BusyBox has the applet. `dmesg` remains a snapshot of the kernel ring at that moment. `zlyme-weston-run` requests the same snapshot before it deletes `/run/zlyme-weston/weston.log`, and clears the Weston cursor after the file is gone. syslogd and klogd are left alone: Zlyme does not own a file for them. PipeWire and `bluetoothd` have no Zlyme log of their own after the startup transcript.

The known files in one system generation are trimmed toward 2 MiB by shortening the session copies. A session copy is also kept to 1 MiB. When the known diagnostic files under `/storage/.logs` exceed 32 MiB, `zlyme-logs` removes its own files in `system-4`, then `system-3`, then `paks/*.log.2` and `paks/*.log.1`. The current `paks/*.log`, `portmaster.txt`, OpenBOR's log directory, and any other name stay. An open writer can grow past these figures until the next completed-file trim. One current log for every shipped PAK, at 1 MiB each, is already more than 32 MiB, so that total is not a hard ceiling. OpenBOR can also keep a separate native file for each name it creates, each trimmed to 1 MiB only on the next launch. Ruffle's native launcher tees one log per SWF under its auxiliary directory. That file can grow for the whole launch. The next logs-on launch trims regular files there to 1 MiB. Neither program is stopped because a log reached a size. Two files reach the card on every boot regardless of the flag: `rc.late` copies `/tmp/boot-timing` to `/storage/.config/zlyme/boot-timing` and `/tmp/nextui.txt` to `/storage/.config/nextui/my355/logs/nextui.txt` six times, 5 s apart, so a hung panel still leaves evidence after the card is pulled.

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

A later release does not rewrite U-Boot. The tar's `idbloader.img` and `u-boot.itb` are parked in `/storage/.update/bootloader/`. `zlyme-update uboot` writes them only when `/boot` is the primary boot partition on the primary disk, that disk's logical block size is 512 bytes, and the one `uboot` partition on that disk starts at LBA 16384 and can hold the payload. It reads both regions back. Host checks resolve the target and do not write a real disk. The zlyme44.6 image is the exception. `make-update-tar.sh` sets `ZLYME_UBOOT_MIGRATE=zlyme44.6` in the archived `post-update.sh` only while `ZLYME_VERSION` is `zlyme44.6`. The published 44.5 updater extracts that hook and not a separate marker file. The hook uses `cp`, `mkdir`, and `printf`, which the initramfs has, and copies that tar's `idbloader.img` and `u-boot.itb` to `/storage/.update/uboot-44.6/`. `S19ubootmigrate` writes that saved pair, not a later tar's parked blobs, and only after initramfs has committed the new root and removed `pending`. For later versions the packer leaves that hook gate empty, so the hook does not arm a write. The write is skipped when both regions already match. Below 25% battery, with no supply reporting `online` of 1, the request stays and the next boot tries again before any write. Once `/storage/.config/zlyme/uboot-44.6` records a pair, including a failed or partial write, another boot does not write those bytes. A later zlyme44.6 pair with different hashes is not blocked by that record. The staged blobs and that result file remain. `zlyme-update uboot` is still the manual command.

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
- Settings owns calibration, deadzone, and displayed Rumble Strength. The files live under `/storage/.config/zlyme/miyoo-flip-gamepad/`, and `rc.late` restores them after the first frame. A missing or invalid `rumble.config` uses the displayed product default of 40% (`FF_DEFAULT_GAIN_PERCENT`), which the userspace curve in `ff_gain.c` maps to `FF_GAIN`. A saved `rumble.config` is kept. Fresh Haptic feedback is on. An existing `haptics=` value is kept. Haptic feedback only gates NextUI's own pulses;
- The retired ROCKNIX gamepad package is not part of the product. InputPlumber v0.82.0 starts after the first frame. Its device files `20-zlyme_miyoo_flip.yaml` (built-in pad) and `80-zlyme_external_gamepad.yaml` (external pads) set `auto_manage: false` and target `xb360`. `zlyme-input` then sets `ManageAllDevices` and keeps one composite per player controller. It re-enables management if InputPlumber restarts, and puts external controllers ahead of the built-in pad in player order. The built-in map sends D-pad buttons to hats, digital L2/R2 (`BTN_TL2`/`BTN_TR2`) to binary `ABS_Z`/`ABS_RZ`, and the printed A/B/X/Y buttons to Xbox A/B/X/Y on the `xb360` target. NextUI uses that virtual controller after it appears. Settings → Joysticks releases only the built-in composite, uses the physical pad, then reclaims it. MENU stays on that managed gamepad (`BTN_MODE` physically, Guide on the virtual pad). Volume, power, and the lid switch remain independent system inputs;
- lid switch (`gpio-keys-hall`, `SW_LID`);
- power key (RK817 `rk805 pwrkey`);
- volume keys (`gpio-keys-volume`) and MENU+volume brightness;
- NextUI `my355` platform code;
- `zlyme-keylidmon` while another application owns the screen. It is Class A because it hosts NextUI's msettings shared memory. Its MENU state comes from the virtual Guide button. Volume, power, and the lid stay on their own devices;
- `zlyme-pak-hotkey` exits a pak on MENU+START from one virtual controller. It does not combine those buttons across two controllers. It reads only InputPlumber `xb360` targets, so the MENU+START exit needs InputPlumber running.

The physical driver leaves Linux `flat` and `fuzz` at 0. A nonzero `flat` would add a second deadzone in a consumer that honors it, and a nonzero `fuzz` filters axis changes in the input core.

These are board/platform responsibilities.

Frontend and emulator launch code should consume normal Linux input/SDL interfaces rather than Miyoo-specific sysfs or GPIO knowledge whenever possible.

### Sleep and suspend

NextUI owns sleep while `nextui.elf` is on screen. `zlyme-keylidmon` owns it while a pak owns the screen. Both use the same suspend helper and radio ordering.

- NextUI, power press: `PWR_sleepNow` mutes audio, turns the backlight off, sends `SIGSTOP` to `zlyme-keylidmon`, sets CPU powersave, syncs, runs `zlyme-radios pre`, then runs the suspend helper. Holding power for 1 s powers off instead.
- NextUI, lid close: `PWR_sleepNow`, the same mem path as a short power press. A second close while the lid stays shut does not stack another request. The one-second resume guard drops a lid edge as well as a power edge.
- NextUI, screen timeout: `PWR_sleep` is hybrid sleep, with the screen and radios off while it waits for a wake input. After the suspend timeout it enters the same mem suspend, unless the device is charging or USB keep-awake applies.
- Pak on screen, power press: `zlyme-keylidmon` runs `zlyme-governor idle`, `zlyme-radios pre`, the suspend helper, then `zlyme-governor resume` and `zlyme-radios resume`, and ignores the wake press for 1 s.
- Pak on screen, lid close: the same mem sequence as the power press. A close while that period is already asleep does not request mem again. Opening the lid clears the period. The hall node is unchanged. On the installed candidate, one lid open woke the device after that close. A long suspend was not part of that check.

The suspend helper is `package/system/nextui/zlyme/suspend`, installed as `/usr/share/nextui/bin/suspend`. It syncs and writes `mem` to `/sys/power/state`. It leaves an existing RTC wake alarm in place. Published `zlyme44` clears any RTC wake alarm, then programs a relative alarm of 86400 s before it syncs and writes `mem`. That timer is software policy left over from the 2026-09-13 timed-suspend test (`083e8061c47354325e7356966541642bb3062cfe`). No Miyoo Flip hardware limit of 24 hours is documented, and a full 24-hour suspend was not part of hardware acceptance. Normal wake sources (power button, volume keys, lid open) are separate. Published `zlyme44.2` does not read, clear, or program `/sys/class/rtc/rtc0/wakealarm`. An alarm programmed on purpose is preserved. RTC support stays in the kernel, and an RTC wake remains a valid hardware wake source. That helper was device-accepted in the unpublished `zlyme44.1` source at `6a398b311310246ef6a5515ed72805c6f58d787d` and shipped in `zlyme44.2`. The helper in this tree is that same program. The acceptance record is in `docs/MAINTENANCE.md`.

`zlyme-radios pre` stops Bluetooth before Wi-Fi: it saves the BlueZ store, then stops `bluetoothd` and Wi-Fi. Bluetooth goes first so `rtl8733bu_power` can cut the combo chip in its late suspend phase without hanging `hci_dev_close`. `zlyme-radios resume` starts Wi-Fi first, then `btusb` and `bluetoothd`, and reopens the DMC range once. NextUI runs `zlyme-radios resume` in the background. `/tmp/zlyme-keep-emu` still suppresses a library rescan while a test holds it. The 25-second hold that existed for `zlyme-btsink` is gone.

Kernel patch `9901` disables async suspend/resume by default. On the Flip, mem suspend is BL31 deep suspend (see "Deep suspend" below).

## 11. Frontend and PAK runtime

Five roles stay distinct. Production boot still starts NextUI. That is the released default frontend. `zlyme-ui --shell` is the native development frontend. No boot script starts it, and the minimal image does not select the package. `zlyme-session` is the frontend-independent session owner: the lock, the launch record, the pak waiter, and the execution receipt. `ra-run` is still installed by the NextUI package at `/usr/bin/ra-run`. That path is a transitional dependency for RetroArch launches, not a second copy. After cutover, the shared launcher belongs with the session, and the NextUI compatibility names retire at 21J1. Host tests are not hardware acceptance, and this shell is not the accepted root.

The dated frontend notes in section 6 record how the native shell was built. They are not a second current contract. They stay until a maintainer accepts a retirement. The clause map for that review is `docs/research/phase-21-frontend-contract-map.md`.

`zlyme-ui` is an AArch64 PIE that needs `librmlui.so`, `libSDL3_image.so.0`, `libSDL3.so.0`, and `libfreetype.so.6`, with no RPATH.

### Native shell

The native shell is one 640×480 document. The shell is one row: a 64 px rail and a stage that takes the remaining width. The stage anchors the page canvas above a 32 px footer. List rows take the width of their list. The list column is 320 px, a game row is 54 px, and the system list is the unheaded 432 px height. Headed pages start at y=50. System and game artwork are absolute layers inside the canvas. The launch dialog is an overlay; its panel is 480 px wide and centered. Quick Menu rows use `margin-bottom: 8px`. `row-gap` on a column flex box in RmlUi `ba95ffe8` does not separate those rows. The volume thumb is 18 px, in a lane that is the track minus that thumb. Production initialization is a 640×480 backend and one RmlUi context. A later physical scale uses that renderer boundary and does not also resize the context. Home stays in the document. Product navigation does not open it. An unknown radio stays a 22 px slot with `visibility: hidden`.

Systems, Games, Collections, collection contents, and Recently Played share one row markup and one visible window. Settings Appearance and About use that same row markup. Each screen keeps its own actions. C++ owns state, focus, navigation, and values. RML owns the hierarchy. RCSS owns presentation. RmlUi calculates positions.

A game identity is the unique filesystem UUID and the relative ROM path. One catalog lookup resolves that pair for the recents list, for artwork, and for opening a recent entry. Opening the entry then uses the same per-system row index as the rest of the library, and it requires the catalog game's volume. A missing pair, or a volume that does not match, stays unavailable and does not open another card's file. Games, Collections, and Recently Played open one Details dialog. The page that opened it is the page Back returns to.

`/storage/.config/zlyme-ui/prefs.tsv` is schema 1. The key is that volume and relative path. The value is the emulator id chosen on Details. Opening Details, scanning, showing the table default, and launching do not create a row. A missing, empty, `-`, `ambiguous`, or duplicate volume, or a stale publication, is not written. A volume that is not durable keeps one session choice for that library path, relative path, and publication. That choice is not a durable key. The grammar is UTF-8, LF, no NUL, and no raw CR. A line is at most 1024 bytes without the LF. The file is at most 64 KiB. Fields escape `\\`, tab, LF, and CR. Extra fields are kept. Schema 2 or higher is displayed and is not rewritten. The same parser accepts a live file and a candidate. The writer validates the candidate, `fsync`s it, and renames it over the live file. `Published` means the rename finished and the directory sync succeeded or is unsupported. `Uncertain` means the rename finished and the directory sync failed. The new bytes are then the live file. A failure before rename leaves the previous file. Power loss on exFAT is not established. The worker copies one immutable game and publication. A later choice for that key queues a successor and does not change the request already executing. The queue holds at most eight requests. The preference worker finishes accepted requests before the library worker stops. Display, cycling, and launch read one preference snapshot. The native shell does not read or write `zlyme-prefs.txt`.

`/storage/.config/zlyme-ui/recents.tsv` is a separate schema-1 table. A row is the volume, the relative path, and the launch attempt. At most 20 rows are kept, newest first, with no timestamp. The same parser accepts a live file and a candidate. The frontend is the only writer. It applies `/run/zlyme/exec-confirmed` when `ZLYME_UI_SESSION=1`, and only after publication is `Published` or `Uncertain`. A failed publish leaves the receipt. The same attempt does not move a row again. A missing or ambiguous volume is not a row. The library list shows Recently Played when the table has rows. The main thread applies that insertion. When the library serial is unchanged, the selected library row moves by one, so the same system stays selected. An unresolved recent shows its basename and stays unavailable. Settings has no visibility control for this list yet.

Rail, Quick Menu, and status glyphs are Tabler Icons outline SVGs, release v3.59.0, commit `c703485ba549bed90bbaae32d87b74f794f97f9f`, under the MIT notice recorded in `theme/icons/ICON-PROVENANCE`. The installed PNGs are white masks. The stylesheet applies the tints. The logical boxes are 34 px, 28 px, and 22 px. The SVG sources are not installed.

`zlyme-pak-spawn` creates the acknowledgement pipe when `ZLYME_EXEC_ACK=1`. `zlyme-exec-ack` writes the absolute path it is about to exec and marks that descriptor close-on-exec. It ignores `SIGPIPE` only for that write, then restores the previous disposition before `execvp`. A failed path, write, or descriptor is closed. That failure does not stop the exec and does not publish a receipt. Exec failure writes `F` and returns 127. The waiter renames `exec-pending` to `exec-confirmed` only when the message is exactly that path and `/proc/<pid>/exe` of the still-live process is the same image. If the read end cannot be set non-blocking, the waiter closes it and does not account. The drain does not block session cleanup. `native_started` means the validated attempt began. It is why the return record can be written. It is not a recent. `ra-run` is the covered path. It still reads `minuisettings.txt` and passes RetroArch `--appendconfig` for achievements, save and BIOS directories, joypad routing, and the content overlay. That NextUI configuration is why `nextui.mk` still installs the one path `/usr/bin/ra-run`. Standalone launchers that do not reach `zlyme-exec-ack` stay unaccounted. A process that exits before its image can be read stays unaccounted. Confirmation is process start, not a rendered frame.

Host suites exercise this shell. They are not hardware acceptance. An incremental package rebuild can empty that package's `.files-list.txt`. 21D, 21E, and 21F stay open.

ZcrapeGoat is the built-in artwork, manual, and cheat tool. Its tree is a vendored upstream import plus ordinary Zlyme commits, not a patch stack. It reads `/run/zlyme/libraries`. Artwork stays beside the ROM. Cheats stay on `/storage/Cheats`.

NextUI writes `/tmp/next` and exits. The file is text, not a shell command:

```text
ZLYME1
1 or 2
/absolute/path/launch.sh
/optional/rom
```

The count is 1 for a Tool, Settings, or an assigned function button, and 2 when a ROM is passed. A newline or other ASCII control except a tab is not queued. `nextui-session` rejects a file that is truncated, has the wrong marker, has a count other than 1 or 2, has any bytes after the last field, contains a NUL, contains an ASCII control other than a tab, or names an executable that is not an absolute `launch.sh`. The executable and the ROM are arguments of one fixed shell program. `PORTS.pak` and `WINE.pak` cleanup looks at that executable path. A ROM whose name contains those strings does not select the cleanup. The input filter is sourced inside the pak process. Settings does not get it. The proxy URL is taken from `zlyme-proxy get` inside that same process and exported only when the host and port match the helper's checks.

The launcher lifecycle is approximately:

```text
NextUI
  v
PAK launch.sh
  v
nextui-session stops the splash and drops DRM master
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
NextUI restarts/resumes
```

`zlyme-pak-spawn` publishes the leader only after `setsid()` succeeds and records both the leader's and its own `/proc` start times. `zlyme-pak-hotkey` opens and retains a pidfd for that exact spawn waiter before reading input. MENU+START signals only the waiter through the pidfd; the helper never targets the frontend or a numeric process group. The waiter owns bounded TERM/KILL cleanup of the recorded pak session. When the leader exits, it enumerates the original session. Zombies do not count as owners. A member is signaled only while its PID, start time, session, and process group still match, using a pidfd; it never falls back to an unchecked numeric PID. Enumeration errors, allocation failures, identity changes, and members that remain after bounded TERM and KILL waits return status 125. A pak's own status 125 is remapped to an ordinary launch failure so it cannot imitate that ownership result. PortMaster cleanup and Wine prefix cleanup still run. PSP, Flycast, and Dolphin keep their recorded mounts. `nextui-session` writes `/run/zlyme/pak-cleanup-failed`, removes the relaunch permit, and leaves its loop before it reads `/tmp/poweroff` or `/tmp/reboot`. It does not start another direct-KMS frontend and does not run `zlyme-halt`. `zlyme-led watch` does not read that marker. A power cycle that does not depend on this session is the recovery path.

That ownership boundary is the session created for the launch. A process that deliberately creates a new session leaves it. PortMaster's known detached Wine and compatibility resources have separate recorded cleanup owners. Zlyme does not add a subreaper, global process-name killer, or launcher watchdog without runtime evidence that a supported port needs a broader boundary.

PAK and emulator behavior should be portable across devices where possible.

Device-specific frontend integration belongs in a NextUI platform directory such as:

```text
workspace/my355/
```

`nextui.mk` builds the platform named by `BR2_PACKAGE_NEXTUI_PLATFORM`, so platform selection is part of the selected device configuration. `zlyme-session` still hardcodes `my355` (section 4).

NextUI selects `zlyme-artbook`. That package runs only on the build host. It installs the finished system and Tool PNGs, `special/recent.png`, and `special/tools.png` for the Tools root, at `/usr/share/nextui/artbook` in the root squashfs. The full card image stores that squashfs as `zlyme` on the boot partition, and the normal OTA carries the same `zlyme` member. The Flip does not download an artwork pack. User `.media` images and `/storage/bg.png` stay on the card. The minimal image does not build NextUI, so it does not install these files. `board/my355/assert-input-rootfs.sh` checks the packed list when NextUI is in the image. NextUI resolves Recently Played in this order: `/storage/.config/nextui/shared/artbook/special/recent.png`, then `/storage/bg.png`, then `/usr/share/nextui/artbook/special/recent.png`. A file left at `/storage/Recently Played/.media/bg.png` is not used. The folder can be absent. Only the firmware file reserves the name column. `zlyme-stock-seed` does not copy, delete, or rewrite that picture. `board/my355/post-update.sh` copies a regular file from the zlyme44.3 folder path into the shared override when the override is absent and the file is not one of the two built-in renders. It leaves the old file and the history list in place.

### Frontend source and Settings

Frontend behavior comes from the `Zetarancio/NextUI` fork at the exact commit pinned by `NEXTUI_VERSION` in `package/system/nextui/nextui.mk`. The fork records its LoveRetro base in `UPSTREAM`. `nextui.elf`, `settings.elf`, the `PWR_*` sleep path, the my355 platform code, and the Settings menus (GPU, Joysticks, update, reset) live in that fork, not in this repository. The session is `package/system/zlyme-session/zlyme-session`. The NextUI package keeps the `zlyme/` helpers and the stock PAKs. A frontend change is a fork commit plus a pin change. `docs/MAINTENANCE.md` describes that workflow.

Settings stores Zlyme policy as one file per flag, `/storage/.config/zlyme/<name>`, through `zlyme-ctl get` and `set`. Init scripts read the same flags with `zlyme-ctl want`. An empty or missing file means the default in `zlyme-ctl`, which matches the `S15bootpart` seed. The application proxy is one exception: one file, `/storage/.config/zlyme/proxy.conf`, read and written by `zlyme-proxy`. The updater asks that helper on each request. `nextui-session` applies it inside the pak process at launch, from `zlyme-proxy get`, not by evaluating shell text. It is not a transparent tunnel. The helper creates that file with a restrictive mode when the filesystem can store one. `/storage` is exFAT, so the mode is not stored and is not a confidentiality control. The file has no credentials.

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

`nextui-session` exports `LD_LIBRARY_PATH=/storage/.config/zlyme/lib:/usr/lib`. `portmaster-launch` starts the PortMaster GUI and prepends `/usr/share/nextui/lib:/usr/lib`. `PORTS.pak/launch.sh` starts one port and does not set `LD_LIBRARY_PATH`, so the port inherits the session value. A port that calls `get_controls` then has `/usr/lib/compat` in front of that. `zlyme-portmaster-exec` does not change the variable. The Weston wrapper it can install prepends that runtime's `lib_aarch64` for the AArch64 Weston path.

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

RetroArch's stock configuration is `/usr/share/zlyme/retroarch/retroarch.cfg`. `zlyme-stock-seed` copies it to `/storage/.config/retroarch/retroarch.cfg` when that file is missing or empty, and when Reset RetroArch configuration runs. `ra-run` does not write that file. Session values go through `--appendconfig`. RetroArch 1.22.2 installs a file at `/etc/retroarch.cfg` and uses it as the skeleton only when it creates a missing user file. The overlay at that path has no settings. The stock file sets `config_save_on_exit` to false. Saving the configuration from RetroArch's own menu still writes the running settings.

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

After the first-frame gate (section 5), `rc.late` starts these in the background: seedrng, syslogd, klogd, sysctl, Avahi setup, zram, LEDs and the `smart` governor profile (`S27led`), udev coldplug for everything except block devices (`S29udevtrigger`), IRQ affinity, network, Avahi, crond, `zlyme-net-services`, Samba's init script, Wi-Fi, and `S49ntp`. `zlyme-net-services` starts SSH, Samba, and Syncthing only when Wi-Fi is on and that service is enabled. Turning Wi-Fi off stops all three. Settings and the quick menu call that same helper without waiting for it. One short-lived worker serializes those passes and rereads the saved flag after it takes the lock. `rc.late` still starts the helper in the background after the first frame. The quick menu treats the saved Wi-Fi flag as enabled, whether or not the radio has associated. A separate background chain starts D-Bus, then forks InputPlumber, `zlyme-input`, `btusb`, and `bluetoothd` beside `S33pipewire`. PipeWire does not wait for Bluetooth, and input does not wait for a codec node. There is no `S21pulse`, `zlyme-btsink`, or BlueALSA in that chain. After an OTA it also runs `zlyme-update reapply`.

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

Nothing loads the combo chip at boot. `zlyme-combo` loads `rtl8733bu_power` and `8733bu` on demand and toggles rfkill. `rc.late` runs `S30wifi`, `S35btusb`, and `S40bluetoothd`, and each does nothing unless its `wifi` or `bluetooth` flag is on (both default on). The BlueZ store lives on tmpfs (`/run/bluetooth`) because exFAT cannot hold its file names. `zlyme-bluetooth` saves and restores it as `/storage/.config/bluetooth.tar`. The Wi-Fi regulatory country is the global `country=` line in `/storage/.config/wpa_supplicant.conf`, written by `zlyme-wifi`. No line means world (`00`).

### Time

The RTC and the system clock are UTC. `S49ntp` starts in the background from `rc.late`, after the first frame. If the clock year is before 2024 it reads the HTTP `Date` header from `http://1.1.1.1`, sets the system clock as UTC, and writes the RTC with `hwclock -u -w`. It then starts one BusyBox `ntpd` client against `time.cloudflare.com` and `pool.ntp.org`. The initramfs busybox does not include `ntpd`. BusyBox passes the callback an action argument (`step`, `stratum`, `periodic`, or `unsync`) and puts the offset in the environment. A `step` whose absolute integer seconds are 30 or more writes the RTC, again with `hwclock -u -w`. Smaller steps, and the other actions, do not. `start`, `kick`, and `reopen` share a lock so only one client runs. Wi-Fi association and resume ask `S49ntp` to run again. A start, kick, or reopen with Wi-Fi left off, or with no default route, does not leave a client polling. `/etc/localtime` is a squashfs symlink to `/storage/.config/nextui/shared/localtime`, which `zlyme-timezone` maintains. `S15bootpart` ensures that file exists before NextUI starts. The frontend clock reads the system time when it draws, so a correction shows on the next frame.

## 14. Package boundary

`package/` should contain reusable software packages.

A package may be used only by `my355` today without being moved under a fake generic framework.

When a package is inherently board-specific, express that dependency explicitly in Kconfig or keep the hardware implementation in the board overlay.

Examples:

- `zlyme-jackd`, `zlyme-keylidmon`, `zlyme-input`, `zlyme-usb-transfer`, `miyoo-flip-gamepad`, `rk3568-dmc`, and `rtl8733bu-power` depend on `BR2_ZLYME_DEVICE_MY355` in Kconfig, even where the package directory is under `package/system`. `zlyme-usb-transfer` reads the controller name from `device.conf`.
- `gpudriver`, `libmali`, and `mali-kbase` describe the RK3566 dual-Mali-stack implementation and should not be assumed universal. Their Kconfig does not depend on `BR2_ZLYME_DEVICE_MY355`: `gpudriver` and `libmali` depend only on `mali-kbase`, which depends only on the kernel.
- `zlyme-governor` is my355 policy installed by the generic `nextui` package (section 4).
- emulator recipes are generally reusable.

## 15. Sources of truth

For Zlyme userspace/build behavior, this repository is authoritative.

For frontend behavior, the pinned `Zetarancio/NextUI` commit in `nextui.mk` is authoritative (section 11).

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
