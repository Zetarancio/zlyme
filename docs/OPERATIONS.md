# Miyoo Flip operations

This document contains durable operational facts for the Miyoo Flip, the only supported Zlyme device.

```text
device id: my355
device:    Miyoo Flip
SoC:       Rockchip RK3566
```

This is a maintainer runbook, not the architecture specification.

## Serial console

The Miyoo Flip debug UART uses:

```text
ttyS2
1500000 baud
8N1
3.3 V
```

Do not depend on a particular host USB-UART device path in repository code or canonical documentation.

The reliable host setup established during bring-up uses `stty` to set 1500000 baud before opening the descriptor.

## Boot identity

The DTB name, the OS-card nodes, and both labels come from `board/my355/fsoverlay/usr/share/zlyme/device.conf`:

```text
kernel DTB:     rk3566-miyoo-flip.dtb
OS disk:        /dev/mmcblk0
boot partition: /dev/mmcblk0p2
storage:        /dev/mmcblk0p3
boot label:     ZLYMEBOOT
storage label:  ZLYME
root payload:   zlyme (squashfs file on boot FAT)
```

The right-hand slot is the OS card. The device nodes select it. The labels confirm the partitions and are not unique across cards. Boot, storage, first-boot resize, and `zlyme-update uboot` do not follow a second card that repeats those labels. This is implemented and host-tested. It is awaiting Flip validation with both cards installed.

## Image layout

The my355 image uses:
- idbloader beginning at 32 KiB;
- `uboot` GPT partition at 8 MiB;
- FAT32 `ZLYMEBOOT`;
- exFAT `ZLYME`, GPT type Microsoft Basic Data on a freshly written image;
- no rootfs GPT partition.

The squashfs root is a file on `ZLYMEBOOT`. A fresh image also puts `miyoo355_fw.img` at the FAT root. Stock consumes that installer. An ordinary OTA does not write it.

The image build also leaves `miyoo355_fw-multiboot.img`, `miyoo355_fw-maskrom.img`, and `miyoo355_fw-restore.img` beside `zlyme.img`, with a `.sha256` for each. `miyoo355_fw-multiboot.img` is the same bytes as `miyoo355_fw.img`. The other two are stock-side helpers: one derives the right-slot recovery preloader from the preloader on that unit, and the other writes back the single `mtd5-original-<sha256>.img` saved on the card. The restore helper runs only after stock has booted, so it undoes the normal repaired preloader. An armed recovery preloader does not boot stock; leave that state from Zlyme with Disarm, or with the physical MASKROM button if no right-slot Zlyme card will boot. Stock runs a helper only when the file on the card is named `miyoo355_fw.img`. None of the three extra files is inside `zlyme.img` or the OTA. Host tests cover the derivation, the refusals, the simulated rollback, and that a verified write does not reboot when the card is `/dev/mmcblk0p1`, `/dev/mmcblk1p1`, or `/dev/mmcblk2p1`. On 2026-10-08 one Flip hardware-accepted the public helper paths for this unit. Restore wrote `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d` back to the saved original `dfdd7d20d6fd3beb18350dcf8fa58740b40b4baaf39467d45076f949053a2922`, and a later stock read of `/dev/mtd5ro` matched that hash with bad blocks 0. The MASKROM helper wrote `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d` to `f7d9a25255080ac19e88df88d1232bf45a90bdf2e86c9f7e23b73d32a003f367`. Started again from that original stock image, the same helper applied the `/pinctrl` repair and wrote the same recovery image. Zlyme then booted from the physical right-hand slot and read `f7d9a25255080ac19e88df88d1232bf45a90bdf2e86c9f7e23b73d32a003f367` with `mode=recovery` and `recovery=armed`. `disarm-recovery` restored `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d` with bad blocks 0, `mode=normal`, and `recovery=ready`. Each of those NAND writes was one verified attempt, with no rollback. The raw logs are in the hardware wiki. An earlier helper card in the physical left slot was classified as `/dev/mmcblk1p*`. A later stock boot of a left-slot card used `/dev/mmcblk2p1` at `/media/sdcard1`. The Zlyme boot above showed only `/dev/mmcblk0`. Those indexes are not a physical-slot map. This acceptance is that unit. It does not cover every vendor SPL revision or another unit's backup. A passing host test is not itself a NAND trial. The physical MASKROM button and `xrock` stay the last-resort path and are separate from these files.

`zlyme-preloader` is the only NAND writer in the image. Settings → System → Advanced → Recovery calls `status-machine` for the status page, `prepare-recovery` followed by `arm-recovery` for Arm, `disarm-recovery` for Disarm, and `restore` for Restore stock. `status` remains the human reading. `erase-preloader` is CLI-only and is not on that page. `status` and `status-machine` are safe to read. `status` says whether a valid original backup is available. `status` and `status-machine` collect the same facts in the shell that identified `mtd0`. The machine command prints `preloader`, `mode`, `recovery`, `source_backup`, `stock_restore`, `backup`, `battery`, and `charger` as `key=value` lines. It prints `fallback=compatible` when that per-device backup is absent and the live image is the known patched revision whose bundled stock file matches, including DDR. It prints `fallback=incompatible` when the backup is absent and that pair does not match. It omits `fallback` when a valid original backup exists. `backup=unavailable` still means there is no per-device original. `error` is the only line when a gate fails. It does not parse the human log. `mode` is `normal`, `recovery`, or `unknown`. `recovery` is `ready`, `armed`, `not-prepared`, or `invalid`. `source_backup` is `available` or `missing`. `stock_restore` is `available` or `unavailable`. The recovery class comes from the live bytes, the manifest, and the deterministic derivative. The command does not prepare a recovery image. The status page is a fixed list. It does not dump the human log into an overlay. `restore` and `erase-preloader` erase `mtd0` (`preloader`, 2 MiB) and, for restore, `nandwrite` the verified backup. Battery must be at least 25%, or lower only while a charger `online` file reads `1`. The tool refuses a wrong model, a second MTD partition, bad blocks, a current preloader that fails the RKNS checks, or a backup whose filename hash, size, or RKNS IDB hashes do not match. One valid `mtd5-original-<sha256>.img` is the restore source and it wins over the bundled file. If that backup is absent, restore may write `/usr/share/zlyme/recovery/preloader-stock.img` only when the live image is exactly `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d`, the bundled file's SHA-256 is `dfdd7d20d6fd3beb18350dcf8fa58740b40b4baaf39467d45076f949053a2922`, the structure check passes, and the DDR payloads match. Every other combination refuses before erase. `preloader-stock.PROVENANCE` identifies that file. There is no force switch. Disarm does not write it. Restore also refuses a backup whose DDR payload differs from the current preloader. A failed restore write tries three times, then writes the saved current preloader back and checks that readback. That rollback is not a successful stock restore. A failed erase is not a successful erase; it tries the same rollback. Erase success is `flash_erase`'s own status, not a read of `0xff`, and it is not USB MASKROM. With a bootable Zlyme card installed, the boot ROM can load that card's idbloader. Neither NAND command reboots. Do not run them from SSH as a test.

`prepare-recovery` reads the live preloader, saves that exact image as `preloader-current-<sha256>.img`, and derives the right-slot recovery image under `/storage/.config/zlyme/preloader-recovery/`. The manifest there binds the two hashes, the backup file name, the DDR hash, and the Nov 02 SPL banner. It is not a signature. The same source backup, a note, and a copy of the manifest are published on the boot FAT through `zlyme-boot-write`. This command does not erase or program NAND. `disarm-recovery` restores that saved source only after it regenerates the recovery image from the file and the result is byte-for-byte the live preloader. It uses the same erase, write, readback, and rollback path. A failed write puts the recovery image back. `arm-recovery` takes no pathname. It refuses unless the live preloader, the saved source, the derived image, and the FAT backup, manifest, and note all describe the same source, and `/boot` is already read-only. It then writes that derived image through the same path and does not reboot. A failed arm writes the source back. `restore` does not read `preloader-current-*.img`. ZlymeUI starts both confirmations on Cancel and does not interrupt a started write. It offers Shut down or Restart only after a verified arm, disarm, or stock restore. Those choices write `/tmp/poweroff` or `/tmp/reboot`, and `zlyme-session` runs `zlyme-halt`. A verified write or an unverified write result locks out further menu writes for that boot, including after a frontend restart; `/run/zlyme/preloader-result` keeps the result. A refusal before writing or a verified rollback can be retried. A CRITICAL result is not a verified rollback; preserve the result and use the recovery procedure rather than retrying from the menu. Restart is a normal reboot. MASKROM entry remains shut down, the right-hand bootable card removed, then a cold power-on.

On 2026-10-08, Linux was still running the installed root `b0b3a062eeb52511558f9fffaefade400a3c5f54eb4979cd838a3eda32df6861` (`zlyme44.2 (2026-10-07)`, candidate `fd57d042a890`). A temporary copy of `arm-recovery` wrote the derived image. Battery capacity was 100%. `/sys/class/power_supply/battery/status` read `Discharging` while `/sys/class/power_supply/charger/online` was `1`, which is the charger bit the command accepts. Bad blocks stayed 0. `/boot` stayed read-only. The full `/dev/mtd0ro` readback was `f7d9a25255080ac19e88df88d1232bf45a90bdf2e86c9f7e23b73d32a003f367`. `disarm-recovery` then restored `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d`, and that readback matched the saved source byte for byte. Each command used one erase and one `nandwrite`. The kernel log added no MTD or ECC error. UART stayed silent. The board was not rebooted.

Later the same day, with the recovery image installed and a known-good Zlyme card in the right slot, serial showed the vendor DDR and SPL, `Trying to boot from MMC2`, Zlyme U-Boot, and Zlyme Linux. NAND stayed `f7d9a25255080ac19e88df88d1232bf45a90bdf2e86c9f7e23b73d32a003f367`. The installed `disarm-recovery` then restored `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d`. With the recovery image installed and the right card removed, the same SPL tried only MMC2, printed `Card did not respond to voltage select`, `mmc_init: -95`, `SPL: failed to boot from all boot devices`, and `# Reset the board to bootrom #`. The host saw USB `2207:350a`. No MMC1, NAND, MTD, or SPI boot source was attempted. A later `xrock flash` loaded a RAM usbplug to identify the NAND and did not write it. Those loader lines are not preloader behavior. These two hashes are this unit's pair, not a universal allowlist. After that experiment the right card was inserted, Zlyme booted, and `disarm-recovery` restored the same source again. `/boot` stayed read-only. The board was not rebooted after that restore. This does not accept Phase 11C. The card's U-Boot at that moment was still the diagnostic `CONFIG_BOOTDELAY=5` build. Later the same day `zlyme-update uboot` installed the production image. Raw readback matched idbloader `2312107bacc63dacb00f333cec93852d46620ddf015ca054bb767e3adf163719` and FIT `38dd59c86c8f4f7745a38cd555a73c2dfe3378ff275ff13ad3565d1bef29b6ee`, the build whose configuration is `CONFIG_BOOTDELAY=-2`, and Linux booted. That accepts the bootloader install. `status-machine` on the installed closure root still exited 2 with no output, so Phase 11C stays open.

Later on 2026-10-08 the status collector was fixed and the stock fallback was restored. The installed root `b61cb24b4712c375cd7b56d0c6e5932e2b55b46fd47d3b81cc87ca8e0e7be7a0` reported `preloader=valid`, `mode=normal`, `recovery=ready`, `source_backup=available`, `stock_restore=available`, `backup=unavailable`, and `fallback=compatible`, with NAND still `ed10591f62ae0b8845ac9bd6cf80c896a2b172d32c7c4ef6564d305e8662c13d`. Recovery was armed again for the closure UART capture. The no-card log repeated the MMC2 failure and the BootROM reset three times, and the host saw `2207:350a`. The right-slot log then ran from DDR through `zlyme login:` on the production U-Boot, with no countdown. Disarm restored the saved source byte for byte. Restore stock was available and was not executed. Those two logs are `logs/boot_log_ZLYME_recovery-preloader-maskrom-20261008.txt` and `logs/boot_log_ZLYME_right-slot-normal-20261008.txt` in the hardware wiki. The sentence above that leaves Phase 11C open is the state before this closure.

On 2026-10-07 the maintainer ran `restore` on a Flip at 27% with the charger online. The tool saved the current preloader, erased `/dev/mtd0`, wrote the full 2 MiB backup, reported `restored original preloader`, and a later `status` recognized that backup. That run does not accept Phase 11C. The same day `flash_erase` completed and the board did not enter USB MASKROM, because a bootable card was present. `Preloader Recovery.pak` did not work and is not the UI.

The boot-file helper `zlyme-maskrom` and U-Boot `my355 maskrom-request` were removed. They wrote `/boot/zlyme-maskrom.request` and asked for an ordinary restart so U-Boot could call `rbrom`. That path is not the recovery preloader, and it is not shipped. A leftover `/boot/zlyme-maskrom.request` is inert. `rbrom` remains a manual U-Boot command. `erase-preloader` remains the separate CLI erase. It is not deterministic MASKROM.

On 2026-10-07 a fresh `zlyme.img` in the right-hand slot was booted from stock. Stock ran the included `miyoo355_fw.img`, the installer rebooted, and Zlyme came up. `/boot/zlyme` was `14b2cd609ba37d66a6414627026af2da30001064429674d16aaa0def5bf97a03`. That accepts the stock-assisted fresh-install path only. The same image's Recovery confirmations were checked: Cancel stayed the default on both restore confirmations and both MASKROM confirmations, and the final labels were `RESTORE STOCK PRELOADER` and `REBOOT TO MASKROM`. The preloader status overlay was hard to read. Selecting `REBOOT TO MASKROM` turned the screen black. The host did not see USB `2207:350a`. A physical reset booted Zlyme again. The preloader was not erased.

A later serial diagnostic on that same root ran `sync` and `/usr/sbin/zlyme-maskrom` once. The kernel logged `Restarting system with command 'maskrom'`. UART then stayed silent for more than four minutes: no DDR line, no SPL, no U-Boot. The host still did not see `2207:350a`. Before the command, `PMUGRF_OS_REG0` was `0x5242C300` and `/sys/class/udc/fcc00000.usb/state` was `not attached`, so the missing USB id does not by itself prove the boot ROM stayed out of download mode. The run does prove the command reached the kernel and that a normal loader did not print. A normal reboot prints DDR. A physical reset was required. That direct Linux PMUGRF and CRU restart is a failed product path. The kernel driver and the `maskrom` restart command were removed. They are not a fallback. The boot-file request that followed them was also removed. Phase 11C stays open.

Later the same day the maintainer wrote the image from `0e09c31933bd5c429e5f24238307838717231c28`. The fixed preloader status page was readable and the previous text overlap was gone. Reboot to MASKROM wrote `/boot/zlyme-maskrom.request`, rebooted, and returned to Zlyme with that file still present. The uploaded logs are normal boots. They do not show U-Boot inspecting the request. The surviving file means that consumer did not consume it. That U-Boot opened `mmc 0:2`, the `sdhci` alias, so `rbrom` was not reached. That test does not classify `rbrom` as failed. The request consumer was later removed and was not run on a Flip. A leftover `/boot/zlyme-maskrom.request` does not select a boot path.

## First-boot resize

The storage partition is seeded small in the image and grown on first boot.

A critical historical finding:

- do not run `partprobe` in the dangerous first-boot resize sequence while the live boot FAT is mounted;
- the proven sequence grows/reformats storage and reboots;
- protect the boot FAT from unnecessary partition-table reprobe activity.

Treat this as filesystem-integrity-sensitive code. `S13resize` runs only when the mounted `/boot` and `/storage` are the primary nodes in Boot identity and the storage label is `ZLYME`. Otherwise it leaves `autoresize=true` and does not partition or format. That guard is host-tested and awaiting Flip validation.

## Persistent state

The root filesystem is read-only.

Application and system configuration on the OS card lives under:

```text
/storage/.config
```

Examples are `/storage/.config/zlyme` (policy, including whether Samba is enabled), `/storage/.config/syncthing`, and `/storage/.config/<application>`. Syncthing stays off until that flag is on. A new home gets GUI user `zlyme` and password `zlyme`, stored as Syncthing 2.0.13's bcrypt hash. A home that already has a login is not rewritten. `zlyme-syncthing-gui` reads the parsed GUI configuration. A login that exists only inside an XML comment does not count, and a duplicated or malformed GUI element does not count. If the log says the GUI authentication is missing, Syncthing does not listen, and the files stay. The recovery is `syncthing --home=/storage/.config/syncthing generate --gui-user=<user> --gui-password=- --no-port-probing`, then the password on stdin. That command sets the login. It does not replace an existing device key. This was checked with the host build of Syncthing 2.0.13, including a login on `127.0.0.1`. On the installed candidate, a GUI password change was accepted and the listener stayed up. About did not show that password. `/storage/.config/nextui` on an upgraded card is the older frontend's tree. Keep it: it is the only copy of what the conversion skipped.

Per-library user content stays on that library: `Roms`, `Saves`, and `Bios`. User media such as `/storage/Music`, `/storage/Podcasts`, and the Cheats directory is content, not configuration. Transient data belongs in `/run` or `/tmp`. Samba's live private database stays `/tmp/samba-lib` because exFAT has no POSIX mode bits. The NT hash export is `/storage/.config/zlyme/samba.account`. Logs are described below.

`/storage` is SD card 1. A card in the second SD slot (`sdmmc1`, `mmc@fe2c0000`) is mounted at `/mnt/sd2` and shown as SD card 2, including when the card is blank. USB disks are mounted at `/mnt/media/<name>` and shown as `USB: <name>`. `<name>` is the volume label with spaces and ordinary punctuation kept. `/` and control characters are replaced with `-`, so the mount cannot leave `/mnt/media`. An empty result, `.`, or `..` uses the kernel device name. A second disk that would reuse the same path is mounted at `/mnt/media/<name>-<device>` and is not stacked on the first. `/run/zlyme/libraries` lists that decoded path. Slot identity does not depend on a `Roms` directory already being present.

`/storage` is exFAT. Frontend shutdown syncs it and unmounts it with a normal `umount` before `reboot -f` or `poweroff -f`. If that unmount fails, the forced reboot or poweroff still runs. A shell `reboot` or `poweroff` without `-f` goes through `rcK` first. `S90zlyme-session stop` removes `/tmp/zlyme-session.run` and stops `zlyme-ui`, so the session does not start the frontend again. On this kernel, a `VOLUME_DIRTY` bit that is already set at mount stays set after a later unmount, and the next boot prints that the volume was not properly unmounted. That line is not proof of damaged files. `sync` does not clear the bit. Filesystem repair is an offline maintenance operation. Do not run `fsck.exfat` while `/storage` is mounted.

Important classes include:
- Zlyme flags;
- Wi-Fi configuration;
- RetroArch configuration/options;
- ZlymeUI settings, game choices and Recents, and the state of PAKs;
- SSH host keys;
- SSH password (`/storage/.config/zlyme/ssh.password`, plaintext; `zlyme-ssh-auth` rebuilds the shadow hash under `/run` on each boot);
- Bluetooth state;
- saves/BIOS/ROM libraries;
- optional logs;
- OTA staging.

Do not introduce mutable state into squashfs paths.

## Logs

Every boot, `rc.late` copies `/tmp/boot-timing` to `/storage/.config/zlyme/boot-timing`. The copy repeats every 5 s for 30 s after the first frame, whatever the log setting. A boot that hangs the panel still leaves that file on the card.

Full logs are off by default. Settings → System → Advanced → System logs is the request for the next boot. This boot keeps the state S15 latched in `/run/zlyme/logs-effective`. The early kernel copy also needs `/boot/zlyme-logs` and that saved request to be on. A stale boot-card marker does not produce it. A failed boot-card write is reported and is not treated as done. With the effective state on:

- `zlyme-logs` keeps five boot generations, `/storage/.logs/system-0` through `system-4`. `system-0` is the newest. The background seed in `S15bootpart` takes that generation. `S28zlyme-session` does not. The session process stays on `/tmp/zlyme-session.log` and `/tmp/zlyme-session.txt`. While the effective state is on, new bytes from those files are appended to `system-0/session.txt` and `system-0/next.txt`. `system-0` also holds a kernel snapshot and, for `/tmp/zlyme-ui.txt` and the service logs named in `docs/ARCHITECTURE.md`, only the bytes written while the effective state was on, kept to 64 KiB. Zlyme-owned lines include the UTC wall clock and the seconds since boot. The wall clock can be wrong until the time is set.
- Each PAK keeps its last three launches as `/storage/.logs/paks/<tag>.log`, `.log.1`, and `.log.2`. A launch that already has that file open keeps writing it until it exits. The next launch trims the completed file to 1 MiB and then rotates. The same trim applies to a finished PortMaster transcript and to OpenBOR's native log files. Saves and screenshots are not in those directories.
- The initramfs writes its kernel log to `/boot/zlyme-dmesg.txt` and `/storage/.logs/dmesg-init.txt`.

Changing the switch does not start or stop capture until the next boot. A game that is still running can grow its open log past 1 MiB. The 32 MiB figure for the whole directory is the point where old generations are removed. It is not a ceiling on files a process still has open. `zlyme-logs` does not delete a file whose name it does not own.

## Boot classes

`rcS` is the frontend-critical path.

`rc.late` starts optional/background work after the frontend first-frame gate.

Do not move Wi-Fi, Bluetooth, SSH, NTP, Samba, Syncthing, broad udev coldplug, or similar work back onto the critical path without measuring the impact and proving a dependency. SSH, Samba, and Syncthing stay down while the Wi-Fi flag is off. Their enable flags stay, and they start again when Wi-Fi is turned on.

The OTA apply step is exceptional: when an update is pending, it must not be forked in a way that allows the frontend to appear and then be abruptly rebooted underneath the user.

## GPU

The Miyoo Flip can use:
- Panfrost/Mesa;
- vendor Mali/libmali.

The default is libmali (`mali_kbase`). Settings → System → Advanced → GPU offers `mali_kbase` and Panfrost and writes that choice to `/storage/.config/zlyme/gpu`. `S15gpudriver` reads it and loads one stack before the frontend. `panvk` is not one of those Settings choices. `zlyme-gpu-env.sh` enables the experimental PanVK driver only when the saved value is exactly `panvk`. Selecting Panfrost does not do that.

They cannot bind the GPU simultaneously.

Switching stacks is a reboot-level change.

`gpudriver` (`package/system/gpudriver`) selects the stack. `zlyme-governor` (`package/system/zlyme-session/governor.sh`) sets the CPU, GPU devfreq, and DMC profiles. Both contain RK3566/my355 knowledge but live under `package/system`, not `board/my355`. `docs/DEVICE_PORTING.md` records that seam.

Do not generalize this dual-stack model into a requirement for future boards.

## Audio

Local codec ALSA ID:

```text
rk817ext
```

That is the id in `/proc/asound/card1/id`. The kernel short name `rk817_ext` is not an ALSA card id. `hw:rk817_ext,0` does not open.

Speaker/headphones share the RK817 codec route.

`zlyme-jackd` follows the headphone jack and changes `Playback Mux`.

Playback on the product image goes through one PipeWire daemon, WirePlumber, and `pipewire-pulse`. The default ALSA PCM is the PipeWire plugin. `libpulse` clients use the compatibility socket under `/run/zlyme/pipewire`. BlueALSA is not the A2DP owner. The minimal image uses the same mixer and has no frontend. A saved `ZLYME_VOLUME` percent is kept. `FlipVolume` was the previous softvol. A card that already has `ZLYME_VOLUME` keeps it. A published `zlyme44.3` card with only that softvol is read once through `amixer` during migration, and a missing value starts at 40. `wpctl set-volume` takes the normalized percent, and WirePlumber applies the cubic mixer scale, so a stored 40 becomes linear gain `0.064` and is about −23.88 dB. The shell must not pass that already-cubed gain to `wpctl`. The marker is `ZLYME_VOLUME_SRC=pipewire-cubic`. It is the saved percent, not proof that a sink has the gain. Every new graph applies it again. Playback sinks are identified by `alsa.id` (`rk817ext` or `HDMI`). They do not carry `api.alsa.card.id`. `api.alsa.card.name` for the codec is the descriptive name `rk817_ext`. Automatic playback is A2DP, then HDMI when an HDMI-A connector is connected and its ELD `sad_count` is at least 1, then the codec. `zlyme-audio hdmi-event` runs from a `HOTPLUG=1` change on the primary DRM card. It reads connector status itself. A disconnected connector is not HDMI, even if the ELD file still lists a format. An ELD with no `sad_count` field, on a connector that is still connected, is not a display without audio. A stream already on HDMI stays there until that published state changes, and HDMI is not selected until the field is parsed. WirePlumber selects the default sink from metadata. The policy script cannot open files. The shell saves the preference and publishes the ELD state. It does not call `set-default`. `zlyme-audio follow` writes the route file from the effective default sink. A removed sink is WirePlumber's own rescan. `setSystemVolume` saves the percent and returns. One background apply holds a kernel lock until it has re-read the latest percent, including when PipeWire was down at the first request. Killing that apply releases the lock. `bluez5.auto-connect` asks once for the remote Audio Sink profile when a paired trusted device object already lists that UUID. That can page the headset. It is not a reconnect loop, and it does nothing until BlueZ has registered the device. The ready path does not start a second connection. Before one HDMI listen, `touch /storage/.config/zlyme/hdmi-audio-trace` records up to twelve HDMI-event lines in `/storage/.logs/hdmi-audio-trace.log` and then stops. That file does not change the route. A BlueZ device can be connected before any A2DP transport exists. That is not a playback sink. A HID pad has no Audio Sink profile, so it is not asked to connect. Trust and pairing are not changed. A udev ACL event does not run a connection. `/run/zlyme/pipewire/active` is the effective default sink: `bt`, `hdmi`, or `codec`. A missing or removed default deletes the file, so a stale `bt` is not a Bluetooth sink. The following icon behavior belongs to the earlier NextUI hardware evidence: a radio link drew the rune, a non-default sink drew the external-audio mark, and the volume pill used the rune for Bluetooth above zero and the headset glyph at zero. It is not a current ZlymeUI display contract. A DRM event that still sees no ELD audio starts one recheck, at most thirty seconds, and stops when a format appears or the connector drops. On `6ea59c` an A2DP sink appeared on one boot without that command, and a stream was linked to HDMI and to the buds. Neither was heard. The ELD fields are tab-separated. A match on spaces leaves a display that advertises LPCM on the speaker. `zlyme-audio hold` changes the live gain and does not write `ZLYME_VOLUME`. The image built from `59c56f1` is not accepted. `0d8a3cf` plays on the speaker and on headphones, and the jack switch follows the plug. On that image a connected display with `sad_count 2` stayed on the codec, and a paired headset answered the page with `br-connection-page-timeout` while it was powered off. On 2026-10-23 the installed image is `zlyme-my355-20261022-0b35a90e9388.tar`. HDMI television audio, disconnect back to the speaker, the external-audio mark clearing, reconnect back to the television, and Bluetooth disconnect and reconnect are accepted. Volume and mute, including sound returning after mute, are accepted on this image. `74597688` left the speaker silent and the mark up after HDMI unplug. `be5d8c0` failed both disconnects. Those results stay with those images. That volume check is closed. It was not a quality or latency measurement. The `be5d8c0` image was accepted for the status icons, speaker quality, HDMI television audio, Bluetooth playback, the headphone jack, and charger suppression of the 0% shutdown. The delays were not measured. On `be5d8c0`, unplugging HDMI did not return sound to the speaker, and disconnecting Bluetooth did not either. NextUI at HDMI 720p, and the internal panel coming back, are accepted on this image. RetroArch's own KMS path was not observed. A normal boot leaves `ZLYME_HDMI_720P` unset, so inserting the cable does not turn the panel off.

Abombniball returned from the Ports list after a physical MENU+START on installed source `c67692f`; that individual gate is accepted. A shell launch is not the same test. A game that does not leave can be traced once: create `/storage/.config/zlyme/pak-trace`, launch it from the menu, and press MENU+START. The flag file is removed when the launch ends. `/tmp/zlyme-pak-trace.txt` then has the leader session, hotkey helper, virtual pad, MENU and START state changes, signals, and cleanup result. It does not list other buttons.

Do not recover a stuck port with a historical process-group id, `killall`, or `pkill -f`. Inspect current `/proc` identities first. The session waiter signals only live members whose PID, session, process group, and start time still match. If it cannot completely inspect the session or a confirmed member survives bounded TERM/KILL cleanup, it returns the reserved cleanup failure and `zlyme-session` writes `/run/zlyme/pak-cleanup-failed` without starting another direct-KMS frontend. A later start in that boot, including `S28zlyme-session`, also refuses. Leave that state alone and use a normal physical power-button reboot, which clears `/run`. Do not start a second frontend or signal a group whose ownership is uncertain.

For a bounded normal menu launch, run `scripts/device/phase14-port-observer.sh` over the existing authenticated SSH session and then operate the frontend physically. The observer is passive: it does not launch, signal, mount, or inject input. It records relevant PID/PPID/PGID/SID/start-time data, DRM clients, KMS state, and compatibility mounts for up to 300 seconds. `scripts/device/phase14h-readonly.sh` records the image, ARMHF/Box runtimes, selected PortMaster tree, shared runtimes, and current mounts without updating the installation. The Phase 14 SDL3, GL4ES, and PortMaster Validation Tools entries and their on-image probes were acceptance fixtures, not product tools. Phase 14P removed them. Its update migration removes only an unchanged generated entry whose ownership marker and launcher bytes both match; a modified or user-created entry stays.

The current graph does not run a standalone PulseAudio daemon. Its status is `/run/zlyme/pipewire/service`. The old server under `/run/zlyme/pulse` and BlueALSA as the A2DP owner are the earlier candidate.

Always use stable ALSA card IDs rather than assuming numeric card order.

`zlyme-led watch` is the only battery monitor. It samples every 10 seconds. Two consecutive numeric 0% readings call `zlyme-halt poweroff` when no non-battery supply has `online` of 1. On 2026-10-19 the maintainer observed one automatic shutdown at 0%. The samples and the charger state were not captured. That is one event, not a cycle count and not a test that a connected charger suppresses the shutdown.

## Wi-Fi and Bluetooth

The Miyoo Flip uses the RTL8733BU USB combo chip: Wi-Fi driver `8733bu`, Bluetooth firmware `rtl8723fu`. `rtl8733bu_power` owns the chip's power and rfkill.

Wi-Fi and Bluetooth share power/firmware interactions. Module/startup ordering is not arbitrary. `btusb` loads only after `8733bu` (`rtl8733bu-combo.conf`). That needs real kmod, because BusyBox modprobe ignores `blacklist` and `softdep`. Both radios start from `rc.late` after the first frame. Pairing answers come from `zlyme-bluetooth agent` (`bluetoothctl --agent=NoInputNoOutput`), started with `bluetoothd`. Settings does not register a second agent. It starts a discovery session when the Bluetooth page is open and releases that session when the page closes.

Do not remove the my355-specific module ordering/blacklist behavior as generic cleanup unless the hardware interaction has been revalidated.

Networking must remain non-critical for frontend startup.

Wi-Fi off and on, with the enabled services returning, is accepted on installed `0b35a90`. Settings and the quick menu both call `zlyme-wifi enable` or `disable`. That saves the Wi-Fi flag, starts or stops `S30wifi`, and asks one short-lived worker to run `zlyme-net-services apply`. SSH, Samba, and Syncthing each keep their own flag. Wi-Fi off stops all three and does not clear those flags. A second toggle while the worker is running is the state that remains. Do not turn Wi-Fi off from an SSH session that is using that radio. The accepted check turned the radio off on the Flip, saw the enabled service stop, then turned it on and saw that service return. A service whose own switch was off stayed off.

## Input and lid

The built-in pad is the out-of-tree `miyoo-flip-gamepad` driver, input device `Miyoo Flip Gamepad`. It loads early from `modules-load.d`. `rc.late` restores its calibration, deadzone, and rumble gain after the first frame.

InputPlumber starts after the first frame. It owns each player controller as one composite and exposes one virtual `xb360` pad per controller. `zlyme-input` orders the players and enables management. Applications use the virtual pads, not `Miyoo Flip Gamepad`.

Settings → System → Joysticks is the physical-maintenance exception. It releases only the built-in composite for calibration, deadzone, and rumble, then reclaims it on exit.

Volume keys, the power key, and the lid switch are separate evdev devices and stay outside InputPlumber. `zlyme-keylidmon` handles them in the shell and while a PAK runs.

Do not hardcode `/dev/input/eventN`.

Use names/capabilities/stable interfaces.

## Suspend

Every suspend is Linux `mem` sleep, and `mem` is BL31 deep suspend (`/sys/power/mem_sleep` reads `s2idle [deep]`). The node, masks, rail policy, entry paths, and radio ordering are in `docs/ARCHITECTURE.md` ("Sleep and suspend" and "Deep suspend"). Closing the lid requests that `mem` path in the shell and while a pak owns the screen. The power button uses the same helper. This is the current source behavior. On the installed candidate, one lid open woke the device after that close. A long suspend was not part of that check.

Published `zlyme44` clears the RTC wake alarm and then programs a 24-hour relative alarm before every `mem`. That was software policy left from suspend testing, not a Miyoo Flip hardware sleep limit. A full 24-hour suspend was not a hardware-acceptance test. The power button, volume keys, and lid open remain the normal wake sources. Published `zlyme44.2` does not read, clear, or program `/sys/class/rtc/rtc0/wakealarm`, so an alarm programmed on purpose survives suspend. RTC wake stays available. The helper in this tree is that same program: it syncs, writes `mem`, and leaves the alarm in place. That helper was device-accepted in the unpublished `zlyme44.1` source at `6a398b311310246ef6a5515ed72805c6f58d787d` and shipped in `zlyme44.2`. The acceptance record is in `docs/MAINTENANCE.md`.

Phase 6 hardware acceptance (`docs/research/phase-06-deep-suspend.md`, accepted runtime `b709719aac5c5540394d0369e5e06981b8aa00bc`) covered repeated power-button cycles, suspend from the NextUI menu, and suspend in game. Display, audio, the built-in and virtual pads, `/storage`, Wi-Fi and SSH, DMC devfreq, and `mali_kbase` recovered. Each installed, hardware-tested Phase 7 image repeated one physical deep suspend. That does not include the later failure-path correction in `docs/phases/phase-07.md`, which was source-reviewed and host-built and was not given its own suspend. Standby current, long cycle counts, USB-host and Wi-Fi/Bluetooth combinations, and a lid-specific deep-suspend test were not part of that acceptance.

Check a suspend with:

```sh
dmesg | grep 'res.a0='
```

An `xHC error in resume, USBSTS 0x401, Reinit` line is the USB Wi-Fi device recovering.

A suspend started over SSH with `echo mem > /sys/power/state` bypasses `zlyme-keylidmon`. It then does not ignore the wake press, so it can suspend a second time. Use the power button to test the real path.

The archived Zetarancio/distribution ROCKNIX fork left its own deep-suspend patches disabled (`.testing-disabled`). Its behavior is not Zlyme evidence. The hardware detail, including the `vdd_logic` and `ARMOFF_LOGOFF` constraint, is in the device wiki: [suspend-and-vdd-logic.md](https://github.com/Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering/blob/main/docs/drivers-and-dts/suspend-and-vdd-logic.md).

## DRM ownership

The frontend and direct-KMS applications may own DRM master at different times.

Application launch/exit must leave DRM in a state where the next client can acquire it.

Normal HDMI and the forced 720p session are separate. The maintainer reports that connecting HDMI normally switched NextUI to the television and that the internal display remained on. No particular CRTC clock, 720p timing, or DSI power state was measured in that observation. A normal boot leaves `ZLYME_HDMI_720P` unset.

The optional forced session sets `ZLYME_HDMI_720P=1`. On 2026-10-23 the maintainer accepted NextUI at HDMI 720p and the internal panel coming back on installed `0b35a90`. RetroArch's independent KMS path was not given a separate CRTC observation, and Phase 14 did not require replacing the frontend session to obtain one. Do not start a second session beside the one that owns DRM. The accepted NextUI scanout was an HDMI CRTC at 1280×720 with clock 74250 kHz for the 1650×750 60 Hz mode, the DSI CRTC inactive, the panel dark, and NextUI's 640×480 picture letterboxed. That measurement belongs to NextUI, not RetroArch. Debugfs `dri/0/state` is the clock. The sysfs `mode` file is width and height only. A failed HDMI modeset does not write `/run/zlyme/hdmi-panel-off` and leaves the panel scanning. After a successful modeset the SDL client disables the separate DSI CRTC and writes that marker. Exiting the process does not program DSI back. Quitting the picture restarts it still gated, because the variable belongs to that session. The marker makes the next ungated SDL client open the DSI display, and it removes the marker when its own framebuffer is scanning. `/storage/.config/zlyme/display_mode` is not written by this path. A hang has no watchdog. Process death leaves the DSI CRTC as it was. `zlyme-drm-release` drops DRM master and does not modeset the panel. If the ungated client cannot be started, or the panel stays dark, reboot from the power button: `/run` is cleared and boot is ungated. RetroArch is a separate KMS client. `ra-run.sh` can add a session size when the same gate is set, and it does not edit the user's RetroArch file and does not use the SDL panel-off patch. Dolphin and PPSSPP Vulkan are not that path.

Do not end the frontend with `killall` or wait for its name with `pidof`. The session restarts a frontend that ends unexpectedly, and `pidof` also matches a new child and a zombie. With NextUI, on 2026-10-23, such a `pidof` loop did not finish and had to be interrupted.

Do not start another frontend while one DRM client is running. Do not use `killall`. If a future session has to be replaced, read the pids once. One `kill -9` of those exact pids, then one look. If `zlyme-session` or `zlyme-ui` is still there, including a zombie or a new pid, stop. Hold the power button and reboot. `/run` is cleared and boot is ungated. Do not poll.

The regression check for an application-scoped display stack is:

```text
frontend -> compatibility app -> frontend -> compatibility app -> frontend
```

After the app exits, the frontend must be able to take DRM again. No temporary Weston, WestonPack, or Xwayland process should remain.

PortMaster may mount WestonPack at `/tmp/weston` for one port. MENU+START can kill that port's process group, so the session cleans the mount, including binds underneath it, before the frontend resumes. The same cleanup unmounts a mount recorded by `zlyme-portmaster-exec` only when that mountinfo id is still the visible mount at the recorded path. A mount created by another program, by `mount` outside the wrapper, or later at the same path, stays. It unbinds the `/roms/ports` cover. A remount is not one of those mounts. It does not unmount a library root, `/storage` itself, or a second card. If `umount` is busy, or the recorded mount is covered or hidden, that recorded mount stays and the next port launch tries again. It is not detached lazily. USB Transfer then still refuses the primary storage. Its screen says another filesystem is mounted inside storage. The nested path is in the tool log, not on that screen. A restart drops these binds. That restart was the recovery seen earlier. This cleanup is host-tested for recorded mounts. It has not been repeated on a Flip, and it does not show that a port's own untracked mount is gone. A later boot should not show a WestonPack, `seatd`, or Xwayland process left from that launch.

When USB Transfer refuses storage after a port, collect this read-only record. This check only reads those three files:

```sh
cat /proc/self/mountinfo
echo '---'
cat /run/zlyme-portmaster/owned-mounts
echo '---'
cat /run/zlyme/libraries
```

A registry line is a mount id, a tab, and a path. The id is the first field of a mountinfo line. The parent id is the second field. The visible mount at a path is the one that is not the parent of any other mount at that path, when the top mount of every shorter prefix is its ancestor. The order of the lines is not that test. A nested path under `/storage` whose id is not in the registry was not created through the wrapper. That is the still-open port-to-MTP case. A line whose id is present but is not the visible mount stays mounted. A line with no id is not unmounted. A mount id can be reused after it is unmounted, and this check and a later unmount are separate, so the record cannot prove which filesystem that unmount removed.

PortMaster itself is not started at boot. `zlyme-portmaster-prepare` runs when the PortMaster tool or a port is launched. It unpacks `/usr/share/portmaster/PortMaster.zip` onto the selected library when that library has no valid PortMaster tree, and it replaces a tree that is not a real PortMaster directory. It does not copy `/storage/PortMaster` or a `Roms/Ports (PORTS)/PortMaster` directory. Reset PortMaster is `zlyme-reset portmaster`. It removes the selected live tree and PortMaster's config, keeps `Roms/Ports (PORTS)`, and does not delete those obsolete PortMaster directories. The next launch unpacks the seed. PortMaster location selects both the active tree and the destination for new installs. It does not move earlier installations or games. A port on another mounted library uses the active engine and binds its own game directory; failure to bind stops launch. A selected non-primary card that is not listed in `/run/zlyme/libraries`, or is listed but is not a current mount, is an error, even when its mountpoint directory still exists. The command does not reset `/storage` instead. PortMaster ports prepend `/usr/lib/compat` to their library path. That directory holds the libtheora 1.1.1 decoder, libxml2 2.13.9, and the ROCKNIX SONAME allowlist. The system libtheora stays 1.2. The system libxml2 stays `libxml2.so.16`.

Wine's prefix directory is `/storage/.config/paks/home/wine-prefix/`. `zlyme-wine-prefix prepare` creates it, creates `drive_c`, copies any missing Wine PE builtins into `system32` and `syswow64`, copies the x86 WinSxS common-controls `comctl32.dll` when that assembly file is absent, mounts a 1 MiB tmpfs on `dosdevices`, and links `c:` to `../drive_c` and `z:` to `/`. `cleanup` stops the wineserver for that prefix and unmounts `dosdevices` only when `/proc/mounts` shows a tmpfs on that exact path. The session calls `cleanup`, because MENU+START can kill the pak before a launcher trap runs. Prefix files on the card stay. An update removes `/storage/.config/nextui/my355/wine-prefix.ext4` when that file is present.

Resource cleanup is part of compatibility.

## Updates

OTA artifacts are named `zlyme-my355-*` and carry the my355 DTB. `zlyme-update status` prints:

- `storage=`;
- `queued=yes` with the queued tar path and, when staged, `pending=<VERSION>`, or `queued=no`;
- `failed=` when a failure file exists;
- `reapply=yes` when the governor, LED, and zram settings have not yet been reapplied after an OTA;
- `pending/zlyme=yes (reboot to commit)` when a reconstructed or extracted root is waiting for reboot;
- `root=squashfs-file` when `/boot/zlyme` is present, otherwise `root=other`.

An install can reboot more than once. The updater says so before the download and again when the tar is queued. Leave the card inserted and do not power off until Zlyme has started normally. That reboot is not a NAND write. The download line shows a recent rate, in KiB/s or MiB/s, over about two seconds of newly received bytes. A resumed prefix is not counted as new transfer.

Settings selects a delta only when `from_sha256` equals the SHA-256 of the installed `/boot/zlyme`. Otherwise it uses the full OTA. A baseline release has no deltas. Reconstruction writes the new root under `/storage/.update/reconstruct` and moves it to `/storage/.update/pending/zlyme` only after the hash and size match and the SquashFS 4 superblock check passes. The hash match is not that check. A symlink is rejected even when its target is a valid image. A file that fails the check is not published, the tar is quarantined, and the updater does not reboot. The check does not decompress the image, and it does not make the later copy crash-safe. `/boot/zlyme` stays the running system until initramfs copies the pending file on reboot. A power cut during that copy can leave the file incomplete. Recovery from a partially overwritten root has not been established on hardware. Kernel, DTB, and overlays are written to the boot volume at apply time. Routine OTAs do not rewrite U-Boot, except for the one-time 44.6 migration described below. `zlyme-update uboot` remains the separate manual command. It writes only the primary card, and only when `/boot` is that card's boot partition and the disk reports 512-byte logical sectors. Host checks do not write. On 2026-10-08 `zlyme-update uboot` wrote the production idbloader and FIT on this unit's right-hand card. The raw card bytes matched that build, and the later UART log shows bootloader 2026.01 with no boot-delay countdown. On 2026-12-12 the maintainer ran the same command for the December 11 blobs and rebooted. The idbloader at LBA 64 is 200704 bytes, SHA-256 `0be0daa698421edefebac2f9a41da05f8d9d762333fdeda8d0cd42f0a14ba9c0`, and the FIT at LBA 16384 is 1270784 bytes, SHA-256 `c434397fdd1ab10735efeb2ee2a05f78866dfd59686f6283b0bf5dea32c7cabc`. Both match that OTA and the staged copies. `/boot/zlyme` was unchanged. The device tree reports U-Boot 2026.10. There is no UART capture of that boot. The 44.6 update schedules one automatic write of its own blobs after the new root is committed. Keep power connected. The migration skips matching regions, waits below 25% without external power, verifies the write and reboots once; it does not automatically retry a recorded failure. The accepted readback and reboot are in the [Phase 20 plan](research/phase-20-plan.md#phase-20g-publication-2026-12-13). Later updates do not schedule this write.

`test-stage` is not a user command. It runs only when `ZLYME_UPDATE_TEST=1`. It uses the same stage path, so it can create `/boot/zlyme-splash.progress` for the duration of the run. That flag is not a root or kernel write. A test `pending` directory must be removed before any reboot. Do not leave a test tar under `/storage/.update`, where a reboot can queue it.

On the 1 GiB Flip, a root-sized `--patch-from` decode has to map the installed squashfs (`--mmap-dict`). The same decode without that flag mallocs a second copy of the root and was OOM-killed. `--memory=2048MB` only raises the window cap. It does not allocate 2 GiB by itself.

A tar is structurally acceptable only when `tar -tf` itself exits 0 and the complete listing contains the required members. A listing that prints those names and then fails is rejected before extraction. An incomplete download stays `*.tar.part`, which this script ignores. Failure leaves `FAILED` and does not replace `/boot/zlyme`. Clear a known failed attempt before starting another, and do not delete an unexplained failure just to retry. Manual bootloader writes and the 44.6 automatic migration both use the checked primary-card target. Recovery of a root the machine can still mount is a new full OTA, not an in-place patch of the live squashfs. If `cp -f` has already unlinked `/boot/zlyme` and the new copy is incomplete, the machine may not boot, and it then cannot apply an OTA by itself. Putting a new OTA on that card does not restore the root. The boot files have to be copied back from external media.

### Upgrade from zlyme44 and the way back

The first start of an image without NextUI converts the card's configuration. `/storage/.config/zlyme-ui/migration` records the result: `status=committed`, and one `skipped=` line for each input that could not be read. `zlyme-migrate-45 --status` prints `pending` for a missing record, `committed` for the supported completed record, `corrupt` for an invalid record, or `higher-schema` for a card from a newer version. A missing record allows continuation; a corrupt or newer record stops conversion and is not overwritten. `legacy-cards` beside it lists the cards whose game choices and Recents were converted. The transcript of that boot is `/tmp/zlyme-migrate.log`. For an unexpected status or incomplete conversion, preserve the existing configuration, PAK state and migration records before investigating. Do not delete the marker, pending rows or destination files as a routine retry; an existing destination may contain newer user data. Any repair or restart of the conversion needs a reviewed, card-specific recovery procedure.

To go back, queue a known-good full `zlyme44.6` OTA on the mounted SD card under `/storage/.update/`, or restore `/boot/zlyme`, `Image.gz`, `rk3566-miyoo-flip.dtb`, and `overlays/` on `ZLYMEBOOT` from external media. The older frontend can read its retained settings, but that is not a complete rollback. The PAK folders were moved from `/storage/.config/nextui/my355` and `/storage/.config/nextui/shared` to `/storage/.config/paks/home` and `/storage/.config/paks/shared`. Before reverting an upgraded card, preserve both configuration trees and inspect conflicts, including state written since conversion. Restore from a verified pre-upgrade backup or use a reviewed reverse mapping that preserves both copies; do not overwrite existing PAK data blindly. A firmware rollback alone does not revert persistent state. The reverse path has not been hardware-accepted.

A regular file `/storage/.zlyme-ui-disable` keeps the frontend from starting, so a card with a frontend that hangs can still be reached over SSH.

Read-only radio checks, when a shell is available, are `zlyme-wifi link`, `zlyme-wifi status`, `zlyme-bluetooth status`, `ls /sys/class/net/wlan0 /sys/class/bluetooth/hci0`, and `pidof wpa_supplicant bluetoothd`. `wifi=off` is the saved-independent link with an interface and no live supplicant. `wifi=unavailable` means the interface is absent. `bluetooth=unavailable` means `hci0` is absent. `bluetooth=unknown` means the adapter is present and BlueZ did not answer. These commands do not enable a radio, associate, or pair. Do not copy logs or images off the device over the network.

## Performance checks

For performance-related changes capture more than average FPS.

Useful measurements:
- first-frame boot time;
- p95/p99 frame time;
- audio underruns;
- temperature/throttling;
- CPU/GPU/DMC frequencies;
- battery/power behavior where practical.

Keep thermal protection enabled.

## Live-device truth

A source build and a device test are different states.

When documentation says something is proven on hardware, preserve the distinction between:
- built;
- booted;
- launched;
- tested;
- stress-tested.

Do not turn a newly integrated compatibility path into a supported feature merely because binaries exist.


## Hardware-wiki invariants

The Miyoo Flip hardware wiki is canonical for the following details.

Do not regress these while pruning kernel patches:

- upper USB-C host needs `usb2phy1_otg`, EHCI, OHCI, `vcc5v0_host`, and the OHCI PHY clock;
- both SD slots share `vqmmc`, so mixed 1.8 V / 3.3 V operation is not a supported assumption;
- RK817 off-state drain requires patch `0007`, which clears `SYS_CAN_SD`;
- VDD_CPU is RK8600 (`rk8600@40`) on the retail units this tree supports;
- DMC devfreq is the external module `rk3568_dmc` (`package/drivers/rk3568-dmc`), autoloaded from `rockchip,rk3568-dmc`. It uses the RK3568 V2 SIP protocol;
- `vdd_logic` off-in-suspend requires `ARMOFF_LOGOFF` in the BL31 mode mask.

Patch `0030` logs the RK817/RK809 ON and OFF source registers with `dev_info` at MFD probe:

```sh
dmesg | grep -E 'ON_SOURCE|OFF_SOURCE'
```

That line is only a read of those registers. It helps distinguish boot and shutdown histories. No runtime policy parses it. It does not write a PMIC register, and it does not change shutdown or `SYS_CAN_SD`. Treat the register values as diagnostic evidence. They do not replace a direct physical-current measurement.

ROCKNIX RK817 `002`, `005`, and `008` stay unapplied. `005` needs code added by `002`. `008` needs `002`'s counter-first boot and treats a loaded terminal voltage as an OCV bound. The mainline charger driver does not read `factory-internal-resistance-micro-ohms`; 0.1 Ω at 1 A is 100 mV on the Flip curve. The 5% relax threshold in `002` is from other handhelds, not a Flip measurement. A coherent `OFF_CNT` OCV reseed, in `docs/LOGBOOK.md`, does not justify those algorithms. The sleep-gauge samples are in `docs/research/phase-06-deep-suspend.md`. Factory reset does not clear gauge NVRAM or set `BAT_CON`. Do not set `BAT_CON` or clear gauge NVRAM to force a gauge test. That write reinitializes the gauge on the next power-on.
