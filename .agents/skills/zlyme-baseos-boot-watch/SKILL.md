---
name: zlyme-baseos-boot-watch
description: Check apommel FlipBase for U-Boot, SPL, Linux boot, device-tree, decompression, splash, and measured boot-time changes, and propose a Zlyme adaptation without applying it. Use when asked to watch FlipBase or BaseOS, compare U-Boot, or review boot and recovery changes.
---

# FlipBase boot watch

This procedure is optional. Follow `AGENTS.md`. It does not replace `docs/UPSTREAMS.md`, `docs/DEVELOPMENT.md`, `docs/DEVICE_PORTING.md`, or `docs/OPERATIONS.md`. The device wiki is the primary documented Flip reference. A measurement, an original dump, or upstream driver semantics can supersede an earlier interpretation.

The default operation is read-only. Do not edit source, compile U-Boot, build an image, write NAND or storage, enter MASKROM, make an OTA, or run a hardware test unless the maintainer explicitly authorizes that implementation. A newer FlipBase commit does not move Zlyme's U-Boot version. Discovery is not implementation. The current U-Boot and installer pins are the selected source. They are not a permanent ban on a later authorized boot-chain change, and that change keeps the stronger evidence bar in `docs/ENGINEERING_PRINCIPLES.md`.

These identities are different. Read each one. Do not move one because another distribution moved another. A host build does not show which bootloader ran. Bootloader acceptance needs a boot from media that contains that bootloader, and a log or banner that identifies it. A later OTA does not install U-Boot. zlyme44.6 is the one release that schedules a single write of its own idbloader and FIT after the new root is committed.

- `apommel/FlipBase` branch `main` is the live tip. `apommel/baseos-my355` redirects to that repository. FlipBase is the Miyoo Flip reference for boot optimization.
- The FlipBase row in [phase-17-upstream-monitor.md](../../../docs/research/phase-17-upstream-monitor.md) holds the last observed HEAD. The boot-review checkpoint in that file is the last completed boot comparison. An observed HEAD is not a review. Do not advance the checkpoint after an incomplete scan.
- `MY355_FW_INSTALLER_VERSION` is the stock-installer pin. It is not that cursor.
- Zlyme's U-Boot pin is `BR2_TARGET_UBOOT_CUSTOM_VERSION_VALUE` in `configs/zlyme_my355_defconfig`, with the hash in `board/my355/uboot/patches/uboot/uboot.hash`.
- `board/my355/uboot/patches/uboot/` holds Zlyme's U-Boot patches. The current production set is `001` through `007`. That count is not a permanent limit. A later justified patch updates this skill, `AGENTS.md`, and the tests that reject the old paths. The diagnostic boot-delay patch and the MASKROM-request patches stay out of the stack.
- `BR2_PACKAGE_ROCKCHIP_RKBIN_TPL_FILENAME` and `BR2_PACKAGE_ROCKCHIP_RKBIN_BL31_FILENAME` are the DDR/TPL and BL31 pair.
- `package/system/zlyme-preloader/preloader-stock.img` is the known vendor preloader. The recovery preloader is the one-entry image recorded in `docs/ARCHITECTURE.md`. Erasing the preloader is not MASKROM recovery.
- Archived `Zetarancio/distribution` is historical evidence, not live upstream.

Before a comparison, read the documents above and the checkpoint. Read the wiki when a hardware fact is required.

Examine U-Boot and SPL, Linux boot-related changes, device-tree changes, boot-media read and decompression, early userspace and splash initialization, measured performance notes, and later corrections or reverts.

Then:

1. Read Zlyme's U-Boot configuration, patches, boot scripts, and the pins above.
2. Verify the live `main` tip. List the interval after the recorded boot-review checkpoint. Do not treat the installer pin as a completed review, and do not treat an earlier observation as proof that every commit through it was reviewed. History before the checkpoint stays the older unreviewed backlog unless this scan reads it.
3. Read subjects, paths, and the diffs. Prefer U-Boot, the boot chain, SD boot, decompression, the splash, and recovery. A mainline change outside the interval is historical context, not a new commit in the range.
4. Check whether selected upstream U-Boot or Zlyme already has the behavior. Do not copy FlipBase's updater, vendor-kernel DTB rewrite, init, EROFS layout, or filesystem layout. Classify with the classes in `docs/UPSTREAMS.md`. FlipBase's measured times are not Zlyme results.
5. For a potentially useful commit, name the FlipBase SHA, date, and paths; the problem; whether Zlyme is affected; the Zlyme files and the smallest adaptation; dependencies and patch conflicts; the benefit and the regression; the host check; a device test only when one is needed; and the rollback or rejection test. End with one recommendation: investigate, adapt later, already present, or do not import. Do not apply it.

Mark a candidate hardware-critical when it touches DDR, TPL/SPL, BL31, BootROM order, U-Boot boot targets, recovery or MASKROM, stock firmware install, NAND, raw block writes, SD enumeration, regulators, or boot voltage and charging. Recommending implementation then requires the current and proposed source, wiki evidence, expected Flip behavior, boot-media compatibility, recovery, the host check, the proposed device test, and the brick case. That recommendation is not authorization. A host check is not Miyoo Flip acceptance.

Record a completed interval in `docs/research/phase-17-upstream-monitor.md`: repository, branch, release, observed HEAD and UTC time, the reviewed interval, the integration commit, dispositions, and what older history remains unread. A fetched tip does not move the checkpoint.
