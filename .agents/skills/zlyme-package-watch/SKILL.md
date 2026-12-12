---
name: zlyme-package-watch
description: Investigate an updated package, emulator version, dependency, or patch and report a proposal without applying it. Use when asked to compare a Zlyme package with ROCKNIX, Batocera, KNULLI, or SpruceOS.
---

# Package watch

This procedure is optional. Follow `AGENTS.md`. It does not replace `docs/UPSTREAMS.md`, `docs/MAINTENANCE.md`, `docs/ENGINEERING_PRINCIPLES.md`, or `docs/DEVELOPMENT.md`. The distribution campaign lives in `docs/MAINTENANCE.md`. Do not copy that procedure here.

The default operation is read-only. Do not change a pin, copy a patch stack, launcher, filesystem layout, or service framework, upgrade a dependency, or import an asset whose license is unknown. Do not build, make an OTA, or run a hardware test. A comparison of recipes does not advance a reviewed-through cursor. A component pin is not that cursor. Reading this skill does not authorize a change.

Before a comparison:

1. Read `docs/UPSTREAMS.md` for the source hierarchy, the package procedure, and the patch classes.
2. Read `docs/MAINTENANCE.md` and `docs/DEVELOPMENT.md` for the update and build boundaries.
3. Read [phase-17-upstream-monitor.md](../../../docs/research/phase-17-upstream-monitor.md). A FlipBase boot-chain comparison is [zlyme-baseos-boot-watch](../zlyme-baseos-boot-watch/SKILL.md), not this skill.

Then:

1. Identify the Zlyme recipe, the component's own upstream, and Zlyme's current pin. Do not take "latest" from another distribution.
2. Verify the live tips that the comparison needs. ROCKNIX is `ROCKNIX/distribution` branch `next`. KNULLI is `knulli-cfw/knulli-linux` branch `knulli-main`. Batocera is `batocera-linux/batocera.linux` branch `master`. SpruceOS is the Miyoo Flip emulator-selection and handheld-configuration reference. Do not use archived `knulli-cfw/distribution`. A local checkout is optional and is not a required path. An observed tip is not a reviewed interval.
3. Locate the corresponding recipes. A standalone program, a libretro core, and a fork are different packages. When compatibility and performance are adequate, prefer the maintained libretro implementation and an existing Zlyme launcher. `docs/ENGINEERING_PRINCIPLES.md` owns that choice.
4. Compare version, dependencies, build options, patch stacks, and license. Include a later correction or revert. Check whether the component upstream already has the fix. For an RK3566 kernel or board question, stop and use the kernel skill. This skill does not select a kernel.
5. Check Zlyme's graphics, input, audio, storage, and runtime contracts.
6. Classify with the classes in `docs/UPSTREAMS.md`. Keep the proposal separate from the change. Name the host package build. A runtime change gets one representative run inside the integrated campaign in `docs/MAINTENANCE.md`. It does not get its own hardware gate or its own OTA. Documentation, metadata, and source identity stop at the host check. A host build is not Miyoo Flip acceptance.

The final recommendation keeps these facts apart. One does not fill in another. `docs/UPSTREAMS.md` owns the procedure; do not copy it here.

- Official upstream version, from that project.
- Reference recipe version, from the ROCKNIX, KNULLI, or Batocera revision that was read.
- Whether that revision is a published distribution release, and whether a runtime test was recorded.
- Zlyme's current pin and the source archive hash Buildroot can check. A missing hash stays missing. A GitHub archive of a tag is not that release tarball. Hash the file the recipe downloads. When the publisher moves, record the URL that served those bytes and keep the filename the recipe expects. A warm download cache does not prove the recipe requests that URL. Confirm the resolved site with an empty download directory and the canonical build command, and confirm the recorded hash is the line that gets checked. Prefer the existing Buildroot site or a version-scoped override in the external tree. Do not fork an upstream recipe only to change its site.
- Upstream license text and the recipe's license field, including the license file. A `LICENSE` file in the recipe directory is not the upstream file.
- The newest upstream tag is not the selection. Prefer the version the selected Buildroot release already carries when it covers the defect. A reference distribution's pin is evidence. When that distribution reverts a newer tag, read the revert diff and the request that merged it. The subject line is not the reason. Do not copy another handheld's device files, IMU configuration, or service scripts with the version.
- Do not add a private copy of a Buildroot recipe to move a version number. Record one disposition: already current, a suitable independent update, a justified backport, defer to the next Buildroot release, or an incompatible or unnecessary update.
- Dependency and patch changes.
- The package build, and the hardware acceptance still required.

Reading this skill does not authorize an update. Implementation starts when the maintainer authorizes that package or a distribution refresh that includes it. An authorized refresh may select a newer maintained version for an ordinary package inside its scope. It does not authorize a bootloader, a voltage change, a storage write, or a user-data migration. `docs/ENGINEERING_PRINCIPLES.md` owns that distinction. A recorded pin is the current selection, not a ban on the next authorized refresh.

## Selection

These points apply after that authorization. They do not lower the evidence bar for a bootloader, a raw storage write, hardware topology, CPU or GPU voltage, filesystem integrity, or a persistent user-data migration. An ordinary pin inside an authorized refresh does not need its own authorization.

- The inventory is every package the product defconfig and its companion defconfig select. The supported-system count is a launcher count. It is not the package count.
- Prefer a recent compatible maintained release. A rolling project takes a reviewed immutable commit. A missing stable tag, a missing Flip run, or the lack of a reference-distribution pin does not by itself keep the old version. A successful compile is not hardware acceptance.
- A changed content, graphics, or save contract is investigated and adapted. A missing standard library may be added under `BR2_EXTERNAL` when the selected Buildroot release does not carry it. A large interval gets a proportionate review.
- A reference distribution's pin is useful evidence. Record whether that tree is a released distribution or a development snapshot.
- PortMaster's application archive, its catalog, and a port runtime are different releases. The channel is the release text. GitHub's prerelease flag does not decide it. Keep a compatibility library an installed port needs. Do not reinstall a user's ports, and do not move saves, a Wine prefix, or port data because the seed version changed.
- Do not copy another distribution's unused platform branches. A same-series update of a package in the gitignored Buildroot clone is a patch under `board/my355/buildroot-pins`. `scripts/apply-buildroot-pins.sh` checks the recorded base commit and the bytes of each file the patch names. A hunk check is not that comparison. Version strings are not that check. Do not copy that recipe into `BR2_EXTERNAL` for a version and a hash.
- Keep an emulator's existing standalone or libretro shape unless the change has a concrete maintenance benefit. Prefer one libretro backend when it covers the same function. Do not keep two backends, and do not treat an online report as measured performance.
- A genuine compatibility blocker, an upstream regression, an unsupportable dependency, or a disproportionate maintenance burden is a reason to retain a version.
