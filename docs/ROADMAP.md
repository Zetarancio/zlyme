# Zlyme roadmap

This is the sequencing map. It is not the architecture. A phase outcome is [docs/phases/](phases/README.md). The full text this file replaced is [docs/archive/roadmap-2026-11-17.md](archive/roadmap-2026-11-17.md), commit `8d61d33d263434de4cd4e5f5f6200becd3756908`.

## Current status

Phase 19 is closed with limitations, 2026-11-29. It did not change firmware. The outcome is [Phase 19](phases/phase-19.md).

Phase 20 is accepted on the installed candidate. [Zlyme 44.6](https://github.com/Zetarancio/zlyme/releases/tag/zlyme-49263409927) was published on 2026-12-14. The installed root is the corrected image in the [Phase 20 plan](research/phase-20-plan.md#phase-20g-publication-2026-12-13). The automatic bootloader write completed and the device rebooted. `zlyme45` is reserved for after Phase 21. The maintainer authorized Phase 21 development before publication on 2026-12-13; work is isolated on `phase-21`. See [Phase 21 plan](research/phase-21-plan.md). `ZLYME_VERSION` is `zlyme44.6`. The acceptance record and the remaining limitations are in that plan.

Phase 18 is closed, 2026-11-21, after `zlyme44.5` was published and this documentation was reconciled. The original plan named `zlyme45`, and that name was not used. 18A and 18B are closed. 18C remains closed as an investigation. The 2026-11-18 launches are later evidence: the five GBA ZIPs started, an ASCII Windows program started, and a non-ASCII Windows filename did not. 18D is closed for the accepted DSperate scope. 18E is accepted by the maintainer. 18F3 is hardware-accepted. 18F4 is in the published source, is source and host-tested, and is not hardware-accepted. The published image has not been installed. The outcome is [Phase 18](phases/phase-18.md).

## Next action

The 44.6 publication completed from `952944097a51880ab8f6033c702ae1dd08561e7e` ([run 49263409927](https://github.com/Zetarancio/zlyme/actions/runs/49263409927)). The earlier failed attempts and release-only corrections are recorded in the Phase 20 plan. Phase 21 stays on `phase-21`. 21A1 is accepted as baseline evidence. 21A2 and 21A2.1 are accepted as planning and discovery evidence. Neither is hardware acceptance. 21A3 and 21A4 are accepted as planning and architecture. 21A5 is closed for the files the tracer adopts. 21B implementation is complete. Its isolated display correction was seen on both GPU stacks. Production hardware acceptance of the SDL3 snapshot is pending and does not block later source work. 21C1 corrections are in source. 21C2 stores independent speaker and headphone levels in `zlyme-audio`, and the brightness step in the OS configuration. The timezone path is not moved. 21C3 is the launch-preparation work. 21C is not closed. The `zlyme-ui` shell has labelled home, library, and status screens, a read-only grouped system and game list, collections, and a ZLYME1 launch record. 21E and the Quick Menu are in progress on the host and are not closed. Host Settings, Appearance, and About screens are informational and are not hardware acceptance. Visual implementation of the approved ZlymeUI prototype is brought forward inside 21D, 21E, and 21F, and it is not finished. The shared native screens now use one parent-relative shell. That host migration comes before further UI expansion. It does not close 21D, 21E, or 21F, and HDMI output remains a later gate. 21D is not hardware-accepted. A device launch is not started. NextUI remains the frontend. The earlier candidates remain historical evidence. Q1, Q2, and Q3 are decided. Phase 21 does not merge into main at an intermediate gate, including after 44.6 publication. 21J3 is the merge review and needs an explicit authorization. Do not change the 44.6 release inputs or publish a Phase 21 image. Reconcile release-only changes onto `phase-21` when they exist. That reconciliation is not the merge. The Phase 20 acceptance and FlipBase comparison remain in their original record.

### Phase 21 consolidation checkpoint

The launch-accounting correction and the shared list, identity, and text-table helpers are in source. A failed acknowledgement does not stop an otherwise valid exec. Recently Played insertion keeps the selected library entry. The frontend and session documentation reconciliation stays on `phase-21-frontend-contract` and is not merged. The [Phase 21 plan](research/phase-21-plan.md#consolidation-before-further-screen-expansion) owns the remaining sequence. Continue 21C neutral-runtime ownership work as dependencies are resolved; NextUI remains the boot frontend until cutover. At 21J1 retire legacy-only code and tests after their consumers and contracts are accounted for; at 21J2 retire obsolete documentation through the existing retention review. Shared regressions, migration fixtures, and indispensable evidence remain. 21J3 still requires explicit merge authorization.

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
| 20 | Accepted, 2026-12-13. Publication pending at branch creation. | [Phase 20](phases/phase-20.md) |
| 21 | 21A closed for planning. 21B implementation is complete; its image is not hardware-accepted. 21C1 corrections are in source. 21C2 stores the two audio levels and the brightness step. The timezone path is not moved. NextUI remains the frontend. 21C is not closed. The `zlyme-ui` shell has labelled screens, a read-only grouped game list, collections, a ZLYME1 launch record, and a host Quick Menu. The shared screens use one parent-relative shell. Visual implementation of the approved ZlymeUI prototype is brought forward inside 21D, 21E, and 21F. It is not finished and it is not hardware acceptance. HDMI output remains a later gate. 21E and 21F are not closed. 21D is not hardware-accepted. A device launch is not started. No intermediate merge. | [Phase 21 plan](research/phase-21-plan.md) |

## Historical records

- [Roadmap snapshot, 2026-11-17](archive/roadmap-2026-11-17.md), including [Where we are](archive/roadmap-2026-11-17.md#where-we-are) and [Closed phases](archive/roadmap-2026-11-17.md#closed-phases)
- [Research index](research/README.md)
- [Logbook](LOGBOOK.md)
