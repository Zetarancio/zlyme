# Phase 20 plan

Status: active, 2026-11-30. Phase 20B is accepted. Temporary. It is not a contract. The phase summary is [docs/phases/phase-20.md](../phases/phase-20.md). Phase 19 is closed with limitations. Current behavior stays in the owning technical document. The existing watch skills stay read-only.

Update, 2026-11-30. OpenCode loaded all six skills and stayed read-only. `agent` and `cursor-agent` are not installed, and `cursor` is the editor, so `cursor agent` does not start a skill session. The skill files were not changed. Standalone PPSSPP is `v1.20.4`, commit `fa50bb1976065c4f8b1b47af227d367fe9771555`. The other observed tips were not reviewed. No hardware acceptance is recorded.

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

20C is the survey under Version selection. The checkpoint is the commit that was read.

20D integrates an approved subset and uses the checks under Before an upgrade. Replacing local code is allowed when this record shows a lower lifetime cost and the contract remains. A small stable patch can cost less than a large migration. Decide that from the diff, not from a preference for either.

20E removes a superseded patch, wrapper, duplicated current-state sentence, or redundant test only when that integration shows it is unnecessary. It is not a pass over every subsystem.

20F checks the selected runtime change, provenance, recovery, and the maintenance difference that was claimed. The phase stops there.

`commit_update` is not a safe proof path for a firmware experiment. Choosing the recovery invariant, and any replacement of that copy, waits for a separate authorization. `rename` and extra partitions are not assumed to fit the boot filesystem. The `zlyme-audio` `save` status remains a targeted correction, not the first task.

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

The six Zlyme skills stay as they are. No skill file changes in this proposal. Validate explicit and automatic invocation before changing one. The later routing change, if invocation is shown, is a sentence in the owning skill that a Phase 20 scan records the fields above. A seventh skill is not required.

Three external references were read and not installed. `Producdevity/sbc-handheld-development-skill` is a handheld packaging and device-test skill for other firmware, including input automation. `agentskills/agentskills` is the Agent Skills format: a directory whose `SKILL.md` has a name and a description. `brunofbloq/embedded-agent-skills` separates architecture, implementation, and verification for MCU and embedded Linux work, and it monitors its own upstreams. None of them knows Zlyme's hardware, recovery, or license rules. Their code is not imported.

## Before an upgrade

These are questions for the first authorized upgrade. They are not a new build system.

`build.sh` selects Buildroot by the tag name `2026.08` and `git describe --tags --exact-match`. A checkout that already has that name is not checked for local edits, and the container mounts it writable. A hosted Build uses the digest in `scripts/ci/build-container.digest`. A local `build.sh` image is identified by the Dockerfile checksum label. Unpinned apt packages in that Dockerfile can resolve differently. `docs/DEVELOPMENT.md` already says most packages have no `.hash` file and that two builds on different dates are not byte-identical roots. An upgrade updates the relevant hash and provenance, not only the version string.

Keep these identities separate: pinned source selection, source-hash verification, the configured dependency set, build-environment identity, artifact provenance, and bit-for-bit reproducibility. The local experimental build stays available and stays distinguishable from a published release.

`assert_no_raw_device_writes` is a source grep that can refuse to start. `--privileged` is the container's device capability. `build.sh --loops` detaches a loop whose backing path is under the output tree, under `/zlyme/output`, or matches `*/zlyme-*.img`. The compiler cache is not redesigned here. `docs/DEVELOPMENT.md` already says the 8GiB limit is not a measured optimum.

`commit_update` is not crash-safe. The open item is in `docs/MAINTENANCE.md`. An OTA hardware test does not rely on that copy until that item is resolved. A runtime, kernel, or boot change still needs the hardware acceptance its risk requires. `docs/UPSTREAMS.md` owns that gate.
