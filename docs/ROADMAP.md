# Zlyme roadmap

This is the sequencing map. It is not the architecture. A phase outcome is [docs/phases/](phases/README.md). The full text this file replaced is [docs/archive/roadmap-2026-11-17.md](archive/roadmap-2026-11-17.md), commit `8d61d33d263434de4cd4e5f5f6200becd3756908`.

## Current status

Phase 19 is closed with limitations, 2026-11-29. It did not change firmware. The outcome is [Phase 19](phases/phase-19.md).

Phase 20 is active, 2026-11-30, and is not complete. Phase 20B is accepted. OpenCode loaded the six skills and they stayed read-only. The standalone Cursor agent CLI is not installed, so `cursor agent` does not run a skill session. Standalone PPSSPP is v1.20.4. Phase 20C is closed. Its source batches are ProSystem, PokeMini, FreeIntv, and Handy `bc55d462f0b2d6b073ea93dc552ebd73cec60fd1`. Those batches are not hardware acceptance. Phase 20D is active. It is a stable-version refresh of the configured distribution, and it does not add a system. The supported set stays 54 systems. The remaining low-risk candidates are disposed in the plan. Phase 20 targets the point release `zlyme44.6`. `zlyme45` is reserved for after Phase 21, and Phase 21 is not defined. A normal OTA from published `zlyme44.5` to `zlyme44.6` is a release requirement. `zlyme44.6` uses the existing point-release delta policy. One integrated hardware campaign is the target after orderly compatibility and recovery preparation. An orderly OTA does not prove that a power loss during a FAT or root write still boots. Hardware acceptance and publication are separate gates. `ZLYME_VERSION` stays `zlyme44.5` until the Phase 20 source freeze. No Phase 20 OTA has been installed.

Phase 18 is closed, 2026-11-21, after `zlyme44.5` was published and this documentation was reconciled. The original plan named `zlyme45`, and that name was not used. 18A and 18B are closed. 18C remains closed as an investigation. The 2026-11-18 launches are later evidence: the five GBA ZIPs started, an ASCII Windows program started, and a non-ASCII Windows filename did not. 18D is closed for the accepted DSperate scope. 18E is accepted by the maintainer. 18F3 is hardware-accepted. 18F4 is in the published source, is source and host-tested, and is not hardware-accepted. The published image has not been installed. The outcome is [Phase 18](phases/phase-18.md).

## Next action

Phase 20D is active. Linux is 7.3.7 in the product and minimal defconfigs. That move is host-built and is not Flip acceptance. The next product image has to start from a clean AArch64 output. The kernel build installed 7.3.7 headers into the sysroot, and GCC and glibc were not rebuilt. ARMHF stays on its own 7.1 headers. ROCKNIX `next` was still on 7.3.5 for RK3566 and did not gate the selection. The ROCKNIX review through `1f458414f03e0ae6ce946c742f1580d1421c93b8` is recorded in `docs/research/phase-17-upstream-monitor.md`. The SD resume retry was removed. The three higher CPU OPP voltages are a development candidate and are not production policy. Amiga uses the Amiberry v8.5.0 libretro core and the ordinary launcher. The standalone package and the WHDBoot tool are removed. Phase 20F is the one hardware campaign in `docs/MAINTENANCE.md`. Buildroot `2026.08.2` is checked out. The local product image from source `395fcd35231e9e03a3eb82a72466f62a3e24b7f7` is `zlyme-my355-20261201-archive-pre-phase-19-docs-117-g395fcd35231e.tar`, SHA-256 `1756e0f7d8569664056d0bd9e6e74309e4a7f4614f8a15ed83dbcaabf59afb42`, rootfs SHA-256 `e12449d5e906ca4257845cc9a82be0b9a8b2bb36da81f0925b8372bc063b999e`. That image is not installed and is not hardware acceptance. The previous `output` and `output-armhf` trees were removed. They are not a rollback target. A return to Buildroot `2026.08` sets `BUILDROOT_VERSION` back and builds clean outputs. Linux, U-Boot, NextUI, graphics, audio, the other emulator cores, Dolphin, ScummVM, Hypseus, Wine, Box, PortMaster, libmali, and the drivers still need their own dispositions. Phase 20D remains open. Orderly `zlyme44.5` to `zlyme44.6` OTA compatibility, and recovery preparation for that campaign, come before the one hardware install. That campaign does not wait on a crash-safe root replacement, and a successful run does not prove interruption safety. Standalone PPSSPP v1.20.4, ProSystem, PokeMini, FreeIntv, and Handy are in source and are not hardware-accepted.

## Blockers and deferred work

These limitations remain. They are not open release blockers:

- The five tested GBA ZIPs launched. Correct display of a non-UTF-8 name is not proven, and the shipped fonts do not contain the Chinese characters that were tried.
- An ASCII Windows program launched. A non-ASCII executable filename did not. A non-ASCII folder name was not the case that failed. Wine does not run a ZIP. The earlier Wine-probe freeze is a separate event.
- The Wine-probe freeze has no identified cause. No further device Wine test is authorized by the 18C closure.
- 18F4 was not run on the Flip. An exceptional `setpgid()` failure remains an integration review item.
- The F3 sign-off does not record individual screen text, a before/after timezone name, or a headset. A headset check is not required for that pill change.
- Older SD2 `EIO`, `EUCLEAN`, and superblock write errors are a maintenance concern.
- Phase 16 still defers a failed `/storage` unmount that continues into forced shutdown, status 125 recovery, a direct `reboot` without `-f` on the Flip, and the prelaunch window.

## Latest installed acceptance

The latest installed image is `zlyme-my355-20261116-9d0fc4e3f12d.tar`, SHA-256 `9159f90d0ebccf1394a9702b799968754574829b54d0c934258868c674bea784`, from `9d0fc4e3f12d52d3b1f56fd3e0a75fc8d6a0e6ea`. The maintainer accepted the applicable F3 checklist on 2026-11-17. Phase 18D's tested scope stays the earlier image `zlyme-my355-20261116-fc414c6ba084.tar`. That installed image is not the published `zlyme44.5` release.

## Phase index

| Phase | Outcome | Summary |
| --- | --- | --- |
| 0 | Closed, 2026-09-22. Product image booted to NextUI. | [Phase 0](phases/phase-00.md) |
| 1 | Closed, 2026-09-23. Application-scoped Weston. | [Phase 1](phases/phase-01.md) |
| 2 | Closed, 2026-09-23. Eighteen kernel patches remained. | [Phase 2](phases/phase-02.md) |
| 3 | Closed, 2026-09-25. Built-in gamepad accepted. | [Phase 3](phases/phase-03.md) |
| 4 | Closed, 2026-09-28. Applications use InputPlumber `xb360` pads. | [Phase 4](phases/phase-04.md) |
| 5 | Closed, 2026-09-28. Second patch reduction. | [Phase 5](phases/phase-05.md) |
| 6 | Closed. Deep suspend from the power button. | [Phase 6](phases/phase-06.md) |
| 7 | Closed. DMC is an external module. | [Phase 7](phases/phase-07.md) |
| 8 | Closed, 2026-09-30. NextUI is a pinned fork. | [Phase 8](phases/phase-08.md) |
| 9 | Closed, 2026-10-04. Published `zlyme44`. | [Phase 9](phases/phase-09.md) |
| 10 | Closed, 2026-10-06. `zlyme44.1` was not published. | [Phase 10](phases/phase-10.md) |
| 11 | Closed, 2026-10-08. Published `zlyme44.2`. | [Phase 11](phases/phase-11.md) |
| 12 | Closed, 2026-10-14, with the recorded limits. | [Phase 12](phases/phase-12.md) |
| 13 | Closed, 2026-10-16, on `ccd99997`. B6 and C1 excluded. | [Phase 13](phases/phase-13.md) |
| 14 | Closed, 2026-10-26. Release not published in that phase. | [Phase 14](phases/phase-14.md) |
| 15 | Closed, 2026-10-27. `zlyme44.4` published separately. | [Phase 15](phases/phase-15.md) |
| 16 | Closed, 2026-11-02. Local logging audit. Not a public release. | [Phase 16](phases/phase-16.md) |
| 17 | Closed, 2026-11-04. Documentation and local agents. Not firmware. | [Phase 17](phases/phase-17.md) |
| 18 | Closed, 2026-11-21. Published `zlyme44.5`. | [Phase 18](phases/phase-18.md) |
| 19 | Closed with limitations, 2026-11-29. Not firmware. The 19F image SBOM was not produced. | [Phase 19](phases/phase-19.md) |
| 20 | Active, 2026-11-30. 20B accepted. 20C is not hardware-accepted. Targets `zlyme44.6`. Orderly 44.5 to 44.6 OTA compatibility is required. | [Phase 20](phases/phase-20.md) |

## Historical records

- [Roadmap snapshot, 2026-11-17](archive/roadmap-2026-11-17.md), including [Where we are](archive/roadmap-2026-11-17.md#where-we-are) and [Closed phases](archive/roadmap-2026-11-17.md#closed-phases)
- [Research index](research/README.md)
- [Logbook](LOGBOOK.md)
