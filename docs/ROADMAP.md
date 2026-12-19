# Zlyme roadmap

This is the sequencing map. It is not the architecture. A phase outcome is [docs/phases/](phases/README.md). The full text this file replaced is [docs/archive/roadmap-2026-11-17.md](archive/roadmap-2026-11-17.md), commit `8d61d33d263434de4cd4e5f5f6200becd3756908`.

## Current status

Phase 19 is closed with limitations, 2026-11-29. It did not change firmware. The outcome is [Phase 19](phases/phase-19.md).

Phase 20 is accepted on the installed candidate. [Zlyme 44.6](https://github.com/Zetarancio/zlyme/releases/tag/zlyme-49263409927) was published on 2026-12-14. The installed root is the corrected image in the [Phase 20 plan](research/phase-20-plan.md#phase-20g-publication-2026-12-13). The automatic bootloader write completed and the device rebooted. `zlyme45` is reserved for after Phase 21. The maintainer authorized Phase 21 development before publication on 2026-12-13; work is isolated on `phase-21`. See [Phase 21 plan](research/phase-21-plan.md). `ZLYME_VERSION` is `zlyme44.6`. The acceptance record and the remaining limitations are in that plan.

Phase 18 is closed, 2026-11-21, after `zlyme44.5` was published and this documentation was reconciled. The original plan named `zlyme45`, and that name was not used. 18A and 18B are closed. 18C remains closed as an investigation. The 2026-11-18 launches are later evidence: the five GBA ZIPs started, an ASCII Windows program started, and a non-ASCII Windows filename did not. 18D is closed for the accepted DSperate scope. 18E is accepted by the maintainer. 18F3 is hardware-accepted. 18F4 is in the published source, is source and host-tested, and is not hardware-accepted. The published image has not been installed. The outcome is [Phase 18](phases/phase-18.md).

## Next action

Architecture and Maintenance are reconciled. Continue the narrow 21C neutral-runtime correction and advance host-safe 21D/21E frontend work in parallel. Neither closes the hardware and clean-image gates. The [Phase 21 plan](research/phase-21-plan.md#consolidation-before-further-screen-expansion) owns the detailed sequence.

Shared-runtime extraction has produced a provisional native-only squashfs; its manually removed NextUI files and missing shared `zone.tab` mean it is not reproducibility or device acceptance. Continue focused native lifecycle and dependency work without another full local OS build. `zlyme-session` installs `ra-run`, `zlyme-stock-seed`, and `zlyme-core-sync`. `zlyme-emu-paks` owns the whole Emus tree, including `FLASH.pak`. Tools stay with NextUI. `zlyme-session` installs the PPSSPP and Flycast bind helpers, `zlyme-governor`, and `zlyme-suspend`. `zlyme-input` installs the SDL controller database and `/usr/sbin/zlyme-gamepad-ff`. `settings.elf` compiles that same `ff_gain.c`. `zlyme-keylidmon` builds without NextUI. The legacy build remains the SharedSettings host. A native-only development image installs `/usr/share/zlyme/frontend` with `name=zlyme-ui`; `S28minui`, `zlyme-session`, and `rc.late` read that marker, and the session runs `/usr/bin/zlyme-ui --shell`. The product image does not install the marker. A missing `nextui.elf` does not select the native shell. `zlyme-bcsh` stays on `libmsettings`. `libmsettings` retires after its last consumer. `zlyme-game-cleanup` stays with NextUI until its destructive actions and legacy-state dependencies are separated. Bring forward the implementation-removal part of 21J1 when its dependency, build, runtime, recovery and applicable hardware gates pass; do not wait for all Settings and Tools screens. Preserve a pinned pre-cutover reference. Until that gate NextUI remains the boot frontend. Released main and zlyme44.6 stay unchanged.

Local clean OS rebuilds are deferred during feature development; use focused host tests and existing-output incremental builds instead. The GitHub Build workflow currently validates the NextUI product defconfig, not a native-only image. A separately configured clean native-only GitHub candidate and packed-rootfs inspection remain mandatory before the 21J1 development cutover, with physical Flip acceptance separate. No such build is dispatched by this sequencing decision.

21A is accepted for planning. 21B is implemented, but the complete SDL3 snapshot and native product root have not been accepted on the Flip. 21C–21F remain open. After development cutover, consolidate shared native components and complete 21D–21G, data migration (21H), integrated hardware acceptance including HDMI (21I), final legacy-absence audit (21J1), and final contract reconciliation (21J2). No intermediate merge or public Phase 21 release. 21J3, device installation and zlyme45 publication retain their separate authorizations.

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

The installed root is SHA-256 `c7d8e16601f5b7d4d6a9a473ee78240ecb119ba687215da80dbb586ca3f6821b`, from `output/images/zlyme-my355-20261212-archive-pre-phase-19-docs-240-g63aae00c8a30.tar`, source `63aae00c8a3078ea7b150286b69082f382a75bea`. NextUI was running. The automatic bootloader write read back the expected pair and rebooted. Earlier installed roots stay in the Phase 20 plan. The published release is zlyme44.6; this installed-candidate record is not acceptance of the hosted release bytes.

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
| 20 | Accepted, 2026-12-13; zlyme44.6 published 2026-12-14. | [Phase 20](phases/phase-20.md) |
| 21 | Open. Canonical frontend/maintenance reconciliation accepted; shared-runtime extraction before native-only development cutover. | [Phase 21 plan](research/phase-21-plan.md) |

## Historical records

- [Roadmap snapshot, 2026-11-17](archive/roadmap-2026-11-17.md), including [Where we are](archive/roadmap-2026-11-17.md#where-we-are) and [Closed phases](archive/roadmap-2026-11-17.md#closed-phases)
- [Research index](research/README.md)
- [Logbook](LOGBOOK.md)
