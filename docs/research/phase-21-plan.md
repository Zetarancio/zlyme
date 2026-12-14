# Phase 21 plan

Status: development authorized, 2026-12-13, on `phase-21`. Temporary sequencing, not shipped architecture. The maintainer superseded the Phase 20 publication prerequisite for starting development. Phase 20 hardware acceptance stands; release remains a separate operation. Phase 21 stays on `phase-21` until 21J3. No intermediate merge into main, including after 44.6 is published. Release publication and reconciliation of release-only changes stay separate from that merge. 21J3 requires an explicit maintainer authorization. This plan does not grant it. The earlier condition, a merge after 44.6 publication and reconciliation, is replaced by that rule. No authorization to install an OTA, write boot media or change persistent device state follows from this plan.

## Baseline and release isolation

Development base: `3aa3526e88e18413620988d1fa5f6455a1a93c7b`. Installed accepted candidate: `63aae00c8a3078ea7b150286b69082f382a75bea`; SquashFS SHA-256 `c7d8e16601f5b7d4d6a9a473ee78240ecb119ba687215da80dbb586ca3f6821b`. NextUI pin `3aff9c42777bf69ff476601b7011b05f753ba8cd`. The two firmware source revisions differ only in ten documentation files. Buildroot 2026.08.2, pin `cd8011d7c9965e1bcfc9c18d4272943f9c333b68`. See [Phase 20 acceptance](phase-20-plan.md#phase-20g-publication-2026-12-13). At branch creation public release remains 44.5 and [44.6 Build 49059195341](https://github.com/Zetarancio/zlyme/actions/runs/49059195341) is in progress. Do not cancel, re-dispatch or modify that release run. Main and ZLYME_VERSION release inputs remain untouched. Reconcile published source, manifest, hashes and any release-only commits when available, without blocking development on them.

## Scope principle

The maintainer set this on 2026-12-13. It binds every later Phase 21 gate.

ZlymeUI does not reproduce NextUI. It adapts the functionality that is useful and applicable to Zlyme into a simpler frontend that follows Zlyme's engineering principles and architecture. NextUI is a discovery and behavioral reference, not the implementation specification. Useful functionality and valuable user data are preserved. Legacy functionality is improved, consolidated, replaced, or retired where that is justified. An unused upstream feature, an unnecessary SDK interface, a redundant control, a historical implementation detail, or a poor architectural decision is not carried forward for parity. The approved ZlymeUI prototype remains the default visual reference.

The 21A2 matrix and the 21A2.1 ledger are a discovery instrument and an implementation checklist. They are not a mandate. A later gate gives each item one disposition: keep the behavior with the owner it has, redesign the interaction or implementation, consolidate redundant mechanisms, replace a frontend-coupled dependency, keep an independent application, retire it, record it as inapplicable to the product, or leave it open with a named decision and gate. No omission goes unexplained. Exact implementation parity is not required. User state that has value is not removed silently.

The IDs, dispositions, open decisions, and owning gates are in the [capability and state record](phase-21-capability-record.md).

## 21A1 first local task

Verify physical checkout, clean/dirty state and refs, read AGENTS and relevant canonical docs. Use a single local implementation writer on the phase branch. Keep release and development output trees separate; do not overwrite accepted artifacts or reuse a running build output.

Inventory the existing verified local accepted OTA/SquashFS first. Record source and root hash, product config, available Buildroot show-info and package file lists, installed paths, symlinks, ELF dependencies and literal legacy paths. Reuse the documented inventory-configured, list-squashfs-paths and reconcile-rootfs-paths tools in [DEVELOPMENT](../DEVELOPMENT.md); do not infer package ownership or runtime reachability from a path list. If existing evidence lacks the configured graph or necessary rootfs data, the maintainer authorizes one local baseline product build for inspection, using the accepted source (or documentation-only equivalent base), an isolated output directory, pinned toolchain and existing downloads/cache. Build the ordinary product defconfig, not minimal; no unrelated pin changes or broad cleanup. No installation, remote build, release, delta generation or bootloader write. Record exact identity and differences; a rebuilt root is not the installed root. Prefer no build if existing evidence is sufficient. Stop after baseline evidence for engineering review.

## 21A1 evidence, 2026-12-13

Awaiting engineering review. Not closed. No product build was run. The retained product output already held the accepted SquashFS and its target installation list. Configuration-only `show-info` used a temporary output and did not write the retained tree. This section is documentation. The independent post-change reviewer was skipped for that reason.

Checkout started clean at `846e3de0a6527b7179e23aeded86286403544f69` on local `main`. `origin/main` had moved to `3aa3526e88e18413620988d1fa5f6455a1a93c7b`, the release-documentation commit `docs: reconcile 44.6 release contracts with final acceptance`. That commit changes eight documentation files and is the parent of `phase-21`. It was not edited here, and local `main` was not fast-forwarded. `phase-21` is `2d0e36a17882024f6d6fa9bfbda99448b6b651e7`. From accepted source `63aae00c8a3078ea7b150286b69082f382a75bea` to that head is six commits and twelve documentation files. The `phase-21` commit itself changes `docs/ROADMAP.md`, `docs/research/README.md`, and this file. Public release remains `zlyme44.5`, tag `zlyme-44857224770`, target `803664a98875b0c128f16726b8d117e2b1b41e25`. Build run `49059195341` was still in progress on `3aa3526e` when this record was written. It was not cancelled or re-dispatched.

The accepted OTA is a regular file, 732579840 bytes, SHA-256 `5a731c46a5665506e191066cb44520fd4ad1641d7d4802560dc9ea1590c954f0`. Its archive has one regular member named `zlyme`, 678957056 bytes, SHA-256 `c7d8e16601f5b7d4d6a9a473ee78240ecb119ba687215da80dbb586ca3f6821b`. The streamed copy and `output/images/rootfs.squashfs` match that digest. `output/build/packages-file-list.txt` is from the same output, one minute before that SquashFS. Those strings were supplied as one build id. The reconciliation tool does not observe a build, and a matching string is not that proof. The configured inventory is a later `show-info` of this documentation-equivalent tree, so its identifier was recorded as different and license text was withheld.

Buildroot is tag `2026.08.2`, commit `cd8011d7c9965e1bcfc9c18d4272943f9c333b68`, patch `phase-20d6-platforms.patch` SHA-256 `90c39d34c277e4b2a2da980152c79470185e606d1db542fe7501d71dd7f56941`. The local checkout is detached at that commit with that pin applied. The product compiler reports `2026.08.2-dirty` GCC 15.3.0. Product `.config` names `zlyme_my355_defconfig` and Linux `7.3.7`. Isolated `show-info` counts are product 398 entries (258 target, 138 host, 2 rootfs), minimal 178 (70 target, 106 host, 2 rootfs), and ARMHF 95 (33 target, 60 host, 2 rootfs). The external counts, 92, 6, and 4, are BR2_EXTERNAL recipe origin. They are not a fourth install class and are not added to those totals. Product `nextui` is pin `3aff9c42777bf69ff476601b7011b05f753ba8cd`, which is identical to NextUI `zlyme`. Its direct build dependencies include `sdl2`, `zlyme-artbook`, and `zlyme-hdmi`. They are not a runtime closure. `zlyme-armhf-runtime` and `zlyme-box86` resolve to `missing` in that temporary `show-info` because the manifest files are not in the temporary output. The retained `output-armhf` manifests are dated 2026-12-05, SHA-256 `79824e88d7e4c0ebf056f29f1cccfc1cc80759503dfed3c7550f926a592daf62` and `7084d42b2e1bbf1d782353a093f9721f932d400c5ec9dc24b4f0703c31403fcb`. Nothing in the product build directory was found that proves those bytes are the ones inside the accepted image.

`list-squashfs-paths.py` with `output/host/bin/unsquashfs` 4.7.5 listed the accepted image: 12308 regular files, 1278 symlinks, 1069 directories, and no device nodes. Path-list SHA-256 `91ab819877ecebe0f42fdecb0f1c970e2f43fe31ac8c09cd830b84a36201021f`. Reconciliation against the target installation list: 11725 paths in both, 1861 only in the image, 11424 only in the installation list, 82 paths with more than one listed name. The installation-only names are mostly headers, static libraries, man pages, and docs removed before the image, plus the Buildroot marker file. `usr/sbin/nextui-session` and `usr/bin/nextui.elf` are listed as `nextui`. `usr/sbin/zlyme-update` and `etc/init.d/S19ubootmigrate` are in the image and absent from the installation list, which matches board overlay files copied after that list. `post-image.sh` runs `assert-input-rootfs.sh` only when `usr/sbin/nextui-session` is present, so the minimal image does not take that gate. The path list is not byte ownership and not runtime reachability.

`nextui.elf` is aarch64, interpreter `/lib/ld-linux-aarch64.so.1`, and needs `libmsettings.so`, SDL2, SDL2_image, SDL2_ttf, GLESv2, EGL, and libdrm. No RPATH or RUNPATH was recorded. The installed `libmsettings.so` contains `/SharedSettings` and `%s/msettings.bin`. The my355 source defines `SETTINGS_VERSION` 2, separate `speaker` and `headphones` fields, and POSIX shared memory `/SharedSettings`. `zlyme-keylidmon` is a separate ELF that needs `libmsettings.so`. `zlyme-storage` bumps `/run/zlyme/bios-generation` and, when no listed game is running, sends `SIGUSR1` to `nextui.elf`. In pinned NextUI `workspace/all/nextui/nextui.c`, the handler at lines 2230–2233 only sets `libraries_dirty`. The frontend loop at lines 3225–3229 clears that flag, calls `rescanLibraries()`, selects `SCREEN_GAMELIST`, and continues. `rescanLibraries()` at lines 2236–2250 reloads the library, rebuilds the menu, and restores the previous path when it still exists. That is source order, not a device test of a replacement. All 54 `Emus` launchers and all 9 `Tools` launchers source `pak-log.sh` only when that file is readable. Sourcing it is optional for log rotation, which runs only when logs are wanted. After that conditional block, `pak-log.sh` calls `zlyme_library_for` whenever `ROM` is nonempty and `zlyme-library.sh` is readable, and it exits 1 if that call fails. `zlyme_library_for` selects the library, builds the BIOS view, looks up scoped preferences, and chooses and creates the save root. `ra-run.sh` repeats that call when the ROM is not already resolved, and otherwise falls back to `/storage/Saves` and `/storage/Bios`. A standalone launcher that only creates directories, including PPSSPP, does not by itself select that save root. Whether a given launch reaches the helper is conditional on the file being readable and on `ROM` being set. Runtime success of that preparation was not established here. Extracting the mandatory preparation from the log helper remains 21C3. `rcS` runs `S19ubootmigrate` after `S18zlymeupdate`. The archived `post-update.sh` still carries the `zlyme44.6` gate. PortMaster prepare and the PPSSPP SDL3 KMS plus save-bind launcher are present in this source and in the image. Missing PS2 fixtures, unwatched PortMaster play, and unmeasured boot time stay Phase 20 limitations.

The lexical scan of `63aae00c` counted 1550 firmware blobs and 1129 NextUI blobs, with 6561 and 2099 matching lines. The scanner scripts used for that run are SHA-256 `a1d8ffed09050b351517657a594a1fe98c313daea4dcd514b6df5dd710029ef7` and `9560578c9692a338b29be52cf6a682bc15dd854acb79ae0ac1c14dffb140da9b`. `74a452c5` has 1546 tracked firmware files. The four added tracked files are `S19ubootmigrate`, two PPSSPP SDL3 patches, and `scripts/tests/test_uboot_migrate.sh`. The `phase-21` rescan adds one documentation file and eight documentation matches. Source and test class counts do not change. NextUI stays 1129. Local `v1.17.0.tar.gz` and `PortMaster.zip` match the external scanner's expected hashes. The packaged Moonlight client is `moonlight-embedded` `a6bf7154a743d4f74a1b377e730f188352a1b80c`. The December audit's Moonlight input is `nextui-moonlight-pak` `1f0478798c0c8cea0e2b2c7d6cb71c66cdcd2394`, which was not present locally and was not downloaded. Nested archives were not opened. The scan is lexical coverage, not an SBOM or a license audit.

Configured inventory `c702bd0c5b3aa961c3f32ae4cede74f8d713c34bd1a84420535f25d5fdbe9892`. Static package inventory `b1a4289fd725fca04f9459b2f5ae390bc2dfe03715c54679353fb239136e2bbb`. Reconciliation `783ad0a2c88b95583b7244be77b33a49eab25d403e54f196eb6a7f70be7bd656`. Accepted-source audit summary `ee59c0ebf6d7cb593d8f6acdc817a947aecb4ba8d3bb26c329e7cd4ab612934a`. `phase-21` audit summary `1f83972e75c6bcca4c9eb5404a818822df588866f8b9d50e4f05ae6b4c0b1d44`. Persistent card state was not read. No device session was started.

21A1 is accepted as baseline evidence after the library-helper correction above. That acceptance is not a new firmware image and not hardware acceptance. The ARMHF manifest provenance limit, the unread card state, and the unproven runtime of library preparation stay open and belong to their later gates.

## 21A2 evidence, 2026-12-13

Accepted on 2026-12-13 as planning and discovery evidence, with the limits in this section and the corrections under 21A3. It is not hardware acceptance. No firmware image, device session, or private implementation was added. The reconciled matrix stays outside this repository. Its SHA-256 is recorded in the task report, not repeated here as a substitute for the matrix.

`pak-log.sh` remains the mandatory library-preparation path for a launcher that sources it with a ROM. Extraction of that preparation is still 21C3. The library refresh path is source-only: `zlyme-storage` sends `SIGUSR1`, NextUI sets `libraries_dirty`, and the frontend loop then calls `rescanLibraries()` and returns to the game list.

The product has nine Tool launchers. Eight are the preview's Tool entries: USB Transfer, Overlays, ZcrapeGoat, Moonlight, Music Player, Files, PortMaster, and RetroArch. Settings is the ninth launcher and is the rail, not a Tool tile. WHDBoot stays removed. `minui-list` and `minui-presenter` are helpers, not tiles. The Moonlight tile runs the vendored `moonlight-pak` UI and streams with the image's `moonlight-embedded` binary at `a6bf7154a743d4f74a1b377e730f188352a1b80c`. The historical pak repository was not treated as that binary.

Quick Menu keeps seven exclusive controls: the Wi-Fi, Bluetooth, SSH, Samba, and Syncthing toggles, plus volume and brightness. Settings keeps the detail pages and does not regain the nine approved Appearance removals. Existing `zlyme-audio`, `zlyme-wifi`, `zlyme-ctl`, `zlyme-net-services`, `zlyme-update`, `zlyme-storage`, and `zlyme-reset` remain the owners. A command's presence is not proof of every proposed interaction. Backup and restore, RetroAchievements storage, resume compatibility, and the Bluetooth sampling-rate effect stay unresolved in this section. 21A5, dated 2026-12-13, decides the account and the configuration backup. Resume compatibility and the Bluetooth sampling-rate effect stay unresolved. Eject can ignore an unmount error. Orphan cleanup can be wrong when a card is missing. Those findings are not fixed here.

PortMaster's engine root and game library, PPSSPP's SDL3 KMS and save binds, and the version-gated 44.6 bootloader write stay as accepted Phase 20 behavior. 21A3 owns the per-key map. 21C extracts frontend-coupled helpers. 21E and 21F own the library and settings presentation. 21G owns retained tools. No native action was wired.

## 21A2.1 coverage, 2026-12-13

Accepted on 2026-12-13 as planning and discovery evidence, with the corrections under 21A3. The extended ledger is local evidence. This section is the sanitized record as it was written. The sentences that 21A3 corrects are marked.

`show.elf` is the message display. `nextval.elf` exports NextUI configuration as JSON through `CFG_init` and `CFG_get` or `CFG_print`. It is not a message helper. ZcrapeGoat's recipe does not list `nextui` as a Buildroot dependency, and it still compiles against `package/system/nextui/apostrophe/include`. The Moonlight UI is a separate prebuilt `moonlight-pak`. Those two Apostrophe consumers are not shown to be the same revision.

`rcS` runs `S19ubootmigrate` after `S18zlymeupdate`. The architecture whitelist now includes it. `PORTS.pak/launch.sh` does not exec the game. This section first said that two source comments still claimed it did. That was wrong. Only `pak-launch.sh` had one, and `zlyme-portmaster-mounts.sh` never did.

The pinned NextUI tree has 1129 tracked files. `nextui.mk` builds `nextui.elf`, `settings.elf`, `show.elf`, `nextval.elf`, `libmsettings.so`, and the Zlyme helpers, and it deletes any installed `minarch.elf`, `keymon.elf`, and `gametimectl.elf`. Minarch, minput, batmon, audiomon, bootlogo, clock, show2, syncsettings, ledcontrol, and the game-time tools are present in that tree and are not selected by this recipe. my355 function buttons `BTN_FN1`, `BTN_FN2`, and `BTN_FN3` are `BTN_NONE`. Resume is `BTN_X`. Brightness chord is MENU. There is no volume modifier button.

Presenter and list are separate packages. Their READMEs describe the public flags. Shipped callers are USB Transfer and Overlays, which use a subset. Presenter's initialized timeout is 0. A source comment that says the default is 1 does not match that initializer. Exit 3 exists in the presenter enum and is absent from its README list.

The private preview simulates the eight Tool workflows and does not wire production backends. Search, favorites, and resume compatibility remain unresolved. No percentage is claimed. The denominator is the component list, the settings screens that this recipe compiles, the presenter and list public flags, and the architecture contracts named in the ledger.

## 21A3 evidence, 2026-12-13

This section was awaiting engineering review. Accepted on 2026-12-13 as planning and architecture. That acceptance is not implementation and not hardware acceptance. The maintainer reports that the engineering reviewer matched the six ledger hashes named under 21B source. The migration sentences later in this section are the 21A3 recommendation as it was written. 21A4 supersedes the load-from-temporary-file rule, the treatment of a missing file as a finished migration, and the lossless-rollback wording. The inventory sentences stay. This is a design and an inventory. No migration code exists, nothing was migrated, and `/storage/.config/zlyme-ui/` is not created by any shipped program. No card, credential, token, or device was read. Every statement about state is from source at firmware `63aae00c8a3078ea7b150286b69082f382a75bea` and NextUI `3aff9c42777bf69ff476601b7011b05f753ba8cd`. It does not describe what a card contains. The per-entry state ledger is local evidence. Its sanitized index is the [capability and state record](phase-21-capability-record.md).

Corrections to 21A2.1:

- NextUI's battery percentage is a setting that defaults to on. The approved ZlymeUI default theme always shows the percentage. Those are two statements. The earlier text gave only the second.
- The replacement frontend is not exempt from measurement. First frame, idle wakeups, memory, and input-to-frame time are measured at 21B, 21D, and 21I against one baseline capture of the accepted image. The accepted boot order is not retested for its own sake.
- `minui-presenter`, `minui-list`, and Music Player call the NextUI input and power families and libmsettings, not only its drawing code. Music Player also reads the NextUI theme colors and font and can set the font. Retiring NextUI needs a neutral owner for each of those before 21G can remove the three programs' dependency.
- The settings section has 17 rows. The architecture section has 14 contracts, not 13.
- The stale exec comment was in `pak-launch.sh` alone. Commit `2358b60c` corrects it. That commit changes a comment and no behavior.

Automatic resume, the Bluetooth sampling-rate limit, controls with no effect on the Flip, and interfaces kept only for third-party NextUI programs are candidates for redesign or retirement. They are not required features.

Inventory. `minuisettings.txt` holds about sixty keys in one file that `CFG_sync` rewrites in place, with no temporary file and no lock. `ra-run.sh` parses it, `zlyme-card-defaults` edits it with `sed`, `nextval.elf` exports it, and `zlyme-reset settings` deletes it. Thirteen keys have no effect in the programs this recipe builds for the Flip, four are second copies of a value another owner holds, and eight belong to the approved Appearance removals. No stored key for text size was found at this pin. The RetroAchievements account, password included, is in the same file.

libmsettings keeps a 36-byte record in `msettings.bin`, mapped as `/SharedSettings` and hosted by `zlyme-keylidmon`. Brightness and two volume steps are the fields in use. Contrast and saturation are forced to zero at start, and the jack, HDMI, and sink fields are runtime facts. libmsettings is the only caller of `zlyme-audio setSystemVolume` in this tree. `audio.conf` therefore holds the percent last applied, and a libmsettings client overwrites it when it starts. One level has two stores. 21C2 chooses the owner. This gate does not.

Recents, the per-game preference file with its lock, and the saved recent-game image are frontend state under `.config/nextui/shared`. Collections, name maps, artwork, and palettes are user content on the library or the card. Resume markers have no production writer, because minarch is not built. The 18 `zlyme-ctl` flags, the proxy, credentials, radio state, calibration, update staging, and recovery state already belong to `zlyme-*` owners under neutral paths. The timezone is the exception: `zlyme-timezone` keeps it under `.config/nextui/shared`.

Fifty stock launchers run with `HOME` set to `.config/nextui/my355`. VTree, PICO-8, Wine, Flycast, Dolphin, OpenBOR, and the Overlays tool keep state under the legacy tree without being frontend state. Each needs a neutral path and a copy before 21J.

Recommended target, for 21A4 and 21A5 to confirm: line-oriented text files under `/storage/.config/zlyme-ui/`, with a kind and schema line first and a completeness line last. Settings, theme options, per-game preferences, the achievements account, recents, and a migration record are separate files. ZlymeUI is the only writer. A launcher gets what it needs through a session file under `/run/zlyme` and through `zlyme-library.sh`. A write is a temporary file, `fsync`, rename, and directory `fsync`, and the reader falls back from target to temporary file to defaults. Unknown keys survive a rewrite. A file with a higher schema is read-only. There is no database, daemon, interpreter, or persistence framework.

Migration design: copy, validate, publish, switch. Legacy files are read and never written. A file is published only when its target is absent, so the frontend's later changes are not overwritten. The migration record is written last, and without it the next start repeats the work. Card removal, a full or read-only volume, power loss, and a malformed source leave the source untouched and the frontend on defaults. There are no dual writes and no legacy symlinks. Switching the frontend back, and installing an older firmware, both find the legacy files as they were. Removing the legacy tree is 21J and needs its own authorization. A file nothing recognizes is left in place.

The Settings backup archives all of `/storage/.config`, stored credentials included, onto the shared volume, and restore unpacks over live files. 21H replaces it with an allowlist that excludes secrets and a staged restore. 21A5, dated 2026-12-13, supersedes that allowlist: the configuration archive includes credential files, and the staged restore stays.

`scripts/tests/test_persist_paths.sh` forbids a shell `zlyme_migrate_tree`. The design keeps that test. The import is frontend code that 21H adds with its own tests and synthetic fixtures.

Three questions wait for the maintainer in this section: whether the achievements password is kept, whether speaker and headphone volume stay separate, and whether any backup may contain credentials. 21A5, dated 2026-12-13, answers them. Rename durability on the storage volume, the trees emulators create under the legacy `HOME`, the allowed ranges of retained settings, and the Moonlight UI's state location are not established.

## Isolation and final integration

The maintainer set this on 2026-12-13. It binds the rest of Phase 21.

Two Phase 20 identities stay distinct. Later commits do not rewrite either one.

| identity | record |
| --- | --- |
| Hardware acceptance | Source `63aae00c8a3078ea7b150286b69082f382a75bea`, root SHA-256 `c7d8e16601f5b7d4d6a9a473ee78240ecb119ba687215da80dbb586ca3f6821b`. Publication is a separate identity. |
| 44.6 release source | `3aa3526e88e18413620988d1fa5f6455a1a93c7b` on `main`. It differs from the hardware source by documentation. The artifact hash waits for Build 49059195341, which was still in progress when this section was written. |

After that build publishes, the recommendation is one archival ref, `phase-20-44.6`, at the published source commit. The hardware-acceptance commit stays reachable as itself. This task does not create or move that ref.

Commits on `phase-21` are development. Commits that land on `main` after the branch point and are not in `phase-21` are release-only. Reconciliation copies a release-only change onto `phase-21` only when it is release identity or documentation, and the record names both commits. No force push and no history rewrite.

Before any merge, 21J3 compares the published 44.6 source with the integration commit: the diff, the defconfigs, the architecture and contract documents, the tests that were added, deleted, or changed, the license and provenance records, and the acceptance evidence. A weakened test is listed with the contract it still protects. The merge still waits for a separate maintainer authorization.

## Documentation integrity

The canonical documents remain the policy. This section names the rules that already apply and the two gaps.

`docs/WRITING.md` keeps historical text in place, requires a dated note when a later decision supersedes a sentence, and refuses retirement of `AGENTS.md`, the engineering principles, the architecture documents, and the other canonical contracts without a clause-level review. An accepted behavior change updates the owning document in that same change. `docs/ENGINEERING_PRINCIPLES.md` section 26 keeps a regression test that can still fail for a distinct reason, and deleting one is a behavior change. `docs/AUDITING.md` requires the evidence before a regression check is removed. `AGENTS.md` skips the post-change reviewer for a typo, a comment, a documentation-only edit, or behavior-neutral metadata.

Phase 21 adds this operating rule, in this plan, until a later accepted edit carries the two clauses below into the canonical files:

- `docs/ARCHITECTURE.md` and the other current-state documents describe the branch as it is, including NextUI remaining the frontend during the migration. This plan owns proposals. A proposal is not written into those documents as shipped behavior.
- An accepted checkpoint updates the implementation, the affected contract, the tests, and the owning document together.
- A failed test is not a reason to weaken the contract it protects. An interface change updates a test to the new contract and keeps a check that the new contract still forbids.
- The documentation-only reviewer skip does not cover a change that alters a requirement in the canonical files named above.

The two clauses below were proposed here. They were applied on 2026-12-13 in `AGENTS.md` and `docs/ENGINEERING_PRINCIPLES.md`. The proposal text stays as the record of what was proposed.

Existing `AGENTS.md` sentence: "A typo, a comment, a documentation-only edit, or a behavior-neutral metadata change may skip it." Proposed addition: a change to `AGENTS.md`, `docs/ENGINEERING_PRINCIPLES.md`, `docs/ARCHITECTURE.md`, `docs/architecture/audio.md`, `docs/WRITING.md`, `docs/AUDITING.md`, `docs/DEVELOPMENT.md`, `docs/DEVICE_PORTING.md`, `docs/UPSTREAMS.md`, `docs/OPERATIONS.md`, or `docs/MAINTENANCE.md` is not that exemption when it changes a requirement. Wording that leaves the requirement the same may still skip the reviewer, and the commit says why. The affected invariant is that a contract change is reviewed. Enforcement is the reviewer `AGENTS.md` already names.

Existing `docs/ENGINEERING_PRINCIPLES.md` section 26: "A regression test stays when it can fail for a distinct reason. ... Deleting one is a behavior change." Proposed addition: an interface change updates the test to the new contract and does not drop a check the new contract still forbids. A failing test is not a reason to weaken that contract. The affected invariant is that tests protect contracts. Enforcement is review of the test diff, together with the regression-check evidence in `docs/AUDITING.md`.

## 21A4 evidence, 2026-12-13

This section was awaiting engineering review. Accepted on 2026-12-13 as architecture. That acceptance is not implementation and not hardware acceptance. No production code, package, import, build, or device session was added. `/storage/.config/zlyme-ui/` is still not created by any shipped program. NextUI remains the frontend. The private draft was read and not modified. Nothing from it was copied into this repository.

### Persistence

The 21A3 inventory stands. The publication design is corrected as follows. 21A5 can still reject the file format.

A temporary file is never loaded. The writer validates `<file>.tmp` and only then renames it to `<file>.ready`. The live file wins when it validates. `<file>.ready` is the recovery source when the live file is missing or invalid. `<file>.tmp` is discarded. `fsync` and `rename` are not a claim about exFAT. 21H tests power loss on the storage volume. 21A5, dated 2026-12-13, supersedes the sentence that loads `<file>.ready` when the live file is missing. A `.ready` file is loaded only when the committed generation record names it.

`settings.conf`, the named theme file, `prefs.tsv`, `recents.tsv`, and `ra.conf` are one generation. `migration` is written last and is the only success record. A missing file, a partial `.ready` set, or a stop before that record is a failed upgrade. Defaults may run for that boot, and the failure stays visible. A clean install is the case with no legacy sources and no staging, recorded as `clean`. 21A5 supersedes "defaults may run" as the only result of a partial publish: existing live files stay, and defaults apply only to a file that has no live copy. The failure stays visible.

The importer does not write legacy files. NextUI and the OS helpers that already edit those files still can, for as long as NextUI is installed. After the generation commits there is no second import. The two trees are not kept equal.

Rollback is not lossless. An older firmware and the old frontend both read the legacy paths as they are at that boot. They do not recover ZlymeUI edits, and they do not recover a pre-migration snapshot unless 21H made one and proved the restore. The recommended mechanism is a quarantine copy taken before the first publish, written by neither frontend. It is untested.

The offline achievement cache can be fetched again. The ledger cannot. `ra_offline.h` makes an unlock record the source of truth until a sync acknowledgement. Minarch appends those records and is not built. `settings.elf` links the same objects and can still submit a ledger that is already on the card. 21H leaves `ledger.bin` in place. 21J1 deletes it only after a reader reports no pending unlock, or the user confirms. The cache is not progress and may be dropped at 21J1.

ZlymeUI migrates only its own files. OS and application state stay with their owners. One later helper may sequence those owners. It is not a general tree rewriter, and `test_persist_paths.sh` still forbids `zlyme_migrate_tree`.

Reset, import, and restore of the frontend root are modes of the frontend writer, using one lock under `/run/zlyme` and the same publish sequence. `zlyme-reset` calls that mode. It does not delete the new root by pathname.

The selected representation is `key=value` text, and tab-separated rows for the two tables, with a schema line and an `end` line. A database was rejected. JSON was rejected because it needs a library C++17 does not have. Unknown keys survive. A higher schema is read-only.

Q1, Q2, and Q3 were open recommendations in this section. 21A5 records the decisions. Q2 asked for two volume levels under `zlyme-audio`. That command stores one percent today.

### Frontend boundary

ZlymeUI is the presentation and the frontend domain. It calls existing OS commands through narrow C++17 adapters. An adapter uses a fixed executable path and a validated argument vector. It does not build a shell command, and there is no adapter that runs an arbitrary shell string.

SDL3 input, drawing, image decoding, and navigation stay in the process. A frame does not spawn a process. A long operation runs off the event loop and has a cancel path. Status polling is bounded. The private draft's host build already has no idle timed redraw; the firmware program has to meet that same bar at 21D and 21I.

No backend daemon, IPC framework, plugin loader, or service registry is added. PipeWire, InputPlumber, and direct DRM/KMS stay as they are. Backend replaceability is the adapter boundary. It is not permission to replace those subsystems.

`zlyme-governor` is installed by the NextUI package and contains my355 policy. Moving that script to a neutral package is 21C2 or 21J1. The frontend still calls the command.

Commands that exist, and the adapter each one implies:

| owner | verbs that exist | adapter | gap | gate |
| --- | --- | --- | --- | --- |
| `zlyme-audio` | `status`, `get`, `set {auto,codec,hdmi,bt}`, `getSystemVolume`, `setSystemVolume` | read the route and the saved percent; set either | one percent, not two jack levels; `setSystemVolume` returns before apply | 21C2, 21F |
| `zlyme-wifi` | `scanlist`, `list`, `enable`, `disable`, `connect SSID [psk]`, `disconnect`, `forget SSID`, `status`, `country` | saved flag is `zlyme-ctl`; association is `status` | scan and connect need a bound runtime and must not log the PSK | 21F |
| `zlyme-bluetooth` | `save`, `restore`, `adapter-on`, `adapter-off`, `agent`, `agent-stop` | adapter power and the saved store | pairing and connect are `bluetoothctl` in current callers, not this command | 21F |
| `zlyme-ctl` | `get`, `want`, `set`, `toggle`, and the `apply-*` verbs | `get` is the saved flag; `want` is the boot value | several `apply-*` verbs are not a result the UI can show without reading the target | 21F |
| `zlyme-net-services` | `apply`, `start` | request SSH, Samba, Syncthing | saved and effective differ; the worker is asynchronous | 21F |
| `zlyme-storage` | `start`, `add`, `remove`, `eject`, `status`, `classify`, `libraries` | library list and eject | eject can ignore an unmount error | 21H |
| `zlyme-storage-format` | `list`, `format DEV exfat\|ext4 [LABEL]` | destructive format | revalidate the device immediately before the write | 21H |
| `zlyme-update` | `queue`, `apply`, `verify`, `status`, `cancel`, `dry-run`; `uboot` is manual | queue and status | download and apply are long; cancel has to be the command's own verb | 21F |
| `zlyme-reset` | `settings`, `factory`, `portmaster` | call the matching verb after a second confirmation | frontend root goes through the frontend mode once it exists | 21H |
| `zlyme-halt` | `poweroff` or `reboot` | the session calls it | a failed `/storage` unmount still continues | 21I |
| `zlyme-governor` | `smart`, `play`, `heavy`, `idle`, `emu <tag>` | launchers pass the tag | implementation is my355-specific inside the NextUI package | 21C2 |
| `zlyme-gamepad-cal` | `show`, `restore` | read and restore | the usage line has no capture verb | 21F |
| `zlyme-usb-transfer` | usage: `start`, `stop`, `status` | the four states `off`, `waiting`, `bound`, `partial` | the dispatcher also accepts `reap`, `link`, and `link-once`; those are not frontend verbs until 21G reads them | 21G |
| `zlyme-timezone` | `ensure`, `apply ZONE` | settings pass the zone name | the files still live under the legacy directory | 21C2, 21H |
| `zlyme-led` | `apply` and the named patterns | the policy verb | samples and the 0% shutdown stay in the daemon | 21F |
| `zlyme-proxy` | `get`, `set`, `test` | the settings page | no credentials in the file | 21F |
| `zlyme-ssh-auth` | `get`, `set` on stdin, `clear`, `apply` | set and clear; do not render the stored secret | About's current display is `dec.about` | 21F |
| `zlyme-hdmi` | query when `ZLYME_HDMI_720P=1` | read the active mode | a normal boot does not set that gate | 21F, 21I |

Brightness has no `zlyme-*` command. libmsettings writes it. 21C2 adds one narrow owner or extends an existing one. The frontend does not open the backlight device. No name is reserved here, because the command does not exist.

Every adapter shares these rules. Arguments are explicit. The result distinguishes the saved request from the effective state. Missing hardware is a result, not a crash. A hung helper is killed on a bound timeout and its process group is collected. Destructive verbs require a fresh confirmation. Secrets are not logged.

### Tools and the SDK

Native tool screens use the ZlymeUI stack. Apostrophe, `minui-presenter`, `minui-list`, `nextval.elf`, `show.elf`, and the NextUI graphics and configuration objects have no live dependency at 21J1. Useful behavior is kept. The widget API is not reimplemented. Arbitrary NextUI PAK compatibility is not a product requirement. User systems, tools, launchers, and user data stay.

| tool | production disposition |
| --- | --- |
| USB Transfer | Native screens over `zlyme-usb-transfer`. Keep `waiting`, `bound`, host `configured`, and teardown. Presenter goes. |
| Overlays | Native catalogue, selection, preview, and install. Keep the download and install mechanism. List and presenter go. |
| ZcrapeGoat | The recipe license is MIT. Keep scraping, mapping, downloads, cheats, and the queue behind a narrow interface. Replace the Apostrophe presentation. Apostrophe's own sources are MIT; that does not keep the dependency. |
| Moonlight | Keep `moonlight-embedded` at the pinned commit. Native discovery, pairing, selection, and launch are the proposal. The prebuilt `moonlight-pak` UI and its pairing-state location stay until that provenance is resolved. |
| Music Player | The recipe license is MIT. Keep playback and podcast behavior. Remove the NextUI SDK calls without rewriting the decoder. |
| Files | Stays an application. Its config leaves the NextUI directory. |
| RetroArch and PortMaster | Unchanged applications. Phase 20 launch behavior stays. |
| `nextval.elf` | Retires when ZcrapeGoat no longer needs the JSON export. |
| `show.elf` | Replaced by the frontend's own message display. |

### Package

Two shapes were compared.

One Buildroot package, `package/system/zlyme-ui/`, in this repository. Inside it: a host-testable core with no SDL, the RmlUi and SDL3 presentation, the frontend domain, native tool screens, one adapter translation unit per command, and theme resources with a built-in fallback. my355 facts stay behind the adapters or a board file. OS commands stay where they are. Host tests compile the core the way `scripts/tests` already compiles small programs. The target ELF links Buildroot's SDL3, a pinned RmlUi recipe added at 21B, FreeType, and GLES. This is the recommendation. 21A5 has to accept it before any source is added.

A pinned external repository, on the NextUI pattern, was the alternative. It is rejected for production while the draft is private, because a production build cannot depend on a private GitHub repository or private CI credentials. Splitting the package into core, tools, and theme packages is also rejected: nothing else links those pieces, and the extra recipes are a framework without a second consumer.

The private CMake file fetches SDL `4efb4a0d` (3.4.22), SDL_image `11154afb` (3.2.4), and RmlUi `ba95ffe` (6.3) with FetchContent. That is desktop research. The firmware build does not use it. RmlUi is not a package in this tree today. SDL3 is.

The private draft has no root license. Its source is not importable on that basis. Fonts found there carry SIL OFL 1.1 notices: Atkinson Hyperlegible, Mulish, Rubik, and DejaVu Sans with its license text. Device memory for those faces is unmeasured. The Art Book pictures are already owned by `package/system/zlyme-artbook` under CC BY-NC-SA 2.0. They are not imported again from the draft. Palette values in the draft are marked as NextUI data under PolyForm Noncommercial 1.0.0. They are not copied into a new package. `dec.theme-colors` decides the theme's own roles. 21A5 is the import manifest: one row per file, its license, its notice, and an explicit yes or no. No row was approved here.

## 21A5 adoption dossier, 2026-12-13

This dossier was awaiting approval. Closed on 2026-12-13 for the selected files in the 21B source section. The maintainer licensed original ZlymeUI work as MIT. That grant does not cover third-party code, fonts, artwork, or generated data. No file whose provenance is unresolved was copied. NextUI remains the frontend. Phase 21 stays on `phase-21` until 21J3. This dossier does not wait for 44.6 publication.

### Decisions

Q1. The RetroAchievements username, plaintext password, and token are kept. The maintainer accepts the storage risk. They move to a frontend account file under `/storage/.config/zlyme-ui/`, apart from theme and ordinary settings. That file is omitted from general settings exports, logs, diagnostics, command arguments, fixtures, and Git. Authentication, reauthentication, and an explicit clear remain. `ledger.bin` stays until a reader reports no pending unlock or the user confirms deletion. The earlier recommendation to drop the password is superseded.

Q2. Speaker and wired-headphone volumes are independent saved levels. Authority moves to `zlyme-audio` at 21C2. The UI uses the audio adapter. The levels survive jack changes, reboot, suspend, and another application's launch. HDMI and Bluetooth remain routes under the PipeWire contract and do not gain saved volume profiles. libmsettings and the single `audio.conf` percent stop being a second authority. `zlyme-audio` stores one percent today. No audio code changes in this task.

Q3. A configuration backup includes the credential files in its scope. The maintainer accepts the confidentiality risk. The archive does not redact them. The UI warns that the backup contains sensitive information and that exFAT stores no protecting mode. The scope is frontend, service, and application configuration. It is not the whole card. Restore is staged, validated, and published by each owner. It does not unpack over live files. Implementation remains 21H. The shipped backup is still the full `.config` archive. The recommendation to omit secrets is superseded.

### Persistence

A validated file is a candidate. `migration` commits a generation by naming each expected file and that file's size and SHA-256. `.staging/` and `<file>.tmp` are never loaded. A `.ready` file is loaded only when that record names it. A partial set is a visible failure. Every existing live file stays, and that file is the last known-good copy. A file with no live copy uses defaults for that boot. This is the recovery rule. The 21A4 sentences that load an unnamed `.ready` file, or that boot entirely on defaults after a partial publish, are superseded above.

A routine settings save after migration rewrites one file: temporary file, validation, then replace that live file. It does not rewrite the other files or `migration`.

The text format is UTF-8, LF, no NUL, a schema line first, and `end` last. A value is the rest of the line after the first `=`. The escapes are `\\`, `\n`, `\r`, and `\t`, which is how a credential can contain those characters. A duplicate key makes the file invalid. Unknown keys are kept. A higher schema is read-only. A line over 1024 bytes or a file over 64 KiB is invalid. The reader is C++. No shell sources the file. Power loss on exFAT is unproven until 21H. Each owner migrates its own state. There is no permanent dual write and no legacy symlink.

### Private draft

The draft at `d9936f6ac74c40859b05e80375e8fb5e3538c934` was read and not modified. Its index matches that commit, 158 files. It has no root license. That absence is not a grant, and this dossier does not choose a license for the original code.

Conflicts to reconcile when the private notes are next edited:

- `DESIGN.md` describes the backup preview as ordinary choices and never secrets. Q3 includes credential files in the real configuration backup. Fixtures stay synthetic.
- `USE_CASES.md` H08 forbids leaking credentials. That covers logs and exports. It does not omit credential files from the archive.
- The draft has one volume. Q2 has two levels at `zlyme-audio`.

### Package and the first tracer

The package is `package/system/zlyme-ui/` in this repository. It is not a Buildroot site pointing at the private repository. Inside it, after approval: a host-testable core with no SDL, the RmlUi and SDL3 presentation, the frontend domain, native tool screens, one adapter translation unit per existing command, and theme resources with a built-in fallback. Adapters use fixed paths and argument vectors. There is no shell-string adapter, backend daemon, plugin loader, or compatibility SDK.

Target dependencies are Buildroot's SDL3 3.4.22, FreeType, GLES, and libdrm. That SDL3 release is the dependency this dossier recorded. The 2026-12-13 pin below replaces it with `d106d0adf6cec2849368d9cf1c786c23802a4e25`. SDL_image is added only if the tracer decodes PNG and JPEG through it. RmlUi is a new pinned package at `ba95ffe8bfb6370efb2cdcca927eaad4710c5413`, whose `LICENSE.txt` is the MIT license with the copyright notices of CodePoint Ltd, Shift Technology Ltd, and The RmlUi Team. The recipe installs that file. Lua bindings stay off. The desktop FetchContent block is not the firmware build. The GL3 probe is not the Flip renderer.

21B, when authorized, is an opt-in tracer. NextUI stays the default. The session starts the tracer only when that opt-in is set. Acceptance on the Flip is a 640×480 frame, both libmali and Panfrost, controller input, DRM release and reacquire back to NextUI, a clean exit, and measured first-frame time, memory, and idle against one baseline capture. The existing frontend and the minimal image still build and still pass their current checks. The minimal image does not gain a frontend. None of that is built here.

### Import manifest

158 tracked files. 118 exclude, 34 defer, 5 regenerate, 1 adapt. Nothing is imported. The per-file blob list is outside this repository, at the attachment `21a5-import-manifest.md`, SHA-256 `d5a7197e3888ddb8dff6d847ebf423158c6f85d80b5de3b3118f822c7a49ebe3`. It is not a private source file. Every deferred, regenerate, and adapt path is named here.

Defer, pending a license declaration or a notice:

`native/appearance.h`, `native/artwork-backend.h`, `native/controller-demo.h`, `native/demo-library.h`, `native/game-menu.h`, `native/main.cpp`, `native/maintenance-demo.h`, `native/model.h`, `native/model-test.cpp`, `native/settings-workflows.h`, `native/tool-session.h`, `native/tool-workflows.h`, `native/update-deadline.h`, `native/update-deadline-test.cpp`, `native/theme/main.rml`, `native/theme/style.rcss`, `native/theme/tokens.rcss`, `native/theme/list-row-label.rml`, `native/theme/value-bar.rml`, `native/theme/opacity-probe.rml`, `native/theme/reference-probe.rml`.

Fonts, each with its own notice. The deferred paths are `native/theme/fonts/atkinson-regular.ttf`, `native/theme/fonts/atkinson-bold.ttf`, `native/theme/fonts/dejavu-sans.ttf`, `native/theme/fonts/DejaVu-LICENSE.txt`, `prototype/fonts/Atkinson-OFL.txt`, `prototype/fonts/Mulish-OFL.txt`, `prototype/fonts/Rubik-OFL.txt`, `prototype/fonts/mulish-medium.ttf`, `prototype/fonts/rubik-regular.ttf`, and `prototype/fonts/README.md`. Atkinson is SIL OFL 1.1, copyright 2020 Braille Institute of America, Inc. Mulish Medium is SIL OFL 1.1, copyright 2016 The Mulish Project Authors. Rubik Regular is SIL OFL 1.1, copyright 2015 The Rubik Project Authors. DejaVu Sans is the Bitstream Vera license, with DejaVu changes stated as public domain and Arev glyphs copyright Tavmjong Bah. It is not the SIL OFL. The WOFF2 files are browser encodings and are excluded. Device memory for the faces is unmeasured.

The seven theme concepts stay deferred, in two labs, and are not the default design: `prototype/templates/README.md`, `prototype/templates/zlyme-theme-lab.html`, and `prototype/templates/zlyme-wild-lab.html`.

Regenerate, and do not treat the current blob as source: `native/settings-data.h`, `native/generate-settings-data.cjs`, `native/theme/icons.png`, `native/theme/generate-icons.py`, `native/theme/generate-sample-art.py`.

Adapt: `native/CMakeLists.txt`, by replacing FetchContent with the Buildroot dependencies above.

Exclude, as sets: the private design documents, CI workflows, research scripts, the browser prototype, `native/palette-data.h` and its generator, `native/gl3-reference-probe.cpp`, `native/tests/`, and `prototype/artbook/` plus its preview sheets. Art Book stays in `package/system/zlyme-artbook`. Palette data stays out. Its LICENSE blob equals the NextUI pin LICENSE. Amiga WHDBoot art is in the draft and is not a product tool.

## Final retirement

At the end of Phase 21 the running system has no live dependency on NextUI, MinUI, or Apostrophe. Credits, notices, provenance, and historical documents stay. Legacy path strings that an upgrade from zlyme44.6 still has to read stay inside the migration reader and its fixtures. 21H and 21J1 decide that exception. 21J2 checks the documents. 21J3 is still the merge, and it needs its own authorization. 21B does not rename or delete the current frontend.

## 21B source, 2026-12-13

Not closed. A local product candidate was built on 2026-12-13 from `72be53ce` in the retained `./output` tree. The OTA is `zlyme-my355-20261213-archive-pre-phase-19-docs-262-g72be53ceb2b2.tar`, 733726720 bytes, SHA-256 `5147e4e3ead5016b0ed035be3926357ccc7c0d9091ddd8909686a7fe4b39822b`. Its `zlyme` member matches rootfs SHA-256 `a3192d9b7b80b42aa414751a359cdf1a811a9708bc0668d142add7feccdf7e8c`. The accepted 2026-12-12 archive is still `5a731c46a5665506e191066cb44520fd4ad1641d7d4802560dc9ea1590c954f0`. The candidate has not been installed or run. NextUI remains the default frontend. The product defconfig selects `rmlui` and `zlyme-ui`. The minimal defconfig does not. No init script starts `zlyme-ui`.

That first candidate stays as historical evidence. It is superseded for hardware testing. The replacement, built the same day from `65a60f4f6c47461a16f7138bc814698dc97e6d8b` after the exclusive capture and launcher corrections, is `output/images/zlyme-my355-20261213-archive-pre-phase-19-docs-264-g65a60f4f6c47.tar`, 733726720 bytes, SHA-256 `5a8d36f68f52f9dbc892e8df18ae614d12b34b58de70fdef1f398b477fd80918`. Its `zlyme` member matches rootfs SHA-256 `8344b481478cbd40417be5195ec8dc3c8085e58387b5e56175a75c3daf150fb1`. It has not been installed or run. Use that archive for the hardware check. The earlier archive and the accepted 2026-12-12 archive were still intact after this build.

Update, 2026-12-13, later the same day. The replacement was installed. `/boot/zlyme` matched `8344b481478cbd40417be5195ec8dc3c8085e58387b5e56175a75c3daf150fb1`. One present left the panel black on libmali and on Panfrost. The readback was the expected pattern, and `Esmart0-win0` was scanning a framebuffer allocated by `zlyme-ui`. A 600-frame Panfrost run showed the pattern and created a second DRM framebuffer. One present with no readback stayed black and created only one. `SDL_KMSDRM_ATOMIC=0` did not change the single-present result. `first-present-ms` is the return from `SDL_RenderPresent`. That function returns true even when the GLES present reports failure, so the number is not a scanout time. Each run returned to NextUI with status 0 and no cleanup latch. This is not acceptance. The local notes are in `output/phase-21b-hardware/`.

The black single frame comes from recreating the GBM surface on the first swap. Window creation builds the surface, then `ApplyWindowFlags` calls `SDL_SetWindowFullscreen(false)` and marks it dirty even though the mode is still 640×480. The first swap destroys the rendered surface and scans a new one. A second rendered frame draws into that replacement, which is why the 600-frame run and a two-frame hold became visible. The stable correction is `d106d0adf6cec2849368d9cf1c786c23802a4e25` on SDL `release-3.4.x`, a cherry-pick of `88a6d99667754a3b39b67319ab83c8e4313ee24f`. It skips that recreation when the mode is unchanged. A private build of SDL 3.4.22 plus that patch, loaded only by the tracer, kept the surface and showed one frame twice on Panfrost and twice on libmali. The installed `/usr/lib/libSDL3.so.0.4.22` was not replaced. That private library is not the production pin. The maintainer rejected a cherry-pick. The product pin is the whole `release-3.4.x` tree at `d106d0adf6cec2849368d9cf1c786c23802a4e25`, five commits ahead of release `3.4.22` (`4efb4a0d95e8187a77f2574d197e6843e483c5bf`) and zero behind. The sources declare `3.4.23`. A second rendered frame and a periodic redraw were not adopted. The complete snapshot has not been run on the Flip. Manual PPSSPP GLES play, a Vulkan window, HDMI mode selection, and a controller regression pass are deferred by the maintainer. They are not recorded as passed. A local product image of this pin was built on 2026-12-13 from `daac04de3d8545095f7777a875ae2d210537823d`. The OTA is `output/images/zlyme-my355-20261213-archive-pre-phase-19-docs-266-gdaac04de3d85.tar`, 733726720 bytes, SHA-256 `3b701edfaaf46ff7767254a99402a1e783748dd3416138ef014a85aa1f7b5596`. Its `zlyme` member matches rootfs SHA-256 `d1c3ea9223aa5cdd7c0ab889a3712a5c947fd544c58b34c0c0dfc01f6501be03`. The packed SDL library is `libSDL3.so.0.4.23`, SONAME `libSDL3.so.0`. It has not been installed. The earlier archives remain. This is not acceptance.

The six hashes the engineering reviewer matched are:

| file | SHA-256 |
| --- | --- |
| 21A2 matrix | `6bcd32ed64ca81ad9252480eeb98c6c1b9f246d4b969410b6c3fb07dd9689de8` |
| 21A2.1 ledger | `50d7fea29204141810742fa0add13a6ab10d69782ade4b821945411a3cab3022` |
| 21A3 ledger | `713892175616d2a931bd1e4df6aece811920c4dfe10257b1e2cb596f01627546` |
| 21A4 addendum | `25ef0d30f66d385bfb8cc5de4055bce888ccb436bb32ed5a0700ef2dcbe72315` |
| 21A5 decisions | `b67016a31ca9e4aac3336ed746d558368e6178c2149bc1a2c20bd3d70869e735` |
| 21A5 manifest | `d5a7197e3888ddb8dff6d847ebf423158c6f85d80b5de3b3118f822c7a49ebe3` |

These implementation requirements stay open. Migration code is not started.

- A stale migration candidate must not restore old credentials or replace newer committed state.
- An ambiguous library identity stays unresolved. It does not fall back to the OS card.
- A nonempty RetroAchievements token is not current authentication.
- Pending offline achievement progress stays.
- exFAT interruption behavior is a 21H measurement.
- A general settings export does not include account secrets.
- Configuration backups include credentials, as decided.
- Speaker and wired-headphone volume stay OS-owned, at 21C2.

### Selected files

| source | blob | destination | license | what changed |
| --- | --- | --- | --- | --- |
| `native/update-deadline.h` | `04da68eac420037fa7c1ae226bec9f4bd481c81e` | `package/system/zlyme-ui/src/deadline.h` | MIT, original | Comment added. The pacing rule is the same bytes. |
| `native/update-deadline-test.cpp` | `9f9cc2c6368e76e95fcf231065f82a96d362db96` | `package/system/zlyme-ui/src/deadline-test.cpp` | MIT, original | The include name. The checks are the same bytes. |
| new | — | `package/system/zlyme-ui/src/tracer.cpp` | MIT, original | The frame loop. It is not a copy of `main.cpp`. |

`package/system/rmlui` fetches commit `ba95ffe8bfb6370efb2cdcca927eaad4710c5413`. Its `LICENSE.txt` is MIT. The tracer compiles that commit's SDL platform, SDL renderer, and SDL backend. Those files are not copied into this repository. Samples, Lua, Lottie, and SVG are off. The font engine is FreeType. No font file is shipped: the first document has no text. SDL3_image is linked because that renderer includes it. The render driver hint is `opengles2`. Whether libmali and Panfrost actually select it is a later device run.

### Left out

`native/appearance.h` includes the excluded palette table, so it was not copied. The tracer has no palette data. `native/model.h` includes generated settings data and the simulated menus, so it was not copied. The tracer does not build the settings model. `native/generate-settings-data.cjs` and `prototype/settings.js` are not build inputs. `native/theme/generate-icons.py`, `prototype/index.html`, and `icons.png` are not copied. `native/main.cpp` and `native/artwork-backend.h` keep prototype and Art Book paths, so they were not copied. `native/CMakeLists.txt` is not the firmware build. Fonts, the seven theme labs, the browser prototype, and Art Book stay out. Art Book remains `zlyme-artbook`.

The tracer asks SDL for a 640×480 window. The document is a dark field with a left yellow bar, a blue rectangle, a small light square at the top right, and a red bar along the bottom that does not span the full width. It uses no font and no image. Each loop opens a gamepad that was not open yet, then reads events, so a pad attached while the program waits is opened before the next button is consumed. The event wait is `deadline.h`. Exit is Escape, a gamepad button, `--frames N`, or a quit event. `--frames N` waits at most 17 ms between frames so a static document does not block the count. This has not been executed on a device.

Ordinary local product builds use the repository `./output` tree, with the retained toolchain, downloads, and ccache. A second full product output tree is not the default. The accepted Phase 20 archive and root stay in that tree until a later image build replaces them. A package target does not rebuild those images. `build.sh` overwrites `output/build.log` at the start of a logged run, so that log is copied aside first.

`zlyme-ui` is a local package. `build.sh` fingerprints `package/system/zlyme-ui` and the RmlUi recipe files. The extracted RmlUi tree is not hashed. A package-only make target still does not run that refresh. The first image build after the entry is added dircleans `zlyme-ui` once.

`zlyme-ui [--frames N] [--screenshot PATH]` captures once, after `Render` and before `SDL_RenderPresent`, with `SDL_RenderReadPixels` and `SDL_SavePNG_IO`. `N` is 1 to 10000. Without `--frames`, the capture still happens once and the frame then stays until Escape or a later button. The PNG is written to a file description opened with `O_CREAT|O_EXCL|O_NOFOLLOW`. An existing path is not replaced. A failed encode removes that file only while the directory entry still names it. The renderer must be the one window this process created. `EndFrame` at this RmlUi pin is empty, so the tracer presents itself and does not count a failed present. Escape sets an application flag that is checked again before the idle wait. A button already down when the pad opens does not skip the first frame. Stderr records the video driver, renderer name, window size, renderer output size, context size, screenshot surface size, first-present time, frame count, screenshot result, and exit status. A readback is not scanout. A renderer other than `opengles2` is named as different from the request. `/storage/Screenshots/ZlymeUI/` remains 21D. This pattern is not README artwork.

Update, 2026-12-13, sequencing. 21B implementation is complete. The isolated surface correction was demonstrated on both GPU stacks with a private library. Production acceptance of the complete SDL3 snapshot remains pending and is carried into the later integrated campaign. That pending install does not block 21C1 source work. The maintainer authorized 21C1 and declined another OTA at this stage. The deferred manual SDL consumer checks stay deferred.

The sentence above that says this tracer has not been executed on a device is the plan as first written. The 2026-12-13 device runs supersede it for the diagnostic tracer. They do not accept 21B.

The hardware launch is `package/system/zlyme-ui/dev/ZlymeUI-tracer.pak`. The image does not install it. The launcher resolves its own directory before reading `mode`, because the session's working directory is `/storage`. `interactive` captures once into a new `/tmp/zlyme-ui-tracer.*/frame.png` and stays up. `screenshot` uses `--frames 1` and a new path in that same directory. The log is `tracer.log` there, and `/tmp/zlyme-ui-tracer-latest` names the directory. Earlier captures are left in place. Do not start the tracer from SSH while NextUI holds the display.

`zlyme-session` owns the session. `S28minui` starts that program by name, so its process name is `zlyme-session`. `nextui-session` and `minui-session` are compatibility names for the same program. A process started through one of those names keeps that name. `/run/zlyme/frontend-ready` is boot software readiness. `wait_boot_list` accepts it only when its three text lines name the selected frontend, `signal=software-ready`, and `not-physical-scanout`. The NextUI `nextui-first-flip` marker publishes that record only for `nextui.elf`, until 21J1. `bios-generation` is the library generation. `library-generation` is a symlink to that file. `zlyme-storage` still sends `SIGUSR1` to `nextui.elf`; that signal retires at 21J1. While `/run/zlyme/pak-cleanup-failed` exists, `S28minui` and the session do not start a frontend. The session checks the latch again after `flock` and does not start when `flock` is missing. `bios-generation` advances only after `library-generation` can be installed, and the stored value has to be one decimal integer. A reboot clears `/run`. NextUI's Kconfig selects `zlyme-session`. The session package does not select NextUI. `zlyme-session` installs `pak-launch.sh`, `pak-log.sh`, `zlyme-library.sh`, `pak-input.sh`, `zlyme-drm-release`, `zlyme-pak-spawn`, and `zlyme-pak-hotkey`. The `/usr/share/nextui/bin` names are symlinks and retire at 21J1. The product selects `zlyme-session` directly. The minimal image does not. A full rootfs inspection of this package is pending the next product image. No OTA is built for 21C1.

21C2, 2026-12-13. `zlyme-audio` stores speaker and headphone percents. `ZLYME_VOLUME` is the effective percent. HDMI and Bluetooth keep that one route percent. `zlyme-jackd` publishes the jack and applies the matching stored level. The NextUI development pin is `f0aef33555d64f9ddd3be0e00c1f64a55978d219` on `phase-21-volume`. NextUI `zlyme` is still `3aff9c42777bf69ff476601b7011b05f753ba8cd`. Firmware main must not pin `f0aef33` until that commit is reachable from NextUI `zlyme`. `InitSettings`, `SetJack`, and `SetAudioSink` do not write volume. Explicit `SetVolume` does. Missing audio.conf levels are imported once from the legacy steps, and that file is not rewritten. `zlyme-brightness` stores the saved step with the OS configuration and writes the panel from that step. HDMI and blanking do not change the saved step. Explicit volume steps go through `zlyme-audio setSystemVolume +N` so the shared-memory step is only a display. `zlyme-timezone` remains the zone API. Its path moves at 21H. The governor, BCSH, and reset owners are unchanged. `launch-prep.sh` is the mandatory library preparation. A stock launcher sources it when a ROM is set, and `pak-log.sh` sources it again so an older pak still prepares when logging is absent or the log cannot be written. An unknown library is not the OS card, and a missing library list is not `/storage`. Preparation is scoped to the ROM that was resolved. `zlyme-session` owns the shared launch helpers. The NextUI bin paths are compatibility symlinks until 21J1.

Migration decision, 2026-12-14. This supersedes the earlier proposal that ZlymeUI itself imports legacy NextUI settings. The safety rules already in this plan stay: staged files, a committed generation, no load of an unvalidated temporary file, no `zlyme_migrate_tree`, quarantine rather than a claim of lossless rollback, and pending achievement unlocks left in place. The new rule is that the importer is temporary and detachable. Its package is `zlyme-migrate-45`. ZlymeUI and the permanent OS settings commands do not select it and do not keep checking legacy filenames. A full or delta OTA schedules the migration with a small post-update hook that older updaters can still run, because the hook is an existing script rather than a new archive member. A boot component under the new root then runs the migration before settings consumers start. It is not an initramfs rewriter. A clean install does not import historical defaults. The supported source versions and schemas are fixed at 21H. Versions outside that window need an intermediate supported upgrade or a clean installation. The exact last release that still ships the package is a later release decision. After a validated commit, migrated files leave their active legacy paths. `/storage/.config/nextui` is not deleted as a tree. Each file has one disposition: transform and retire, move and preserve, keep with its application owner, quarantine for recovery, or preserve because it is unknown. ROMs, BIOS, saves, savestates, collections, user-created PAKs, credentials, and unrecognized user data are not deleted. One pre-migration quarantine copy lives outside the active configuration. This task does not create that copy and does not delete anything. The package, its Kconfig entry, and its boot hook can be removed together without editing the permanent frontend. None of that package exists yet. Implementation remains 21H.

Publication reconciliation, 2026-12-14. [zlyme44.6](https://github.com/Zetarancio/zlyme/releases/tag/zlyme-49263409927) is public from `952944097a51880ab8f6033c702ae1dd08561e7e`; see the publication record in the [Phase 20 plan](phase-20-plan.md#phase-20g-publication-2026-12-13). The publication-only changes were already reconciled into this branch. No intermediate merge, new hardware acceptance, or cutover follows from publication.

21D foundation, 2026-12-14. This does not close 21C or 21D. `zlyme-ui --shell` is an opt-in screen loop in the existing package: labelled home, library, and status screens. Volume and brightness are read off the frame thread when status is opened, and a failed volume read does not hide a brightness value. A frame tick does not start a process. The tracer flags remain the default. The theme files are a foundation fallback, not the approved theme, and a host screenshot of them is not hardware acceptance. No private prototype file or PolyForm palette was copied. The packaged fallback face is DejaVu Sans, SHA-256 `6038a160b491e121c1f12c7bccb4a9c8730296e3adc1086a059404ed84b7451c`, from DejaVu fonts 2.37. Its notice is `package/system/zlyme-ui/theme/DejaVu-LICENSE`. It is not the private prototype file and it is not Atkinson Hyperlegible. `ZLYME_UI_FONT` remains a development override. NextUI remains the product frontend. Hosted source CI sets `ZLYME_UDEV_NAMESPACE=0` because the runner cannot write a user namespace uid map. That mode does not run the synthetic udev event. A local run with the default mode does. Neither is hardware acceptance.

21E, first slice, 2026-12-14. The shell can list systems and games from the library registry and `Roms/` trees. A game's identity is the library root plus its path. The same filename on two cards stays two rows. Opening the library starts one scan for that visit, off the frame thread. Leaving and opening it again scans again. A pending, unavailable, or empty list cannot be confirmed. Back from the game list restores the system row. A system or game title is inserted as text. Launch, resume, and preference writes are not in this slice. Multi-disc grouping and collections are not implemented.

21E, library contract, 2026-12-14. The system, extension, and emulator tables have one owner, `package/system/zlyme-systems`. NextUI installs compatibility copies from that source. The shell groups same-tag folders into one system and keeps each game's library and path. Extensions, hidden names, `map.txt`, companion discs, and the `Roms` then `roms` then `ROMS` order follow the existing NextUI rules. A symlink is not walked. Generation is absent, invalid, or a value, and zero is a value. A scan is dropped when the registry bytes or the generation change before it returns. Selection is restored by tag and path. After a generation change, the same path is the same game only when the size and mtime still match. The registry does not publish a volume serial. The painted list is at most eight rows. Host scans of 2000 synthetic games took 28 ms and 45 ms and moved from about 4.4 MiB to about 5.5 MiB resident. That is not a device measurement. The visible row count on that run was 8. Files nested in ordinary folders are listed flat up to depth 8. `PORTS` directories are not entered. PICO is omitted unless `pico8_64` and `pico8.dat` are on a library.

21E, games presentation, 2026-12-14. This supersedes the size-and-mtime selection note above as a durable identity. Browsing still uses the library root and the relative path. A generation change restores that path only when `library-volumes` gives both sides the same unique filesystem UUID. A missing, duplicate, or unread id is not durable and does not fall back to `/storage`. `zlyme-storage` writes that sidecar before it bumps `bios-generation`. The path list in `/run/zlyme/libraries` is unchanged. A cue or m3u hides a file only when the descriptor names it. A cue without `FILE` does not hide a ROM. Collection files under `<library>/Collections` stay in place and are read in order. A missing or ambiguous line is not replaced with another game. The game screen can show the Art Book image `(TAG).png` from `/usr/share/nextui/artbook/system` and a ZcrapeGoat `.media/<stem>.png` beside the ROM. Those files stay owned by their packages. The details screen reads `emu-defaults.txt` and `emu-alts.txt`. Launch writes a `ZLYME1` record and a companion `.meta` file only when the session exported a matching token. A standalone shell and the tracer cannot publish `/tmp/next`. A rejected record does not quit the shell. `zlyme-session` runs `zlyme-ui --shell` only when `ZLYME_UI_SESSION=1`. Selecting the binary without that argument still starts the tracer. NextUI remains the default and is still invoked with no arguments. A native exit without a launch record ends the session instead of restarting it. The supervisor checks the companion metadata before it runs a native pak. Splore carts, the disc picker, preference writes, and history are not in this slice. Quick Menu is a separate home row for volume and brightness commands. A command result is not a hardware reading. The row metrics were reduced so eight rows fit a 640×480 frame. A host games screenshot is not scanout and not the approved theme.

21E, publication, 2026-12-14. `publish_libraries` holds the generation lock across the path list, the volume sidecar, and the generation bump. The two renames are still separate. A reader that sees the new generation reads both files. A sidecar failure restores the previous path list and does not bump. `library-volumes` is part of the publication snapshot the shell compares. This supersedes any wording that the two files are one atomic write. The hosted synthetic-udev limit is unchanged. The Knulli extension-table provenance is unchanged and the MIT package notice is not a new grant.

21E and 21F, host continuation, 2026-12-14. This does not close 21E or 21F. `zlyme-session` invokes `zlyme-ui --shell`. That is the argument vector, not a selection flag by itself. NextUI is still started with no arguments. The session mints a 32-hex token into a file, removes that file when the frontend exits, and does not leave it in the pak environment. A native exit with no launch record still honors `/tmp/poweroff` and `/tmp/reboot`, then ends the session. `native-launch.sh` rejects a missing field, a duplicate field, a repeated UUID, a generation that is not the live counter, a mount whose `blkid` UUID does not match, and an emulator id that is not in the neutral tables or whose core file is absent. `native` is the PICO-style id and is not a libretro filename. The check copies the publication under a shared non-blocking lock and runs `blkid` after the unlock. It does not stop a card from being removed after it returns. The shell restores a game by library, relative path, and volume id. A missing game stays unavailable. A collection is the owning library plus the file name. EasyRPG directories remain the directory rows. The details screen can select an installed core from `emu-defaults.txt` and `emu-alts.txt`. That choice is `ZLYME_LAUNCH_EMU` for the launch. `zlyme-prefs.txt` is not written. Recents are not written. The return file `/run/zlyme/ui-return` is written only after the pak waiter returns. Quick Menu has volume, brightness, Wi-Fi, Bluetooth, SSH, Samba, and Syncthing. Volume and brightness read back through the same commands. Service rows report the saved `zlyme-ctl` value and whether the apply command finished. They do not report a connection or a running daemon from that result. The guide button and F1 open the menu. Settings does not grow those controls. Host SDL3_image is still not a decoder in the shell test. Up and Down on an unavailable details row do not select another game. A scan that has not finished does not move that row to the first game. A collection is restored by its library and its file name. Wi-Fi enable and disable wait up to 20 seconds, and Bluetooth adapter-on and adapter-off wait up to 12 seconds, so those commands are not killed during their own interface waits. The follow-up review of the later selection paths was not repeated after that correction. 21D is not hardware-accepted.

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
| 21D | Native UI foundation, theme fallback, status and input, same host/target core; replace fixture adapters only with tested contracts. Isolated foundation work may start before 21C is closed. |
| 21E | Real Games library, identity, preferences, history, collections, artwork and applicable launch/resume. |
| 21F | Quick Menu/Settings with actual OS owners, verified result, maintenance/credentials and update safety. |
| 21G | Tool migration, retain engines where appropriate; remove list/presenter, app and packaging dependencies when consumers resolved. |
| 21H | Copy/verify/switch persistent data, repeated/interrupted migration, existing/clean cards, backup/reset and rollback. The importer is the temporary `zlyme-migrate-45` package, not code inside ZlymeUI. |
| 21I | Integrated device acceptance against measured baseline, both GPUs, HDMI, power, audio, input, libraries, tools and representative launches. |
| 21J1 | Retire live NextUI, MinUI, and Apostrophe dependencies. No permanent aliases and no recreation of the legacy directories. Image, ELF, and build-graph evidence. |
| 21J2 | Documentation, architecture, and contract integrity for the whole migration. Owning documents match the source. Historical evidence stays. Tests still protect their contracts. |
| 21J3 | Final integration review against the published Phase 20 identities, then an explicit maintainer authorization before any merge to main. `zlyme45` stays a separate release approval. |

Do not treat host prototype success as device acceptance. Preserve accepted Phase 20 contracts, particularly corrected PortMaster game-library versus engine-root selection, PPSSPP 2.0 SDL3 KMS and save binds, and the release-specific U-Boot migration. No unrelated kernel, boot or emulator updates. Keep historical limitations in Phase 20 rather than converting missing fixtures to accepted results. Avoid copying restricted NextUI implementation; review provenance and licenses before importing any code or asset. Seven optional future theme concepts are deferred until after stable native API/cutover; no duplicate controls or frontend-specific OS state. Existing neutral ROMs, BIOS, Saves, Collections and app state retain their owners. No destructive migration before its separate approval.

## Work and review

ChatGPT specifies and reviews bounded diffs; Cursor or OpenCode implements locally, runs relevant checks and records evidence. Follow AGENTS and AUDITING: fresh post-change reviewer for nontrivial changes, original baseline and actual diff, one comprehensive review plus focused follow-up where required. No competing remote/local writers or force pushes. Report exact commits, changed files, executed tests, reviewer invocation and limitations. Firmware build, OTA, device mutation and release are distinct authorizations. The conditional baseline build above is inspection only. Keep the existing documentation owners; record future implementation changes as they are accepted, not as shipped features in advance.
