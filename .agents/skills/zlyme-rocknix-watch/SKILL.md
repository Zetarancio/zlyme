---
name: zlyme-rocknix-watch
description: Check newer official ROCKNIX next commits for RK3566 patches and fixes, and propose a Zlyme adaptation without applying it. Use when asked to watch ROCKNIX, compare RK3566 kernel or driver fixes, or update the ROCKNIX checkpoint.
---

# ROCKNIX watch

Follow `AGENTS.md`. This skill does not replace `docs/UPSTREAMS.md`.

The default operation is read-only. Do not apply a patch, change a kernel version or source pin, copy a patch stack, build, make an OTA, or run a hardware test. ROCKNIX's kernel version does not select Zlyme's kernel. The kernel skill owns that selection and prefers the latest official stable unless a concrete compatibility or maintenance issue says otherwise. A change for another RK3566 board, including its DTS, OPP voltages, or regulator settings, does not apply to the Miyoo Flip until the Flip evidence supports it. Do not advance the reviewed-through cursor unless the whole interval was enumerated and the relevant candidates were triaged. That triage does not mean every package diff was read. The scope has to say what was read and what was classified from the subject and path. A checkpoint is not a future source pin. A failed or partial scan leaves that cursor where it is. If upstream history was rewritten, report it. Do not reset the cursor silently.

Before a comparison:

1. Read `docs/UPSTREAMS.md` for the source hierarchy, the upstream-first procedure, and the patch classes.
2. Read the hardware wiki when a device fact is required. It is the primary documented reference, and a measurement, an original dump, or upstream driver semantics can supersede an earlier interpretation. Official ROCKNIX is comparison evidence, not the hardware authority. A regulator range does not prove an OPP voltage is stable.
3. Use `ROCKNIX/distribution` branch `next`. Do not treat archived `Zetarancio/distribution` as live upstream state.
4. Read Zlyme's current kernel version, configuration, modules, graphics choice, and board files before judging a commit.
5. Read [phase-17-upstream-monitor.md](../../../docs/research/phase-17-upstream-monitor.md). An observed HEAD is not a reviewed SHA. A source pin is not a scan checkpoint.

Then:

1. Verify the live `next` tip. Do not record a stale tip as a completed scan.
2. Enumerate the interval with Git, including merges. `git rev-list` and `git log` of a fetched repository are the coverage. A GitHub compare response is a limited file list, it is not chronological, and it is not complete coverage. A truncated page does not close the interval.
3. Read subjects and paths. Read the diff of a relevant candidate, including a generic fix outside an RK3566 directory, and read later commits that change or revert that diff before adopting it. A revert subject is not the reason. Read the revert diff and the request that merged it. A commit that only touches another SoC can be classified from its subject and path. Before adopting a generic SoC patch, check the board DTS for a shared regulator, clock, or power domain. Another board's DTS is not that check. If that shared resource makes the effect unresolved, defer the patch. Do not add a fault-injection test to settle it.
4. Check whether selected upstream Linux or Zlyme already has the fix.
5. Classify the candidate with the classes in `docs/UPSTREAMS.md`. Record the SHA, date, path, and upstream link.
6. Separate a review from an implementation. Name the host checks, and name a device test only when the change is relevant. A host check is not Miyoo Flip acceptance.

Keep three sets separate. Do not repeat a candidate whose recorded evidence is still valid and which upstream has not superseded. Do not turn an incomplete scan into a reviewed-through SHA. An observed tip is not that cursor. A ROCKNIX package version does not select Zlyme's kernel. Leave earlier survey results in the monitor file.

- New commits since the last observed HEAD.
- Unresolved candidates already identified.
- The unreviewed historical backlog.

For each potentially useful commit, give the maintainer enough to request a separate implementation task. Include the ROCKNIX SHA, date, and paths; the problem or improvement; whether Zlyme is affected; whether selected upstream Linux or Zlyme already has it; the Zlyme paths and the smallest safe adaptation; dependencies and kernel compatibility; likely regressions; the narrow host check; a hardware test only when one is needed; and the rollback or rejection test. End with one recommendation: investigate, adapt later, already present, or do not import. Do not apply the change.
