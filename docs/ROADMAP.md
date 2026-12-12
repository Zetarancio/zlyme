# Zlyme roadmap

This is the sequencing map. It is not the architecture. A phase outcome is [docs/phases/](phases/README.md). The full text this file replaced is [docs/archive/roadmap-2026-11-17.md](archive/roadmap-2026-11-17.md), commit `8d61d33d263434de4cd4e5f5f6200becd3756908`.

## Current status

Phase 19 is closed with limitations, 2026-11-29. It did not change firmware. The outcome is [Phase 19](phases/phase-19.md).

Phase 20 is active, 2026-11-30, and is not complete. Phase 20B is accepted. OpenCode loaded the six skills and they stayed read-only. The standalone Cursor agent CLI is not installed, so `cursor agent` does not run a skill session. Standalone PPSSPP on the December 11 root is 2.0. OpenGL on Panfrost is accepted there. Phase 20C is closed. Its source batches are ProSystem, PokeMini, FreeIntv, and Handy `bc55d462f0b2d6b073ea93dc552ebd73cec60fd1`. Those batches are not hardware acceptance. The Phase 20D source refresh is on main and did not add a system. The supported set stays 54 systems. The remaining low-risk candidates are disposed in the plan. Phase 20 targets the point release `zlyme44.6`. `zlyme45` is reserved for after Phase 21, and Phase 21 is not defined. A normal OTA from published `zlyme44.5` to `zlyme44.6` is a release requirement. `zlyme44.6` uses the existing point-release delta policy. One integrated hardware campaign is the target after orderly compatibility and recovery preparation. An orderly OTA does not prove that a power loss during a FAT or root write still boots. Hardware acceptance and publication are separate gates. `ZLYME_VERSION` is `zlyme44.6`. On 2026-12-05 the maintainer accepted the functional checklist on the installed root `f21421e2efd6a6ddc58db41bc65fa0f975bdd7f1fd179a91d2a3cfa98db9165e`. That acceptance left published `zlyme44.5` compatibility, U-Boot execution, Panfrost, logs off, and the base voltage table open. The December 11 root is the installed image now, and its later results are the next action. The acceptance matrix is in the Phase 20 plan.

Phase 18 is closed, 2026-11-21, after `zlyme44.5` was published and this documentation was reconciled. The original plan named `zlyme45`, and that name was not used. 18A and 18B are closed. 18C remains closed as an investigation. The 2026-11-18 launches are later evidence: the five GBA ZIPs started, an ASCII Windows program started, and a non-ASCII Windows filename did not. 18D is closed for the accepted DSperate scope. 18E is accepted by the maintainer. 18F3 is hardware-accepted. 18F4 is in the published source, is source and host-tested, and is not hardware-accepted. The published image has not been installed. The outcome is [Phase 18](phases/phase-18.md).

## Next action

Phase 20F has a clean hosted product candidate from [Build 48173580461](https://github.com/Zetarancio/zlyme/actions/runs/48173580461), source `113a62e627c27072d127fc54aae83b9e2486c2b2`, built 2026-12-09. Stage B produced `zlyme-my355-20261209-113a62e627c2.tar`; the required-image check passed and publication was skipped. PR [#59](https://github.com/Zetarancio/zlyme/pull/59) is merged; the new build-container digest is approved for hosted Builds. The candidate builds ARMSX2 3.0.2 libretro instead of AetherSX2. Its final SquashFS still needs inspection and it has not been installed. The December 5 acceptance below remains the installed baseline. The maintainer chose a fresh local build instead of downloading the hosted artifact. That local image is recorded in the [Phase 20 plan](research/phase-20-plan.md#local-product-candidate-2026-12-11). It was inspected and installed on 2026-12-12. The root hash matched. The maintainer has accepted HDMI, a local 44.5 to 44.6 OTA, the CPU voltage table, PPSSPP OpenGL on Panfrost, and the U-Boot write. A separate published-44.5 OTA and a voltage stress run are waived. PS2 and the other missing fixtures stay untested limitations. PanVK stays off. Phase 20F2 takes the FlipBase PMIC I2C speed and the existing 1104 MHz preboot helper. FlipBase's own timings are not a Zlyme boot figure. Publication waits for the maintainer. Do not start Phase 21 here.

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

The installed image is `zlyme-my355-20261205-archive-pre-phase-19-docs-180-g436d2d36a056.tar`, source `436d2d36a056d28bc4deec4accbb294267697b97`, root `f21421e2efd6a6ddc58db41bc65fa0f975bdd7f1fd179a91d2a3cfa98db9165e`. The maintainer accepted that candidate's functional checklist on 2026-12-05. It does not contain the ARMSX2 core. The 2026-11-16 image `zlyme-my355-20261116-9d0fc4e3f12d.tar` remains the earlier F3 acceptance, and Phase 18D's tested scope stays `zlyme-my355-20261116-fc414c6ba084.tar`. Neither is the published `zlyme44.5` release.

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
