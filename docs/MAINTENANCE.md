# Maintenance

This is the maintainer index. The documents below own the detail. This page says which one to open.

| Question | Document |
| --- | --- |
| How an agent should change this tree | `AGENTS.md` |
| How an AI-assisted audit finds and classifies a defect | `docs/AUDITING.md` |
| Design priorities | `docs/ENGINEERING_PRINCIPLES.md` |
| What the system is | `docs/ARCHITECTURE.md` |
| How a device is isolated | `docs/DEVICE_PORTING.md` |
| How to build | `docs/DEVELOPMENT.md` |
| Live device, recovery, updates | `docs/OPERATIONS.md` |
| Where a version or patch comes from | `docs/UPSTREAMS.md` |
| Which source is the hardware authority | `docs/UPSTREAMS.md` |
| Pinned Buildroot, Linux, U-Boot, BL31; compiler `-O2` pins | `docs/DEVELOPMENT.md` |
| Governor CPU floors (SpruceOS-derived) | `docs/UPSTREAMS.md`, `docs/DEVICE_PORTING.md` |
| How docs, the README, the changelog, and the roadmap are written | `docs/WRITING.md` |
| How a person starts contributing | `CONTRIBUTING.md` |
| What changed in each release, for users | `CHANGELOG.md` |
| Which phase is active | `docs/ROADMAP.md` |
| Why a past choice was made | `docs/decisions/` and `docs/research/` |

Product status, kept separate from the procedure below:

- Published `zlyme44` is tag `zlyme-37164297221`, from `337ccbce2587393463a4b49c551f94e33e318e44`.
- Published `zlyme44.2` is tag `zlyme-38098037074`, from `9b7d91d5ce6e36764aa663748a92ef7e7be6f3f3`.
- Published `zlyme44.3` is tag `zlyme-38828679802`, from `1ce2f56af1ec91a1087a01b23f741464fc6c34f6`, published 2026-10-16.
- Published `zlyme44.4` is tag `zlyme-40439819817`, from `cb9770424011c1ccfc32cd99457364ca97ac19ea`, published 2026-10-27. That release's `ZLYME_VERSION` was `zlyme44.4`. Phase 16 commits after that source are not part of the published release. Phase 16B was accepted on local OTA `zlyme-my355-20261029-c8f952407098.tar`, rootfs `51653daec4d5dc53ff155b4b0079784f2bfe7c7d62d677c3fb912fe3916bbda8`. Phase 16C2 was accepted on local OTA `zlyme-my355-20261030-90a22fa47825.tar`, rootfs `042c873a0a1f8485883feceb4868ff09626cf0926031337b50480f6d93be2868`, `Image.gz` `438a839b21a3220b557239c24d833bbc8fbe89bb26716bbc0ff8ef870ccdfe56`. Phase 16C3 frontend-owned shutdown was accepted on local OTA `zlyme-my355-20261031-4d1f74efea54.tar`, rootfs `2cf9d268e5e724563c55cc7a16391425baade2b117d012874fa42962d9f8706f`, `Image.gz` `438a839b21a3220b557239c24d833bbc8fbe89bb26716bbc0ff8ef870ccdfe56`. A direct `reboot` without `-f` was not tested on that image. None of these images is published.
- Published `zlyme44.5` is tag `zlyme-44857224770`, from `803664a98875b0c128f16726b8d117e2b1b41e25`, published 2026-11-21. Workflow `44857224770` produced the image in stage A. The full OTA is `zlyme-my355-20261121-803664a98875.tar`, SHA-256 `f068e62d841b5e4a994754838da39b377f3317e1012d305c6d9b2ec2253f9828`, 766126080 bytes. The manifest root is SHA-256 `cd004e8c2543abab7bee798cce6b948a833dd23338f42efd72bc8791826d416d`, 712646656 bytes. `zlyme.img` is SHA-256 `605f8e245b42f7c3a63c6a6c3bf1c46f5251cba55062660b131dcb6f42afd31e`, 1409306624 bytes. That image is not installed. The record is in `docs/phases/phase-18.md`.
- Phase 14 and Phase 15 are closed. Phase 15 acceptance is `zlyme-my355-20261027-14ad7238a42e.tar`. Phase 16 acceptance remains the Phase 16C3 OTA `zlyme-my355-20261031-4d1f74efea54.tar`. It is not the published release. The latest installed diagnostic image is `zlyme-my355-20261116-9d0fc4e3f12d.tar`, SHA-256 `9159f90d0ebccf1394a9702b799968754574829b54d0c934258868c674bea784`, from `9d0fc4e3f12d52d3b1f56fd3e0a75fc8d6a0e6ea`. SSH on 2026-11-16 matched that root. Phase 18D stays closed for the scope tested on the earlier image. Phase 18E and the installed F3 checklist are accepted for the maintainer's 2026-11-17 sign-off. Phase 18F4 is accepted as source and a host test. It is in the published source. It is not in that installed image, and it is not hardware-accepted. Phase 18C is closed as an investigation. GBA ZIP names and Wine Unicode paths stay unresolved. `ZLYME_VERSION` in this source is `zlyme44.6`. Published `zlyme44.5` is the release above. Build run `44429282687`, from `f0ccbc64faea1088a07a6cf133202514408e6d3c`, finished without an image and did not publish. Phase 18 is closed, 2026-11-21. The Phase 16C2 and Phase 16B images remain the earlier records. A direct `reboot` without `-f` is not accepted on the 16C3 image. The exFAT dirty-volume warning on that card remains an unresolved origin. A mounted `fsck.exfat -n` of `/dev/sdb3` is not the offline check. After that partition was unmounted, `fsck.exfat -n` reported `/dev/sdb3: clean. directories 264, files 2410`. That check found no inconsistency and did not clear `VOLUME_DIRTY`. Phase 16 is closed on that image. Documentation after `4d1f74efea54a731ff038edb31038527a3f4590d` is not firmware, and this closure does not publish a release. `zlyme-halt` keeps one `/storage` unmount and then a forced shutdown. The maintainer accepted that policy. A failed unmount can leave exFAT dirty, and that failure was not shown on hardware. Ordinary shutdown and the 0% path both call this script. Measuring a failed unmount on each path is still open. The accepted policy stays. A direct `reboot` without `-f` remains host-tested only. The Quickswitcher candidate is not installed. Gates and image hashes are in `docs/phases/`, `docs/archive/roadmap-2026-11-17.md`, and `docs/LOGBOOK.md`. `docs/ROADMAP.md` is the current phase index.
- Dated product-status snapshots are not current state. [Retired copy](https://github.com/Zetarancio/zlyme/blob/2c6851c72d3b5930ef3ff781969ad852a6494b11/docs/research/phase-15-documentation-audit.md#preserved-maintenance-snapshots).
- The NextUI pin in `package/system/nextui/nextui.mk` is `3aff9c42777bf69ff476601b7011b05f753ba8cd`. That commit is on NextUI `zlyme`. It is not on NextUI `main`. The 2026-12-02 comparison with LoveRetro `b6ec1343` did not move it. The rule in the NextUI section below still applies.

## Audio on a live Flip

The product mixer is PipeWire 1.6.12 with WirePlumber 0.5.19 (`main-embedded`) and `pipewire-pulse`. `rcS` does not start it. `rc.late` starts D-Bus, then InputPlumber and Bluetooth in one background group and PipeWire in another. `/run/zlyme/pipewire/service` is `launching`, `core`, `wireplumber`, `pulse`, then `ready` only after a codec Audio/Sink exists. `codec-waiting` means the sockets are up and the RK817 node is not. `zlyme-jackd` still owns the RK817 Playback Mux. The minimal image selects the same PipeWire, WirePlumber, `libpulse`, and SBC lines and does not select NextUI. Do not treat a host test as playback on the Flip. PulseAudio 17 and BlueALSA are not either graph. A clean output is how a retired init script leaves the target. `BR2_PACKAGE_PULSEAUDIO_DAEMON` is off, so Buildroot does not install `S50pulseaudio`. The daemon executable is still installed with the client libraries; `external.mk` removes that binary and `pulseaudio-system.conf`. That file only lets a `pulse` user own `org.pulseaudio.Server`. The user is not created. `74597688` had the file, so dbus-daemon logged the unknown name and ignored the policy. `pipewire-pulse` does not use it. Installed `0b35a90` omits the file. That image is accepted for HDMI television audio, disconnect back to the speaker, the external-audio mark clearing, reconnect, and Bluetooth disconnect and reconnect. Volume and mute, including sound returning after mute, are accepted on that image. `74597688` left the speaker silent after HDMI unplug because its rule matched the connector device. The `0b35a90` image matches `HOTPLUG=1` on `card0` or `card1`.

## Distribution update

This is the procedure for a refresh of the configured distribution. It covers Buildroot, Linux, U-Boot, the frontend, graphics, audio, emulators, runtime libraries, compatibility layers, firmware, and drivers. Phase 20 and later distribution updates use it. `docs/ENGINEERING_PRINCIPLES.md` owns the difference between a recorded identity and a later selection. `docs/UPSTREAMS.md` owns provenance, hardware authority, and the package steps, including how a refresh reads the current tree. `.agents/skills/zlyme-kernel-upgrade-plan/SKILL.md` is the kernel investigation. `.agents/skills/zlyme-package-watch/SKILL.md` is a package comparison. Both stay read-only until the maintainer asks for the change. An authorized refresh may select the ordinary packages inside its scope. It does not by itself authorize a bootloader write, a voltage change, a storage-integrity change, or a user-data migration. Neither skill authorizes a build or an install.

1. Start from the recipes, defconfigs, and resolved Buildroot metadata in this tree. For each component in the campaign, identify the official stable release, its tag or commit, and the source archive identity. An observed upstream tip is not a reviewed interval, and a previous checkpoint is not the next pin. Record the last commit that was actually read, and say whether the interval from the selected baseline was reviewed or only the tip was seen.
2. Read the relevant upstream changes across that interval. Record reference-distribution adoption at a pinned revision. ROCKNIX, Batocera, and KNULLI stay the established references. SpruceOS is the reference for Miyoo Flip emulator selection and handheld-specific configuration. For RK3566 kernel and board work, read ROCKNIX's relevant board and SoC changes first. A change made for another RK3566 device does not apply to the Miyoo Flip until the Flip evidence supports it.
3. List local patches, dependencies, and the source identity the build will fetch. Give every component that stays on its current pin an explicit disposition. Unchanged is a disposition.
4. Keep the source work in bounded batches. Use one integrated hardware campaign for the result. A complete image rebuild or install needs a specific reason. A source commit by itself is not that reason.
5. Name the validation for the batch: patch application, configuration, the package or kernel build, and hardware behavior when the change can reach the device. A host build is not Miyoo Flip acceptance.

Hardware validation follows the change.

- Documentation, metadata, source identity, and a change that does not run on the device stop at the host check.
- A patch-context refresh or an API adaptation needs source review and a compile. It does not start its own device campaign.
- A runtime change gets a representative functional check. Shared subsystems are checked together.
- Evidence already recorded stays valid when the behavior and its dependencies are unchanged.
- A rejected or deferred change adds no hardware test.
- One representative system is enough. The campaign does not launch every supported system, and it does not build a separate OTA for each source integration.
- An exceptional path that was not observed is an open limitation. It is not a failed test.
- Compilation is not hardware acceptance.

Phase 20F is one integrated product OTA, in four groups. After acceptance it finalizes the `zlyme44.6` changelog. `CHANGELOG.md` keeps an empty `Unreleased` heading until that acceptance. Prefer the existing SSH diagnostics. Use the controls, the cable, or the display when the behavior is only visible that way.

1. Update, boot, storage, and power: the orderly OTA, the kernel identity, both SD cards, battery reporting, charging, and suspend/resume.
2. Graphics, display, and audio: one Mali workload, one Panfrost workload, a BCSH change, HDMI connect and disconnect, and the normal audio route.
3. Connectivity and input: Wi-Fi, Bluetooth, the physical controls, USB host, and USB file transfer.
4. Applications and the frontend: Amiga through the ordinary launcher, the other packages that changed, a save, the return to NextUI, and the frontend behavior that changed. The dated application list for this campaign is in `docs/research/phase-20-plan.md`. A package that stayed on its previous pin adds no check. A host compile is not one of these launches.

The SD resume retry is not in the kernel. Do not force a failed SD resume. If a later tree contains that retry and ordinary suspend does not enter it, record that limit. A U-Boot change is outside this OTA. The bootloader integration names its own boot-medium check, because an OTA does not write the bootloader. Confirm the bootloader that actually ran. A stock or previously installed bootloader that loads a new kernel is not acceptance of the new U-Boot. U-Boot, the TPL, BL31, and the DDR binary are separate identities. Do not move one because another distribution moved another. Orderly OTA compatibility and recovery from an interrupted write stay separate gates.

A CPU OPP voltage candidate is not production policy. Before a public release that includes it, one check on a backed-up spare card covers the changed operating points, the transitions between them, normal load, and suspend/resume. Use the existing cpufreq controls with undervolt Off, so the three candidate voltages are the ones that run. L1, L2, and L3 replace that table. Instability, a wrong result, a hang, an unexpected reset, or a storage error reverts that candidate. If the check is not available, the release keeps the upstream voltages. The check joins this campaign. It is not a separate optimization run. A regulator that can supply the voltage is not that check.


## Kernel and board patches

1. Name the Linux version this tree builds before comparing anything else (`docs/DEVELOPMENT.md`, Pinned baseline).
2. Check upstream Linux for that behavior.
3. Then look at official ROCKNIX `next` RK3566 work at a pinned commit.
4. The device wiki, `Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering`, is the primary documented reference. `docs/UPSTREAMS.md` says when a measurement or a dump supersedes an earlier interpretation.
5. `Zetarancio/distribution` is archived ROCKNIX evidence. Do not treat it as the current tree.

Classify every local or borrowed patch as upstream, backport, board-specific, still required, or obsolete. Keep provenance and authorship. A hardware-facing change needs hardware revalidation. `docs/UPSTREAMS.md` and `docs/DEVICE_PORTING.md` own the rest.

The latest official stable release on kernel.org is the starting kernel selection. Another version needs a concrete compatibility or maintenance reason. A reference distribution's kernel pin does not make that selection. The skill named above discovers and recommends. It guides the patch adaptation only after the maintainer authorizes the implementation.

## Emulator, core, and package updates

The project's own upstream is the version and source authority. Active KNULLI and ROCKNIX recipes are packaging references. Compare version, dependencies, options, patches, and license. Do not import another distribution's integration because the recipe exists.

Keep Zlyme's direct KMS, input, audio, and storage contracts. Build the package by itself before a full image. A missing device run does not block the source candidate. Hardware smoke is for a runtime change, not for a comment or a pin that does not change behavior, and a compile is not that smoke. Procedure: `docs/UPSTREAMS.md`. Build mechanics: `docs/DEVELOPMENT.md`.

The ARMHF runtime is a separate Buildroot tree. `scripts/build-armhf-sysroot.sh` builds `configs/zlyme_my355_armhf_defconfig` into `output-armhf` and writes `zlyme-armhf-runtime.manifest` plus the separate `zlyme-box86.manifest`. The product defconfig selects `zlyme-armhf-runtime` and `zlyme-box86`, which verify and import only their owned files. A product build without matching manifests fails. The manifest hashes are package versions. Recipe edits use the local-package fingerprint list and dirclean only the affected importer or probe package. `ZLYME_FINGERPRINT_CHECK` is the host test of that list. It is unset for a product build. The GitHub image workflow builds `output-armhf` before the product image. The image job receives that runtime as one tar and still fails closed when either manifest does not match. A loose artifact upload dropped the loader mode on run `39031848308` and turned `libatomic.so` into a regular file on run `39035776085`. The minimal defconfig does not select the package. `control.txt` exports `DEVICE_HAS_ARMHF=Y` after `xdelta3.armhf` ran on a Flip. That is the ABI, not a claim that every ARMHF port runs. Box86 CPU execution and ARMHF Mesa/GL4ES graphics are separate validation results. The build commands are in `docs/DEVELOPMENT.md`. The layout is in `docs/ARCHITECTURE.md`.

A Buildroot release bump changes the tag and commit in `board/my355/buildroot-pins/selection` and the pinned baseline in `docs/DEVELOPMENT.md`. The optional patch in that file is reviewed with the new base. `docs/DEVELOPMENT.md` records the unpin and rebuild order. Linux and U-Boot stay on their own pins. The product image's PanVK selection is a build choice. Mali-G52 Vulkan with that driver needs `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1`. `zlyme-gpu-env.sh` exports that only when the saved GPU choice is exactly `panvk`. Settings offers `mali_kbase` and `panfrost`; `panfrost` remains the OpenGL stack and does not enable PanVK. One orange frame was presented twice on a Flip. PanVK stays experimental. PPSSPP on Panfrost does not acquire the DRM display. The closure note is in `docs/phases/phase-12.md` and [Phase 12 of the 2026-11-17 snapshot](archive/roadmap-2026-11-17.md#phase-12-zlyme443-development). The current contract is `docs/ARCHITECTURE.md`. The chronological session is [the 2026-10-15 roadmap](https://github.com/Zetarancio/zlyme/blob/9439d82fd99a859ad6b185275676f08b3fd02477/docs/archive/roadmap-2026-10-15.md#correction-later-on-2026-10-14).

## NextUI list layout

Phase 14 item 14O is accepted on installed `zlyme-my355-20261023-465207696ff8.tar` for the rows that were looked at: a ROM list's first row and a later row with no art, a ROM thumbnail, Art Book system and tool artwork, a long name staying inside the selection pill, and the default Game art width showing a nonzero percent. A user background was not a separate check. That limit does not reopen the rows that were seen. Do not change the list geometry again without a demonstrated regression. Do not hide Game art width. The notes are in [Phase 14](phases/phase-14.md) and the [14O heading of the 2026-11-17 snapshot](archive/roadmap-2026-11-17.md#14o-list-text-width).

Abombniball's physical MENU+START return is accepted on the maintainer-installed candidate built from `c67692fe7ba7d65b0a1762ee7d26a6ee5ddc4456` with NextUI `b0960dcde4d69d32871d6605c354b1b901621eb5`. Later PAK waiter hardening must re-run that focused gate before release. A source or host test does not inherit the hardware result.

## Vendored helpers

`minui-list` 0.15.2 and `minui-presenter` 0.13.2 are vendored snapshots. Repository, tag, commit, and license are recorded in `package/system/minui-list/UPSTREAM` and `package/system/minui-presenter/UPSTREAM`. parson `ec53fb65` is the JSON helper vendored beside minui-list because upstream gitignores the directory the compiler includes. Stay on those recorded commits until a review says otherwise. Do not comment that vendored source for style.

ZcrapeGoat is not a patch stack and not a submodule. `package/system/zcrapegoat/src` is a pristine upstream v2.3.0 import, then ordinary Zlyme commits. A later update imports a new pinned revision. Do not follow upstream HEAD. Record: `package/system/zcrapegoat/src/UPSTREAM` and `docs/UPSTREAMS.md`.

## NextUI fork

`Zetarancio/NextUI` is the fork. `main` on that fork stays the separate upstream and general-development line. Zlyme's `main` pins one immutable commit, `NEXTUI_VERSION` in `package/system/nextui/nextui.mk`, and that commit has to be reachable from the fork's `zlyme` branch. Do not point Buildroot at a moving branch, and do not move the pin without a review. A Zlyme development branch may pin a matching NextUI development branch while the work is in progress. Before that pin lands on Zlyme `main`, the commit has to be on NextUI `zlyme` first. Review LoveRetro changes deliberately. Do not rebase the fork onto upstream HEAD to look current. Keep other-platform source in the fork. Hardware equivalence is required when runtime behavior changes, not for a documentation-only pin note. Never merge a Zlyme change into NextUI `main` to make a pin reachable.

### Integrating a phase onto main

This is the checklist for a phase that used the NextUI pin rule. Building a candidate is not publishing a release. A candidate dispatch leaves `publish_release` false. A release the maintainer has accepted uses the same Build workflow with `publish_release` true.

1. Finish and accept the phase implementation.
2. Finish the local validation that phase requires.
3. Confirm the exact NextUI development pin that Zlyme will keep.
4. Integrate that commit into NextUI `zlyme` first.
5. Verify the pinned SHA is reachable from NextUI `zlyme`.
6. Review the Zlyme changes and merge the phase branch into Zlyme `main` with the repository's normal fast-forward or reviewed merge. Do not force the history.
7. Verify `main` pins that immutable SHA and does not pin a branch name.
8. Dispatch one remote clean Build from Zlyme `main`. Leave `publish_release` false for a candidate. Set it true only for a release the maintainer has accepted.
9. Review the remote build result. A failed build is fixed before that `main` is the baseline for the next phase.

A phase is not closed until the documentation check in `docs/WRITING.md` has been done. That check is part of step 1, not a separate release.

The 2026-10-26 fast-forward of Phase 14 onto `main` did not dispatch that remote build. The maintainer waived it for that merge because a local product image from the same source had already been built and installed. That waiver does not change step 8 for a later phase.

Phase 14 followed this sequence. A later phase starts from the accepted `main`. Create a matching NextUI development branch only when that phase changes NextUI.

## Default system artwork

Every system in `package/system/nextui/rom-dirs.txt` and every built-in Tool pak under `package/system/nextui/paks/Tools` needs a transparent 640×480 artwork image. Add or rename one only together with that image.

These pictures are firmware. NextUI selects `zlyme-artbook`. The package downloads Art Book Next at the commit in its `.mk` and `.hash`, composes the PNGs on the build host, and installs them at `/usr/share/nextui/artbook`. That directory is in the squashfs. The full image stores the squashfs as `zlyme` on the boot partition, and the normal OTA includes the same member. There is no artwork download, no post-boot converter, and no pack for the user to copy. The minimal image does not select NextUI, so it does not install the pictures.

The build composes `system/(TAG).png` from `_inc/systems/artwork` and `_inc/systems/logos`. A system with no upstream picture uses `tools/custom/<TAG>/background.png`. Every built-in Tool uses `tools/<Exact Name>.pak/background.png`, a 454×1080 RGBA picture. The build clips that picture to `resources/system-art-alpha.png` and draws the logo from the pak name, without `.pak`. Do not add a logo file for one tool. Do not vendor the upstream image set. The mask and the reusable prompt are in that package. Do not ship a ROM-list wallpaper. The styled logo, including its contour and shadow, stays at most 291 pixels wide. It is centered in the right half of the frame, horizontally and vertically, for systems, tools, and Recently Played. Tool pak wordmarks and the Recently Played wordmark are the uppercase FreeType string. System labels, including a shared wordmark such as MKXP-Z, are not. `board/my355/assert-input-rootfs.sh` checks the packed squashfs for the exact PNG list, including `special/recent.png` and `special/tools.png`, when the image includes NextUI. `special/tools.png` is composed from the pinned archive's `tools.png` and `tools.svg`. It is not one of the nine pak pictures. MKXP-Z uses that archive's `easyrpg.png` and a generated MKXP-Z wordmark. Generated wordmarks load `_inc/fonts/ChangaOne-Italic.ttf` with Pillow. System logos that are path geometry stay on the SVG. The drop-in steps are in `package/system/zlyme-artbook/README.md`. A rebuild replaces `system/`, `tools/`, and `special/` in the image staging tree. It does not touch `/storage`.

Recently Played is not a pak. Its source is `special/Recently Played/background.png` and the firmware file is `special/recent.png`. NextUI uses the shared override `/storage/.config/nextui/shared/artbook/special/recent.png` when that file exists, then `/storage/bg.png`, then the firmware file. The folder on the card is not required, and a picture left in it is not used. The firmware file reserves the name column. The override and `/storage/bg.png` do not. `zlyme-stock-seed` does not copy, delete, or rewrite a Recently Played picture and does not write a marker. Factory reset does not delete Recently Played history. `board/my355/post-update.sh` is the only migration. It copies a regular file from `/storage/Recently Played/.media/bg.png` to the shared override when the override is absent and the SHA-256 is not one of the two built-in renders in that script. Those renders are the DejaVu compose and the mixed-case Changa One compose, also listed in `/usr/share/zlyme/recent-stock.sha256`. The old file stays. A picture the person already put in the override stays. The history list stays.

User `.media` images and `/storage/bg.png` stay in front. An update must not copy stock images over them. The license is CC BY-NC-SA 2.0. Provenance is in `docs/UPSTREAMS.md` and `package/system/zlyme-artbook/NOTICE.md`.

## Releases

This section owns the release and delta policy. The code is `scripts/zlyme_release.py` and `scripts/make-release-deltas.py`.

- `zlymeNN` is a baseline: a full OTA and a manifest with zero deltas. `zlymeNN.0` is not a version.
- A point release `zlymeNN.M` builds deltas from the same-major baseline and from up to the last three earlier point releases of that major. A base must publish a manifest whose full OTA and root hashes verify. Other majors are never bases.
- Each delta is round-trip verified. A delta at or above 70% of the full OTA size is not published.
- Settings picks the smallest delta whose `from_sha256` exactly matches the installed `/boot/zlyme` SHA-256, otherwise the full OTA. The displayed version string does not select anything.

`./build.sh` writes a full OTA only. A GitHub `Build` dispatch can produce that same kind of clean candidate and upload the stage artifacts without publishing a release. The `publish_release` input defaults to false. Setting it true runs the release job, which writes `release-manifest.json` and any deltas and publishes the stable/latest release (`prerelease: false`, `make_latest: true`). The release assets include `zlyme.img`, `zlyme.img.sha256`, the OTA and its checksum, `release-manifest.json`, `miyoo355_fw.img`, and the standalone helpers `miyoo355_fw-multiboot.img`, `miyoo355_fw-maskrom.img`, and `miyoo355_fw-restore.img`, each with a `.sha256`. `zlyme.img.sha256` is the card image checksum in the same two-space `sha256sum` format as the helpers. It is not an OTA member and it is not added to `release-manifest.json`. Those helpers are not OTA members and are not added to `release-manifest.json`. A clean build candidate is not hardware acceptance. Before publication, the release job checks the OTA, card image, preloader helpers, manifest, and release notes. A missing or mismatched file stops that publication. The release job does not run unless `scripts/ci/require-product-image.sh` has seen an image from one of the build stages. A stage reports that image only when its build status is 0 and the stage artifact set is present. A workflow conclusion of success is not that image. The stage and cache policy are in `docs/DEVELOPMENT.md`. Only an explicitly published, validated release is the public stable/latest release. Release notes describe accepted user behavior, not this log. They are the `CHANGELOG.md` section whose heading is `ZLYME_VERSION`, under the rules in `docs/WRITING.md`. The release job fails if that section is missing. It does not publish GitHub's generated commit list. Architecture of the apply path is in `docs/ARCHITECTURE.md`. The device runbook is in `docs/OPERATIONS.md`.

Published `zlyme44.5` keeps the two unknown-license exceptions that published `zlyme44.4` already carried. The provenance files are unchanged from `cb9770424011c1ccfc32cd99457364ca97ac19ea`. The exceptions are `preloader-stock.img` and the 41 ROCKNIX compatibility files named in `package/system/portmaster-rocknix-compat/PROVENANCE`. Each provenance record says maintainer-approved as-is. Redistribution rights remain unverified. The records are not license grants, and they do not cover any other file. `docs/UPSTREAMS.md` names both.

Published `zlyme44` is `zlyme-37164297221`, built by run `37164297221` from `337ccbce2587393463a4b49c551f94e33e318e44`, with zero deltas. Its root differs from the locally accepted image because the build dates differ (`docs/DEVELOPMENT.md`, Release artifacts). The published root SHA-256 is `a831ad6aa8e2543a44fd8810ec4d76a18b317deebaf8dfcdaaec23b7011f650b`. The locally accepted root is `9462f77f78bb750680b36f1ab720ef22e6954be6d76f7caab5127b7010288213`. A delta matches the installed root, not the version string.

Published `zlyme44.2` is `zlyme-38098037074`, built by run `38098037074` from `9b7d91d5ce6e36764aa663748a92ef7e7be6f3f3`. Documentation commits after that SHA do not replace the published firmware. `zlyme44.1` was not published as its own release.

The installer is a separate repository, `Zetarancio/zlymeOS-Installer`, branch `zlyme-installer`. Build All Platforms moves only the reused `beta-zlyme-installer` tag to the commit it builds, and the platform builds refuse to upload a different commit. Create Latest Release targets that exact commit. Later commits may touch only Markdown or the release workflow. The first normal release, `V1.8.0`, predates that fix. Its tag is at `678f6440f1409dbf0e824fb4e3d6d4a1499d23c0`, and its binaries were built at `b33d31b42b3726305724e7b59c3b397d1bdc6edd`. Between those commits only the README and the release workflow changed.

## Open validation debt

This is the current index. Historical Phase 10 findings `(a)` through `(q)`, including the ones later accepted, are in the [Phase 10 audit](https://github.com/Zetarancio/zlyme/blob/07a7e80e24371117f2e709ce18054899ac24fffc/docs/research/phase-10-documentation-audit.md). When a finding is fixed, accepted, superseded, or deferred, update this index in the same change. `docs/WRITING.md` owns that rule.

Accepted, with the limits recorded here:

- Phase 18D's tested scope is accepted on `zlyme-my355-20261116-fc414c6ba084.tar`: KMS play, audible audio, the gamepad, MENU-alone pause, resume, MENU+START back to NextUI, and a battery save under the selected library's `Saves/NDS/dsperate`. Earlier DraStic files stay. That does not cover every DS game. `docs/phases/phase-18.md`.
- The single Time zone row was seen on that image. A changed zone was not checked after closing and reopening Settings. The shorter description `Left/right: change zone.` is NextUI `33ae31b22360cd494d77826917ce3e5cb7093c3e`. It was absent from `fc414c6` and is present in the installed F3 image. SSH read Europe/Berlin at index 316 before the sign-off. On 2026-11-17 the maintainer accepted the applicable checklist, including timezone persistence, and reported no regressions. This record does not include a before/after zone name. The full `zone.tab` order is unchanged. The NextUI pin `3aff9c42777bf69ff476601b7011b05f753ba8cd` is on NextUI `zlyme`.
- The startup governor stays `smart`. The recorded boots do not show it limiting the first frame. `docs/phases/phase-18.md`.
- The status pill on `zlyme45-phase-18f` reads the Bluetooth link through an SDL atomic. The enable flag is a lock-free atomic on the existing bool, and the settings line stays `bluetooth=%i`. The Wi-Fi symbol reads one published signal category, and `settings.wifi` is a lock-free atomic on the existing bool. The settings line stays `wifi=%i`. The audio glyph and the five-second poll are unchanged. The maintainer installed `zlyme-my355-20261116-9d0fc4e3f12d.tar` on 2026-11-16, and SSH matched the image. On 2026-11-17 the applicable checklist was signed off with no reported regressions. The Bluetooth device was a controller. No headset audio check was done, and that check is not required to close the pill change.

Still deferred:

- The ARMSX2 3.0.2 libretro core is selected and host-built. No product image contains it, and it has not been run on the Flip. The December 5 installed root still has AetherSX2. `docs/research/phase-20-plan.md`.

- `commit_update` in `package/boot/zlyme-initramfs/init` copies the pending root onto the only `/boot/zlyme`. The initramfs BusyBox has `CONFIG_FEATURE_NON_POSIX_CP` enabled, so `cp -f` unlinks that file before writing the new one. A failed copy logs that the previous root was not verified and leaves the pending file in place. `cp -f` may already have unlinked the only root. The caller logs the failure and continues. The shell runs only when `do_root` itself fails, including when the root is missing or will not mount after that unlink. Kernel, DTB, and overlays are written before the reboot. `docs/ARCHITECTURE.md` already records that the copy is not atomic and that recovery of a partial root is not established. A machine that can no longer mount that root cannot apply another OTA. Restoring the boot files is a copy from external media, and `docs/OPERATIONS.md` owns that procedure. No replacement update algorithm is authorized. A later OTA test does not treat this path as crash-safe.
- `board/my355/fsoverlay/usr/sbin/zlyme-audio` `save` and `drop_key` follow `mv -f` with `rmdir` of the lock, and the `rmdir` failure is ignored. Callers that check `save` can treat a failed move as success. A lock directory left by a killed process was not observed on hardware and is not confirmed. Do not change the audio path for this note.
- `runCmdTimeout()` reaps the shell it started if that thread is cancelled. That source and its host regression are accepted. The installed F3 image does not contain the helper, the helper was not run on the Flip, and an exceptional `setpgid()` failure remains an integration review item.
- Phase 18C is closed as an investigation. On 2026-11-18 the five GBA ZIP fixtures launched. Correct display of a non-UTF-8 member name is not proven, and the shipped fonts lack the Chinese characters that were tried. An ASCII Windows executable launched. The same program with a non-ASCII filename did not. A non-ASCII folder was not that failure. Wine does not run a ZIP. No `C.UTF-8` locale is installed, and no Wine locale change is in this release. The four Phase 18C commits that are not in main are on annotated tag `archive/phase-18c-investigation`, peeled commit `2525168d0a81de4f85a864f1a4559e694edb0616`. That tag is investigation evidence, not a firmware release. Ruleset `28158867` blocks updates and deletions of it. The branch name was removed. Those commits are not merged. Older SD2 read errors stay a separate maintenance concern. The earlier freeze stays unexplained.
- Flycast's Dreamcast faces follow Xbox letters. A mapping file would replace the whole stick and shoulder map, and the joystick name it must match is not proven. `docs/research/phase-15d-button-layouts.md`.
- The three emulator save-bind scripts still repeat the mount-id sequence. `docs/research/phase-15d-save-bind-ownership.md`. Extract them only as their own change.
- PortMaster still waits `0.4` s before the GUI. Replace that wait when the readiness condition is known.
- `zlyme44.5` keeps the two unknown-license exceptions named above. Redistribution rights remain unverified. The Quickswitcher and orphan-text image was not installed. The maintainer waived a hardware pass for those two settings changes.
- PAK status 125 stays fail-closed. `nextui-session` does not start another direct-KMS frontend, and it does not run `zlyme-halt` for a reboot or poweroff flag that is already waiting. The device can remain up without NextUI. A future task has to find a recovery that does not weaken process ownership.
- A direct BusyBox `reboot` without `-f` was not run on the Flip. The `S90minui` fix is host-tested. The maintainer waived that hardware run for Phase 16 closure. It is not hardware-accepted.
- An extra NextUI start is still possible after the session has passed its `while` test and before `nextui.elf` is running. Leave it unless a reproduction shows an impact. Do not add synchronization without that reproduction.
- OpenCode does not load `.cursor/rules/knulli-packages.mdc`. Disposable tasks have written before documents `AGENTS.md` requires, so loading `AGENTS.md` did not show that those reads happen. Phase 19C accepted no instruction reduction. The three instruction files stay unchanged. Removing or rerouting an agent rule needs a separate validation.
