---
name: zlyme-kernel-upgrade-plan
description: Plan a Zlyme Linux kernel upgrade, compare a newer kernel with the current pin, and inventory patch, module, and Kconfig compatibility. Use when asked to plan a kernel migration, check whether patches still apply, or prepare kernel validation without building.
---

# Kernel upgrade plan

This procedure is optional. Follow `AGENTS.md`. It does not replace `docs/UPSTREAMS.md`, `docs/MAINTENANCE.md`, `docs/DEVELOPMENT.md`, `docs/DEVICE_PORTING.md`, or `docs/OPERATIONS.md`. Hardware facts come from the device wiki. The repository is the implementation.

The default operation is read-only planning. Invoking this skill does not authorize a pin change, a compile, an image, an OTA, or a hardware test. Read the active defconfig. Do not treat a version written in an old note as the current pin.

Before a plan, read those documents and [phase-17-upstream-monitor.md](../../../docs/research/phase-17-upstream-monitor.md). Separate the kernel version, the tarball hash, the upstream tag, the header configuration, the config and fragments, the board DTS, the patch order, in-tree drivers, out-of-tree modules, firmware, userspace interfaces, and the U-Boot pin. They are not one identity.

Then investigate. The default result is a recommendation. Implementation steps apply only after the maintainer explicitly authorizes that implementation.

1. Check kernel.org for the latest official stable release. Record the UTC time and whether that series is still maintained. An end-of-life series is a comparison, not the starting selection.
2. Record the official tag, the commit, and the source identity, including the tarball hash. Verify the pinned tarball hash against kernel.org. Read `configs/zlyme_my355_defconfig`, the minimal and ARMHF defconfigs, `board/my355/linux/linux.config`, `board/my355/linux/my355.fragment`, the board DTS, and `board/my355/linux/patches/`. The patch order in `BR2_GLOBAL_PATCH_DIR` is load-bearing.
3. Prefer that official stable release. A reference distribution's kernel, including ROCKNIX, does not make the selection. Choose a different version only for a concrete compatibility or maintenance reason, and record that reason.
4. Review the upstream interval from the installed or pinned baseline through the selected release. An observed tip is not that review. Say which commits were read.
5. Classify every existing Zlyme patch from its diff as retained, adapted, upstreamed, obsolete, or unresolved. A similar upstream subject is not permission to drop a patch. A backport or a board-specific fact can be recorded with the disposition. It does not replace the disposition.
6. Review new ROCKNIX kernel patches, configuration changes, and RK3566 platform improvements since the last genuinely reviewed revision. Read official ROCKNIX `next` at a pinned commit. It is comparison evidence, not the kernel authority. Archived `Zetarancio/distribution` is historical. Do not import ROCKNIX patches, OPP voltages, regulator settings, or another board's DTS as a block.
7. Consider relevant CPU, GPU, OPP, DMC, CMA, thermal, regulator, suspend, display, HDMI, audio, MMC, USB, Wi-Fi, Bluetooth, and input changes. Compare the board DTS with the included upstream DTSI, including nodes the board file only comments on. Check out-of-tree modules under `package/drivers/` and any other `kernel-module` package. Keep Mali kbase separate from Panfrost and PanVK.
8. Recommend applicable changes from Miyoo Flip hardware evidence. A change for another RK3566 device does not apply to the Flip until that evidence supports it.
9. When implementation is explicitly authorized, adapt the necessary patches to the selected kernel, remove patches shown to be obsolete, and adopt new patches the recommendation justified. `scripts/refresh-kernel-patches.sh` regenerates patch context for Buildroot's `-F0` apply. Run it only in that authorized implementation, after the new patches are copied in. Do not run it during a planning scan.
10. Validate patch application, the kernel configuration, the DTS, the toolchain headers, the build, and the hardware behavior the change can affect. A successful compile is not Flip acceptance. Name the host checks and the Flip checks. Rollback is the previous known-good image. An OTA does not repair NAND or the bootloader. Do not propose a NAND or U-Boot write as part of a kernel experiment.
11. Record the review coverage and the provenance of every patch. Name the baseline, the selected tag and commit, and the ROCKNIX revision that was actually read.

A plan may conclude defer, no change, or unresolved. Do not select a new pin unless the task explicitly authorizes that selection.
