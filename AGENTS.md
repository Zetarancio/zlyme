# Zlyme agent instructions

## Project

Zlyme is a purpose-built Buildroot Linux distribution for handheld gaming devices.

**The only supported device today is the Miyoo Flip (`my355`, Rockchip RK3566).**

The repository should be structured so another device can be added later without rewriting generic Zlyme code, but do not implement hypothetical devices or abstractions with no current user.

External source-of-truth model:

- `Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering` is the distribution-independent Miyoo Flip hardware/firmware wiki and the primary device reference.
- This Zlyme repository is authoritative for the active OS implementation.
- `Zetarancio/distribution` is an archived historical ROCKNIX implementation/evidence source. Do not treat it as current project state or try to keep it synchronized.
- `ROCKNIX/distribution`, KNULLI, and Batocera are established comparison and packaging references, not authorities for Zlyme behavior. SpruceOS is a reference for Miyoo Flip emulator selection and handheld-specific configuration. For RK3566 kernel and board work, ROCKNIX's relevant board and SoC changes come first. A change for another RK3566 device does not apply to the Miyoo Flip by itself.
- Do not modify the hardware wiki or archived ROCKNIX fork as part of a Zlyme task unless the task explicitly requests work in that repository.

Primary goals, in order:

1. Hardware safety and correctness.
2. Reproducible builds.
3. Low runtime latency and predictable frame times.
4. Fast boot to the frontend.
5. Minimal runtime footprint.
6. Simple, understandable implementation.
7. Maintainability.
8. Build speed and image size.

Prefer explicit code and narrow interfaces over framework-building.

## Required context

This section is the agent reading list. Cursor and OpenCode V2 both follow this file. `.cursor/rules/zlyme-core.mdc` keeps only a short summary that defers to it. The shared workflow is in `docs/DEVELOPMENT.md`.

Before making code changes, read:

- `docs/ENGINEERING_PRINCIPLES.md`

Before architectural, boot, device, graphics, audio, storage, packaging, update, or runtime changes, also read:

- `docs/ARCHITECTURE.md`
- `docs/DEVICE_PORTING.md`

For audio work, also read `docs/architecture/audio.md`. That file is the authoritative detailed audio contract. `docs/ARCHITECTURE.md` remains the entry point for the surrounding architecture, and its `## 9. Audio` heading links to the detailed contract. The reads already required above still apply.

For design/refactoring work also read:

- `docs/ENGINEERING_PRINCIPLES.md`

For build/package/toolchain work also read:

- `docs/DEVELOPMENT.md`
- `docs/UPSTREAMS.md`

For maintenance, kernel-patch review, package updates, vendored helpers, and releases, also read:

- `docs/MAINTENANCE.md`

For README, user-guide, changelog, release-note, or other prose work also read:

- `docs/WRITING.md`

`docs/WRITING.md` owns prose style, the README and changelog rules, and how `docs/ROADMAP.md` is written. `CONTRIBUTING.md` is the entry point for human contributors. This file stays the operating contract.

For live-device and recovery work also read:

- `docs/OPERATIONS.md`

For an AI-assisted defect investigation, also read:

- `docs/AUDITING.md`

That procedure is separate from the ordinary change review below. A dedicated audit is not part of every change.

For sequencing project work, read:

- `docs/ROADMAP.md`

`ROADMAP.md` is non-normative: it records where the work is, what is closed, what is next, and what blocks it. It is not the current architecture. How to write it is in `docs/WRITING.md`. Do not implement a later roadmap phase unless the active task asks for it.

Read the matching summary in `docs/phases/` when the task is that phase. Historical phase summaries and `docs/research/` are optional context, not a startup reading list. When the task depends on a measurement, a checksum, a rejected alternative, or a dated acceptance, read the underlying research, logbook, or archived roadmap. Current architecture stays in the owning technical document.

Architecture documents state what the system is and why. This file states how changes should be made.

## Current architecture invariants

Preserve these unless the task explicitly requires changing them:

- Buildroot remains a `BR2_EXTERNAL` tree. Do not modify upstream Buildroot.
- Miyoo Flip / `my355` is the only supported target.
- Normal graphics use direct DRM/KMS.
- Do not add a permanent desktop environment.
- Do not add a permanently running X11 or Wayland compositor just to support one program.
- Software that cannot use direct KMS may use an application-scoped compatibility runtime such as Weston/WestonPack.
- BusyBox init is the normal init system.
- Optional services must not delay the frontend first frame.
- One PipeWire daemon is the mixer on both the product image and the minimal image, with WirePlumber and `pipewire-pulse`. ALSA is the hardware backend. PipeWire's BlueZ monitor owns A2DP. `zlyme-audio` chooses the sink. The minimal image omits emulators and the frontend. It does not use a second audio backend.
- The root filesystem is read-only squashfs; persistent state belongs under `/storage`.
- The curated emulator model is intentional. Do not add alternate cores merely because they exist.
- Hardware safety, thermal protection, and filesystem integrity outrank benchmark results.
- Do not redistribute ROMs, BIOS files, keys, commercial software, or vendor binaries without a verified right or a named exception in `docs/UPSTREAMS.md`. An unknown license is not that right. See Licensing.
- ZlymeUI (`package/system/zlyme-ui`) is the only frontend. Do not add a second one, a frontend selector, or a hidden fallback. Every capability has one implementation: a page of the shell or a supervised standalone program, not both.

## Superseded designs

These were replaced. Do not revive them.

- An ALSA-only minimal image, and the `dmix`/`FlipVolume` default graph. Both images use PipeWire. `hw_codec` and `hw_hdmi` remain diagnostic PCMs.
- The ROCKNIX joypad package (`rocknix-joypad`, `rocknix-singleadc-joypad`). The built-in pad is `miyoo-flip-gamepad`, and applications read InputPlumber's virtual `xb360` pads. `board/my355/post-build.sh` deletes leftover modules.
- A mergerfs pool of `/storage/Roms`. Each card is its own library, and the active libraries are listed in `/run/zlyme/libraries`. The mergerfs package is not in the tree.
- The Artwork Scraper and Cheat Downloader tools. ZcrapeGoat replaced both. `board/my355/post-update.sh` removes old card copies.
- A cloned PortMaster theme directory (`PortMaster/themes/Zlyme`). Zlyme is a color scheme inside PortMaster's default theme.
- KNULLI/Batocera `/userdata` paths and NextUI `/mnt/SDCARD/.userdata/shared` paths. `/userdata` does not exist on the read-only root. `/mnt/SDCARD` is a symlink to `/storage`, so a copied `.userdata` path silently writes onto the OS card. Persistent configuration is `/storage/.config/<owner>`. PAK state is `/storage/.config/paks/home` and `/storage/.config/paks/shared`.
- NextUI, `minui-list`, `minui-presenter`, `libmsettings`, and the coexistence image. `/storage/.config/nextui` is an input of `zlyme-migrate-45`, not live state. Published zlyme44.6 still contains that frontend; `docs/MAINTENANCE.md` has the rule for it.
- A permanent compositor. Weston runs for one application at a time through `zlyme-weston-run`. WestonPack belongs to PortMaster.
- Patching `/boot/zlyme` in place. A delta reconstructs a new root under `/storage/.update/reconstruct`, and initramfs copies the verified `pending/zlyme` on reboot. `/boot` stays read-only at runtime. Writes go through `zlyme-boot-write`.
- Software reboot to MASKROM: `zlyme-maskrom`, the boot-FAT request, and the U-Boot consumer that was meant to call `rbrom`. MASKROM recovery is the one-entry recovery preloader. Erasing the preloader is not that path. Production U-Boot patches stay `001`–`007`. The diagnostic boot-delay patch and the MASKROM-request patches are not in the stack.

## Device-boundary rule

Do not make generic Zlyme code know Miyoo Flip hardware details unless the detail is part of a documented stable interface.

Good boundaries:

- `board/my355/` owns Miyoo Flip kernel, U-Boot, DT, image layout, board overlay, and hardware policy.
- A future board gets its own `board/<device>/`.
- Board-specific Buildroot hooks belong in the board's make integration, not in the global `external.mk`, when they only apply to that board.
- Device-specific runtime implementations may expose stable Zlyme commands such as `zlyme-audio`, `zlyme-governor`, `zlyme-led`, and `zlyme-halt`.
- Generic callers depend on the command contract, not RK817 mixer names, GPIO numbers, DRM connector names, or sysfs paths.
- The PAK platform name is a device property, not a universal constant.
- Update artifact prefix and DTB name are device properties, not universal constants.

Do not create a generic abstraction solely because a second device might exist someday. Extract an interface only when it cleanly describes the current implementation.

## Change policy

Before changing code:

For a nontrivial bug fix or design choice, follow the upstream-first procedure in `docs/UPSTREAMS.md`. A typo, a comment, or an obviously local mistake does not require that comparison.

1. Read the relevant implementation and adjacent files.
2. Search for existing helpers and conventions.
3. Identify the smallest change that solves the problem.
4. Preserve unrelated behavior.
5. Validate with the narrowest useful test.
6. Inspect the final diff for unrelated modifications.

After a nontrivial implementation change, and after the relevant tests, perform an independent post-change review against the recorded baseline before finalizing or committing. A high-risk change, as named in `docs/AUDITING.md`, requires this review. A typo, a comment, a documentation-only edit, or a behavior-neutral metadata change may skip it. Say why it was skipped. A change to a requirement in `AGENTS.md`, `docs/ENGINEERING_PRINCIPLES.md`, `docs/ARCHITECTURE.md`, `docs/architecture/audio.md`, `docs/WRITING.md`, `docs/AUDITING.md`, `docs/DEVELOPMENT.md`, `docs/DEVICE_PORTING.md`, `docs/UPSTREAMS.md`, `docs/OPERATIONS.md`, or `docs/MAINTENANCE.md` does not use that skip. Wording that leaves the requirement the same may skip the reviewer, and the commit says why.

That review is not a dedicated audit. `docs/AUDITING.md` applies only when its own trigger conditions are met.

The review is one named diff. Cursor implements it with `.cursor/agents/zlyme-code-reviewer.md`. OpenCode V2 implements it with `.opencode/agents/zlyme-code-reviewer.md`. Both follow this file and `docs/AUDITING.md`.

Use a fresh reviewer context. Pass the baseline SHA, the current worktree state, and the review scope. Do not pass findings, rationale, a suggested fix, or a previous reviewer's verdict. A fresh context is not independent when the prompt already contains the conclusion. A fresh context that uses the same model is a separate context. It is not a second model. Report whether the reviewer ran. If it was unavailable, blocked, or not actually invoked, say so. Do not describe the change as independently reviewed.

Verify an actionable finding against the source. Correct only a defect the task authorizes. Rerun the affected checks. The review cadence in `docs/AUDITING.md` is one comprehensive post-change review and one follow-up after a substantive correction. A maintainer-authorized large or high-risk task may add one final independent verification pass. A serious confirmed finding is not waived silently. Deferral follows `docs/AUDITING.md`: an explicit decision and a recorded limitation.

Do not perform drive-by refactors.

Do not rename, reformat, reorganize, or modernize unrelated code while implementing another feature.

Prefer one conceptual reason per commit. One implementation session may contain several commits. Syncthing authentication, the About credentials screen, a PortMaster lifecycle correction, RetroArch dead-file cleanup, and a roadmap restructuring are separate commits when they are separate changes. Keep the tests with the code they verify, and keep the documentation of that change with it. Do not combine unrelated subsystems because they were handled in the same session. Do not make a separate commit for every trivial edit. Before each commit, review the changed paths, the conceptual scope, accidental unrelated changes, and the tests and documentation that belong with that change. This applies to Phase 13 and Phase 14 the same way it applies to any other change.

Do not introduce an abstraction until it either:
- removes a current source of duplication/error, or
- defines a stable device boundary already required by the current Miyoo Flip implementation.

## Buildroot rules

Keep packages self-contained.

Package-specific workarounds belong with that package whenever practical.

Use global `external.mk` only for:
- package discovery;
- genuinely global Buildroot integration;
- board dispatch.

Board-only Linux/U-Boot hooks should live with the board.

For downloaded packages provide where applicable:

- explicit version;
- immutable reference where practical;
- dependencies;
- license identifier;
- license file(s);
- hashes.

Do not track moving branches for reproducible packages unless there is a documented reason.

Use the Buildroot target toolchain:

- `$(TARGET_CC)`
- `$(TARGET_CXX)`
- `$(TARGET_AR)`
- `$(TARGET_STRIP)`
- target CFLAGS/CPPFLAGS/LDFLAGS

Never accidentally build target software with the host compiler.

Do not fetch dependencies from package build/install commands when Buildroot can manage them.

## Shell

Use POSIX `sh` for target scripts unless Bash is genuinely required.

For host Bash scripts use:

```bash
set -euo pipefail
```

unless documented otherwise.

Quote path and variable expansions.

Avoid `eval`.

Use `mktemp` and `trap` for temporary resources.

Prefer idempotent scripts.

Do not use arbitrary `sleep` for readiness when an observable condition exists.

Background only independent work.

Validate destructive destinations before filesystem or block-device writes.

## C and C++

Keep hardware daemons small and single-purpose.

Check return values from syscalls, ioctl, ALSA, allocation, file operations, and device initialization.

Do not conflate:

- device absent;
- valid negative state;
- transient error;
- permanent failure.

Use stable identities:
- ALSA card IDs, not card numbers;
- capabilities/names, not `/dev/input/eventN`;
- persistent identifiers, not probe order.

Prefer event-driven behavior over polling.

Keep ownership and cleanup obvious.

`goto cleanup` is acceptable in C when it makes cleanup more correct.

Project-owned C/C++ should compile cleanly with at least `-Wall -Wextra` where practical.

## Native UI

The native shell is C++17, RmlUi, and SDL3. These rules apply to the screens that exist and to a later native screen:

- C++ owns application state, focus, navigation, actions, and values.
- RML owns the element hierarchy.
- RCSS owns presentation and layout.
- RmlUi calculates element positions and dimensions.
- SDL3 owns display presentation and input integration.
- A parent container places its children. Prefer normal flow, flexible layout, and parent-relative sizing.
- A fixed length is an intentional design constraint, such as the 64 px rail, the 320 px list column, a 54 px row, or an 18 px thumb.
- Do not copy the same length into both application code and a stylesheet.
- Absolute positioning is for an overlay, background artwork, or an element anchored to its containing box.
- Do not add a C++ layout engine, and do not add a second frontend for another resolution.
- The production logical composition stays 640×480 until a later display gate. A future scale is one renderer logical presentation. Do not also scale the RmlUi context.
- Reuse a function, caller, or component that already owns the behavior. `docs/ENGINEERING_PRINCIPLES.md` section 11 is the rule: extract shared code when the duplicated behavior has the same reason to change, and do not merge unrelated subsystems.
- Standard interface glyphs come from one pinned open-source family. This shell uses Tabler Icons. Do not draw a new glyph for a symbol that family already provides. Keep the upstream license, the selected revision, and the recorded raster command.

## Runtime

Distinguish mandatory hardware from optional features.

Required storage/display/input failures must be diagnosable.

Missing Wi-Fi, Bluetooth, headphones, HDMI, or USB should degrade gracefully when possible.

Networking must not be required for the frontend first frame.

Persistent daemons need a clear reason to exist.

Avoid pointless wakeups, polling, writes, and logs.

## Performance

Do not assume an optimization helps. Measure it.

For runtime/emulator changes prefer:

- frame-time consistency;
- p95/p99 frame time;
- audio underruns;
- input latency where measurable;
- CPU/GPU utilization;
- required clocks;
- temperature/throttling;
- power consumption.

Average FPS alone is insufficient.

Do not silently change compiler optimization policy, governor policy, affinity, voltage, or overclocking.

The current repository intentionally has performance-specific choices. Preserve them unless the task is specifically to revisit them.

## Documentation

Comments explain why, hardware quirks, upstream limitations, safety constraints, and compatibility requirements.

Do not write comments that merely restate code.

Do not remove a workaround until its original reason has been understood and proven obsolete.

Update documentation when changing:
- architecture;
- build commands;
- device contract;
- storage/update format;
- runtime interfaces;
- package layout;
- user-visible behavior.

A phase is not closed until the documents that own the changed behavior match the final source. That check is in `docs/WRITING.md`. It is not a second pass over every sentence after every commit. The same file requires the Open validation debt index in `docs/MAINTENANCE.md` to move with a finding that is fixed, accepted, superseded, or deferred.

## Licensing

Every package and shipped PAK must have its licensing understood.

Do not assume source availability means redistribution permission.

Do not remove copyright or license notices.

Attribute original maintainer work to Zetarancio or Zlyme contributors. Do not introduce the maintainer's personal identity into repository content, commit metadata or generated artifacts. Preserve third-party attribution and license notices.

A third-party or vendor binary with no usable license text may be redistributed only when every one of these is true:

- the maintainer explicitly chose to redistribute that specific artifact;
- the exact bytes or build are identified;
- origin and provenance are documented;
- SHA-256 is recorded where practical;
- whether it is unmodified or modified is explicit;
- its purpose is documented;
- its package metadata uses a `LicenseRef-...-unspecified` identifier, not MIT, GPL, or another known license;
- the provenance record says that it is not a license grant and that redistribution rights are unverified;
- the exception names that artifact. It is not permission to publish arbitrary unlicensed files.

If there is no meaningful provenance, do not ship the file because its license is unknown. The wording for an accepted exception is: redistribution status, maintainer-approved as-is; upstream/vendor license unspecified. That is a Zlyme distribution decision, not a legal conclusion.

Two artifacts are the current exceptions. `package/system/zlyme-preloader/preloader-stock.img` is recorded in `preloader-stock.PROVENANCE`. `ZLYME_PRELOADER_LICENSE` uses `LicenseRef-Miyoo-vendor-preloader-unspecified` for that file. The script and checker stay MIT. `package/system/portmaster-rocknix-compat` installs the 41 unmodified files named in `PROVENANCE` and `allowlist.sha256`, under `LicenseRef-ROCKNIX-portmaster-compat-unspecified`. `docs/UPSTREAMS.md` records both. Neither record is a license grant, and neither exception covers any other file.

## Validation

Run the narrowest applicable checks first. The approved behavior and the architecture decide the implementation. A test guards that behavior. It does not define it, and a host test is not hardware acceptance. The detail is in `docs/ENGINEERING_PRINCIPLES.md`, and the working rules for a test are in `docs/DEVELOPMENT.md` under Test organization.

Examples:
- Buildroot external-tree checks for package metadata/style.
- ShellCheck for shell changes.
- Compile project-owned C/C++ with warnings enabled.
- Build the affected package before a full image when practical.
- Confirm generated kernel/U-Boot configuration after Kconfig changes.
- Distinguish build validation from real-device validation.

Never claim hardware testing unless it was performed on the Miyoo Flip.

If a validation step cannot be run, say so.

Never fabricate results.

A defect investigation follows `docs/AUDITING.md`. The post-change reviewer is the change-policy step above. Compiling, running a test, or explaining a path does not by itself accept behavior on the Flip.

Diagnostic logging follows `docs/decisions/0012-diagnostic-logging.md`. `docs/ARCHITECTURE.md` keeps the current paths.

## Hardware payload transfer

Do not transfer OTAs, images, runtime archives, libraries, emulator binaries, large logs, or other bulk payloads to or from the Miyoo Flip over Wi-Fi, SSH, SCP, or rsync. Use a physical SD card mounted on the development host. SSH over Wi-Fi is for commands, inspection, and small text diagnostics. If the required card is not mounted on the host, stop and say which card and path are needed. Do not fall back to a network copy. This does not stop PortMaster from downloading its own catalogue or runtimes when a person uses it.

## Source investigation

Confirm the repository root, branch, and HEAD before substantive work. Read the instructions in Required context that apply to the task.

Reuse a path the source already established. Prefer `git grep` and `git ls-files` for tracked files, and keep each search inside the relevant path. Do not search the filesystem root or a generated output tree without a task-specific reason. Read a line range of a large file. Do not dump the whole file again to recover a line already in hand.

Use the search the environment actually provides. Do not invent a tool name.

Inspected source, an executed test, host validation, and hardware acceptance are different claims. A test that was only read did not pass. Trace a lock to the resource it covers and the owner that acquires and releases it. A background command is independent only when later work does not need its result. A plausible execution story is a hypothesis until a reachable path and an observation support it.

Stop when the bounded task has the evidence it needs, or when further calls will not produce it. Say which evidence is missing. `docs/AUDITING.md` remains the standard for a defect investigation.

## Agent behavior

Explicit maintainer authorization is required before an agent builds or installs a firmware image or OTA, dispatches a remote firmware build, publishes a release, flashes or changes boot media, performs a destructive or potentially destructive operation on the Flip, or modifies persistent device state outside an explicitly authorized test. Source inspection, host validation, and explicitly requested non-destructive development work remain available without that authorization. Authorizing one of those operations does not change the physical-SD transfer rule or the release mechanics in `docs/MAINTENANCE.md`.

Do not guess repository behavior when source can answer it.

Search before adding a new implementation.

Do not silently upgrade dependencies. An exact pin makes that build reproducible. It is the current selection, and a later authorized refresh can replace it. `docs/ENGINEERING_PRINCIPLES.md` owns that distinction.

Do not silently change kernel, bootloader, init, graphics, audio, update, storage, or package architecture.

Do not replace a small implementation with a framework without a demonstrated requirement.

Do not add compatibility code for hypothetical future hardware.

Do not add a second-device code path until a second device actually exists.

When preparing the repository for future devices, isolate current Miyoo Flip assumptions behind explicit board/runtime contracts instead of adding unused generic machinery.

At completion report:
- what changed;
- why;
- validation actually performed;
- anything that still needs Miyoo Flip hardware testing.

## Rule precedence

If a general engineering principle conflicts with a documented Zlyme architecture or hardware-safety constraint, the Zlyme-specific constraint wins.

Use `docs/ROADMAP.md` for sequencing major migrations. Do not execute multiple roadmap phases in one task unless the maintainer explicitly asks for that.
