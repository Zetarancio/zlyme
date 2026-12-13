# Phase 21 plan

Status: development authorized, 2026-12-13, on `phase-21`. Temporary sequencing, not shipped architecture. The maintainer superseded the Phase 20 publication prerequisite for starting development. Phase 20 hardware acceptance stands; release remains a separate operation. No merge to main or Phase 21 publication before 44.6 publication is verified and release-only changes reconciled. No authorization to install an OTA, write boot media or change persistent device state follows from this plan.

## Baseline and release isolation

Development base: `3aa3526e88e18413620988d1fa5f6455a1a93c7b`. Installed accepted candidate: `63aae00c8a3078ea7b150286b69082f382a75bea`; SquashFS SHA-256 `c7d8e16601f5b7d4d6a9a473ee78240ecb119ba687215da80dbb586ca3f6821b`. NextUI pin `3aff9c42777bf69ff476601b7011b05f753ba8cd`. The two firmware source revisions differ only in ten documentation files. Buildroot 2026.08.2, pin `cd8011d7c9965e1bcfc9c18d4272943f9c333b68`. See [Phase 20 acceptance](phase-20-plan.md#phase-20g-publication-2026-12-13). At branch creation public release remains 44.5 and [44.6 Build 49059195341](https://github.com/Zetarancio/zlyme/actions/runs/49059195341) is in progress. Do not cancel, re-dispatch or modify that release run. Main and ZLYME_VERSION release inputs remain untouched. Reconcile published source, manifest, hashes and any release-only commits when available, without blocking development on them.

## 21A1 first local task

Verify physical checkout, clean/dirty state and refs, read AGENTS and relevant canonical docs. Use a single local implementation writer on the phase branch. Keep release and development output trees separate; do not overwrite accepted artifacts or reuse a running build output.

Inventory the existing verified local accepted OTA/SquashFS first. Record source and root hash, product config, available Buildroot show-info and package file lists, installed paths, symlinks, ELF dependencies and literal legacy paths. Reuse the documented inventory-configured, list-squashfs-paths and reconcile-rootfs-paths tools in [DEVELOPMENT](../DEVELOPMENT.md); do not infer package ownership or runtime reachability from a path list. If existing evidence lacks the configured graph or necessary rootfs data, the maintainer authorizes one local baseline product build for inspection, using the accepted source (or documentation-only equivalent base), an isolated output directory, pinned toolchain and existing downloads/cache. Build the ordinary product defconfig, not minimal; no unrelated pin changes or broad cleanup. No installation, remote build, release, delta generation or bootloader write. Record exact identity and differences; a rebuilt root is not the installed root. Prefer no build if existing evidence is sufficient. Stop after baseline evidence for engineering review.

## Sequence

| Phase | Deliverable and gate |
| --- | --- |
| 21A1 | Reconciled source/configured graph and rootfs, legacy readers/writers and outstanding evidence. |
| 21A2 | Applicable capability inventory, retained Tools/emulators, action owners, errors and acceptance. |
| 21A3 | Per-key and per-file owner/format map, one frontend settings root `/storage/.config/zlyme-ui/`, neutral OS/app ownership, verified migration and rollback design. |
| 21A4 | Review native UI architecture, proposed local Buildroot package in this repository, licensing/redistribution and explicit import approval, stable typed actions and theme fallback. No private source or unlicensed assets in public Git. |
| 21A5 | Approve production source ownership, phase scope, acceptance and build strategy. Keep one implementation and canonical docs; no duplicate maintenance. |
| 21B | Opt-in native SDL3/RmlUi GLES tracer with pinned target dependencies, NextUI default; both libmali and Panfrost, KMS release/reacquire, input, memory/idle and actual screen acceptance. |
| 21C1 | Neutral boot/session/readiness, hotplug and packaging; product rootfs validation independent of NextUI. Existing frontend still works. |
| 21C2 | Hardware state, libmsettings/SHM, keylidmon, BCSH, governor, timezone, reset and services; one owner per setting. |
| 21C3 | Mandatory launch/library setup separate from logging; shared PAK helpers, preference lock/path, save/BIOS/PortMaster bind and cleanup contracts. Verify existing frontend. |
| 21D | Native UI foundation, theme fallback, status and input, same host/target core; replace fixture adapters only with tested contracts. |
| 21E | Real Games library, identity, preferences, history, collections, artwork and applicable launch/resume. |
| 21F | Quick Menu/Settings with actual OS owners, verified result, maintenance/credentials and update safety. |
| 21G | Tool migration, retain engines where appropriate; remove list/presenter, app and packaging dependencies when consumers resolved. |
| 21H | Copy/verify/switch persistent data, repeated/interrupted migration, existing/clean cards, backup/reset and rollback. |
| 21I | Integrated device acceptance against measured baseline, both GPUs, HDMI, power, audio, input, libraries, tools and representative launches. |
| 21J | Retire NextUI and live legacy directories, no permanent aliases or recreation. Clean image, ELF and build graph, runtime path evidence and recovery; separate zlyme45 release approval. |

Do not treat host prototype success as device acceptance. Preserve accepted Phase 20 contracts, particularly corrected PortMaster game-library versus engine-root selection, PPSSPP 2.0 SDL3 KMS and save binds, and the release-specific U-Boot migration. No unrelated kernel, boot or emulator updates. Keep historical limitations in Phase 20 rather than converting missing fixtures to accepted results. Avoid copying restricted NextUI implementation; review provenance and licenses before importing any code or asset. Seven optional future theme concepts are deferred until after stable native API/cutover; no duplicate controls or frontend-specific OS state. Existing neutral ROMs, BIOS, Saves, Collections and app state retain their owners. No destructive migration before its separate approval.

## Work and review

ChatGPT specifies and reviews bounded diffs; Cursor or OpenCode implements locally, runs relevant checks and records evidence. Follow AGENTS and AUDITING: fresh post-change reviewer for nontrivial changes, original baseline and actual diff, one comprehensive review plus focused follow-up where required. No competing remote/local writers or force pushes. Report exact commits, changed files, executed tests, reviewer invocation and limitations. Firmware build, OTA, device mutation and release are distinct authorizations. The conditional baseline build above is inspection only. Keep the existing documentation owners; record future implementation changes as they are accepted, not as shipped features in advance.
