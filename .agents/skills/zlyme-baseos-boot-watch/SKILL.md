---
name: zlyme-baseos-boot-watch
description: Check apommel FlipBase (formerly BaseOS) for U-Boot, boot-chain, kernel and startup improvements relevant to the Miyoo Flip; compare with Zlyme and propose adaptations. Use for FlipBase releases, boot performance, U-Boot upgrades and recovery review.
---

# FlipBase boot watch

This procedure is optional. Follow `AGENTS.md`. It does not replace `docs/UPSTREAMS.md`, `docs/DEVELOPMENT.md`, `docs/DEVICE_PORTING.md`, or `docs/OPERATIONS.md`. The device wiki is the primary documented Flip reference. A measurement, an original dump, or upstream driver semantics can supersede an earlier interpretation.

The default operation is read-only. Do not edit source, compile U-Boot, build an image, write NAND or storage, enter MASKROM, make an OTA, or run a hardware test. A newer BaseOS commit does not move Zlyme's U-Boot version. Discovery is not implementation. The current U-Boot and installer pins are the selected source. They are not a permanent ban on a later authorized boot-chain change, and that change keeps the stronger evidence bar in `docs/ENGINEERING_PRINCIPLES.md`.

These identities are different. Read each one. Do not move one because another distribution moved another. A host build does not show which bootloader ran. Bootloader acceptance needs a boot from media that contains that bootloader, and a log or banner that identifies it. Ordinary OTAs stage U-Boot; zlyme44.6 has a release-specific, verified one-time migration. Read its implementation before recommending bootloader changes.

- `apommel/FlipBase` branch `main` is the live tip. `apommel/baseos-my355` redirects to that repository.
- The FlipBase row and dated scoped comparisons in [phase-17-upstream-monitor.md](../../../docs/research/phase-17-upstream-monitor.md) hold the last observed HEAD, reviewed-through cursor and outstanding candidates. An observed HEAD is not a review. A boot-only interval does not close an older or wider unreviewed backlog.
- `MY355_FW_INSTALLER_VERSION` is the stock-installer pin. It is not that cursor.
- Zlyme's U-Boot pin is `BR2_TARGET_UBOOT_CUSTOM_VERSION_VALUE` in `configs/zlyme_my355_defconfig`, with the hash in `board/my355/uboot/patches/uboot/uboot.hash`.
- `board/my355/uboot/patches/uboot/` holds Zlyme's U-Boot patches. Read the actual selected series; a historical patch count is not a permanent constraint.
- `BR2_PACKAGE_ROCKCHIP_RKBIN_TPL_FILENAME` and `BR2_PACKAGE_ROCKCHIP_RKBIN_BL31_FILENAME` are the DDR/TPL and BL31 pair.
- `package/system/zlyme-preloader/preloader-stock.img` is the known vendor preloader. The recovery preloader is the one-entry image recorded in `docs/ARCHITECTURE.md`. Erasing the preloader is not MASKROM recovery.
- Archived `Zetarancio/distribution` is historical evidence, not live upstream.

Before a comparison, read the documents above and the checkpoint. Read the wiki when a hardware fact is required.

Then:

1. Read Zlyme's U-Boot configuration, patches, boot scripts, and the pins above.
2. Resolve the relevant release tag to its commit and verify the live `main` tip. Enumerate the interval after the last applicable scoped review; separate new commits, outstanding candidates and any older unreviewed backlog. Read the upstream boot-time and U-Boot notes at the reviewed revision. Do not treat the installer pin or observation as a completed review.
3. Read subjects, paths, and the diffs. Prefer U-Boot, the boot chain, SD boot, charging, and recovery. Include a later correction or revert. A mainline U-Boot change outside the interval is historical context, not a new commit in the range.
4. Check whether selected upstream U-Boot or Zlyme already has the behavior. Compare the effective configuration, compiler flags, boot script, kernel compression and image format, kernel/initramfs and frontend hand-off. Separate elapsed time to kernel, logo, frontend process and usable menu, and compare like-for-like cold or warm boots. Never infer a Zlyme speedup from a FlipBase measurement. Do not copy BaseOS's updater, vendor-kernel DTB rewrite, init, or filesystem layout. Classify with the classes in `docs/UPSTREAMS.md`.
5. For a potentially useful commit, name the BaseOS SHA, date, and paths; the problem; whether Zlyme is affected; the Zlyme files and the smallest adaptation; dependencies and patch conflicts; the benefit and the regression; the host check; a device test only when one is needed; and the rollback or rejection test. End with one recommendation: investigate, adapt later, already present, or do not import. Do not apply it.
6. Finish with the exact source URL, observed HEAD, release commit, reviewed interval and scope, unresolved candidates and per-candidate disposition. On an explicitly authorized checkpoint update, write these into the existing FlipBase checkpoint and its dated note; do not create a second ledger or advance a wider reviewed-through cursor after a partial scan. Otherwise return the proposed checkpoint edit. A subsequent authorized integration records its own commit and evidence in the owning phase plan, not in this skill. Consult the FlipBase checkpoint whenever U-Boot is next refreshed.

Mark a candidate hardware-critical when it touches DDR, TPL/SPL, BL31, BootROM order, U-Boot boot targets, recovery or MASKROM, stock firmware install, NAND, raw block writes, SD enumeration, regulators, or boot voltage and charging. Recommending implementation then requires the current and proposed source, wiki evidence, expected Flip behavior, boot-media compatibility, recovery, the host check, the proposed device test, and the brick case. That recommendation is not authorization. A host check is not Miyoo Flip acceptance. A check that the firmware helpers stay in the product build names the workflows that may mention them. It does not count the workflow files.
