# Frontend contract review map

Status: proposed, not integrated. The source branch's documentation-priority sequencing commit `bd6f6002daba1915a06c50bcf2a8931cf355cf2a` is included; its firmware tree is unchanged. Source baseline `df55a323cb146863d0bc3eb3f3ac95c4ae009d66`; original proposal tip `1aa84dbe4a6dcfa73ecdbff11e8a712dc6930153` remains an ancestor. Phase 20 reference is `952944097a51880ab8f6033c702ae1dd08561e7e`. This is a review of one coherent Architecture unit (storage publication and frontend/session), not a permission to retire source history or other canonical documents.

## Preservation review

The candidate removes the duplicate chronological presentation from section 6 and replaces the incomplete section 11 proposal with present-tense contracts. The original source branch still contains every removed paragraph. The old proposal remains in Git. No firmware source, test, license, provenance file, hardware record, logbook or Phase 20 contract outside this unit is changed.

| Original section 6 clause at df55a323 | Current destination in Architecture | Evidence / retirement disposition |
| --- | --- | --- |
| 295: system tables, native selection and publication | 6 publication; 11 native library; transitional adapter | `zlyme-systems`, `zlyme-storage`, `zlyme-session`; retain neutral tables, opt-in and compatibility semantics |
| 297: publication rollback, companion and commands | 6 publication; 11 native library, controls | `publish_libraries`, `native-launch.sh`, shell tests; preserve lock, rollback, token, blkid and timeout boundaries |
| 299: collection identity, PICO, core availability, Quick Menu | 11 native library, controls | `library.cpp`, `shell_view.cpp`, `pico-runtime.sh`, host tests; replace old unread-status / no-preference statements |
| 301: probe abandonment and promotion | 11 native library | Host interaction tests; null decoder was old host evidence, not current contract |
| 303: host instrumentation | 11 native controls | recipe, host test; production exclusion remains |
| 305, 307: visual foundation and rejected design | 11 native frontend | current RCSS, font/color provenance, retained Phase 21 plan; rejected geometry is history |
| 309, 311, 313: decoder, absolute artwork, modal and black wedges | 11 native frontend and controls | host test and plan visual records; preserve decoder distinction, absolute source handling, modal contract and renderer limitation |
| 315, 317: status readings and navigation, Quick Menu results | 11 native frontend, controls | LED/radio helpers, host suites; earlier timer, radio parsing, geometry and CI attribution superseded by later corrections |
| 319, 321: relative layout, radio slots and visual acceptance | 11 native frontend, controls | host geometry and slot tests; alternate context is not HDMI; archive lacks prototype PNGs and smoke-games is not clean accelerated evidence |
| 323–332: preference schema and save semantics | 11 native persistent state and transitional adapter | prefs parser, host suite; preserve grammar, explicit intent, unknown fields, legacy precedence |
| 334, 336, 338: successive queue corrections | 11 native persistent state | immutable executing request, successor and per-key result; eight-request bound, shutdown, prepublication identity validation; old mutable-in-flight wording retired in proposal |
| 340: Tabler masks | 11 native frontend; existing asset provenance | exact pinned revision, MIT notice and conversion already in theme/icons/ICON-PROVENANCE |
| 342: launch confirmation | 11 native launch accounting | exec helper, waiter and tests; live-image evidence, optional failure, no first-frame claim |
| 344: recent table | 11 native persistent state | recents parser and host tests; 20 rows, receipt consumption, unavailable identity and one-slot loss limitation |

Section 11 retains the Phase 20 PAK ownership, pidfd, cleanup latch, proxy, reset, credentials, artwork, PortMaster and ARMHF contracts. The common launch flow and actual session name are clarified; legacy Settings interaction is explicitly scoped. The native shell description is not an assertion that those legacy interactions have been migrated. No retirement of those legacy contracts is proposed.

## Cross-document audit and outstanding checks

- The source comparison shows that WRITING and AUDITING did not change; the original role/retention policy stands. Engineering principles and AGENTS changes are mostly legitimate UI rules, not checkpoint history. DEVELOPMENT's incremental file-list procedure and source pins, UPSTREAMS' actual pins, audio ownership, and OPERATIONS' cleanup safety are substantive contracts, not deletions to restore from main.
- Maintenance's long Phase 21 bullets (source lines 176–184) mix resolved chronology with open validation debt. Reconcile as the next coherent unit after this one is accepted: keep the actual SDL snapshot, rootfs, hardware, software-renderer, reviewer and overlay/accounting debt; remove resolved narrative only after disposition and retention checks. ROADMAP should be a short current sequence rather than repeat the implementation record. Phase 21 plan remains temporary; keep its actual outstanding work, not a second canonical architecture. Preserve Phase 20 publication evidence.
- All full commit hashes and Actions run identifiers in the proposed section 6 removal occur in the existing Phase 21 plan or Maintenance at the source baseline. `frames.OdXzvyT8` is the one identifier that does not. It names a host capture of a radio confirm that read the link again. No test, script, or other document cites it. The behavior is the current radio-readback contract and the host suite. The capture is not device evidence. The identifier stays in the Architecture text at `bd6f6002daba1915a06c50bcf2a8931cf355cf2a` and in this map. It is not copied into Maintenance or the phase plan.
- Incoming references: existing Architecture section headings 6 and 11 and "Frontend source and Settings" remain. AGENTS, ROADMAP, Maintenance, the active plan and reviewer rules reference Architecture. `scripts/tests/test_doc_contracts.py` checks source pins, device.conf and rumble defaults, not completeness of native contracts; `test_doc_links.py` checks links. Full-tree path/heading search, source/test cross-check, independent clause review, actual local tests and verified backup remain required. Do not repair references by changing historical records wholesale.
- Current contract changes here are clarifications/consolidation, not behavior changes. The RetroArch policy reader is `board/my355/fsoverlay/usr/sbin/zlyme-ra-policy`; `ra-run.sh` calls it. This matches the ownership finding O5 in the capability record. The existing NextUI fallback is not the canonical policy owner. Open limits: 21C–21F not closed, no native product hardware acceptance, HDMI/physical scaling and standalone accounting incomplete, exFAT durability unproven, one receipt slot can lose older evidence, NextUI configuration dependencies remain. The prior source and proposal are committed and reachable. A local bundle at `/home/ale/Projects/zlyme-doc-backups/zlyme-arch-2026-12-16.bundle`, SHA-256 `25797e19507111b858e98cfde91b33126f0d3d26e35d3bccbd9aac9ec46740c0`, records a complete history of `a6d2db9a` and therefore of `bd6f6002`. `git bundle verify` passed. A clone recovered Architecture blob `4782d85f748e05fded1d5232bc5da530f090e904`, including `frames.OdXzvyT8`. The Phase 19 bundles were not replaced. Do not merge this proposal or retire original records until the maintainer accepts the clause review.

## Size

- Phase 21 active Architecture: 139892 UTF-8 bytes.
- Previous proposal Architecture: 146609 UTF-8 bytes.
- This proposed Architecture, after the source corrections: 120036 UTF-8 bytes.
- Reduction from active: 19856 bytes. From the previous proposal's 146609 bytes: 26573 bytes.
- The local review measured 19851 added Architecture bytes against 40055 removed before the policy-owner clarification. That ratio (0.49) already exceeds the ordinary-retirement maximum of 0.20. The complete proposal must also count the positive additions to this review map, as required by WRITING. Recompute gross additions and removals against the active baseline before acceptance. The exception must be explicit, limited to this unit, and include the temporary map.
- The map is a temporary review artifact, not a new permanent architecture or history file. Retire it by the same policy after acceptance.
