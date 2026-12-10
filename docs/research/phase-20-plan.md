# Phase 20 plan

Status: active, 2026-11-30. Phase 20B is accepted. Phase 20C is closed. Phase 20D is active. Temporary. It is not a contract. The phase summary is [docs/phases/phase-20.md](../phases/phase-20.md). Phase 19 is closed with limitations. Current behavior stays in the owning technical document. The watch skills stay read-only. The maintainer's 20D instruction authorizes the refresh below. It does not authorize a bootloader or device write.

Update, 2026-12-05, later the same day. The installed `/boot/zlyme` matches the candidate root. The acceptance matrix records which rows were observed. Phase 19F evidence is a recipe inventory, a SquashFS path list, and a reconciliation. It is not a firmware SBOM. Hosted Builds still use the previously approved container digest. The rebuilt image's registry digest is recorded in an open pull request and is not the approved pin.

Update, 2026-12-02, pre-freeze. The morning rows stay as that day's evidence. The second-pass table and the Phase 20E result are the pins read that morning. The configured-inventory section at the end of this file is the later disposition. The product selects 37 libretro packages, including Dolphin, and 54 launchers. That launcher count is not the configured package inventory. SDL2 is 2.32.10 and SDL3 is 3.4.22 in this tree. libiio is not selected. The ARMHF runtime was not rebuilt. This is not hardware acceptance. A sentence below that says a package stays on a version is that investigation's decision. It is not a permanent restriction. `docs/ENGINEERING_PRINCIPLES.md` owns that distinction.

Update, 2026-11-30. OpenCode loaded all six skills and stayed read-only. `agent` and `cursor-agent` are not installed, and `cursor` is the editor, so `cursor agent` does not start a skill session. The skill files were not changed in that check. Standalone PPSSPP is `v1.20.4`, commit `fa50bb1976065c4f8b1b47af227d367fe9771555`. The other observed tips were not reviewed. No hardware acceptance is recorded.

Update, 2026-11-30, later the same day. 20C is the first bounded source batch, not the close of the phase. ProSystem, PokeMini, and FreeIntv move to the commits carried by ROCKNIX `next` `e1ccfe503e722df800d8d5cc47280d4f9916739b` and Batocera `master` `5a305b70f273ee866c9c6f286addbd0ff917c423`. KNULLI `knulli-main` `57afa662009641d181f57241bcc480119b131530` still points its Batocera submodule at `487014d91147610ebdd62f870009d4563ac61763`, which has the previous pins. No local shallow checkout of those trees was present. The tips were read with `git ls-remote` and the named recipes with the GitHub contents API. The intervals were not enumerated, so reviewed-through stays unknown. `zlyme45` is the intended next baseline. `ZLYME_VERSION` does not change until the release is frozen. One final hardware OTA is a target after the initramfs root-copy gate, not a guarantee. Hardware acceptance and publication stay separate. Kernel, U-Boot, graphics, and the NextUI fork are not in this batch.

Reducing lifetime maintenance cost is an objective equal to the upstream refresh. Keeping the current implementation is not a goal. A change is justified when later development, updates, testing, or diagnosis becomes materially easier and the required behavior remains. A larger change can be that reduction. Fewer lines alone are not. A small patch is not preferred when the expensive design stays. Do not rewrite a working boundary without that benefit.

Compare the current and proposed shapes. Record which of these actually fall: independent behaviors, downstream patches, duplicated mechanisms, configuration options, update steps, always-applied context, duplicated current-state prose, redundant tests, or measured build or validation time. Also record clearer recovery or resource ownership when that is the benefit, and record the behavior and check that must survive. No percentage target.

## Baseline, 2026-11-29

Read at `f7cb274bba503f709132788d26dbec83fa352af0`, before this amendment. These counts do not authorize a deletion.

- First-party code, excluding `scripts/tests` and treating `package/**/src` separately: 310 files, 46,859 lines, counting C, C++, shell, Python, Lua, and Make. That separate bucket is 82 files and 48,294 lines. ZcrapeGoat `src` is 42 files and 36,498 lines of it, and Zlyme maintains that program, so the split is not untouched upstream. Binary assets were not counted as lines.
- Regression scripts: 164 files, 33,360 lines. Workflows name 25. Markdown names another 10. Another 31 are named by a script or by one Phase 12 acceptance log. 98 filenames occur in no other tracked file. The largest of those is `test_phase13d_samba.sh` at 481 lines. A missing reference is not obsolescence.
- Files directly under `docs/` are 12 files and 386,806 bytes, mixing contracts with narrative. `docs/phases/` is 46,084 bytes. Research Markdown is 715,788 bytes and includes the open Phase 19 plan and this proposal, so it is not closed history. The logbook is 333,361 bytes. `docs/archive/` is 106,904 bytes. The logbook and the archive are history.
- Always-applied context is `AGENTS.md` at 22,009 bytes, `zlyme-core.mdc` at 1,581, and `knulli-packages.mdc` at 1,193.
- Validation `source` on the documentation push of `f7cb274bba503f709132788d26dbec83fa352af0` finished in 12 seconds and in 8 seconds. A firmware Build duration stays the stage record in `docs/DEVELOPMENT.md`.
- Patches: 15 Linux, 7 U-Boot, 3 SDL, and 50 under `package/`. NextUI is the maintained fork. `docs/MAINTENANCE.md` owns that pin.
- `scripts/inventory-configured.py` and `scripts/export-cyclonedx.py` both read show-info and do not share a parser. They publish different documents. A shared parser waits until the same field has to change in both.
- A package update still follows `docs/UPSTREAMS.md`. That procedure was not timed.

## Sequence

The current-status duplication named for 20A was removed when Phase 19 closed. The roadmap owns the phase sequence. The Phase 19 summary owns that outcome. This plan does not repeat that edit.

20B was the first authorized task: check that the six skills run when asked in Cursor and in OpenCode before any skill edit. That check is accepted, 2026-11-30, with the limitation in the status note. The baseline above stays the comparison point for a later maintenance reduction. That later pilot targets a source, test, or documentation cost that is still being paid. It is not another pass over the Phase 19 status sentences.

20C completes the upstream survey and the justified low-risk package batches. The checkpoint is the commit that was read. Kernel, U-Boot, graphics, and the NextUI fork stay out of those batches. Further batches continue after the first three cores.

20D integrates an approved larger change and uses the checks under Before an upgrade. Kernel, boot, graphics, frontend, and other major runtime changes get an independent review. Replacing local code is allowed when this record shows a lower lifetime cost and the contract remains. A small stable patch can cost less than a large migration. Decide that from the diff, not from a preference for either.

20E removes a superseded patch, wrapper, duplicated current-state sentence, or redundant test only when that integration shows it is unnecessary. It also records the OTA compatibility result and the interruption-recovery limits that remain. It is not a pass over every subsystem.

20F freezes the hardware candidate. It sets `ZLYME_VERSION=zlyme44.6`, builds the clean local image, checks provenance, prepares recovery, and runs the authorized normal OTA and the hardware acceptance campaign. The campaign is the target after orderly `zlyme44.5` to `zlyme44.6` compatibility and recovery preparation. It exercises the normal update. An orderly result leaves interruption safety open. One campaign does not cover every hardware failure.

20G reconciles the documentation and the changelog, checks the source and the release artifacts, and publishes through the protected release workflow after explicit maintainer approval. It then closes Phase 20. A hosted build can differ byte for byte from the locally tested image because the build date is embedded. The acceptance record names the tested source and the published artifacts separately. `zlyme44.6` follows the existing point-release delta policy. The full OTA stays available.

`commit_update` is not a safe proof path for a firmware experiment. Choosing a replacement of that copy waits for a separate authorization. `rename` and extra partitions are not assumed to fit the boot filesystem. The `zlyme-audio` `save` status remains a targeted correction, not the first task.

## Version selection

A candidate records each of these separately. One field does not fill in another.

- The current Zlyme pin, read from source.
- The latest official upstream release, read from that project.
- The version a reference distribution has adopted. The reference distributions are ROCKNIX, KNULLI, and Batocera.
- The repository commit that was actually read, and whether that distribution has released or tested the change.
- What Zlyme would have to integrate, including a new feature the current tree does not use.
- Compatibility and hardware risk. A result on another distribution is not Miyoo Flip acceptance.
- The reviewed-through cursor. An observed tip is not that cursor.
- For each local patch that would be carried forward: already upstream, replaced by an upstream fix, a Buildroot packaging concern, a Miyoo Flip hardware requirement, intentional Zlyme product policy, a historical workaround, or still unverified.

Prefer a version or feature that one of those distributions has already adopted and tested. Do not select it only because it is the newest upstream tag. Do not reject a useful RK3566 patch or emulator feature only because the previous Zlyme version did not need it, or because the integration takes work. Ask that question for each patch, then use the classes in `docs/UPSTREAMS.md`. Do not delete a patch only because a similar upstream commit exists. The aim is no unnecessary downstream patch, not an empty patch directory. Do not import another distribution's filesystem, audio, input, or boot policy. Do not merge, import, or change a pin during the scan.

## Observed tips, 2026-11-29

These tips were read with `git ls-remote` at 2026-11-29T01:04:43Z. No interval was enumerated. Reviewed-through stays unknown for every source. The commits between the November checkpoint and these tips were not reviewed.

| Source | Observed tip | November checkpoint | Zlyme pin read from this tree |
| --- | --- | --- | --- |
| ROCKNIX `next` | `e1ccfe503e722df800d8d5cc47280d4f9916739b` | `ca1093d0ae055453fcdd67f5f9515a214230de2c`, 2026-11-03 | Linux `7.2.10` in `configs/zlyme_my355_defconfig` |
| KNULLI `knulli-main` | `57afa662009641d181f57241bcc480119b131530` | Same tip, 2026-11-03 | Not a repository scan |
| Batocera `master` | `c94aea27274a9f93cb474007a745f700f9b39d33` | `a89288d0979cdf578b2ce69d686a823c06c29d32`, 2026-11-03 | Not a repository scan |
| LoveRetro `NextUI` `main` | `b6ec1343c0a2636ddaf2502fde52cff237c67377` | `5291344b3aceae5fa197437a70824afb41e2d338`, 2026-11-03 | `NEXTUI_VERSION` `3aff9c42777bf69ff476601b7011b05f753ba8cd` |
| apommel `FlipBase` `main` | `5667a0c176eb3533f0dcee2ff09967866e72029f` | `a5c0a03af843afa93d05a601ab0154fe57befb5d`, 2026-11-04 | U-Boot `2026.01`. Installer pin `e09d37bb0f03c34e564d61bd02164f332d8515a8` is not this cursor |

The checkpoint detail remains [phase-17-upstream-monitor.md](phase-17-upstream-monitor.md). This file does not advance it.

## Candidates not re-reviewed

The November ROCKNIX notes named an SD resume retry, a smaller CMA, an RK3566 move to Linux 7.2.11, Mali `WQ_PERCPU`, and lower OPP voltages. The Batocera note named PPSSPP v1.20.4 as unverified. Zlyme's PPSSPP pin was `v1.19.3` in `package/emulators/ppsspp/ppsspp.mk` when these notes were recorded. The 2026-11-30 update above moves standalone PPSSPP to `v1.20.4`. None of those notes was opened against the tips above. Linux 7.2.15 was already end of life on 2026-11-04, and a maintained series has not been selected. Official kernel.org was not treated as a reference distribution.

## Skills

The six Zlyme skills stayed as they were in the original proposal. 20B then showed OpenCode could load them. The later package-watch change is the recommendation list in that skill: upstream version, reference recipe, published or tested evidence, Zlyme pin and source hash, license file, dependencies and patches, and the build and hardware acceptance still required. It does not authorize an implementation. A seventh skill is not required.

Three external references were read and not installed. `Producdevity/sbc-handheld-development-skill` is a handheld packaging and device-test skill for other firmware, including input automation. `agentskills/agentskills` is the Agent Skills format: a directory whose `SKILL.md` has a name and a description. `brunofbloq/embedded-agent-skills` separates architecture, implementation, and verification for MCU and embedded Linux work, and it monitors its own upstreams. None of them knows Zlyme's hardware, recovery, or license rules. Their code is not imported.

## Before an upgrade

These are questions for the first authorized upgrade. They are not a new build system.

`build.sh` selects Buildroot by the tag name `2026.08` and `git describe --tags --exact-match`. A checkout that already has that name is not checked for local edits, and the container mounts it writable. A hosted Build uses the digest in `scripts/ci/build-container.digest`. A local `build.sh` image is identified by the Dockerfile checksum label. Unpinned apt packages in that Dockerfile can resolve differently. `docs/DEVELOPMENT.md` already says most packages have no `.hash` file and that two builds on different dates are not byte-identical roots. An upgrade updates the relevant hash and provenance, not only the version string.

Keep these identities separate: pinned source selection, source-hash verification, the configured dependency set, build-environment identity, artifact provenance, and bit-for-bit reproducibility. The local experimental build stays available and stays distinguishable from a published release.

`assert_no_raw_device_writes` is a source grep that can refuse to start. `--privileged` is the container's device capability. `build.sh --loops` detaches a loop whose backing path is under the output tree, under `/zlyme/output`, or matches `*/zlyme-*.img`. The compiler cache is not redesigned here. `docs/DEVELOPMENT.md` already says the 8GiB limit is not a measured optimum.

`commit_update` is not crash-safe. The open item is in `docs/MAINTENANCE.md`. That is interruption safety, not a finding that an orderly OTA fails. A runtime, kernel, or boot change still needs the hardware acceptance its risk requires. `docs/UPSTREAMS.md` owns that gate.

## Correction, 2026-11-30

An earlier note in this file said an OTA hardware test does not rely on `commit_update` until a crash-safe replacement exists, and the roadmap treated that replacement as the gate before any Phase 20 OTA. That gate is withdrawn.

`board/my355/board.mk` sets `CONFIG_INITRAMFS_SOURCE` and makes the kernel build stamp depend on the initramfs install stamp. `zlyme-update` copies `Image.gz` to the boot FAT before it reboots. If that replacement is intact and the new kernel boots, the first OTA runs the initramfs embedded in the new kernel, not the initramfs that was already installed. This is source and local-artifact evidence. It is not a hardware observation. The packaged `Image` from the 2026-10-28 kernel build contains `usr/initramfs_inc_data`, and that payload contains the current `init`. `Image.gz` is gzip of that `Image`. A changed initramfs source is covered by `scripts/tests/test_initramfs_refresh.sh` at the make-edge level. This pass did not rebuild the kernel, so it did not measure a new `Image.gz` hash.

The power-loss risk remains. BusyBox `cp -f` unlinks the only `/boot/zlyme` before writing. The boot FAT is 1300 MiB, and a second full root does not fit beside the old one. A torn FAT write can also lose the kernel U-Boot has to load. A fallback that loop-mounts the already staged squashfs on storage is a candidate for a later initramfs. It is not authorized here. It would not repair a kernel file that did not boot.

Published `zlyme44.5` is `803664a98875b0c128f16726b8d117e2b1b41e25`, tag `zlyme-44857224770`. The latest installed diagnostic source is `9d0fc4e3f12d52d3b1f56fd3e0a75fc8d6a0e6ea`. Those are not the same image. The updater, initramfs, boot-write helper, hooks, board kernel integration, and Settings release selection are the same blobs in both trees and in current main. `make-update-tar.sh` differs from 44.5 only by replacing a slash in the archive filename. The member list is unchanged. No user-data migration is required beyond the hook `post-update.sh` already ships. `pre-update.sh` stays empty. Neither hook failure stops the update.

Host matrix, still not a power-loss or Flip test:

- Orderly full-tar staging, kernel replacement, staged-root retention, then the initramfs commit and cleanup.
- User data kept. The established post-update removals still run.
- U-Boot members staged and not written.
- Invalid archive rejected with the live root unchanged.
- A root copy that fails after unlink, classified separately from a kernel copy that fails.
- A crash left as residual files, without the updater's cleanup, classified separately from a command that returns an error.

## Target, 2026-11-30

A later decision the same day. Phase 20 targets `zlyme44.6`, a point release in the zlyme44 family. `zlyme45` is reserved for after Phase 21. Phase 21 is not defined. The earlier notes in this file that name `zlyme45` record the plan at that time. `ZLYME_VERSION` stays `zlyme44.5` until the Phase 20 source freeze. The normal update from published `zlyme44.5` to `zlyme44.6` is required. An orderly result leaves a power loss during a FAT or root write as an open risk. Phase 20 is not complete.

`zlyme44.6` uses the existing point-release delta policy in `docs/MAINTENANCE.md`. The candidate bases from the published history `zlyme44`, `zlyme44.2`, `zlyme44.3`, `zlyme44.4`, and `zlyme44.5` are `zlyme44`, `zlyme44.3`, `zlyme44.4`, and `zlyme44.5`. A delta is published only when its manifest verifies, the round trip matches that base root, and the package stays under the size threshold. The full OTA stays available. The displayed version string does not select a delta.

`scripts/tests/test_ota_compat.sh` is a local host integration test. The validation `source` job does not run it. It feeds the current packer output to the published 44.5 updater and runs `commit_update` extracted from the current initramfs. The production init has no host-only branch. File bytes classify a failed root copy. The production log is not that classification. `scripts/tests/test_zlyme_release.py` checks the point-release base set and hash selection with synthetic fixtures.

## Handy, 2026-11-30

`package/emulators/libretro-handy/libretro-handy.mk` moves from `65d6b865544cd441ef2bd18cde7bd834c23d0e48` to `bc55d462f0b2d6b073ea93dc552ebd73cec60fd1`. The compare is six commits ahead and zero behind. ROCKNIX `next` and Batocera `master` both carry that pin. The recipe still builds `platform="$(LIBRETRO_PLATFORM)"`, which is `unix arm64`. It does not import `platform=emuelec`.

Five of the six commits change the Wii U Makefile, the tvOS minimum version, or CI. The core change is in `libretro/libretro.cpp`: `need_fullpath` becomes false and `valid_extensions` becomes `lnx|lyx|o`. `block_extract` stays 0. `retro_set_environment` already requested a content override for those extensions and already loaded from `RETRO_ENVIRONMENT_GET_GAME_INFO_EXT` when the frontend supplied bytes. The fallback still requires a path. Cart type is the `LYNX` or `BS93` magic, or the raw size. `.lyx` is an extension, not a new parser. `.zip` and `.7z` stay a frontend extract. `.bll` is in the NextUI scanner and the user guide, and it is not a core extension. That split predates this pin.

The source archive hash is `65ad333df22aab7f3c8156c21ffd0b8da1ef09c7a7f1775df964b89986aa7324`. The `lynx/license.txt` hash is `c75a7fed8afe9d6a5a70a48c0b52bf37207e8dee49dfa664b0b73819248db671`. Buildroot checked both. The license field stays Zlib. The local package rebuild installed `handy_libretro.so` as an AArch64 shared object. Its needed libraries are `libstdc++`, `libm`, `libgcc_s`, `libc`, and the AArch64 loader. No Lynx ROM or `lynxboot.img` was on this machine, so there is no host content run. The Makefile prints `fatal: not a git repository` while setting its version and then uses `GIT_VERSION`. That is not a compile failure.

The Phase 20F campaign still has to launch a known Lynx ROM from NextUI and check display, controls, and audio. It checks an ordinary `.lnx`, a `.lyx` only when a valid fixture exists, and EEPROM persistence when the cart uses it. The BIOS name remains `lynxboot.img`. This record does not require a ROM to be redistributed. It is not hardware acceptance.

## Low-risk queue, 2026-11-30

20C does not stay open for another small core. These are the dispositions. Pins below that were not read again this pass stay at the earlier comparison, and reviewed-through stays unknown.

| Candidate | Disposition |
| --- | --- |
| Handy `bc55d462` | Implement in this source batch. Not hardware acceptance. |
| PPSSPP v1.20.4, ProSystem, PokeMini, FreeIntv | Already in source. Not hardware acceptance. |
| Flycast and dosbox-pure | Keep. The earlier comparison already matched the selected upstream. Not re-fetched here. |
| Stella, vecx, beetle-ngp, Gambatte, Nestopia, PCSX ReARMed, Yabasanshiro, and the other small cores | Defer. No short reviewed interval with a concrete runtime benefit was established. A later review can reopen one of them. 20C does not sweep them. |
| Kernel, U-Boot, graphics, NextUI, Wine, Box, and audio | Not 20C. The matrix below is the 20D decision, and none of it is implemented here. |

## Phase 20D decision, 2026-11-30

20D has not started. Upstream tips in the table above were read on 2026-11-29 and were not fetched again. Current pins were read from this tree. A recommendation to keep a version is the decision. It is not a claim that a newer upstream was compared today. Current record, 2026-12-02: the dated sections from 2026-12-01 are the pins. This table is the morning record.

| Candidate | Current pin | Recorded upstream or reference | Benefit and risk | Recommendation |
| --- | --- | --- | --- | --- |
| Linux and 15 board patches | `7.2.10` in `configs/zlyme_my355_defconfig`. Patches under `board/my355/linux/patches`. | The plan already records Linux 7.2.15 as end of life on 2026-11-04. No maintained series was selected. ROCKNIX notes named 7.2.11, CMA, and OPP changes and were not opened against the tip. | Boot, power, display, and input. The kernel embeds the initramfs, so a kernel change rebuilds the image. Hardware: boot, controls, display, suspend, audio, and Bluetooth. | Preferred next integration. Review the 15 patches and keep `7.2.10` until a maintained series is chosen. Do not bump it in the Handy change. |
| U-Boot, RKBin, FlipBase | U-Boot `2026.01`, patches 001–007. Installer `e09d37bb0f03c34e564d61bd02164f332d8515a8`. No separate RKBin recipe. | FlipBase `main` `5667a0c176eb3533f0dcee2ff09967866e72029f` was observed on 2026-11-29. The installer pin is not that cursor. | A bootloader change is not repaired by an OTA. Recovery stays the known-good card, the stock installer, and MASKROM. | Defer the version move with the kernel review. Do not change the installer pin on the strength of the observed tip. |
| Mesa, Panfrost/PanVK, libmali, SDL | Mesa `26.1.8` with Panfrost and PanVK. libmali `4233031d818e97a19e8a9cdbbd5c15795ededd93`. SDL `2.32.10` and the three KMSDRM patches in `board/my355/patches/sdl2`. | Buildroot `2026.08` owns the Mesa, SDL, PipeWire, and BlueZ versions. Those upstreams were not re-fetched. | Display and GLES. The three SDL patches are Flip-specific and have to be rebased before an SDL move. A Mesa move rebuilds graphics and needs a device display test. | Keep. Revisit only after the kernel display path is reviewed. |
| NextUI | `3aff9c42777bf69ff476601b7011b05f753ba8cd` | LoveRetro `main` `b6ec1343c0a2636ddaf2502fde52cff237c67377` was observed on 2026-11-29. The Zlyme branch was not diffed against it here. | The maintained frontend. A bad merge breaks ROM launch for every system. | Defer until a reviewed fork diff exists. Not the next integration. |
| Remaining emulators | The cores named in the queue above. | Reference pins for the deferred cores were not re-read. | A wide or unreviewed interval is the risk. Maintenance reduction is small until a patch or a real defect is named. | Defer. Do not open another 20C-sized batch as 20D. |
| Wine, Box64, Box86, PortMaster | Wine `11.6`. Box64 `2f130fab1d6e1a4ee8a71dc60cfdfcc839ad192a`. Box86 `bb716a2a6576cc06da811bf55e31e2f6f03b7596`. PortMaster `2026.06.23-0015`. | An earlier pass recorded Kron4ek Wine 11.23 and a PortMaster alpha. Neither was compared to a reference recipe, and neither was downloaded again. | ARMHF is a side sysroot. Phase 18C's Wine results stay as recorded. A bump does not explain the unresolved probe freeze. | Keep. The alpha PortMaster tag does not move the pin. |
| PipeWire, WirePlumber, BlueZ | PipeWire `1.6.6`, WirePlumber `0.5.14`, BlueZ `5.86`, from Buildroot `2026.08`. | No newer reference adoption was fetched. | Audio and controllers. No recorded defect names one of these versions as the cause. A bump needs a device audio and Bluetooth test. | Keep. |

## Systems, 2026-11-30

The user guide, `rom-dirs.txt`, and `paks/Emus/` name the same 54 systems. Each has `launch.sh`. `emu-paks.txt` and `emu-defaults.txt` have 53 entries. FLASH is the intentional omission: `FLASH.pak` starts Ruffle Handheld, and that launcher does not select a core id. The native PICO-8 executable stays user-supplied. `usr/bin/pico8` is the wrapper that looks for `Bios/PICO/pico8_64`. Ports runs the ROM script. The catalog id is `port`, and there is no `port` executable. Moonlight stays under Tools. The product defconfig selects the package behind every shipped launcher. The local target root contains those binaries. That is a configured install, not hardware acceptance.

PC Engine and Virtual Boy launch `pce_fast` and `vb`. The catalog names `mednafen_pce_fast` and `mednafen_vb`. Each recipe installs both filenames. Game Gear, Master System, and Mega Drive alternate between Genesis Plus GX and PicoDrive. Both PICO-8 folders alternate between the user binary and fake-08. `ra-run` applies `ZLYME_EMU_CORE`.

`.bll` is the one format mismatch. The guide and `rom-exts.txt` list it for Atari Lynx. Handy advertises `lnx|lyx|o` and has no BLL parser. RetroArch v1.22.2 uses that list to choose a file inside a zip or 7z, so an archived `.bll` is not the selected member. A loose `.bll` is still passed through, and Handy then tries the bytes as a raw image. The smallest correction is to leave the extension in place. Adding `bll` to the core would change archive selection without adding a loader, and dropping it would remove a documented extension. Neither change is made here. A Lynx launch remains a Phase 20F device check.

## Linux patches, 2026-11-30

This is the Phase 20D entry. Linux stays `7.2.10`. These 15 patches were read and not edited. The classes below follow the 2026-11-04 preflight where it already compared 7.2.10 and 7.2.15. This pass did not fetch another kernel tree. Nothing here is marked upstreamed or obsolete. A row called unverified is the preflight's open investigation, not a reason to drop the patch.

| Patch | What it changes | Class |
| --- | --- | --- |
| `0005` RTL8733BU Bluetooth IDs | The Flip combo chip's Bluetooth firmware ID. The preflight found no `8733` string in 7.2.10 or 7.2.15. | Flip-specific hardware requirement |
| `0001` 1992 MHz OPP | RK356x CPU turbo operating point at 1.150 V. The voltage is not reopened here. | Flip-specific hardware requirement |
| `0002` battery and charger names | Renames the RK817 supplies to `battery` and `charger`. Zlyme reads those paths. The patch subject names EmulationStation. | Flip-specific hardware requirement |
| `0003` NVRAM state of charge | Corrects the RK817 percentage bound from 10000 to 100000. Both compared tags still had the old bound. | Flip-specific hardware requirement |
| `0007` SYS_CAN_SD | Clears the off-state drain bit. The string was absent from both compared tags. | Flip-specific hardware requirement |
| `0008` Mali power model | Adds reset and power-model properties on the existing GPU node. It does not create that node. Keep it separate from Panfrost. | Unverified |
| `0021` UART1 dma-names | Adds `tx` and `rx` on RK356x UART1. The 7.2.15 diff was not repeated. | Unverified |
| `0030` ON/OFF source log | Logs RK817 power-on and power-off sources. No log consumer was checked, so it is not obsolete. | Unverified |
| `0666` CMA | Adds a 256 MiB `linux,cma` node. The composed size against `CONFIG_CMA_SIZE_MBYTES` was not measured. | Unverified |
| `1001` idle states | Adds RK356x CPU idle states. The 7.2.15 diff was not repeated. | Unverified |
| `1010` DFI suspend | Restores the DDR monitor after deep sleep. Treat it as required until that diff is repeated. | Flip-specific hardware requirement |
| `1011a` PM bindings | Documents the RK3568 suspend firmware binding. The pair stays together. | Flip-specific hardware requirement |
| `1011b` PM config | Programs that suspend mode through firmware. | Flip-specific hardware requirement |
| `1013` VOP2 BCSH | Applies brightness, contrast, saturation, and hue. The display path uses it. The 7.2.15 diff was not repeated. | Unverified |
| `9901` async suspend | Sets `pm_async_enabled` to 0. Architecture treats that as the current Flip mem-suspend path. Both compared tags still default to 1. | Flip-specific hardware requirement |

## Phase 20D, 2026-11-30

The maintainer expanded 20D after the decision table above. That table stays as the morning record. This section is the correction. 20D is a complete, evidence-based stable-version refresh of the software the product defconfig, the Zlyme recipes, and the Buildroot metadata already select. It does not add a system, an alternate core, or an emulator. `ZLYME_VERSION` stays `zlyme44.5`. 20E remains maintenance reduction and OTA compatibility. 20F remains the source freeze at `zlyme44.6`, the clean candidate, and the authorized hardware campaign. 20G remains release acceptance and publication.

Facts rechecked the same evening, not taken from the morning table:

- The Buildroot downloads index lists `2026.08.2`, released 2026-11-16, and release candidates through `2026.11-rc3`. `2026.08.2` is the latest stable maintenance release of the series Zlyme pins. `2026.11-rc3` is not a stable target. The local checkout stays the `2026.08` tag. Adopting `2026.08.2` replaces that checkout and rebuilds the toolchain and the packages the maintenance release changes. That is a separate integration. It was not started. Whether Batocera or KNULLI already pins `2026.08.2` was not read.
- kernel.org `releases.json` lists Linux `7.3.7` as stable, published 2026-11-30, and `7.2.15` as end of life. Maintained longterm series include `6.18.66`. ROCKNIX `next` `e1ccfe503e722df800d8d5cc47280d4f9916739b` sets Linux `7.3.5` for `RK3566` in `projects/ROCKNIX/packages/linux/package.mk`. That is a maintained development branch, not a published image. `7.3.5` is the candidate because that recipe already uses it on this SoC. `7.3.7` is newer and is not in the recipe that was read. `7.2.15` is not the target. `6.18.66` is the longterm series, and that ROCKNIX file uses `6.18.54` for RK3399, not for RK3566. The 15 board patches were not diffed against `7.3.5`. None is dropped. The classes in the table above stay historical.
- U-Boot tags on GitHub include `v2026.10` and no later final tag. The current pin remains `2026.01`. No reference recipe was read, and no patch was rebased. An OTA does not install U-Boot. This is not an implementation. FlipBase `main` is still `5667a0c176eb3533f0dcee2ff09967866e72029f`. The installer pin is still `e09d37bb0f03c34e564d61bd02164f332d8515a8`.
- LoveRetro NextUI `main` is still `b6ec1343c0a2636ddaf2502fde52cff237c67377`. The Zlyme pin `3aff9c42777bf69ff476601b7011b05f753ba8cd` was not diffed against it. KNULLI `knulli-main` is still `57afa662009641d181f57241bcc480119b131530`. Batocera `master` moved to `02a58f1982d0f460863907fdd9fcdc96fa16bbd3`. That revision is a development branch, not a release image.

Correction, 2026-12-01: Linux `7.3.7` is the selected kernel. The `7.3.5` sentence above records the ROCKNIX recipe that was read. It does not select the kernel. Buildroot `2026.08.2` and U-Boot `2026.10` are also in source. The "not started", "pin remains 2026.01", and "do not delete either tree" sentences above are the 2026-11-30 reading.

### Already at the stable tag that was read

These pins match a published stable tag. They are not bumped.

| Package | Pin | Tag checked |
| --- | --- | --- |
| RetroArch | `v1.22.2` | `v1.22.2`, published 2025-11-20 |
| PPSSPP | `v1.20.4` | `v1.20.4`, published 2026-05-16. Batocera carries the same tag. |
| Flycast | `5aa091fde632fb332c8d8c34e280d62dc951954c` | Identical to `v2.7`, published 2026-08-19. Batocera carries `v2.7`. |
| Box64 | `2f130fab1d6e1a4ee8a71dc60cfdfcc839ad192a` | Identical to `v0.4.4`, published 2026-08-02 |
| GZDoom | `g4.14.2` | `g4.14.2`, published 2025-05-03 |
| liblcf | `0.8.1` | `0.8.1`, published 2025-04-07 |

Box86 `bb716a2a6576cc06da811bf55e31e2f6f03b7596` is dated 2026-10-20. The latest tag `v0.3.8` is 2024-12-06, so the pin is newer than that tag. No newer reference commit was read. It stays.

### First integration

Amiberry moves from `v7.1.0` to `v8.5.0`, published 2026-10-27. Batocera `master` `02a58f1982d0f460863907fdd9fcdc96fa16bbd3` carries that tag. The release is CMake and SDL3. SDL3 `3.4.12` and libcurl are already selected. The recipe selects `sdl3_image`, the header-only JSON package, and the libraries the Linux `find_package` list requires. OpenGL, Vulkan, the SDL bundle, FFmpeg, WebP, genlock, and GPIO are off, so the Flip stays on the existing KMSDRM path and does not gain a second SDL. The launch script still ends with `exec amiberry "$ROM"`. An `.lha` launch runs `amiberry --download-whdboot` into `$HOME/.local/share/amiberry/WHDBoot` until that command exits 0. WHDLoad alone does not count, because the command writes it before the Kickstart RTBs. Disk images do not take this path. That download was not executed. The install replaces `whdboot` and `data` instead of merging them, so a previous v7 tree cannot leave WHDLoad, JST, or the skick RTBs in the image. Those files are not redistributable. `v8` still seeds `/usr/share/amiberry`. Plugins are installed under `/usr/lib/amiberry`, and the KryoFlux non-commercial licence file is installed beside `libcapsimage.so`. Batocera's fullscreen, path, and header patches are not imported. `./build.sh --config zlyme_my355_defconfig amiberry` finished on 2026-11-30. The installed file is a 36 MiB AArch64 PIE. It needs `libSDL3.so.0` and `libSDL3_image.so.0`, and it does not need SDL2. `libcapsimage.so`, `libfloppybridge.so`, and the KryoFlux licence were installed. The files under `output/images` were not rewritten. That build is not a disk launch and not hardware acceptance. Rollback is to restore `v7.1.0` if the package does not configure, does not install, or the later device check has no picture, no controls, or no audio.

Correction, 2026-11-30: an ordinary game launch, including `.lha`, does not run `--download-whdboot` and does not use a marker file. Tools, Amiga WHDBoot asks with A and B, then runs that upstream command. The directory is the `whdboot_path` printed by `--dump-paths`, which is `$HOME/.local/share/amiberry/WHDBoot` unless `amiberry.conf` overrides it. `XDG_DATA_HOME` stays unset. WHDLoad plus the v8.5.0 RTB set is the ready check. A failed or partial download is shown and leaves files already present. The install also replaces `controllers` and `roms`, still only under `usr/share/amiberry` and `usr/lib/amiberry`. ImGuiFileDialog is MIT and is compiled. FloppyBridge is MPL-2.0 or GPL-2.0-or-later and is compiled. CAPSImage stays the KryoFlux non-commercial licence and is not called GPL-compatible.

### Buildroot 2026.08.2 preflight, 2026-11-30

`2026.08.2`, published 2026-11-16, is the newest stable maintenance release. `2026.11-rc3` is not eligible. The checkout stays at `2026.08`. The decision is to migrate, and this task does not build it.

glibc moves from `2.44-36-g2d5421ffca8893534d5e02ad38c28acd8e778fa3` to `2.44-57-g34106fee698c83eb0af71d4d0381e66b399be746`. GCC stays `15.3.0` and `package/gcc/gcc.mk` is unchanged. my355 still takes headers from its kernel. `BR2_KERNEL_HEADERS_7_1` remains, and its default stays `7.1.13`. The older header series move. That does not move the `7.2.10` kernel pin.

Mesa stays `26.1.8`. Its recipe change groups host OpenCL dependencies and sets host RTTI. SDL2 stays `2.32.10` and its archive hash is unchanged, so the three KMSDRM patches apply to the same source. SDL3 stays `3.4.12`. The recipe change adds X11 options, and this defconfig does not select X11. PipeWire stays `1.6.6`. WirePlumber stays `0.5.14`. BlueZ stays `5.86`. SDL3_image moves from `3.1.1` to `3.4.6`. libcurl moves from `8.22.0` to `8.23.0`, zlib from `1.3.2` to `1.4`, libpng from `1.6.58` to `1.6.59`, libpcap from `1.10.6` to `1.10.7`, expat from `2.8.4` to `2.10.0`, and OpenSSL from `3.6.4` to `3.6.5`. libmpeg2 stays `0.5.1` and adds `-std=gnu89`. mpg123 stays `1.33.7` and changes an ARM condition that does not apply to aarch64.

The current output cannot take this toolchain. Use a new output directory. Keep `output`, `output-armhf`, `dl`, `.ccache`, and `.ccache-armhf`. The old ARMHF export is not the new sysroot. `/home` has 47G free. `output` is 79G and `output-armhf` is 34G, so a second full tree does not fit beside them. Do not delete either tree to make room.

Correction, 2026-12-01: those trees were removed. They are not preserved, and a rollback cannot reuse them. `BUILDROOT_VERSION` is `2026.08.2`. Restoring `2026.08` means setting that variable back and building clean `output` and `output-armhf` trees. Checking the old tag out by itself does not stay, because `build.sh` checks out `BUILDROOT_VERSION`.

The local product build from source `395fcd35231e9e03a3eb82a72466f62a3e24b7f7` finished on 2026-12-01. The OTA is `zlyme-my355-20261201-archive-pre-phase-19-docs-117-g395fcd35231e.tar`, SHA-256 `1756e0f7d8569664056d0bd9e6e74309e4a7f4614f8a15ed83dbcaabf59afb42`. `rootfs.squashfs` is SHA-256 `e12449d5e906ca4257845cc9a82be0b9a8b2bb36da81f0925b8372bc063b999e`. SDL2 `2.32.10` took the three KMSDRM patches. GCC is 15.3.0 and glibc is `2.44-57-g34106fee698c83eb0af71d4d0381e66b399be746`. That image is not installed. A later source commit does not by itself require another full image.

Batocera `master` `02a58f1982d0f460863907fdd9fcdc96fa16bbd3` points its Buildroot submodule at `50c810b99e562c14cf08567de734d37098a7f1e2` on the Batocera fork, dated 2026-11-22. That is not the `2026.08.2` tag and not a released device image. KNULLI's submodule file was not present at `57afa662009641d181f57241bcc480119b131530`.

Linux, U-Boot, NextUI, the graphics and audio versions this release does not move, the emulator cores, Dolphin, ScummVM, Hypseus, Wine, Box, PortMaster, libmali, and the drivers remain open. An old pin is not accepted just because this preflight did not reach it.

### Amiga backend, 2026-12-01

The current Amiga backend is the official Amiberry v8.5.0 libretro core. `libretro/Makefile` at that tag builds `amiberry_libretro.so` with `platform=unix` and `ARCH=aarch64`. The recipe points `libretro/deps/nlohmann` at the staged json-for-modern-cpp headers before `make`, so the Makefile does not download a header. The core option `amiberry_internal_vsync` stays at its upstream default, `disabled`. RetroArch paces frames. Kickstarts are user files in `Bios/AMIGA/`. The libretro build seeds missing boot files from `/usr/share/amiberry/whdboot` into `Saves/AMIGA/Amiberry/WHDBoot/`. RetroArch's default save sort puts the core's save directory there. Existing files stay. The user's WHDLoad, JST, and other Kickstart RTB files go in that directory. The firmware does not include them. An `.ipf` disk needs the user's `capsimg.so` in `Bios/AMIGA/`. An existing Amiberry directory on the card stays where it is. The earlier paragraphs in this plan record the standalone investigation. They are not the current decision.

### Unfinished, and not a decision to keep the old pin

The comparison stopped before a target was chosen. Reviewed-through does not advance.

- Linux `7.3.7` is the kernel pin. It is the official stable release published 2026-11-30, tag `v7.3.7`, peeled commit `c75c928bb4af01748aa107d9fb254e7ac79c49a9`, tarball SHA-256 `c4cbb90c12f90d59e49320b9ab0b5e7b7de0c15dd56ede5bc0c81ba16b30e59d`. The host build is not a product image and not Flip acceptance. ROCKNIX's RK3566 reference remains `7.3.5` and did not gate the selection.
- Buildroot `2026.08.2` is checked out. The local image above is the compilation record. BlueZ upstream `5.88` was published 2026-11-05 and is not a hand bump while the maintenance release owns the package.
- Hypseus is `v2.11.5`. Batocera carries `v3.0.2`. The recipe delta was not read.
- ScummVM is `v2.9.1`. Batocera carries `v2026.4.0`. The recipe delta was not read.
- Dolphin is `805307f432dba079caf7339122a07de5b90c4b47`, dated 2025-04-25. Batocera carries `32a2b828e20612807531592002da4e7296fd2207` and calls it `2609.293`. That is not a stable tag. The interval was not reviewed.
- Batocera `master` `02a58f1982d0f460863907fdd9fcdc96fa16bbd3` carries the same pin for dosbox-pure `0.9.9`, FreeIntv, gpSP, Handy, MAME 2003-Plus, mupen64plus-next, PokeMini, and ProSystem. It carries a different commit for Atari800, beetle-ngp, beetle-pce-fast, beetle-supergrafx, beetle-vb, beetle-wswan, blueMSX, fake-08, FBNeo, Gambatte, Genesis Plus GX, Hatari, NeoCD, Nestopia, O2EM, Opera, PCSX ReARMed, PicoDrive, Stella, TIC-80, vecx, and Yabause. Gearcoleco there is tag `1.7.0`. EasyRPG there is `0.8.1.1`, which is also the latest Player tag read from upstream. Those intervals were not diffed, so none of them is selected. Supafaust and a5200 were not in that libretro directory. Ruffle on Batocera is a nightly, and a nightly is not a stable target.
- NextUI against LoveRetro `main`, Wine `11.6`, PortMaster `2026.06.23-0015`, libmali, the out-of-tree Wi-Fi driver, and the ARMHF sysroot were not compared with a newer reference commit in this pass.
- U-Boot `2026.10` is in source. The comparison is the section below. It is not boot acceptance.

Correction, 2026-12-02: the emulator rows in that list are decided in the inventory section below. Hypseus, ScummVM, EasyRPG, Gearcoleco, and Ruffle Handheld moved. Dolphin stayed. The sentences above remain the record of what this preflight had not read.

### U-Boot 2026.10, 2026-12-01

Tag `v2026.10` is annotated object `a58e2b7af42c179ace2c6210de0a219fa3f3cf3c`, message "Prepare v2026.10", and peels to `5508406582f6f7120dce0c4b3059819a41788db2`. No `v2027.01` final tag was selected. The seven patches apply with zero fuzz. `001`, `003`, `006`, and `007` were adapted to moved context. `003` also keys the zstd `CFLAGS_REMOVE` on the object path, which is what kbuild matches. Its `image_decomp` hunk clears `SCTLR.A`. The hunk header has to count every context line, or `patch` accepts the include and drops that clear. `002`, `004`, and `005` are unchanged. The SPL boot order stays `sdmmc0`. The idbloader offset stays 32 KiB and the FIT sector stays `0x4000`.

ROCKNIX `1f458414` builds U-Boot `v2026.01` with upstream TF-A `a881364e03b0c5b3a8c00f20ad6fbdda53a57031` (`ATF_PLATFORM=rk3568`) and rkbin `3e288fe814e059dd06833495f845cab04ac20a5c`, using `rk3568_ddr_1560MHz_v1.26.bin`. That TF-A rk3568 SIP handler implements `RK_SIP_SCMI_AGENT0` and returns unknown for every other call. Zlyme's DMC uses `ROCKCHIP_SIP_DRAM_FREQ` (`0x82000008`) and the suspend node uses `ROCKCHIP_SIP_SUSPEND_MODE` (`0x82000003`) with the stock mask. The vendor BL31 `rk3568_bl31_v1.44` is the firmware that implements those calls. It stays. The DDR table in the Flip DTS is 324–1056 MHz and the TPL is `rk3566_ddr_1056MHz_v1.23.bin`. The 1560 MHz binary was not substituted.

FlipBase `main` was reconfirmed as `5667a0c176eb3533f0dcee2ff09967866e72029f` at 2026-12-01T22:04:06Z. `a5c0a03` is an ancestor. The range is 90 commits. The U-Boot move in `3df7f95` and the zstd flag fix in `8a2c30a` were read. The charge command, the preloader installer, the updater, and the CPU-bin driver were not imported. The installer pin stays `e09d37bb0f03c34e564d61bd02164f332d8515a8`.

The official archive `u-boot-2026.10.tar.bz2` was fetched from `https://git.u-boot-project.org/u-boot/u-boot/-/releases/v2026.10/downloads/u-boot-2026.10.tar.bz2`. Its SHA-256 is `3f856da3cbbc93af51ff95fde18588a348b4a26723b01d9841e999d988481015`. Buildroot 2026.08.2 still assigns `https://ftp.denx.de/pub/u-boot`. `board/my355/board.mk` replaces that site only when the resolved version is 2026.10, after `boot/uboot/uboot.mk` has been read, and the archive name stays `u-boot-2026.10.tar.bz2`. An empty download cache and `./build.sh --config zlyme_my355_defconfig uboot-source` fetched that URL, followed the publisher redirect, and checked the hash above. The normal `dl/` cache was not used for that check. Host and target `uboot-tools` stay unselected at 2026.07, so their `ftp.denx.de` site was left as Buildroot ships it. A targeted `uboot` build on 2026-12-01 applied all seven patches. The generated banner is `U-Boot 2026.10`. `CONFIG_BOOTCOMMAND` stays `bootflow scan -lb`. The TPL bytes sit at offset `0x800` in `idbloader.img` and match `rk3566_ddr_1056MHz_v1.23.bin`. The six BL31 FIT images have the same SHA-256 as the 2026.01 FIT built earlier the same day. `genimage.cfg` still places `idbloader.img` at 32 KiB and `u-boot.itb` at 8 MiB. This host build is not boot acceptance. Binman reported an optional missing OP-TEE blob. Zlyme does not use OP-TEE.

### Linux 7.3.7, 2026-12-01

kernel.org at 2026-12-01T12:28:56Z listed stable 7.3.7, published 2026-11-30. The 7.3 series was not end of life. Tag `v7.3.7` is annotated object `e1447e1265ee1fd287d6caa579bc766627ff8123` and peels to `c75c928bb4af01748aa107d9fb254e7ac79c49a9`. `linux-7.3.7.tar.xz` SHA-256 is `c4cbb90c12f90d59e49320b9ab0b5e7b7de0c15dd56ede5bc0c81ba16b30e59d`. The local download matches. This pass compared the files the Zlyme patches touch. It is not a line-by-line review of every commit from 7.2.10 to 7.3.7.

The 15 retained patches and the CPU voltage candidate apply with Buildroot's zero-fuzz procedure. The SD resume retry was built once and then removed. Dispositions:

| Patch | Disposition |
| --- | --- |
| `0005` RTL8733BU | Adapted. `btrtl.c` is unchanged. The USB id moved from `btusb.c` to `btusb_main.c`. `0x0bda:0xb733` is still absent upstream. |
| `0001` 1992 MHz OPP | Retained. `rk3566.dtsi` has no 1992 MHz OPP. |
| `0001a` reduced high-frequency OPP voltages | Development candidate, not production policy. RK3566-only adaptation of sydarn `a3fee4fde64e`, carried by ROCKNIX `1598dcb6ed71`. 1.416 GHz is 0.900 V, 1.608 GHz is 0.975 V, and 1.800 GHz is 1.050 V. The 1992 MHz OPP stays 1.150 V. No other OPP, regulator limit, or latency changes. |
| `0002` RK817 supply names | Retained. |
| `0003` RK817 NVRAM SoC | Retained. The 7.3.7 charger change is the IRQ error path, not the NVRAM bound. |
| `0007` `SYS_CAN_SD` | Retained. The bit is still not cleared upstream. |
| `0008` Mali kbase properties | Retained. The bifrost compatible is already in `rk356x-base.dtsi`. The resets and power-model nodes are not. |
| `0009` SD resume retry | Deferred and removed. Jacob Cook's patch matches ROCKNIX `142df62157b2`. Upstream resume already power-cycles each SD host. The extra retry power-cycles the shared `vccio_sd` rail while the other slot can be resuming. The block queue is stopped before that resume. No Flip CID-resume failure is recorded, so the patch is not in this integration. |
| `0021` UART1 `dma-names` | Retained. UART1 still has no `dma-names`. |
| `0030` RK817 on/off source log | Retained. The 7.3.7 MFD change is the power-off mode, not this log. |
| `0666` 256 MiB CMA | Retained. The reserved-memory node is the default CMA region, 256 MiB. `CONFIG_CMA_SIZE_MBYTES=128` is the size used when that node is absent. The two values are not added together. ROCKNIX's later 0 MiB setting was not taken. |
| `1001` CPU idle states | Retained. |
| `1010` DFI suspend | Retained. The 7.3.7 DFI change is a sysfs print. |
| `1011a` and `1011b` RK3568 PM config | Retained. The binding and driver are still absent upstream. |
| `1013` VOP2 BCSH | Adapted. The register update is unchanged. `vop2_post_config` now takes the old and new CRTC state, and the bridge connector reset builds state with `atomic_create_state` before applying the TV defaults. |
| `9901` async suspend off | Retained. `kernel/power/main.c` is unchanged. |

The installed `linux-7.2.10` and `linux-7.3.7` configs differ in 70 symbols. An earlier olddefconfig, taken before the build resolved the initramfs source, was counted as 78. The installed pair is the one that was compiled. The device contracts stayed: direct DRM, Panfrost as a module, CMA 128 MiB in the config, DWC3 dual-role, the USB2 PHY, FunctionFS, Rockchip MMC, the PM config, and the embedded initramfs path. `CONFIG_PROC_SYSCTL` folded into `CONFIG_SYSCTL=y`. `CONFIG_BT_RFCOMM` follows `CONFIG_BT=m`. New Arm errata defaults and empty vendor menus were left on their upstream defaults. No new device driver was enabled. The generated initramfs compression stays gzip, which is what the 7.2.10 build already produced.

`package/drivers/rtl8733bu/008-linux-7.3-cfg80211-cookie.patch` keeps the pin `c46aa25`. Linux 7.3 passes the remain-on-channel and management-tx cookie by value after assigning it. The driver reports that cookie. It no longer writes a second one on 7.3. The 7.2 forwarders stay in `007`.

`board/my355/linux/sources/panel-generic-dsi.c` calls `drm_of_get_panel_orientation`. Linux 7.3 renamed `of_drm_get_panel_orientation` and moved the declaration to `drm/drm_of.h`. The function still reads the `rotation` property and fills the same orientation enum. The copied driver is built into the kernel. It is not one of the external module packages.

The AArch64 sysroot received the 7.3.7 headers because the linux-headers package follows the kernel. GCC and glibc were not rebuilt. That output is not a consistent userspace baseline. The next product image starts from a clean AArch64 output. ARMHF stays on `BR2_KERNEL_HEADERS_7_1`.

### Order

1. Buildroot `2026.08.2` is the pin. The local image from `395fcd35231e9e03a3eb82a72466f62a3e24b7f7` is the compilation record. The old output trees were removed.
2. Linux `7.3.7` is the pin. The host kernel and module build is recorded above. The next product image starts from a clean AArch64 output so the headers follow the kernel. It is not Flip acceptance.
3. U-Boot `2026.10` is the pin. The TPL and BL31 filenames are unchanged. The host build is not boot acceptance.
4. The three reduced high-frequency CPU voltages are a development candidate. The spare-card check uses undervolt Off. It is not production policy.
5. Graphics, audio, and input were compared on 2026-12-02. InputPlumber is v0.82.0. Audio and graphics stay on the Buildroot `2026.08.2` pins. The section below is the record.
6. Emulators and the frontend, one dependency boundary at a time. Amiga uses the Amiberry v8.5.0 libretro core. Hypseus, ScummVM, and Dolphin wait on the unfinished rows above. NextUI waits on a fork diff.

Update, 2026-12-02. The wait named in item 6 is closed by the inventory section below. Hypseus is v2.12.1, ScummVM is v2026.4.0, and Dolphin stays `805307f432dba079caf7339122a07de5b90c4b47`. NextUI still waits on a fork diff. That diff is the remaining Phase 20D frontend work and was not started.

Later the same day. Hypseus is v3.0.2 on SDL3, DSperate is v4.2.0, and GameCube and Wii launch the libretro core. The second-pass section is the inventory. NextUI still waits.

7. Maintenance reduction and the OTA gates stay 20E. 20F sets the version string and, after acceptance, finalizes the `zlyme44.6` changelog. `Unreleased` stays empty until that acceptance.

### CPU voltage candidate, 2026-12-01

The maintainer requested the ROCKNIX voltages from `1598dcb6ed71efcb3cbe52bed7e4aa5648e895f8`. The original patch is sydarn `a3fee4fde64eb3c1e6e4e215875a61d4e902696b`. Zlyme keeps the RK3566 hunk only.

Linux 7.3.7 `rk3566.dtsi` has one CPU OPP table and no `opp-supported-hw` entry. `cpufreq-dt` uses that table for every core. There is no runtime silicon-bin selection to implement, and none was added. The October 2024 upstream change raised 1.416, 1.608, and 1.800 GHz to the highest vendor-kernel typical voltage so the one table covers a worse bin. The candidate restores the earlier typical values: 0.900 V, 0.975 V, and 1.050 V. The maximum of each triple stays 1.150 V. The 1992 MHz OPP stays 1.150 V.

The Flip RK8600 `vdd_cpu` limits are 0.7125 V to 1.390 V, so the regulator can supply these requests. That range is not evidence the CPU is stable there. The stock Flip L3 table is 25 mV above the candidate at 1.416 GHz and 1.608 GHz, and equal at 1.800 GHz. The candidate is therefore below the stock worst-bin typical at two points. It is not claimed safe on every Flip.

Before a public release, one check on a backed-up spare card covers all three points, transitions, normal load, and suspend/resume, with the existing cpufreq controls and undervolt Off. L1, L2, and L3 replace the firmware table, so they do not exercise these three voltages. Instability reverts the patch. If that check is unavailable, the release keeps the upstream voltages. U-Boot source work does not wait on this check.

### Platform, graphics, audio, and input, 2026-12-02

Buildroot stays `2026.08.2`. No package below got a private copy of its Buildroot recipe. A newer upstream tag, and a ROCKNIX pin, were comparison evidence. ARMHF does not select InputPlumber, and none of these packages changed, so the ARMHF runtime stays as built.

| Component | Selected | Disposition |
| --- | --- | --- |
| InputPlumber | v0.82.0, commit `d951ef9df713a3ad3a88645a8c07b79ea5592274` | Selected. v0.81.0 was `ea60d873cca17edd1cb655ede26f557108135252`. v0.82.0 is 41 commits ahead of that pin and is the ROCKNIX pin. v0.85.0, commit `0f4b1995e9427463ac8af68ddcf316d07ca8a4dd`, is 108 commits ahead and was not selected. ROCKNIX pull request 3690 says `06c4da6cb0ba` restores 0.82.0 because in-game input failed on RK3566. Later ROCKNIX `2dae3042` enables autocenter and does not return to 0.85.0. The UART source, capability map, `xb360` target, external gamepad, D-Bus policy, BusyBox init, and rescan command stay. The capability-map schema bytes are unchanged. The recipe no longer depends on libiio. The product defconfig still selects it. The built binary needs `libudev.so.1`, `libgcc_s.so.1`, `libm.so.6`, and `libc.so.6`. It does not need libiio. Rust is Buildroot 1.97.1, and the existing host-clang dependency still supplies bindgen. |
| PipeWire | 1.6.6 | Defer. Upstream 1.6.12 exists. Buildroot master still carries 1.6.6. The graph stays one daemon, ALSA, `pipewire-pulse`, and WirePlumber. |
| WirePlumber | 0.5.14 | Defer. ROCKNIX uses 0.5.15. Upstream 0.5.19 was read. 0.5.16 had a regression fixed in 0.5.17. 0.5.18 stops `priority.session` from outranking the stored default, and `zlyme-policy.lua` depends on that ranking. Buildroot master still carries 0.5.14. No second sound server. |
| BlueZ | 5.86 | Defer. Buildroot master has 5.87. Its notes are GATT, BAP, BASS, and AVRCP tracking. Zlyme uses A2DP with HID and HOG, and does not request HSP or HFP. The headers package has to move with it. No named defect. |
| PulseAudio | 17.0, daemon off | Current. The client libraries stay. Buildroot master is 17.0. ARMHF builds the same client. |
| ALSA | lib 1.2.16.1, plugins 1.2.12, utils 1.2.16 | Current. Buildroot master has the same pins. |
| SBC, fdk-aac, speex | 2.1, 2.0.3, 1.2.1 | Current. Buildroot master has the same pins. BlueALSA is not selected. |
| Mesa | 26.1.8, Panfrost GLES, experimental PanVK | Current for this series. 26.1.8 is the latest 26.1 tag. Buildroot master has 26.2.8. That series waits for the next Buildroot release. PanVK stays experimental. Direct DRM/KMS stays. |
| libmali | `4233031d818e97a19e8a9cdbbd5c15795ededd93`, bifrost-g52 g29p1 | Current. The blob is the selected Mali backend. It was not replaced. |
| libdrm | 2.4.134 | Current. That is the latest tag, and Buildroot master matches it. |
| Vulkan headers and loader | 1.4.317 | Current. They stay with the Mesa pin. Buildroot master matches. |
| SDL2 | 2.32.10, three KMSDRM patches | Current. Buildroot master matches. The patches stay on this source. |
| SDL2_image, SDL2_ttf, SDL2_net | 2.8.12, 2.24.0, 2.2.0 | Current. Buildroot owns them. |
| SDL3 and SDL3_image | 3.4.12 and 3.4.6 | Defer. Upstream SDL 3.4.22 and Buildroot master 3.4.20 are later point releases. A private recipe would leave the selected Buildroot release. Revisit with the emulator that needs a named fix. Hypseus 3.0.2 needs SDL3_mixer. Buildroot 2026.08.2 does not package it, and Buildroot master's `package/sdl3_mixer/sdl3_mixer.mk` returned HTTP 404 on 2026-12-02. |
| Weston | 15.0.1, DRM kiosk | Defer the 16.0 series on Buildroot master. Weston stays the per-application kiosk. It is not an always-running compositor, and X11 stays off. |
| eudev, libevdev, libinput | 3.2.14, 1.13.5, 1.31.3 | Current for libevdev and libinput. eudev 3.2.15 is on Buildroot master and waits for that release. |
| wpa_supplicant | 2.12 | Current. Buildroot master matches. iwd is not selected. |
| RTL8733BU and RTL8723FU firmware | driver `c46aa25e237cb43f33390cf58eee5c69d9b32883`, local Bluetooth blobs | Current. `linux-firmware` is not selected. The driver pin is the 7.3 adaptation, not a newer tip. |

### Emulator and compatibility inventory, 2026-12-02

The product defconfig selects 36 `BR2_PACKAGE_LIBRETRO_*` packages and 16 other emulator or compatibility packages: RetroArch, Ruffle Handheld, PPSSPP, Flycast, Box64, PortMaster, its Theora, libxml2, and ROCKNIX compatibility packages, ScummVM, Hypseus Singe, OpenBOR, GZDoom, Wine, DSperate, and Dolphin. That is 52 packages. The ARMHF defconfig adds Box86, GL4ES, and OpenAL. The supported-system count stays 54. Those counts are different facts.

Batocera `master` `02a58f1982d0f460863907fdd9fcdc96fa16bbd3` is a development snapshot, not a released device image. It carries the same pin for dosbox-pure `0.9.9`, FreeIntv, gpSP, Handy, MAME 2003-Plus, mupen64plus-next, PokeMini, and ProSystem. ROCKNIX reviewed-through stays `1f458414f03e0ae6ce946c742f1580d1421c93b8`. SpruceOS was not the version authority for this pass. Default-branch distances below were read on 2026-12-02 with the GitHub compare API. A distance is not a selection.

The host check was `env -u ZLYME_OUTPUT ./build.sh --config zlyme_my355_defconfig hypseus-singe scummvm libretro-easyrpg libretro-gearcoleco ruffle-handheld` on the existing AArch64 output. That output still mixes kernel headers and the userspace toolchain. The next product image starts from a clean AArch64 output. The preserved OTA stays `output/images/zlyme-my355-20261201-archive-pre-phase-19-docs-117-g395fcd35231e.tar`, SHA-256 `1756e0f7d8569664056d0bd9e6e74309e4a7f4614f8a15ed83dbcaabf59afb42`. No ARMHF package changed, so the ARMHF tree was not rebuilt. The AArch64 kernel pin is not a reason to rebuild it.

Buildroot's `support/download/check-hash` accepted the archive line for each of the five, and the license line for Hypseus, ScummVM, EasyRPG, and Gearcoleco. The package build had already printed the same Ruffle OK. No new Buildroot package was downloaded for these five.

| Package | Pin | Disposition | Why |
| --- | --- | --- | --- |
| hypseus-singe | v2.12.1, annotated tag `08ef45c93a58f81ea2bd57fd6c8f043b8f1f45eb`, commit `4cfd20d834ee6cf42c1c347ffd2627d87aaf8e2f`. Archive SHA-256 `d4a1c5a7425c5957c15aaf3f78b1de4e45e4ba8f6208fbab3945b0d0b120d989`. `LICENSE` SHA-256 `c61f12da7cdad526bdcbed47a4c0a603e60dbbfdaf8b66933cd088e9132c303f` | Updated | v3.0.2 is rejected. It requires SDL3_mixer, and that library is absent as recorded in the platform table. v2.12.1 is the last SDL2 release, dated 2026-07-04. The recipe still links SDL2, SDL2_image, SDL2_mixer, SDL2_ttf, and libmpeg2. Patches `001` and `002` applied. The installed `hypseus` is AArch64 and needs those libraries. `DAPHNE.pak` still passes `-framefile`, `-fullscreen`, and `-gamepad`. |
| scummvm | v2026.4.0, annotated tag `3441393a24dbacefb831473eda728fc596bb86a3`, commit `7d2709da5136866589f7602f5f5a7b17de03420e`, dated 2026-10-10. Archive SHA-256 `e9615bad3794121be740aef7270fe3bec75e9b372fbaadaf8a07bb8fe2aa016a`. `COPYING` SHA-256 `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986` | Updated | The maintained configure script still accepts `--opengl-mode=gles`, `--enable-vkeybd`, and the existing engine flags. Configure found SDL 2.32.10. The installed binary is AArch64 and needs the same libraries as the v2.9.1 binary, including SDL2. `--fullscreen`, `--joystick`, `--auto-detect`, and `--savepath` remain in the launcher. |
| libretro-easyrpg | 0.8.1.1, annotated tag `409a0bff37f0049f93286ee2019d851301eb7506`, commit `78328fa29f465315291e161130e6682f69410370`, dated 2025-06-02. Git archive SHA-256 `2bd6f83413df3ddff26c8ffc7460bd44252d3e8648530987d8e8ae1c87092878`. `COPYING` SHA-256 `8ceb4b9ee5adedde47b31e975c1d90c73ad27b6b165a1dcd80c7c545eb65b903` | Updated | Latest Player tag. CMake still builds the libretro target. The installed `easyrpg_libretro.so` is AArch64, exports `retro_init` and `retro_load_game`, advertises `ldb\|zip\|lzh\|easyrpg`, and sets `need_fullpath`. The launcher still uses the ordinary `ra-run` path. |
| libretro-gearcoleco | 1.8.2, annotated tag object `1f5a140f3a5ae40b7ba64a56fecc8fd272b6fabc`, commit `cc4bea36410d185f97a706f78caf0a96b2d59095`, dated 2026-11-29. Archive SHA-256 `18a2bd230824e39b9cb094c4cfce894ae9925fd5080354b32821b6687a6090cf`. `LICENSE` SHA-256 `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986` | Updated | Latest stable tag. `platform=unix` still produces `gearcoleco_libretro.so`. The installed core is AArch64 and needs only the C and C++ runtime. It exports the libretro entry points. BIOS names still include `colecovision.rom` and `coleco.rom`, and also `os7.u2`. Advertised extensions moved from `col\|cv\|bin\|rom` to `col\|cv\|bin\|rom\|zip\|ddp\|dsk\|m3u`. The user guide already names `.col`, `.bin`, `.rom`, `.zip`, and `.7z`. `.ddp`, `.dsk`, `.m3u`, and `os7.u2` stay out of the guide until a device check. The release text names global key mappings. ColecoVision input is one Phase 20F launch, not a new gate. |
| ruffle-handheld | v6.0, published 2026-11-17, asset `rufflehandheld.zip`, 9643301 bytes. SHA-256 `58a737e715ff6df7868d8bf60282efaa900980c6d8c1044c03690b314918bd94` | Updated | v6.0 is the maintained handheld release. v5.x were prereleases, and a desktop nightly was not used. The zip's native binary is a stripped AArch64 executable and needs `libSDL2-2.0.so.0`. `0001-save-under-data-dir.patch` applied. Saves stay under `RUFFLE_DATA_DIR` when that variable is set. `setup.sh` and `core-install.sh` are removed. `FLASH.pak` still executes `runtime/entrypoint.sh`. |
| retroarch | v1.22.2 | Already current | That tag was the latest GitHub release on 2026-12-02. |
| ppsspp | v1.20.4, commit `fa50bb1976065c4f8b1b47af227d367fe9771555` | Already current | That tag was the latest GitHub release. The Phase 20C record stands. |
| flycast | `5aa091fde632fb332c8d8c34e280d62dc951954c`, tag v2.7 | Already current | The pin is the v2.7 commit, and v2.7 was the latest GitHub release. |
| gzdoom | g4.14.2 | Already current | That tag was the latest GitHub release. |
| libretro-handy | `bc55d462f0b2d6b073ea93dc552ebd73cec60fd1` | Already current | Identical to `master`. Phase 20C. |
| libretro-pokemini | `132111b76343559860532a1ccc094f93f1ed5650` | Already current | Identical to `master`. Phase 20C. |
| libretro-prosystem | `8a88014287c7a01cd568067e5a557d0a2b2a051f` | Already current | Identical to `master`. Phase 20C. |
| libretro-freeintv | `ef3e0fe322bec62a7f916c0bb0834c08c348d0b4` | Already current | `master` is one commit ahead, and that commit adds Switch 2 CI. The core this image builds is unchanged. Phase 20C. |
| box64 | `2f130fab1d6e1a4ee8a71dc60cfdfcc839ad192a` | Already current | That commit is tag v0.4.4, published 2026-08-02, and it was the newest release. `BOX32` stays off. |
| box86-armhf | `bb716a2a6576cc06da811bf55e31e2f6f03b7596` | Already current | That commit was still the `master` tip, dated 2026-10-20. Tag v0.3.8 is older. GL4ES ARMHF `2037865590d410bcd7b8d1f22b841472ed6d39ac` and OpenAL Soft 1.24.3 stay. The ARMHF tree was not rebuilt. |
| dolphin-emu | `805307f432dba079caf7339122a07de5b90c4b47`, recipe series 2503a | Retained for compatibility | Stable tag 2609b peels to `3a5b3743b18da3e8f04cbc44f20dc50fbd3a9ef3`, dated 2026-11-07. Annotated tag object `847cc451c687f759f788d12f02a82e0c49252038`. Its `GLInterface` directory has EGL, EGLAndroid, and EGLX11, and it has no EGL DRM source. The no-GUI DRM path is the local patch stack, including `1000-egldrm.patch`. Rebasing that stack onto 2609b is a separate frontend. Batocera `32a2b828e20612807531592002da4e7296fd2207` is a development commit. `master` was 2954 commits ahead. The pin stays. Qt, X11, and Wayland stay off. |
| dsperate | v3.4.0, `aabc4b065afaf582cbc43c16d579de431b808d57` | Retained for compatibility | v4.2.0 was published 2026-11-30. It adds WiiLink DNS and zip play that does not write the game to the card. The accepted touch-screen, firmware, save, and return-to-menu behavior stays on v3.4.0. `main` was 196 commits ahead. DraStic stays unused. |
| wine-amd64 | 11.6, `wine-11.6-amd64-wow64.tar.xz`, SHA-256 `045549657b513c2fb191734b0434c81000b36ba4d482d1688bf99f80a8ee07a5` | Retained for compatibility | Kron4ek 11.23, read on 2026-12-02, is a later development build. `proton-11.0-3` is a different build. 11.6 stays the vanilla amd64-wow64 archive. The Phase 18C non-ASCII path result is unchanged. The prefix stays `/storage/.config/nextui/my355/wine-prefix`. |
| portmaster | `2026.06.23-0015`, SHA-256 `772f2d56fc1abfbf79a3404ca78f240776c81c5a5b92786a0a748ae554339b7b` | Retained for compatibility | In a 100-release read, this was the newest body whose text says stable. Newer tags say beta or alpha in the text, including when GitHub leaves the prerelease flag unset. The GUI archive, the catalog, and port runtimes stay separate. Installed ports are not reinstalled. |
| portmaster-theora-compat | libtheora 1.1.1 | Retained for compatibility | `libtheoradec.so.1` stays for ports built against that SONAME. The PortMaster launcher not linking it is not a reason to remove it. |
| portmaster-xml2-compat | libxml2 2.13.9 | Retained for compatibility | `libxml2.so.2` stays. The system libxml2 SONAME stays `libxml2.so.16`. |
| portmaster-rocknix-compat | `691f24bceb72228f20d41ddb4a1e76ed76a1b0b8` | Retained for compatibility | The allowlisted ELF files stay. The archive's SDL2 objects stay excluded. The provenance record stays the license record. |
| libretro-mkxp-z | `650cb0888a07d0b5044e131160ddfa53feaf595b` | Retained for compatibility | This commit is the tip of `white-axe/mkxp-z` branch `libretro`. The official `mkxp-z/mkxp-z` tree, default branch `dev`, has no libretro build. The fork's `dev` branch has diverged. The WASI, Ruby, and Meson build stays. No prebuilt core was vendored. |
| libretro-amiberry | v8.5.0 | Retained for compatibility | Official libretro backend. `master` was 185 commits ahead and was not reopened. |
| libretro-dosbox-pure | 0.9.9, tag commit `6108e45e5f1c4ba7d66f32aa109027afa67d74a9` | Retained for compatibility | GitHub `main` says the project moved to `https://codeberg.org/schellingb/dosbox-pure` and has no common ancestor with this tag. The 1.0 tags are previews. The Codeberg releases API returned HTTP 404 on 2026-12-02. Batocera carries this pin. |
| libretro-yabasanshiro | `39535a6abcad5abf9f71c8b2a7975f005ee12ed6` | Deferred | Branch `yabasanshiro` is 26 commits ahead, tip `10f50efbbfed` on 2026-11-25. That interval enables an AArch64 SH2 dynarec for `platform=unix`, checks the BIOS through the frontend VFS, and changes sprite colour. The recipe's effective platform is `odroid-c4` because `unix` selected desktop GL. The BIOS and save path commits change the content contract. `master` has no useful compare: the pin diverges from it. The recipe's 11 `BR2_PACKAGE_FLIP_NEVER` branches stay for Phase 20E. |
| libretro-gpsp | `8d268a6bb2cd799f8f2791ebb544a7ef550cfc6f` | Deferred | `master` is 5 commits ahead: dynarec execution from VRAM, GBA I/O reads, and PSG status. Batocera `02a58f19` still carries this pin. There is no stable tag. |
| libretro-a5200 | `526404072821bb2021fab16f8c5dbbca300512c8` | Deferred | `master` is 14 commits ahead. The interval ports savestate to a new memstream API and changes RGB565 packing. |
| libretro-atari800 | `6a18cb23cc4a7cecabd9b16143d2d7332ae8d44b` | Deferred | `master` is 33 commits ahead and moves the bundled Atari800 core from 3.1.0 through 7.0.0, including savestate and VFS changes. |
| libretro-beetle-ngp | `139fe34c8dfc5585d6ee1793a7902bca79d544de` | Deferred | `master` is 4 commits ahead: CI, core-option categories, and 16 KiB Android pages. No RK3566 defect was named. |
| libretro-beetle-pce-fast | `cfbb0946f79de33bc615d0a079e1a92f1454c3e3` | Deferred | `master` is 84 commits ahead. The interval was not reviewed commit by commit, and there is no stable tag. |
| libretro-beetle-supafaust | `e25f66765938d33f9ad5850e8d6cd597e55b7299` | Deferred | `master` is 10 commits ahead. One commit changes `library_name`. The launcher contract was not rechecked on a device. |
| libretro-beetle-supergrafx | `a776133c34ae8da5daf7d9ccb43e3e292e2b07b0` | Deferred | `master` is 7 commits ahead. One commit reads CHD images through libretro-common, which changes the content contract. |
| libretro-beetle-vb | `8f837ebc077afdd6652efb2827fd8308a07113ca` | Deferred | `master` is 25 commits ahead, including VR support and savestate sanitizing. |
| libretro-beetle-wswan | `2aeb47d3a58bf0360c686f842d9bb5bd201306fe` | Deferred | `master` is 21 commits ahead. The interval changes savestate layout and adds WonderWitch flash persistence. |
| libretro-bluemsx | `572c91856a5288b7433c619af651e31f00f3ce7e` | Deferred | `master` is 110 commits ahead. No stable tag was selected. |
| libretro-fake08 | `0d26fd59103941e5f95e0ee665c6e0fb8c6b6f03` | Deferred | `master` is 120 commits ahead. No stable tag was selected. |
| libretro-fbneo | `ae41c16e10a1996e71ac7dd9a5484b725b8d1a51` | Deferred | `master` is 2957 commits ahead. No stable tag was selected. |
| libretro-gambatte | `4041d5a6c474d2d01b4cb1e81324b06b51d0147b` | Deferred | `master` is 90 commits ahead. No stable tag was selected. |
| libretro-genesisplusgx | `302fe82fccbe2e036c3e13891db6513982a497ac` | Deferred | `master` is 128 commits ahead. No stable tag was selected. |
| libretro-hatari | `a4c9eb0bb79e47a2870c12b04566c1f8d25e4bf3`, dated 2023-09-29 | Deferred | `main` and `main-old` have no common ancestor with this pin. `main` tip `97182f749090`, dated 2026-11-29, is a rewritten libretro history. The Nov 2026 input and FPU fixes were not cherry-picked. |
| libretro-mame2003-plus | `5da0428c7f9536577febfa092543c98d3b5767b4` | Deferred | `master` is 314 commits ahead. Batocera `02a58f19` carries this pin. |
| libretro-mupen64plus-next | `6752836de8b224febfd5708444755b77712ac939` | Deferred | Default branch `develop` is 8 commits ahead. That interval replaces the `mupen64plus-core` subrepo and bumps the core to 3.0. It also contains an EGL display-ownership fix that was not split out. Batocera carries this pin. |
| libretro-neocd | `5eca2c8fd567b5261251c65ecafa8cf5b179d1d2` | Deferred | `master` is 118 commits ahead. No stable tag was selected. |
| libretro-nestopia | `2cef539e0df9ae5c8e6adf830a37f5d122bf5f05` | Deferred | `master` is 142 commits ahead. No stable tag was selected. |
| libretro-o2em | `c039e83f2589cb9d21b9aa5dc211954234ab8c97` | Deferred | `master` is 52 commits ahead. No stable tag was selected. |
| libretro-opera | `35e16483be900ea8aa20e87d2710b677437f73ce` | Deferred | `master` is 112 commits ahead. No stable tag was selected. |
| libretro-pcsx | `9aefd427e47e1cdf94578e1913054bc14a44bab6` | Deferred | `master` is 1259 commits ahead. No stable tag was selected. |
| libretro-picodrive | `ad93670449a28825d4b2cebf2eeff72cf03377a9` | Deferred | `master` is 338 commits ahead. No stable tag was selected. |
| libretro-stella | `4557099e5d7a0c0b02424ea85d2a4b093911e048`, dated 2024-02-02 | Deferred | Tag 7.0, dated 2024-10-05, contains `src/os/libretro`. This pin has no ancestor relationship with `master` (3960 commits ahead, 2763 behind), so 7.0 is not a reviewed fast-forward. |
| libretro-tic80 | `765b092744162358246cb5cade712ba7bf32d679` | Deferred | Default branch `main` is 447 commits ahead. No stable tag was selected. |
| libretro-vecx | `56a99fa08a7601b304d752188ca573febf26faeb` | Deferred | `master` is 12 commits ahead. The interval replaces PSG audio and requests a hardware GL context when a game loads. |
| openbor | v7533 | Deferred | Newest tag on 2026-12-02. `master` is 495 commits ahead. The directory-override patch stays. |

Phase 20D7 is the NextUI fork diff against LoveRetro `main`, then the frontend integration that diff justifies. It was not started. The current NextUI pin stays `3aff9c42777bf69ff476601b7011b05f753ba8cd`.

Phase 20E, from this pass:

- `BR2_PACKAGE_LIBIIO` stays selected in `configs/zlyme_my355_defconfig`. InputPlumber v0.82.0 no longer links it. The XML, network, USB, serial, and iiod backends are already off. Remove libiio only after any other configured consumer is identified.
- `libretro-yabasanshiro.mk` has 11 `BR2_PACKAGE_FLIP_NEVER` branches. Remove those dead branches in a later cleanup that preserves `platform=odroid-c4` and the libraries that platform adds. Do that with the deferred 26-commit interval, or without it. This pass did not edit the recipe.
- The deferred core intervals above stay deferred until a stable revision or a named defect is reviewed. They are not a sweep.
- The existing 20E record still owns a superseded patch, wrapper, duplicated sentence, or redundant test, and the OTA compatibility and interruption-recovery limits. This inventory does not close that work.

`CHANGELOG.md` keeps an empty `Unreleased` heading. The `zlyme44.6` notes wait for Phase 20F acceptance. `ZLYME_VERSION` stays `zlyme44.5`.

### Second pass, 2026-12-02

This section supersedes the deferred rows in the morning inventory, the platform rows that named only a missing Buildroot bump, and the two Phase 20E bullets that left the YabaSanshiro branches and the core sweep for later. The morning text stays. The product defconfig selects 37 `BR2_PACKAGE_LIBRETRO_*` packages, including `libretro-dolphin`, and does not select `dolphin-emu`. The supported-system count stays 54. The ARMHF defconfig does not select these packages, so that runtime was not rebuilt.

Archive hashes are SHA-256 of the file Buildroot stored under `dl/`. A host compile is not a launch.

| Package | Pin | Archive |
| --- | --- | --- |
| dsperate | v4.2.0 | `b018e2e72c83b814d99a25a3666b2064a9709691f04aa452be8323df111543d5` |
| hypseus-singe | v3.0.2 | `75bed6db3563d5187718fbee6c41d4f6a6506ad24a23e4659573058448d09688` |
| sdl3-mixer | release-3.2.6 | `65a693f49ca5fde663bff01484b717590879c9971e4b08a6ca86828d8138d77b` |
| SDL3 | 3.4.22 | `60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427` |
| PipeWire | 1.6.12 | `21f8e48f8cd0eaf9ade514c5088c267317d2e99c947277841a8480e721147e23` |
| WirePlumber | 0.5.19 | `e743070200e3788b8a46b5cd35438170dea4458302cfa3bb04ab4a9495ad14a4` |
| BlueZ | 5.88 | `6952c39eb5f8b0ee712cc50ab3bcff03be17c410dd97ca640f4849d9a1653ba3` |
| libretro-dolphin | `09b3ef04d08adc0b57ddc8a52e6366f95cf9de06` | `dd29fc5d66e99d1b913cdd83aa8b767090dc21f7ee145d7acfd5be890c3d47a2` |
| libretro-beetle-ngp | `a50d5ac288a81f2104ddf43195a4efdd15c72227` | `ffeabf2a357548f3a55423d542c31bb1e08571d81d7104f8213df3bfa2eb9c9f` |
| libretro-gpsp | `5819380c2ffb0900219d700a382ee68c464ebb99` | `1dfc919966cd58ce1d8f2580041d9bffe2e313d9442260c713ed0286a048a733` |
| libretro-beetle-supergrafx | `9c11dcd213a79d57d2c86313971631af801f2cdc` | `7fbe720bd6173bac54e76b1f772b11179a3c5aae0f2d6e14f040df71311e2976` |
| libretro-mupen64plus-next | `8623e490a8773fcb6c10f424cebbdb0ac44e88ea` | `8a1221f45668effab37a0d1cf70585e8eb5b0402637c1dafbed9b6893f0c3533` |
| libretro-beetle-supafaust | `642d1d1b6684aa7e306a02a89885f3f5456a5157` | `6636b082fd1b72e40908cf4ed3358f0ce5af988a6242cc109e96a8869d66e246` |
| libretro-vecx | `dccff5402a16d1ea7c112095a8e42632bf149506` | `684808db7e9d3a81647e25e8a7e34df3e0f62ed317df578143055c6536d23a32` |
| libretro-a5200 | `40c6f2f1ad4a3145b328d5baaf010fae6c7e752b` | `1b1c382028a188f58f3e1cb7e0f62c926c754824659612703647ce81b9fd4d9e` |
| libretro-beetle-wswan | `4b01295838ea89e3f1355bbe4cb5cf98aa6108cd` | `bce15c0e2505e15b7b55fa1d51b4a12219d07a67be62bbca5c26678d0d89c659` |
| libretro-beetle-vb | `d5ae54c8e23b573a3b34e888b2d48a588027e92c` | `ccbed557d3f316c9123f81d1ca5357c5f12100bad6aea3326caefca2a1c08189` |
| libretro-yabasanshiro | `10f50efbbfed745757ce20d34ced7c80f06c68dd` | `5097d93ee1bd6236c927fa2c51aeab6a829d694e29180cc2c07df0b452b2e67c` |
| libretro-gambatte | `77f2567d718b8973d02caa2daa8dce4953faf811` | `45e63bc79390093b78de025172ea289ded139f4ecf1e8072242f34d7dd540338` |
| libretro-genesisplusgx | `f27655b592ef43f317272d79883bcaa10d3ac8ad` | `4720dce8f219994951fe5d021e433f3b107ad7c3c64b6295a6a12928f31a73ea` |
| libretro-nestopia | `f1e02d12664834536edbf7352995a3d0cd1caef4` | `39c1567bf60b3c374d40e4b39ba72b1bd453a5bc3db32e8d079976c2b9ef502c` |
| libretro-atari800 | `4e7fbc73765c1a9670c7506616046ad1d4ccda51` | `475f072f17059a23f402ee2744c00476aba5b7c819b1af3b38c933e45bdf2947` |
| libretro-o2em | `679d6fec04963f6e70a7ec217e3d0ebb1fe472fc` | `d69453c179d1a4b63d3f937060bb255c3f02db904e7b2d22ae79042bce3997f1` |
| libretro-opera | `54fe4f3754e9b69c83ff50b5def5d6c60fef06ce` | `1034d58acb38cd9fcb08da6d90980edd6a0439aaa9d47735f1c85d8e6143122b` |
| libretro-beetle-pce-fast | `2de1ce1c3f237b161c126c54ba407990bb86d1e9` | `6a6846f6d3b25d5883b23a80b78ea968127b306c36e21c9499a3b5be00f6831a` |
| libretro-bluemsx | `e3086eb5d36d77fa11704cf53dc176686e70127d` | `55d7f4feed17592d2c726469b00ec239cb4b8f2093a29b912931f25035838b9b` |
| libretro-neocd | `b1e04c738cb48a1dae0574b8877f6a116d270ca1` | `8e2de80d034e2a02e19a2d928c1e57052d388f2a6b0a9231da65332f967ca147` |
| libretro-fake08 | `814991a2571ad3970e386cef48f3b148aa1c27b9` | `88645ca40cea25f13317076336b184a9febf755aec6f71581cbee21098782df2` |
| libretro-hatari | `24e7bd744f24f20b464385f365a3850c269bd140` | `f45c64793a082f1d5a33cb32560276cfd32945912c958066e422f819489817d8` |
| libretro-stella | `514efcfea1216d43b0ed9068669a5d456e011c26` | `0708fe92cd2301c0b8fe8785601c2a1ab6f3e480516a0343c38ee9791fd6a753` |
| libretro-pcsx | `7b0e8f8fadfbce3d170d195b9d9eecaabfa08c8e` | `4f47bd98bac6cdf62dd4f7a56069b0b0d9999aa6800e636334d1788c5cf38ccf` |
| libretro-fbneo | `e5d22930f772b8baff514ec57e5786ea50c1c72e` | `0cb4116f31b3320dda5d6ade26ab2f9043b4c8266856dc15912ec2b0d39314e6` |
| libretro-mame2003-plus | `e455f1783a9a3a3cd00d334e39ae35aaf33b1128` | `438739be3b90ff77389463bec4d0772029d7a5a760ae72579e9049209449ff5a` |
| libretro-tic80 | `6b07ce21ce2cd270e8c93a064e67fba913b677ae` | `e996f14023f734890be31adce6d85f52d0bc8cff06f98500b69b44664e90b8ca` |

DSperate v4.2.0 keeps the SDL2 KMS launcher, ARM64 JIT, NEON, and the existing controls, BIOS paths, and save directories. `0001` still omits the unlicensed analog database. `0002` and `0003` still set the A/B map and MENU pause. `0004` drops a GLES stub the header no longer declares. `0005` includes `<algorithm>` for `std::max`. `0006` changes the C++ default of a missing `cart.cache` key from `keep` to `off`. The launcher does not rewrite an existing ini. An explicit keep, off, or session still wins, including a spaced section or a CRLF file. `off` still unpacks into memory only when the ROM fits with the upstream headroom, and otherwise uses a cache file that is deleted on exit. The miniz MIT notice is hashed as `src/core/cart/miniz/LICENSE`. Save-state format number stays 4. Old states were not loaded on a device. Networking stays off.

SDL3_mixer release-3.2.6 is a `BR2_EXTERNAL` package adapted from the Buildroot list submission and the Batocera recipe at `02a58f1982d0f460863907fdd9fcdc96fa16bbd3`. Vendored codecs are off. FLAC, mpg123, Vorbis, Opus through opusfile, and FluidSynth are on. Hypseus selects FluidSynth so the mixer Config.in does not cycle through SDL3. Hypseus v3.0.2 links `libSDL3.so.0`, `libSDL3_image.so.0`, `libSDL3_ttf.so.0`, and `libSDL3_mixer.so.0`. The Daphne launcher flags are unchanged. SDL2 and its three KMSDRM patches stay for the applications that still use them.

SDL 3.4.22 is the 2026-12-01 stable release. Its notes include KMSDRM fullscreen-mode and refresh-rate fixes. The installed library is `libSDL3.so.0.4.22`. PipeWire 1.6.12 and WirePlumber 0.5.19 are the same-series maintenance releases. WirePlumber 0.5.19 still has `find-best-default-node`, `apply-default-node`, and `selected-node`. `zlyme-policy.lua` sets `selected-node` between those hooks and does not read `priority.session`, so the script was not rewritten. BlueZ 5.88 installs. `0001-keep-runtime-state-link.patch` leaves the existing `/var/lib/bluetooth` symlink to `/run/bluetooth` alone, because `install -d` cannot chmod that link. The old `libSDL3.so.0.4.12`, `libpipewire-0.3.so.0.1606.0`, `libwireplumber-0.5.so.0.514.0`, and `libbluetooth.so.3.19.16` files were removed from the incremental target after the new symlinks landed.

Mesa stays 26.1.8. Buildroot master has 26.2.8, and the five local Mesa patches were not rebased onto that series. Panfrost stays the GLES driver and PanVK stays experimental. SDL's own Vulkan renderer stays off. Weston stays 15.0.1. The kiosk scripts were not reworked for 16.0. eudev stays 3.2.14. Kernel 7.3.7 and U-Boot 2026.10 were not reopened.

Dolphin's production backend is libretro, commit `09b3ef04`, which contains the official 2609b commit in its ancestry. The choice is a source maintenance decision: RetroArch owns the display and the virtual pad, so the old standalone DRM patch stack is not carried. It is not a measured performance comparison, and Miyoo Flip compatibility of this core was not established. `0001` reads an optional IPL from `BIOS_PATH`: `GC/<region>/IPL.bin`, then `GC/IPL.bin`, then `IPL.bin`, then the Sys tree. `0003` uses that same path when deciding whether the IPL boot runs, so a BIOS that exists only in the library union is not ignored. `0002` leaves the user directory empty and uses `/usr/share/dolphin-emu/Sys` when that installed directory exists. The launcher does not export `DOLPHIN_EMU_USERPATH` and does not seed `GCPadNew.ini`. The core's `dolphin_save_load_settings` default is disabled, so a launch writes RetroPad mappings over the live pad files. A file that still names an SDL device, including space around that assignment, is copied once to `*.standalone` and is not treated as the libretro map. A missing, empty, or non-regular backup stops the launch before the core starts, and the original file stays. A symlink is not followed. GameCube A/B/X/Y are RetroPad A/B/X/Y, Z is RetroPad R, and full L/R are the analog triggers or L2/R2. The GC and Wii paks export `EMU_TAG`. The standalone package is removed. The launcher and the bind helper live in the libretro package. Resetting standalone settings removes `/storage/.config/dolphin-emu` and does not remove GameCube or Wii saves. The host build installed an AArch64 `dolphin_libretro.so`. It exports `retro_run` and links EGL. It does not link SDL. Desktop `libGL` is not on the target. Internal resolution stays at the core's 1x default.

The libretro cores above were compared with the ROCKNIX pin at `1f458414f03e0ae6ce946c742f1580d1421c93b8`. Where that pin descends from Zlyme's pin, the recipe uses it. Mupen64Plus-Next's master tip is the old pin. The selected commit is the `develop` tip, which includes the EGL display-ownership fix. Hatari's ROCKNIX pin is 38 commits ahead on the same history. Stella's history was rewritten. The recipe uses the commit ROCKNIX builds, and that core installed. PCSX ReARMed still passes `DYNAREC=ari64`, which is the Makefile's own AArch64 default. FBNeo installs the new DAT files under the existing `datainit` path. YabaSanshiro builds with the upstream `odroid-c4` platform, which enables the AArch64 dynarec, and the unused board branches are gone from the touched recipes. TIC-80 needed `0001-zip-lstat-type.patch` because vendored `zip.c` passed `struct stat64` to `lstat`. The cores in this table whose host build has finished are AArch64 shared objects and export `retro_run`. Supafaust still installs `mednafen_supafaust_libretro.so`. Each of those 26 cores now has a package hash file computed from the archive already in `dl/`. A git checkout is named `name-version-git4.tar.gz`. A GitHub archive is named `name-version.tar.gz`. The cores were not rebuilt just to add the hash. O2EM `679d6fec` contains the i8244 sound-shift correction that closed issue 57, so the old do-not-upgrade comment is gone. No listening test was run. FBNeo still installs its DAT files on the existing `datainit` path. Whether a previously matching ROM set still matches was not retested. vecx still requests GLES when the target has it. Mupen64Plus-Next stays on the `develop` commit that does not open an EGL display the core does not own. YabaSanshiro stays on `odroid-c4`, the AArch64 GLES platform with the SH2 dynarec.

PicoDrive stays `ad93670449a28825d4b2cebf2eeff72cf03377a9`. The ROCKNIX commit `07abb00550528f7bf53087d932dd3d747cf2d0df` diverges from it, 327 commits ahead and 632 behind, so it is not a descendant. Handy, PokeMini, ProSystem, and FreeIntv stay on the Phase 20C pins. Amiberry stays v8.5.0. EasyRPG stays 0.8.1.1. Gearcoleco stays 1.8.2 and `GPL-3.0-or-later`. mkxp-z stays the tip of `white-axe/mkxp-z` branch `libretro`. DOSBox Pure stays 0.9.9. The Codeberg move has no common ancestor, the 1.0 tags are previews, and the Codeberg releases API returned HTTP 404 on 2026-12-02. OpenBOR stays v7533, the newest tag that day, with the directory patch. Wine stays Kron4ek 11.6. 11.23 is a later development build, and the non-ASCII path result was not retested. Box64 stays v0.4.4. Box86 stays `bb716a2a6576cc06da811bf55e31e2f6f03b7596`. PortMaster stays `2026.06.23-0015` because that was still the newest release text that says stable.

Phase 20D7, 2026-12-02. LoveRetro `main` was `b6ec1343c0a2636ddaf2502fde52cff237c67377`. `Zetarancio/NextUI` `zlyme` and the Zlyme pin stayed `3aff9c42777bf69ff476601b7011b05f753ba8cd`, 112 commits ahead of ancestor `5291344b3aceae5fa197437a70824afb41e2d338` and one commit behind LoveRetro. The missing commit only changes status drawing to `PLAT_btIsConnected()`. The pin already calls that function. my355 returns the atomic set by `PLAT_getNetworkStatus`, and only while Bluetooth is enabled. The external-audio glyph, volume, and brightness behavior stay. No frontend source changed and the package was not rebuilt.

Phase 20E, 2026-12-02. No configured product package depends on libiio. The only installed file containing `libiio.so` was the library itself. InputPlumber v0.82.0 does not link it, gnuradio is not selected, and PortMaster's scripts do not name it. The product defconfig no longer selects it. The current `output/` still contains the library because this pass did not rebuild the image. The YabaSanshiro `BR2_PACKAGE_FLIP_NEVER` branches were already removed on main. Untouched recipes that still have a permanently false platform branch were left. Dolphin's standalone tree is already gone. `dolphin_skip_gc_bios` still defaults to skip, so an IPL file is used when that option is off.

The published `zlyme44.5` baseline is tag `zlyme-44857224770`, source `803664a98875b0c128f16726b8d117e2b1b41e25`. Its full OTA is `zlyme-my355-20261121-803664a98875.tar`, SHA-256 `f068e62d841b5e4a994754838da39b377f3317e1012d305c6d9b2ec2253f9828`, 766126080 bytes. The manifest root is SHA-256 `cd004e8c2543abab7bee798cce6b948a833dd23338f42efd72bc8791826d416d`, 712646656 bytes. The candidate source is the main commit that contains this record. `ZLYMEBOOT` is the 1300 MiB FAT. An orderly update writes the kernel, DTB, and overlays before reboot and copies the one root from the pending file. That copy is not crash-safe: `cp -f` can unlink the only root before the new file is complete. If the only root is already gone, the machine cannot apply another OTA. Restoring the boot files is a copy from external media. The update does not format either card's user data. `scripts/tests/test_ota_compat.sh`, `scripts/tests/test_delta_stage.sh`, and `scripts/tests/test_ota_pack_fatal.sh` passed on the host. They do not inject a power loss, and this pass did not generate an OTA from the mixed AArch64 output.

Phase 20F is the remaining work. Set `ZLYME_VERSION` to `zlyme44.6` only at the authorized freeze. Build the product image in a new output directory and a dedicated Buildroot checkout. The existing `output/` mixes kernel headers and the userspace toolchain, and the shared `./buildroot` is the checkout other builds still use:

`ZLYME_BUILDROOT=<dedicated-checkout> ZLYME_OUTPUT=<empty-directory> ./build.sh --config zlyme_my355_defconfig`

That command writes the full OTA. It is not publication. The campaign is one DS launch, one SDL3 Hypseus launch, and one GameCube or Wii libretro launch, with the shared frontend, input, and audio checks. The reduced CPU voltage candidate still needs its stability evidence before a public release. Otherwise the release keeps the upstream voltages and the existing undervolt overlays. The executed U-Boot has to be identified on the boot media. An orderly `zlyme44.5` to `zlyme44.6` update does not make the interrupted-copy path safe.

## Pre-freeze, 2026-12-02

The current inventory is the second-pass table and the Phase 20E result above. The morning tables stay as the evidence from that read. The product defconfig selects 37 libretro packages, including Dolphin, and 54 launchers. SDL2 stays 2.32.10 and SDL3 stays 3.4.22. libiio is not selected. The ARMHF runtime was not rebuilt. None of this is hardware acceptance.

Wine stays Kron4ek 11.6 vanilla `wine-11.6-amd64-wow64.tar.xz`. Kron4ek 11.23, published 2026-11-29, is the newest tag in that series and still publishes `wine-11.23-amd64-wow64.tar.xz`. A newer development build is the same series, so that fact alone does not reject it. It stays unselected. Box64's newest release is still v0.4.4 from 2026-08-02, while `ptitSeb/box64` `main` has later ARM64 and Wine fixes. The prefix seed is `wine-11.6-amd64-wow64`. A matching stamp skips the PE copy, and a newer seed still leaves existing prefix files in place. The non-ASCII filename failure remains the missing `C.UTF-8` locale. No prefix was recreated.

PicoDrive stays `ad93670449a28825d4b2cebf2eeff72cf03377a9` on `libretro/picodrive`. ROCKNIX `next` builds `irixxxx/picodrive` at `07abb00550528f7bf53087d932dd3d747cf2d0df`, dated 2026-10-26, a 32X blank-mode fix. That commit is in `libretro/picodrive` and diverges from this pin, 327 commits ahead and 632 behind. It also diverges from libretro `master` `1890c2932234c9d30f4cd3851d02228baae8f09e`, dated 2026-09-26: `master` is 682 commits ahead and 39 behind. The 39 include a 32X mixing fix, a drz80 binutils fix, and savestate fixes. Divergence is not by itself a blocker. The interval is a different line with a savestate change, and the Zlyme recipe still builds the cyclone submodule for `platform=aarch64` with `-Wno-error=incompatible-pointer-types`. That is a later source review, not a pin change before the freeze.

Mesa stays 26.1.8. The latest stable tag read on 2026-12-02 is `mesa-26.3.1`. `mesa-26.2.8` is the previous stable series, which is what an earlier note attributed to Buildroot master. The five patches in `buildroot/package/mesa3d/` were compared with the upstream files and were not applied to a 26.2 or 26.3 tree. `0001` adds `gallium-vc4-neon`, and that option is absent from both later tags. `0002` includes `stddef.h` from `rand_xor.c` for uClibc, and that include is absent from both. `0003` adds a uClibc `static_assert` fallback in `compiler.h`, and that fallback is absent from both. `0004` guards ARM `fpscr` access with `__SOFTFP__`. That guard is absent from 26.2.8 and present in 26.3.1. `0005` removes a C23 typed enum from the Intel `jay` compiler. 26.2.8 still has `enum jay_predication : uint8_t`. 26.3.1 no longer has that enum, so the patch does not apply there. Zlyme builds Panfrost GLES and experimental PanVK, not VC4 or the Intel compiler, and the product is glibc hardfloat. The patches still belong to the Buildroot recipe. libdrm stays 2.4.134 and the Vulkan headers stay 1.4.317 with this Mesa pin. Weston stays the application-scoped 15.0.1 kiosk. Moving Mesa is a graphics-stack migration, not a small pin bump, and it waits.

On 2026-12-02 `/home` had 49821319168 bytes free. `output/` is 77G, `output-armhf/` is 28G, `dl/` is 31G, `.ccache` is 5.1G, and `buildroot/` is 85M. A second AArch64 output of the current size does not fit. Do not delete `output/` in this source pass. Before a later cleanup, copy `output/images/zlyme-my355-20261201-archive-pre-phase-19-docs-117-g395fcd35231e.tar` out of that tree. The smallest cleanup that makes room is then removing the mixed `output/` and building into a new directory. Keep `output-armhf/`, `dl/`, `.ccache`, and the shared `buildroot/` checkout. The ARMHF defconfig does not select the pinned platform packages, and its manifest check still matches that tree. It does not need a rebuild for this pin.

The candidate command, after the version freeze and after there is room for the new output, is the command above. The freeze sets `ZLYME_VERSION` to `zlyme44.6`.

Later the same day the diagnostic OTA was copied outside `output/` and its SHA-256 still matched `1756e0f7d8569664056d0bd9e6e74309e4a7f4614f8a15ed83dbcaabf59afb42`. The mixed `output/` was then removed. Its apparent size was 77G. The volume uses zstd compression, so the free space afterward was 72959111168 bytes, not 77G more than the earlier reading. `output-armhf/`, `dl/`, `.ccache`, and `buildroot/` stayed.

The application checks for this campaign, moved here from the permanent maintenance procedure, are the ones named with the four groups in `docs/MAINTENANCE.md` plus this dated list. One Amiga launch through the ordinary launcher. The 2026-12-02 emulator changes add Daphne through Hypseus, one ScummVM game using its existing save directory, one EasyRPG game and one ColecoVision game through the ordinary RetroArch launcher, and one Flash SWF through Ruffle Handheld, including a save and the return to NextUI. The later pass the same day adds one Nintendo DS launch through DSperate, one Hypseus launch on SDL3, and one GameCube or Wii launch through the libretro core, covering the picture, controls, audio, a battery save, and the return to NextUI. A package that stayed on its previous pin adds no separate check.

## Configured inventory, 2026-12-02

Compared published `zlyme44.5` at `803664a98875b0c128f16726b8d117e2b1b41e25` with this tree's defconfigs and external recipes. This is not a new review of every Buildroot package. Packages that come from Buildroot itself follow tag `2026.08.2` plus the selected pin patch, unless a row below names them. The 54 supported systems are launchers. They are not this inventory.

Updated during Phase 20. Linux moved from 7.2.10 to 7.3.7. U-Boot moved from 2026.01 to 2026.10. TPL `rk3566_ddr_1056MHz_v1.23` and BL31 `rk3568_bl31_v1.44` did not change. The Buildroot tag stayed `2026.08.2`. The pin patch selects SDL3 3.4.22, PipeWire 1.6.12, WirePlumber 0.5.19, and BlueZ 5.88. External recipe versions that changed are PPSSPP v1.20.4, DSperate v4.2.0, Hypseus v3.0.2, ScummVM v2026.4.0, Ruffle Handheld 6.0, InputPlumber `d951ef9df713a3ad3a88645a8c07b79ea5592274`, EasyRPG 0.8.1.1, Gearcoleco 1.8.2, and the libretro cores whose commits are in the second-pass table: a5200, atari800, beetle-ngp, beetle-pce-fast, beetle-supafaust, beetle-supergrafx, beetle-vb, beetle-wswan, bluemsx, fake08, fbneo, freeintv, gambatte, genesisplusgx, gpsp, handy, hatari, mame2003-plus, mupen64plus-next, neocd, nestopia, o2em, opera, pcsx, pokemini, prosystem, stella, tic80, vecx, and yabasanshiro. Standalone Amiberry and standalone Dolphin were removed. libretro-amiberry and libretro-dolphin were added.

Added dependencies. `json-for-modern-cpp`, SDL3_image, SDL3_mixer, and SDL3_ttf were added to the product defconfig for the packages that now need them.

Removed. libiio is no longer selected. No configured product package depended on it.

Unchanged external recipes. Every other external recipe version is the same as in `803664a98875b0c128f16726b8d117e2b1b41e25`. This audit did not open those recipes again. Their last recorded investigation remains the evidence. The minimal and ARMHF defconfigs added and removed no package symbols.

Retained for this release, 2026-12-02. These are decisions, not permanent restrictions. Wine stays Kron4ek 11.6. PicoDrive stays `ad93670449a28825d4b2cebf2eeff72cf03377a9`. Mesa stays 26.1.8, and its five Buildroot patches do not all have to survive a later Mesa. Weston stays 15.0.1. eudev stays 3.2.14. InputPlumber stays v0.82.0 because the recorded RK3566 revert still applies. That revert is reconsidered when the upstream problem changes. SDL2 2.32.10 and SDL3 3.4.22 may change in a later refresh. NextUI's matching upstream fix does not block a later fork import. Dolphin's libretro core and Amiberry v8.5.0 are the maintained implementations selected here. One backend remains the policy. A later phase can select another maintained implementation when the evidence supports it.

Deferred for this release. Wine 11.23, PicoDrive `07abb00550528f7bf53087d932dd3d747cf2d0df`, and Mesa 26.3.1 stay unselected for the reasons in the pre-freeze section. The reduced CPU voltages stay a candidate until the spare-card check exists. U-Boot 2026.10 is in source and is not accepted until the executed bootloader is identified on boot media.

User-supplied software. Native PICO-8 is the launcher in this tree. The proprietary `pico8_64` executable and `pico8.dat` are supplied by the user. No executable pin changes. `pico8-data-extractor` 0.1.0 is the separate MIT helper.

Local implementation. Board scripts, `zlyme-*` commands, and the NextUI PAK packaging are Zlyme's. The frontend source is the immutable `NEXTUI_VERSION` pin, not a moving branch.

Unresolved provenance. AetherSX2 was selected and missing from the earlier emulator table. The archive identity is now the ROCKNIX/packages commit and hash in `docs/UPSTREAMS.md`. The archive has no license text. `LGPL-3.0` remains the recipe field and is not a verified grant. `patches.zip` in the recipe is a local set of `.pnach` files, SHA-256 `a31953ead6441821691563cefc6d48428296e3eb894cc3df68fffd1bec7aa511`, with no separate upstream grant recorded. The package stays. Public release needs the maintainer to accept those exact bytes or to name a grant that covers them. This note does not add that exception.

## Local candidate, 2026-12-05

The source is `436d2d36a056d28bc4deec4accbb294267697b97` on `main`. `ZLYME_VERSION` is `zlyme44.6`. The product build exited 0. The OTA is `zlyme-my355-20261205-archive-pre-phase-19-docs-180-g436d2d36a056.tar`, 741027840 bytes, SHA-256 `e8acc79d254dfca8eebf66c52e766cf697012a40773acfefaff55cc29f9020b2`. The root is `rootfs.squashfs`, 687403008 bytes, SHA-256 `f21421e2efd6a6ddc58db41bc65fa0f975bdd7f1fd179a91d2a3cfa98db9165e`. The card image is `zlyme.img`, 1409306624 bytes, SHA-256 `45d2f40896219223694310a5963851e152270b3b59f3851de2d87dd9d6b9c1b3`. The earlier candidate hashes stay the evidence of their own builds. This image is a new compilation. On the evening of 2026-12-05 the maintainer installed this OTA. SSH then read `/boot/zlyme` as 687403008 bytes with SHA-256 `f21421e2efd6a6ddc58db41bc65fa0f975bdd7f1fd179a91d2a3cfa98db9165e`. The root is a read-only SquashFS on `/dev/loop0`, backed by that file. `/boot` is read-only vfat. `/usr/share/zlyme/version` is `zlyme44.6 (2026-12-05)`. `uname` is Linux 7.3.7.

The AArch64 tree was configured with `BR2_KERNEL_HEADERS_AS_KERNEL` before GCC final. `linux-headers-7.3.7` installed at 03:15 and `host-gcc-final-15.3.0` at 03:23, both on 2026-12-05, while the build container was still the previous Debian image. That build stopped at a PipeWire download failure. After pull request 27, the local `zlyme-build` image was the new Dockerfile. The ARMHF sysroot was built entirely in that new image. The product build was resumed in that new image, so the cross compiler is from the previous container and the later target packages and the image pack are from the new container. No target ABI mismatch was demonstrated. The publication build still needs one approved container for the whole image. Do not rebuild this installed candidate only to tidy that record. The cross compiler is `aarch64-buildroot-linux-gnu-gcc` 15.3.0. The packed libc is AArch64. The kernel release file is `7.3.7`. The image contains `rk3566-miyoo-flip.dtb`, the six current overlays, `u-boot.itb`, and `idbloader.img`. ARMHF stayed on `BR2_KERNEL_HEADERS_7_1`. Its runtime and Box86 manifests matched the built tree. Box86 in the product root is an ARM EABI hard-float executable. Standalone `dolphin`, `dolphin-emu`, and `amiberry` binaries are absent. `libiio` is absent. `dolphin_libretro.so` and `amiberry_libretro.so` are present. No image SBOM was written.

The build container's Debian base is the digest merged from pull request 27. The local image label matches that Dockerfile. The Docker publication workflow published `ghcr.io/zetarancio/zlyme-build@sha256:a851c6d53970b4cf70ccdbdbf61360eeb20efde5c4a8f1f2e1270522a297078d`. `scripts/ci/build-container.digest` on `main` is still `sha256:49f895822d0aed98c591c221a8382b62cb2c5fceec3228c8e45cdd12bc7fec2c`. Pull request 59 records the new digest and stays open. A nonpublishing hosted firmware Build is still required before that digest can replace the approved pin. Pull request 28 moved `maximize-github-runner-space` to `bbaad53e5c844645ef54d9309adf96be46ab159e` and kept `skip-components: docker-engine`.

ScreenScraper credentials were not present. The build contract allows that, and ZcrapeGoat compiled without them. AetherSX2 stays at ROCKNIX/packages `0b61d2a472751b127b1806207d9c459c7d6e334d`, archive SHA-256 `b44fe609f2914627c2f9d9dba2513e8f6b72d5679e47b2dadabcd28aa05b8b43`. The recipe field `LGPL-3.0` is not a verified redistribution grant. A decision to ship the same bytes in another distribution is not that grant.

## Phase 20F acceptance matrix, 2026-12-05

One campaign covers the rows below. It does not launch every supported system and it does not repeat a destructive failure to close an old limitation. The automated launches used `scripts/phase15-live.sh`. That script writes a ZLYME1 record. If the verified `nextui.elf` ignores SIGTERM, the script sends SIGKILL to that process so the session can read the record. It does not kill `nextui-session`. Those runs show the selected command, process start, and return. The maintainer's later physical pass is the picture, sound, and control evidence. A host build does not check a row.

| Check | What closes it | 2026-12-05 |
| --- | --- | --- |
| Orderly OTA from published `zlyme44.5` to this candidate | The device boots the new root after the normal updater. The published source is `803664a98875b0c128f16726b8d117e2b1b41e25`. | This candidate's root is installed. `apply.log` shows the previous live root was `zlyme-my355-20261116-9d0fc4e3f12d.tar`, source `9d0fc4e3f12d52d3b1f56fd3e0a75fc8d6a0e6ea`, not the published 44.5 image. That compatibility gate stays open. Do not downgrade this card to repeat it. |
| Boot, storage, both cards, charging, battery, suspend | One ordinary session. Do not force a failed SD resume. | Maintainer, 2026-12-05: power-button suspend, lid suspend, shutdown, and restart passed. Both cards were mounted on the later SSH read. A failed SD resume was not forced. |
| Mali, Panfrost, BCSH, HDMI | One workload or connect for each. | Maintainer: HDMI picture, internal picture after disconnect, brightness, and color passed. The saved GPU choice is `libmali` and `mali_kbase` is loaded. Panfrost was not selected. |
| Speaker, HDMI audio, Bluetooth audio | One route each. | Maintainer: speaker, HDMI television audio, volume, mute, and a Bluetooth headset passed. A later read shows the codec sink. |
| Wi-Fi, Bluetooth, a controller, USB host, MTP | One successful use each. | Maintainer: Bluetooth discovery, a controller, USB host, and USB file transfer passed. Wi-Fi remained the SSH path. The saved Bluetooth value was later `off`, and no HCI device was present at that read. |
| USB cable removal and replug | One unplug and one replug. | Maintainer passed removal and reconnection. |
| PortMaster mount cleanup | One port exit leaves no stale mount. | Maintainer launched an installed port and exited. A later mount table had no PortMaster or emulator bind. |
| Representative emulators and saves | A few systems through the ordinary launcher, including a save and the return to NextUI. | Maintainer: GBA Balatro, PSP, EasyRPG, and Flash passed, including picture, sound, and controls where those apply. |
| DSperate controls and touch | One DS launch: picture, controls, touch, audio, a save. | Maintainer: Age of Empires passed picture, controls, emulated stylus, sound, and save. A state file under `Saves/NDS/dsperate/states` is dated 2026-12-05 19:42. |
| SDL3 Hypseus | One launch through the ordinary launcher. | No Daphne fixture is in the libraries. |
| Amiberry and Dolphin libretro | One Amiga launch and one GameCube or Wii launch. No comparative benchmark. | No Amiga, GameCube, or Wii fixture is in the libraries. The cores are installed. |
| Flycast controls | One Dreamcast launch. The face-button map stays the deferred item in `docs/MAINTENANCE.md`. A launch does not close that map. | Maintainer: Alien Front Online passed picture, sound, and A/B/X/Y on the tested configuration. That does not cover every external controller. |
| NextUI, Quickswitcher, timezone, governor | The frontend, one Quickswitcher use, a zone that survives Settings, and the `smart` governor. | Maintainer: Quickswitcher and timezone persistence passed. The CPU policy during NextUI matches the smart profile. |
| Logs, process cleanup, launcher lifecycle | Logs on and off, and one launch that returns without a leftover emulator process. | Launches returned without a leftover emulator. Saved logs and `/run/zlyme/logs-effective` were `on`. The off state needs another boot. |
| Phase 18F4 reaping | One observation of the helper reaping its shell. An exceptional `setpgid()` failure stays an open integration item. | Not run |
| Phase 19F inventory and SBOM | A candidate inventory and an image SBOM. | The external recipe inventory and a SquashFS path list exist. Reconciliation does not establish byte provenance. There is still no firmware SBOM. |
| U-Boot 2026.10 on boot media | Read the bootloader that actually ran. An OTA does not write it. Stock or an older loader that boots this kernel is not acceptance of this U-Boot. | Not written. The staged blobs match the candidate tar. A read of the current 32 KiB and 8 MiB regions does not match those blobs. |
| Reduced CPU OPP voltages | One spare-card pass of the changed points, the transitions, normal load, and suspend, with undervolt Off. L1, L2, and L3 are a different table. Instability restores the upstream voltages before publication. | Maintainer reported ordinary stability while L3 was selected. L3 is 825000, 850000, 875000, and 900000 µV at 1416, 1608, 1800, and 1992 MHz. The base table, 900000, 975000, 1050000, and 1150000 µV, was not the running table. |

Maintainer acceptance on this root, 2026-12-05, is the physical list above. It does not close Panfrost, logs off, published `zlyme44.5` compatibility, U-Boot execution, or the base voltage table. It also does not exercise an exceptional `setpgid()` failure, status 125, or a power loss during the root copy.

The staged bootloader files match the candidate tar. `idbloader.img` is 200704 bytes, SHA-256 `b9349128898537c3b3370d13486f51c07ec0c00062692de0b48bc4f35cd08e04`. `u-boot.itb` is 1270784 bytes, SHA-256 `42147f3be5e3c29df9c7079ef92f393f02629eb0bca95f058d4de34a4da71fdc`. On this unit the boot FAT is `/dev/mmcblk0p2`, the disk is `/dev/mmcblk0`, the logical block size is 512, and the `uboot` partition starts at LBA 16384 and is 8192 sectors. The bytes now at LBA 64 and LBA 16384 do not match the staged blobs. `zlyme-update uboot` may run only after a separate authorization, on a backed-up spare card first. It does not hash the written regions and it does not check the battery. A later write needs both readbacks, one reboot, the loader that actually ran, and an unchanged root. A failed write is not a reason to reboot or to retry blindly. No NAND path and no `miyoo355_fw.img` belong in that step.

These stay open after a successful ordinary campaign: the Wine non-ASCII filename failure, the unexplained Wine-probe freeze, the exceptional shutdown and status-125 paths, and a power loss during the initramfs root copy. `CHANGELOG.md` `Unreleased` stays empty until the accepted user-visible behavior is written there. Phase 20 stays open. Phase 21 is not started.

## Evidence, 2026-12-05 evening

`make show-info` was run on the completed product output and the completed ARMHF output. `scripts/inventory-configured.py` was not used for that graph: it configures a new temporary tree instead of reading the finished `.config`. The product `.config` and both `build.log` files kept their earlier timestamps. Product show-info has 403 entries, SHA-256 `1aa5ab54bd9ebfcf3de959553a9c2a18d210c1dcf8c6f754a36c8ddd443952df`. ARMHF show-info has 96 entries, SHA-256 `399f67ebb0e65a92a5497e38cc5a63e7229db1a867b391668044f3562c791f89`. The CycloneDX 1.6 exports are configuration data with `image_membership=not-established`. The product document is SHA-256 `73cec8998e8be58d51689a8c0aa6f3d14fc598bebdb1e47b87d2bfcec7b5cdf9` and holds 403 package records. The ARMHF document is SHA-256 `afc5ce5198da2d23d913ced10995903fc193e620c2811d8b030dc6cd82f57c8f`. Neither document is a firmware SBOM.

The reconciler's 15,108 install-only paths are development files the final image does not keep: 7,563 under `usr/include`, static libraries, pkg-config and CMake files, Qt mkspecs, and the skeleton marker `THIS_IS_NOT_YOUR_ROOT_FILESYSTEM`. The 1,729 image-only paths are files created after the package install list: 1,093 Python bytecode files, 255 gconv files, 241 files under `etc/ssl`, 11 kernel-module files, and 129 other finalized or overlay paths. That split is ordinary finalization. It does not assign package ownership, and it does not hash shipped bytes. Phase 19F acceptance remains unmet. The missing piece is still an image SBOM whose package names, versions, and license identifiers match the recipes, produced without changing the root hash, plus the release checks for the first image that carries it. No new SBOM framework is added here. That remaining scope stays deferred. The configured graph and CycloneDX exports above are the evidence this candidate can support.

## Phase 20F1, 2026-12-05

The first pass left AetherSX2 selected. The implementation note below replaces that selection. The archive facts from that pass stay. The shipped ELF is `v1.5-3606-g5dd2d545a`, compiled 2022-12-27. The recipe version `1.0.0` is not that application version. The archive at ROCKNIX/packages `0b61d2a472751b127b1806207d9c459c7d6e334d` has SHA-256 `b44fe609f2914627c2f9d9dba2513e8f6b72d5679e47b2dadabcd28aa05b8b43` and no license text. `patches.zip` is 4471 `.pnach` files, SHA-256 `a31953ead6441821691563cefc6d48428296e3eb894cc3df68fffd1bec7aa511`, also without a grant. `patchelf` changes the ELF. ROCKNIX commit `c4d353449eb883a20f5507a7feda19f58cacfe4f` dropped the package for a licensing concern, and `7efd89c6e055f64f4ce551c7ffac0d45a3b19394` reverted that drop. Neither commit is a redistribution grant. CC BY-NC-ND 4.0 is documented for some PCSX2-family assets. It cannot be applied to this exact Linux archive, because the archive does not contain that text. The recipe field `LGPL-3.0` stays as a label, not a grant. No newer native Linux AArch64 AetherSX2 release was found. Android packages are not that upgrade.

The rest of this paragraph is the first pass. The note that follows is the build. ARMSX2 tag `3.0.2` is commit `bcfb7fdd66f31248555e01a447b8b63795b059b2`. `COPYING.GPLv3` is present. The libretro target is real and installs `armsx2_libretro.so` when `ENABLE_LIBRETRO=ON`, with Qt and the SDL frontend off. Its GitHub workflow is a native ARM64 Clang 17 and LLD build. The top-level CMake says only Clang and MSVC are supported. Zlyme's target compiler is GCC 15.3.0, and the completed sysroot has no Clang cross compiler. Configure also requires system `plutovg` 1.1.0 and `plutosvg` 0.0.7, which this tree does not package. The libretro workflow does not set `USE_GLES`. The core's saved renderer is Vulkan, and GLES 3.2/3.1/3.0 is requested only when `USE_GLES` is defined. The product GPU choice is `libmali`. PanVK is not that GLES path. `pcsx2-libretro/Main.cpp` puts resources, BIOS, memory cards, cache, and the INI under `<system directory>/pcsx2` and does not read the libretro save directory. That is not the library `Bios/PS2` and `Saves/PS2` split. SDL3 is a second frontend in `pcsx2-sdl`, and Qt needs Qt 6.10. That pass did not compile a backend. The following note is the compiled selection. A later user-supplied binary, on the PICO-8 pattern, would keep the launcher and omit this archive and `patches.zip`. That arrangement is not implemented. `ZLYME_VERSION` stays `zlyme44.6`. This selection is the current one, not a permanent version requirement.

The same day, the libretro core was compiled and selected. Host Clang 22.1.8, default target `aarch64-buildroot-linux-gnu`, linked a C executable, a C++ executable, and a position-independent shared library against the Buildroot sysroot. The interpreter was `/lib/ld-linux-aarch64.so.1`. `ld.lld` is not in `output/host/bin`, so the core links with the target GNU ld. LTO is off. `USE_GLES=ON` and `USE_VULKAN=OFF`: Shaderc is not packaged, and the GLES path is the one Mali and Panfrost both provide. PanVK is not enabled. ARMSX2 3.0.2 already sets ARM64 page size and cache-line padding, so the ROCKNIX 2.9.5 detection patch was not imported. PlutoVG 1.3.3 and PlutoSVG 0.0.8 are Buildroot packages, MIT, examples off, and both compiled with GCC 15.3.0. The core is `armsx2_libretro.so`, AArch64, 25 `retro_*` exports, no build RPATH. Unstripped it is 54 MiB and a stripped copy is 20 MiB. It needs the target `libstdc++.so.6` and `libgcc_s.so.1` plus the libraries named in the recipe. Internal archives are static. `ARMSX2_EMBED_PATCHES=OFF`, so configure does not download `patches.zip`. `start_armsx2` points BIOS at the active library `Bios/PS2`, memory cards at `Saves/PS2`, savestates at `Saves/PS2/armsx2`, configuration at `/storage/.config/armsx2`, and resources at `/usr/share/armsx2/resources`. It does not copy cards. Qt6 and libaio are no longer in the product defconfig. Their only source consumer was AetherSX2. The existing `output/target` still contains the old AetherSX2 files until a clean image is built. This pass did not build that image. No Flip run is claimed. `ZLYME_VERSION` stays `zlyme44.6`.

The product defconfig now selects 38 libretro packages. The 37 count above is the 2026-12-02 read, before this core was added. The launcher count stays 54.

## Phase 20F1 corrections, 2026-12-06

RetroArch's session file was writing `savestate_directory` to `Saves/PS2`. `ra-run` now writes PS2 serialized states to `Saves/PS2/armsx2` and leaves `savefile_directory` at `Saves/PS2`. Other tags are unchanged. The content overlay is still appended after that file. The user `retroarch.cfg` is not written. `start_armsx2` resolves the ROM through `zlyme-library.sh` when that script is present. BIOS stays the union and is not created. Saves follow `zlyme_save_root`. Configuration is `XDG_CONFIG_HOME`, or `/storage/.config` when that is unset, including when `SDCARD_PATH` points at another card. A directory that cannot be created aborts the launcher. The pinned `Main.cpp` map is what the button test reads. Font Awesome 7 Free Solid 7.2.0 is the name in `fa-solid-900.ttf`. Its notice is Font Awesome tag `7.2.0` `LICENSE.txt`, SHA-256 `20c6f40715a567c97b80f6944beb8bb325835cab47ea7dcab89ee3b8e077eced`. The font bytes are the copy in the ARMSX2 archive, not a separate font download. The shared link uses `-Wl,--no-undefined`. This is still not a product image and not a Flip result.

A later clean product build, when authorized, keeps the accepted OTA, the full image, `output/phase19f`, `dl`, both ccache directories, and `output-armhf`. It uses one local `zlyme-build` container for the whole AArch64 run and starts from a new product output directory so AetherSX2, its `patches.zip`, Qt6, and libaio are absent unless a current recipe still selects them. The SquashFS check is the proof, not a hand deletion of target files. That build is not part of this correction.

A content overlay keeps lines other than its picture keys. For PlayStation 2, `ra-run` appends the session save file again after that overlay, so `savestate_directory`, `savefile_directory`, and `system_directory` in the overlay do not win. A saved emulator name `aethersx2` is ignored even when `aethersx2_libretro.so` is present. Another libretro core name is still honored. Slot 1 memory cards are `Mcd001.ps2` in `Saves/PS2`. Nothing renames or converts an existing card. That compatibility is not established.

Intended changelog wording, not yet the release section. PlayStation 2 uses ARMSX2. BIOS files stay in `Bios/PS2` on the card. Memory cards stay in `Saves/PS2`. New savestates go in `Saves/PS2/armsx2`. States from the previous PlayStation 2 program are not loaded. GameCube and Wii use the Dolphin libretro core. Amiga uses the Amiberry libretro core. Existing saves for those systems stay on the card. Their old savestates are not loaded, and their old settings are not copied. Picture, sound, and controls for these four systems are not confirmed on a device.

The Flip pass for that image, when it exists, is one legally supplied PS2 game and BIOS: Mali GLES picture, audio, controls, and exit; a memory card that is still there after a clean exit; a RetroArch state saved and loaded from `Saves/PS2/armsx2`; the existing AetherSX2 card and states left untouched; HDMI; Panfrost GLES; logs off after a reboot; and the missing Amiga, GameCube or Wii, Hypseus, ScummVM, ColecoVision, and Lynx fixtures where a legal file is available. It does not repeat the 23 checks already accepted on the December 5 root. Published `zlyme44.5` to `zlyme44.6`, U-Boot 2026.10 on boot media, the base voltage table, and the hosted container digest in PR #59 stay open. The spare-card voltage check uses undervolt Off. If that check will not be run, a later candidate restores the upstream base voltages and keeps the overlays. This correction does not change voltages.

## Hosted product candidate, 2026-12-09

This supersedes the earlier local-only build plan and the pending hosted-container gate, not the dated evidence above. The maintainer authorized a nonpublishing hosted Build while away from the development workstation. PR #59 was synchronized with main `2f10518ea6d62a85093db93fc90549323ca8f468`, including PRs #65–68. [Build 48173580461](https://github.com/Zetarancio/zlyme/actions/runs/48173580461) built commit `113a62e627c27072d127fc54aae83b9e2486c2b2` using container `sha256:a851c6d53970b4cf70ccdbdbf61360eeb20efde5c4a8f1f2e1270522a297078d`. ARMHF rebuilt and both the ARMHF and Box86 manifest checks passed before the stage B build. Stage A finished without an image; stage B configured, built and installed ARMSX2, and its log also records installation of Amiberry 8.5.0 and Dolphin libretro to the target. Stage B produced the product image and passed the OTA U-Boot-member check. The required-image job succeeded with stage B reporting true. Stage C and release were skipped. PR #59 merged as `ecd703edfbbf8246260916fcc1d0ccb0cc8b072e`; the merged tree matches the tested source tree byte for byte. The previous approved digest is superseded. No new firmware Build is needed merely for this merge.

| Artifact | Recorded identity |
| --- | --- |
| Firmware ZIP | [zlyme-my355-48173580461](https://github.com/Zetarancio/zlyme/actions/runs/48173580461/artifacts/16267766559), 1403127254 bytes, SHA-256 `cff881a17ca3430c9efec6fb23f07ca1a1ea18fbea43f6218b35f3ffb0dcf739` (Actions archive digest), expires 2026-12-10 09:27:21 UTC |
| OTA | `zlyme-my355-20261209-113a62e627c2.tar`, 732518400 bytes; checksum file uploaded |
| Card image | `zlyme.img`, 1409306624 bytes; checksum file uploaded |
| Build log | [stage B](https://github.com/Zetarancio/zlyme/actions/runs/48173580461/artifacts/16267378450), expires 2026-12-16 09:27:19 UTC |

Download and preserve the firmware ZIP before expiry. The individual OTA, card-image and SquashFS hashes have not been independently read from the archive. Build and upload evidence does not establish final filesystem membership. Before installation, verify the supplied checksums, the root hash, OTA members and final SquashFS: ARMSX2, required dependencies, notices and resources present; retired AetherSX2 executable and unverified patch archive absent; no stale standalone Dolphin or Amiberry payload. Check the corresponding-source and notices obligations before publication. The two existing unknown-license exceptions remain exactly as documented; no new exception is added.

The December 5 root remains the last accepted installed image; no December 9 device result is claimed. Preserve earlier local evidence and do not downgrade the accepted main card. After artifact verification, use a small regression sample and the existing Phase 20F1 checklist: PS2 with a legally supplied game and BIOS, Mali GLES, audio/input, exit and memory card/state persistence; Panfrost GLES, HDMI and logs off; missing emulator fixtures where available. Published 44.5 to 44.6 OTA and U-Boot execution require separate backed-up spare-media preparation. The base voltage table is unchanged; follow the existing undervolt-Off gate or restore upstream base voltages before publication if that check cannot be done. No hardware experiment, publication or Phase 21 is authorized by the build result. Unreleased is populated; reconcile pending entries after acceptance.

## Local acceptance candidate, 2026-12-10

The maintainer will not download the December 9 firmware archive. Its expiry does not invalidate the recorded hosted build or container approval. Build a fresh local product candidate when the workstation is available, using a dedicated Buildroot checkout and a clean product output as specified above. Record the source SHA, build-container identity, ARMHF and Box86 manifest checks, OTA and card-image checksums, and final SquashFS hash. Inspect that local image against the payload checklist above before any installation. The hosted archive remains uninspected; do not assign its digest or the December 5 acceptance to the new local image. Keep the existing hardware and publication gates, including the backed-up spare-media checks. No new hosted firmware Build is needed solely for this change of acceptance artifact.

## PortMaster cross-library acceptance, 2026-12-10

The maintainer requested this correction for the final NextUI release, zlyme44.6 (issue [#70](https://github.com/Zetarancio/zlyme/issues/70)). The pinned PortMaster-GUI `2026.06.23-0015` independently reads `HM_TOOLS_DIR`, `HM_PORTS_DIR`, and `HM_SCRIPTS_DIR` in harbourmaster/config.py; HarbourMaster scans one game library. The existing pinned NextUI selector calls `zlyme-portmaster-root set` and chooses both the live tree and new game installs. The launcher formerly bound the actual game's library and then overwrote its game directory exports with the selected library. The corrected order keeps the selected engine and binds/exports the game library afterwards. A missing removable library, failed bind, or failed root export stops launch. No new upstream patch or migration of existing data is introduced. Inactive installations remain untouched. Host tests use a fake mount table and a seed fixture; actual port compatibility is not established by them.

Use the fresh local OTA, record its root identity, and use backed-up media with legally supplied ports. Test only this new scope plus the outstanding Phase 20 gates:

| Check | Expected result |
| --- | --- |
| Settings → System → Storage → PortMaster location: SD1, SD2 and mounted OTG | One selection controls both the live engine and the new game destination; inspect selected `Roms/.portmaster/PortMaster` and `Roms/Ports (PORTS)`. A pre-existing valid engine stays, a missing one is seeded. |
| Install one small legal port per selected destination | PortMaster GUI manages the selected library; new files and artwork are on that library. Old games and inactive engine trees are not moved or deleted. |
| With a selected engine on SD1, then SD2, then OTG, launch a representative port from each mounted library | The 3×3 combinations use the same selected engine per row and the actual game's library for both exported game paths and `/roms/ports`. Use a native or lightweight legal fixture for the path matrix, then one representative runtime-dependent port, with its runtime present in the selected tree; check picture, controls, sound, exit, and a persistent game save where supported. |
| Switch away and back; reboot and launch a port before opening the GUI | The saved selection survives, the active tree is prepared, no unrelated tree is merged or reset, and the frontend returns. |
| Safely eject the selected removable library while no game is running, then try the GUI and a port on another mounted card | Refuse with a missing-disk indication; no fallback engine or writes to the empty mountpoint. Reinsert or explicitly select an available library to recover. |
| Normal exit and MENU+START on a cross-library port; USB Transfer afterwards | Existing session cleanup releases its temporary bind; no stale game-directory selection or new nested mount leak. |

Do not pull a card or USB disk during a write. No automatic relocation, runtime copying, or multi-library HarbourMaster database is part of this change. A port with a hardcoded nonstandard path may still need a port-specific fix. The December 5 and December 9 evidence stays scoped to those images. Reconcile this entry and the Unreleased changelog after the local test; publication and Phase 21 remain blocked.
