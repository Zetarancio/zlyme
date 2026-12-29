# Upstream and package-update policy

This document tells an agent how to research package/emulator updates without blindly copying another distribution. The short index is `docs/MAINTENANCE.md`.

## Source hierarchy

Different sources answer different questions.

### Emulator/core version and source behavior

Primary authority:

```text
the emulator/core's own upstream repository and release history
```

Use this to establish:
- latest stable release/tag;
- supported build options;
- dependency changes;
- license changes;
- relevant upstream fixes.

For an upstream without releases, a commit that ROCKNIX or KNULLI already carries may be chosen. Record both the upstream commit and the distribution revision that carries it. gpSP is the current example (see Compared revisions).

### Buildroot packaging patterns for handhelds

Strong references:

```text
KNULLI
ROCKNIX
Batocera
upstream Buildroot
```

SpruceOS is a reference for Miyoo Flip emulator selection and handheld-specific configuration. It is not a kernel authority and not a board authority.

Use the references above to learn:
- known-good commits;
- handheld-specific patches;
- cross-compilation flags;
- dependencies;
- ARM64 quirks;
- KMS/DRM/Wayland options;
- controller/audio fixes.

Do not assume their architecture is Zlyme's architecture.

### Miyoo Flip hardware

This document owns the hardware-authority model. Other documents link here.

| Source | Role |
| --- | --- |
| `Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering` (the device wiki) and the primary evidence it cites | Hardware and firmware authority |
| This Zlyme repository | Authority for current implementation state |
| Upstream Linux for the selected kernel | Whether kernel behavior is upstream, backported, changed, or obsolete |
| Official ROCKNIX (`next`) | First comparison for RK3566 kernel, DTS, and driver work. Read the relevant board and SoC changes |
| `Zetarancio/distribution` | Historical evidence only |
| KNULLI | Not a hardware source |

The device wiki is the primary documented Flip reference. It is distribution-independent after its documentation refactor. It is not an infallible source. A hardware observation and an inferred topology are different facts. A stock DTS property is evidence of the vendor's configuration, not by itself proof of the physical wiring. An original dump, a measurement, upstream driver semantics, or a repeated observation supersedes an earlier interpretation when they contradict it. Correct the wiki and the Zlyme DTS when that evidence is established, and leave the original dumps, logs, and the historical investigation in place.

`Zetarancio/distribution` is archived. It remains useful historical evidence for known-working Miyoo Flip kernel/DTS/driver solutions, but it is not current project state and must not be maintained or synchronized.

For RK3566 hardware and kernel work, read ROCKNIX's relevant board and SoC changes before the other references. Do not assume a change for another RK3566 device applies to the Miyoo Flip. Do not take board facts from KNULLI or another RK3566 handheld simply because the SoC is similar. Do not import another board's DTS, OPP voltages, or regulator settings as a block.

### Policy data from another distribution

`zlyme-governor emu <tag>` uses the per-system `scaling_min_freq` values from SpruceOS `2b7bc4a79359de14ea4d4f00da9801a937e2846d` (`Emu/*/config.json`). Each value is resolved to the lowest my355 OPP at or above it. That commit is the recorded governor import. SpruceOS is also a reference when choosing a Miyoo Flip emulator or a handheld-specific configuration. Do not copy Spruce's governor, core layout, or DMC policy. A Spruce selection is a comparison, not a pin.

## KNULLI repository

Use the active repository:

```text
https://github.com/knulli-cfw/knulli-linux
```

The older `knulli-cfw/distribution` repository was archived in 2026.

If a local checkout is available, prefer it for fast searching, but do not encode a developer-specific absolute path as the only source.

## ROCKNIX repositories

External upstream reference:

```text
https://github.com/ROCKNIX/distribution
```

Use official ROCKNIX for generic RK3566, kernel, driver, emulator, and packaging comparisons when relevant. Use its `next` branch and pin the commit you compared. Watch notes for that branch are in [phase-17-upstream-monitor.md](research/phase-17-upstream-monitor.md). A row there is not a pin and does not replace this section.

Historical Miyoo Flip implementation evidence:

```text
https://github.com/Zetarancio/distribution
```

That fork is archived. Consult it only when a historical implementation detail or commit is relevant, preferably through provenance recorded by the device wiki. Do not infer current Zlyme state from it. Do not copy its PortMaster layout into `docs/ARCHITECTURE.md` as if it were deployed.

The 2026-10-23 comparison, not a new fetch, records branch `flip` at PortMaster `2026.05.04-1202`, with ROCKNIX `compat.tar.gz`, a distribution `control.txt`, mapper, `oga_controls`, gptokeyb, `/etc/profile` environment, and `runemu.sh`. Its gpudriver switches global graphics libraries and contains PortMaster-specific SDL handling. A checkout used earlier for kernel comparison is `d249b09bd95120c65555b0c56bc381f72ce073bc`. Official ROCKNIX commits already in the package table below install a PortMaster seed and, at `7cffc96617df2a051af091182e8a3d270fd794a4`, a compatibility archive. KNULLI remains a Buildroot packaging reference whose launcher generates a controller database. Batocera remains a packaging reference, not a proven Miyoo Flip runtime. A proprietary file shipped by one of those trees is not a Zlyme redistribution right. The decision proposal that cites this comparison is [docs/research/phase-14-portmaster-architecture-proposal.md](https://github.com/Zetarancio/zlyme/blob/67a8245796b8c6ae80f70bcbf06f2febd88ab1ea/docs/research/phase-14-portmaster-architecture-proposal.md). It is not approved. The adopted layout is [ADR 0009](decisions/0009-portmaster-isolation.md).

## Upstream-first changes

Use this procedure for a nontrivial bug fix or a design choice. A typo, a comment, a documentation wording fix, or an error that is obviously local to one Zlyme script does not need a survey of other distributions.

1. Establish the current Zlyme implementation and reproduce the problem, or show the source evidence that substantiates it.
2. Name the component that owns the behavior.
3. Read that component's upstream source, history, fixes, and issue reports.
4. For kernel work, compare the selected upstream Linux version and the hardware evidence. For Buildroot packaging, compare the selected Buildroot revision.
5. Where the same problem has been handled, compare the pinned ROCKNIX, KNULLI, and Batocera implementations. Another project counts only when it supplies a concrete relevant fix.
6. Classify each candidate as already upstream, suitable to adapt, distribution-specific, inappropriate, or unverified.
7. Prefer a correct upstream solution, or a small adaptation of one, over a new Zlyme workaround. Do not copy a patch stack wholesale, and do not add a wrapper when an existing interface already solves the problem.
8. Judge boot latency, runtime ownership, dependencies, hardware safety, and the cost of keeping the change.
9. Validate the narrowest useful case and record why the choice fits Zlyme, including what was not tested.

## Package update workflow

A package update follows the procedure above and then these version-specific steps. The distinction between a recorded identity and a later change is in `docs/ENGINEERING_PRINCIPLES.md`. A bootloader, raw storage write, hardware topology change, CPU or GPU voltage change, filesystem-integrity change, or persistent user-data migration keeps the stronger evidence bar. An ordinary emulator or library update prefers a recent compatible maintained release, or a reviewed immutable commit when the project does not tag stable releases. A missing tag, a missing Flip run, or a missing reference pin does not by itself keep the old version. A changed content, graphics, or save contract is adapted. A missing standard library may be packaged under `BR2_EXTERNAL`. A compile is not hardware acceptance.

A future refresh starts from the recipes, defconfigs, and resolved Buildroot metadata in this tree. Read an earlier investigation for evidence and known limits. It is not the inventory. Fetch the eligible upstream releases and reference revisions. For each source, record the selected pin, the latest observed tip or release, the last reviewed-through revision, what that review covered and what it left unread, the outstanding candidates, and the reason and date of a version that stays. Review the new interval. When history has diverged or been rewritten, compare the effective trees and the maintained implementations. Divergence does not forbid an update. Adoption by a reference distribution is evidence, not a requirement. A deferred candidate is not unsuitable forever. Move a reviewed-through checkpoint only after that investigation is finished.

An authorized distribution refresh may select a newer maintained version inside its scope. An ordinary package pin in that refresh does not need a second authorization. The stronger evidence bar above still applies to the named high-risk changes.

When asked to update an emulator/core/package:

### 1. Establish current Zlyme state

Report:
- current Zlyme version/commit;
- current patches;
- current dependencies;
- current build flags;
- current license metadata.

### 2. Determine current upstream release

Check the project's own upstream.

Do not infer "latest" from KNULLI or ROCKNIX.

### 3. Inspect the reference distributions

Search KNULLI, ROCKNIX, and Batocera for the same package. For a Miyoo Flip emulator or handheld-specific configuration, also read the SpruceOS revision named in the comparison table. For an RK3566 kernel or board change, start with ROCKNIX's relevant board and SoC commits.

Compare:
- version/commit;
- package recipe;
- patches;
- CMake/Meson options;
- dependencies;
- architecture-specific changes.

If one distribution has a newer recipe, that does not automatically make it correct for Zlyme.

### 4. Classify every borrowed patch

For each patch say:

```text
needed by Zlyme
not needed
already upstream
distribution-specific
unknown — requires test
```

Do not copy a patch stack wholesale.

### 5. Preserve Zlyme constraints

Normal Zlyme assumptions include:

- AArch64 / Cortex-A55;
- direct DRM/KMS where supported;
- no permanent X11/Wayland stack;
- one PipeWire daemon, WirePlumber, and `pipewire-pulse` for Pulse clients; ALSA is the hardware backend; PipeWire's BlueZ monitor owns A2DP; `zlyme-audio` chooses the sink;
- Buildroot cross compilation;
- curated emulator choices;
- no hidden runtime package manager;
- reproducible pinned source.

Do not enable desktop dependencies merely because another distro does.

### 6. Update reproducibility metadata

Update as applicable:
- version;
- source URL;
- hash;
- license;
- license file hash;
- dependencies;
- patches.

### 7. Build narrowly first

Prefer:

```text
package rebuild
```

before a full image.

Then perform the relevant runtime smoke test.

### 8. Report before/after

An agent should summarize:

```text
Zlyme old -> new
upstream latest
KNULLI version
ROCKNIX version
patches added/removed
dependency changes
validation performed
hardware testing still required
```

## Unspecified vendor binaries

Some artifacts have no usable license text. An unknown license does not grant redistribution. Zlyme ships one only when the maintainer has accepted that specific file and the provenance record can stand on its own.

All of the following are required:

- the maintainer explicitly chose to redistribute that artifact;
- the exact bytes or build are identified;
- origin and provenance are documented;
- SHA-256 is recorded where practical;
- whether the file is unmodified or modified is explicit;
- its purpose is documented;
- package metadata uses a `LicenseRef-...-unspecified` identifier rather than MIT, GPL, or another known license;
- the provenance record says that it is not a license grant and that redistribution rights are unverified;
- the exception is artifact-specific.

Without meaningful provenance, do not ship the file. Accepted wording: `Redistribution status: maintainer-approved as-is; upstream/vendor license unspecified.` That sentence is a Zlyme distribution decision, not a legal conclusion.

The current exceptions are two specific artifacts. Neither record is a license grant, and neither verifies redistribution rights.

`package/system/zlyme-preloader/preloader-stock.img` is the first.

| Field | Record |
| --- | --- |
| Bytes | unmodified 2 MiB image, SHA-256 `dfdd7d20d6fd3beb18350dcf8fa58740b40b4baaf39467d45076f949053a2922` |
| Origin | hardware wiki `preloader-stock-rocknix/App/apommel-multiboot/preloader-stock.img`, introducing commit `8ef495f5711ce13645e9c68df63b7d7a9934cf7e`, recorded again at wiki commit `c126d3235face9ddca5bf021258a84758dca543c` |
| Purpose | Zlyme-side restore of that one stock revision, and only when the live preloader is its paired apommel image and the DDR payloads match |
| Metadata | `LicenseRef-Miyoo-vendor-preloader-unspecified` beside MIT for the script and checker |
| Record | `preloader-stock.PROVENANCE`, which includes `This record is not a license grant.` |

The second exception is the 41 unmodified ELF files installed from ROCKNIX `compat.tar.gz` at `691f24bceb72228f20d41ddb4a1e76ed76a1b0b8` under `/usr/lib/compat`. Their package license is `LicenseRef-ROCKNIX-portmaster-compat-unspecified`. `package/system/portmaster-rocknix-compat/PROVENANCE` names every imported file and its SHA-256, and it says the record is not a license grant. The archive's SDL2 objects, `libxml2.so.2`, and `libtheoradec.so.1` are not imported. The comparison table below records the archive pin.

AetherSX2 is no longer selected and is not a third exception. Its archive is ROCKNIX/packages `aethersx2.tar.gz` at commit `0b61d2a472751b127b1806207d9c459c7d6e334d`, git blob `0b8dc9d109ac70e5a6289acaadd3302c423320d3`, SHA-256 `b44fe609f2914627c2f9d9dba2513e8f6b72d5679e47b2dadabcd28aa05b8b43`. The recipe site is that commit. The member `usr/share/aethersx2` identifies itself as AetherSX2 v1.5-3606-g5dd2d545a, compiled 2022-12-27. The archive contains no license text. The recipe field remains `LGPL-3.0`. That field is not a verified grant. The recipe also installs its own `patches.zip` and `qt.conf`. This record does not add a redistribution exception. The product defconfig no longer selects that package. Selecting it again for a public image still requires the maintainer to accept these exact bytes under the exception rule above or to name a grant that covers them. ARMSX2 3.0.2, commit `bcfb7fdd66f31248555e01a447b8b63795b059b2`, archive SHA-256 `e914ca69b33ae0d8bf0a003f54a1a278021e40810746ac951005b1df18835a4f`, is the selected PS2 source. Its license file is `COPYING.GPLv3`. The recipe declares GPL-3.0-or-later, Apache-2.0 and OFL-1.1; the Font Awesome 7 Free Solid 7.2.0 notice is included alongside the bundled font, and `ARMSX2_EMBED_PATCHES=OFF` excludes the configure-time patch download. The package legal-info check passed on the December 6 host build. Verify final image contents, third-party notices and corresponding-source availability before publication. That selection is the current tree, not a permanent version requirement.

The stock-side helper images `miyoo355_fw.img`, `miyoo355_fw-multiboot.img`, `miyoo355_fw-maskrom.img`, and `miyoo355_fw-restore.img` are generated from pinned `apommel/FlipBase` `e09d37bb0f03c34e564d61bd02164f332d8515a8` plus Zlyme scripts. They are MIT. They do not contain `preloader-stock.img` or any other preloader binary. `apommel/baseos-my355` redirects to `apommel/FlipBase`.

`apommel/baseos-my355` is three separate records. They are not one review.

The installer pin above is a build dependency. Moving `MY355_FW_INSTALLER_VERSION` takes the procedure in the table: read the upstream diff, change the pin and the hash, rebuild, compare `miyoo355_fw.img`, and rerun `scripts/tests/test_fw_helpers.sh` and `scripts/tests/test_phase11c.sh`. The Phase 14 HDMI work did not move it.

The HDMI comparison is only display routing. At `898590462020` that tree assigns RK3566 VOP2 plane masks so the panel and HDMI can scan out together. Zlyme did not copy those masks, the `.hdmi` device tree, or any U-Boot change. The note is in `docs/research/phase-14-portmaster-capability.md`.

The HDMI comparison does not close the general BaseOS comparison. On 2026-12-01, `apommel/FlipBase` `main` was `5667a0c176eb3533f0dcee2ff09967866e72029f`, 90 commits after `a5c0a03af843afa93d05a601ab0154fe57befb5d`. The U-Boot 2026.10 move and the zstd flag fix in that range were read and the matching context was adapted here. The charge command, the CPU-bin driver, the extra DMC driver, the updater, and the installer were not imported. The installer pin stays `e09d37bb0f03c34e564d61bd02164f332d8515a8`. Commits in that range that are not boot-chain changes were classified from their subjects and paths, so this is not a reviewed-through cursor for the whole repository.

[FlipBase](https://github.com/apommel/FlipBase) is also the Miyoo Flip reference for boot optimization: U-Boot and SPL, early Linux, the board device tree, boot-media read and decompression, and the early splash. Its measurements are that tree's results. They are not a Zlyme boot time. The boot-watch procedure is `.agents/skills/zlyme-baseos-boot-watch/SKILL.md`. The installer pin stays separate. A later OTA does not install U-Boot. zlyme44.6 schedules one write of its own pair after the new root is committed.

## Compared revisions

These are recorded comparisons, not a promise to track any tree. Local clone paths are not part of the contract; the remotes are.

### Revisions current code depends on

| Role | Remote | Revision | Used for |
| --- | --- | --- | --- |
| Buildroot | `gitlab.com/buildroot.org/buildroot` tag `2026.08.2` | `cd8011d7c9965e1bcfc9c18d4272943f9c333b68` | `tag`, `commit`, and `patch` in `board/my355/buildroot-pins/selection`. The selected patch is `phase-20d6-platforms.patch`. Annotated tag `9f070abfd764ade65c02bd9fb483e6121c418dda`, peeled to that commit. glibc is `2.44-57-g34106fee698c83eb0af71d4d0381e66b399be746`. Mesa is `26.1.8` and SDL2 is `2.32.10` in this tree. `scripts/apply-buildroot-pins.sh` applies the selected patch: SDL3 `d106d0adf6cec2849368d9cf1c786c23802a4e25` on `release-3.4.x`, whose sources declare `3.4.23` and which is not an SDL release tarball, with its Vulkan backend when the loader and headers are selected, PipeWire `1.6.12`, WirePlumber `0.5.19`, and BlueZ `5.88`. The script checks the base commit, then the bytes of each patched file against that commit plus the selected patch. `patch none` is an unpatched base and reverses a recorded pin when those bytes still match. The product defconfig selects `BR2_PACKAGE_MESA3D_VULKAN_DRIVER_PANFROST`. The minimal defconfig keeps Panfrost GLES and does not select PanVK. Linux 7.3.7 and U-Boot 2026.10 are the Zlyme pins in this tree. A later authorized refresh can replace any of these selections |
| uMTP-Responder | `github.com/viveris/uMTP-Responder` tag `umtprd-1.8.1` | `1.8.1` | Buildroot's `umtprd` package, selected by the product defconfig. Tarball SHA-256 `6f57f61a1993059bcdd5f598d8c2a3888991497ef42ba3594947f00bd7746b1f`, license file SHA-256 `8ceb4b9ee5adedde47b31e975c1d90c73ad27b6b165a1dcd80c7c545eb65b903`. GPL-3.0+. Zlyme ships that recipe unchanged. Phase 12C below |
| Stock preloader installer | `apommel/FlipBase` | `e09d37bb0f03c34e564d61bd02164f332d8515a8` | `MY355_FW_INSTALLER_VERSION`. `apommel/baseos-my355` redirects here. MIT. `mkfwimg.py` writes `miyoo355_fw.img`. `pack-fwimg.py` writes `miyoo355_fw-maskrom.img` and `miyoo355_fw-restore.img` in the same container. `miyoo355_fw-multiboot.img` is a copy of `miyoo355_fw.img`. `post-image.sh` writes a `.sha256` for each. The Build workflow uploads all four images and their checksums. A fresh card receives only `miyoo355_fw.img`. The OTA receives none. To bump: review the upstream diff, change the pin and `.hash`, rebuild, compare `miyoo355_fw.img`, rerun `scripts/tests/test_fw_helpers.sh` and `scripts/tests/test_phase11c.sh`. Do not track `main` |
| NextUI fork | `Zetarancio/NextUI` | `f0aef33555d64f9ddd3be0e00c1f64a55978d219` | `NEXTUI_VERSION` in `package/system/nextui/nextui.mk`. This is the phase-21 development pin on NextUI `phase-21-volume`. NextUI zlyme and firmware main remain 3aff9c42777bf69ff476601b7011b05f753ba8cd. It is not on NextUI `main`. On 2026-12-02 LoveRetro main was b6ec1343c0a2636ddaf2502fde52cff237c67377. The fork was 112 commits ahead and one behind. That commit changes status drawing from `BT_isConnected()` to `PLAT_btIsConnected()`. This pin already does that, and my355 reads the atomic written by the network poll, so the pin did not move and the frontend was not rebuilt. The my355 link cache is an SDL atomic. The Bluetooth enable flag uses a lock-free load and store, and the settings line stays bluetooth=%i. The Wi-Fi pill reads one published signal category. The Wi-Fi enable flag uses a lock-free load and store, and the settings line stays wifi=%i. `runCmdTimeout()` reaps its shell if the calling thread is cancelled. That helper is not in the installed F3 image. Published zlyme44.4 pinned f595d7862d8f5dac722aaa9960307609be903db8. Published zlyme44.3 pinned 9931d99ebbcda2359bd8fcb03c2de11dcfe453ec. The parent of the current pin contains the merge of LoveRetro/NextUI `5291344`. my355 does not list Show Quickswitcher UI, and the getter stays on so a saved off value still draws those controls. Orphan game preferences says "Remove settings for games that no longer exist." A connected radio draws the rune at `(53,104)`. Any non-default sink draws the external-audio glyph at `(79,104)`, including when it is the only extra mark. A Bluetooth volume pill uses the rune above zero and the headset glyph at `(66,104)` at zero. Other sinks use the speaker and mute glyphs. my355 reads `/run/zlyme/pipewire/active` as that sink. That icon behavior has not been seen on a Flip. Recently Played uses the shared override, then `/storage/bg.png`, then the firmware picture. A leftover folder picture is not used. The route file is read at most twice a second. A list row's selection pill and its scrolling text use one width. The hardware cluster limits the first row. Art Book stops at x=320 and does not also subtract that cluster. Game art width percent multiplies before the cast. On the installed 2026-10-23 development image, the first row, a later row, a ROM thumbnail, Art Book artwork, scrolling inside the pill, and the default Game art percent were accepted. A separate user-background check was not made. As of 2026-10-26, f595d7862d8f5dac722aaa9960307609be903db8 was recorded as NextUI `zlyme` HEAD. A later pin still has to reach NextUI `zlyme` before it is the pin on Zlyme `main`. `main` on that fork is the separate upstream line. Closing the lid calls the same mem sleep as the power button. The screen timeout stays a hybrid wait. Game settings can restore the stock RetroArch configuration. Reset PortMaster is on Game. A verified Recovery write offers shutdown or restart and does not write again in that Settings session. The selected description sits above the hint pills. Settings can set the root SSH password and About shows it, plus the Samba account status and the Syncthing status from `zlyme-syncthing-gui`, when that page opens. Settings → Network → Samba Password sets the share password through `zlyme-samba-auth` on stdin. Game art prefers a PNG and also reads a JPEG in the same `.media` directory. The updater says an install may reboot more than once and shows a recent download rate. PAK launches are a ZLYME1 text file carrying the launch.sh path and an optional ROM. A rejected launch removes a leftover /tmp/next and stays in the menu |
| PortMaster | `PortsMaster/PortMaster-GUI` | `2026.06.23-0015` | `PORTMASTER_VERSION`. Stable channel through 2026-10-16. SHA-256 `772f2d56fc1abfbf79a3404ca78f240776c81c5a5b92786a0a748ae554339b7b` in `portmaster.hash`. The image ships the zip as a seed. Prepare maps `zlyme` to `PlatformZlyme`, a `PlatformBase` subclass. Review a newer stable release when one is published. A compatibility fix from a beta or alpha tag needs a named benefit and a named regression risk, and it does not move this pin by itself. GitHub does not mark `2026.10.03-1041` as a prerelease; its release text says alpha. ROCKNIX `next` at `5e81daa9748b5139eaca899578da43c4e10e8724` was compared for the unpack-on-storage pattern. ROCKNIX `7cffc96617df2a051af091182e8a3d270fd794a4` installs PortMaster `2026.09.13-0343` with `/usr/lib/compat` from `compat.tar.gz` and `clibs=/usr/lib/compat/`. Zlyme does not install that ROCKNIX PortMaster package. The later pinned allowlist is the PortMaster ROCKNIX compat archive row. ROCKNIX is not the version authority. On 2026-12-02 the newest release in a 100-release read whose text says stable was still `2026.06.23-0015`. Newer tags in that read say beta or alpha in the release text |
| PortMaster Theora compatibility | Xiph libtheora | `1.1.1` | `PORTMASTER_THEORA_COMPAT_VERSION`. Tarball SHA-256 `f36da409947aa2b3dcc6af0a8c2e3144bc19db2ed547d64e9171c59c66561c61` from `downloads.xiph.org` `SHA256SUMS`. BSD-3-Clause, `COPYING` and `LICENSE`. Built from source. Only `libtheoradec.so.1` is installed, under `/usr/lib/compat`. The system libtheora stays 1.2 |
| PortMaster libxml2 compatibility | GNOME libxml2 | `2.13.9` | `PORTMASTER_XML2_COMPAT_VERSION`. Tarball SHA-256 `a2c9ae7b770da34860050c309f903221c67830c86e4a7e760692b803df95143a`, `Copyright` SHA-256 `c99aae1afe013e50b8b3701e089222b351258043c3025b64053a233fd25b4be7`. MIT. Built from source. Only `libxml2.so.2` is installed, under `/usr/lib/compat`. The system libxml2 stays 2.15, SONAME `libxml2.so.16`. This is the last release before the SONAME rename. `ROCKNIX/packages` `691f24bceb72228f20d41ddb4a1e76ed76a1b0b8` `compat.tar.gz` SHA-256 `4eba88bf7fef74489fc7d113005aec5b335519a8901e776f7d6203bbcc58b791` contains a binary of that SONAME. That file is not installed; the source-built 2.13.9 library is. The archive has no license text and no upstream version for that object. The same commit's `gl4es.tar.gz` SHA-256 `141c2a0139680ca143505b4c51462b4de0b3c2bfcc62ad6a67b86c065ede15c4` is not shipped either |
| SDL2_net | `libsdl-org/SDL_net` | `2.2.0` | Buildroot `sdl2_net`. Zlib. Selected by the product defconfig because X-Moto needs `libSDL2_net-2.0.so.0`. It is not in the ROCKNIX compat archive |
| libmodplug | `Konstanty/libmodplug` | `d1b97ed0020bc620a059d3675d1854b40bd2608d` | Buildroot `libmodplug`. Public domain, `COPYING`. `SOVERSION` 1. Selected by the product defconfig because JVGS's SDL_mixer 1.2 needs `libmodplug.so.1`. It is not in the ROCKNIX compat archive |
| PortMaster ROCKNIX compat archive | `ROCKNIX/packages` | `691f24bceb72228f20d41ddb4a1e76ed76a1b0b8` | `compat.tar.gz` SHA-256 `4eba88bf7fef74489fc7d113005aec5b335519a8901e776f7d6203bbcc58b791`. Fifty unmodified ELF files, forty-nine SONAMEs. Zlyme installs the allowlist under `/usr/lib/compat` and does not install the two SDL2 objects, `libxml2.so.2`, or `libtheoradec.so.1`. Package license `LicenseRef-ROCKNIX-portmaster-compat-unspecified`. `package/system/portmaster-rocknix-compat/PROVENANCE` names every imported file and says it is not a license grant. This is not a ROCKNIX license and it does not relicense the libraries |
| NextUI base | `LoveRetro/NextUI` | `5291344b3aceae5fa197437a70824afb41e2d338` | `UPSTREAM` file inside the fork pin |
| OpenBOR | `DCurrent/openbor` | `v7533` | `OPENBOR_VERSION`. Directory overrides are `package/emulators/openbor/0003-runtime-directories.patch`. On 2026-12-02 this was still the newest tag. `master` was 495 commits ahead and was not selected |
| PPSSPP | `hrydgard/ppsspp` tag `v2.0` | `30ac244e064748164c2ea4a135a597761aa1ab63`, published 2026-12-09 | `PPSSPP_VERSION`. Official `ppsspp-2.0.tar.xz` release asset SHA-256 `c0950f209c62284e7c2429d8668a42ab0c3d2a65c9402440a76475499d40d2da` (publisher digest). Its tarball workflow checks out submodules recursively. The recipe uses SDL3 and SDL3_ttf. Bundled FFmpeg source is LGPL-2.1-or-later; its notices and the unchanged PPSSPP license are hashed. Two local SDL3 patches restore the v1.20.4 direct-display contract and release a failed KMSDRM window before the other graphics backend. No proprietary PSP firmware is added by Zlyme. A product-toolchain cross-compile of PPSSPPSDL succeeded. The December 11 product image contains PPSSPP and its assets. Package legal-info passed; the package-level check is not a complete redistribution audit. The [Phase 20 plan](research/phase-20-plan.md) records accepted OpenGL play and Mali Vulkan pipeline evidence. |
| DSperate | `beebono/DSperate` tag `v4.2.0` | tag `v4.2.0`, published 2026-11-30 | `DSPERATE_VERSION`. GPL-3.0-or-later, plus the FreeBIOS BSD-2-Clause notice, the OFL for the Noto glyphs, the GPL-3.0-or-later font exception for WenQuanYi, and MIT for vendored miniz. `0001` does not link `usrcheat-analog.dat`. JIT and NEON on. Vulkan, GLES, Wayland, achievements, networking, and PGO off. The SDL2 KMS launcher is unchanged. A new config, or one with no active `cart.cache` assignment, sets `cart.cache = off` so a zipped ROM is not kept beside the zip. An existing assignment is left alone. Save-state format number stays 4. The morning comparison that kept v3.4.0 is superseded. |
| mkxp-z | `white-axe/mkxp-z` | `650cb0888a07d0b5044e131160ddfa53feaf595b` | `LIBRETRO_MKXP_Z_VERSION`. One wrapper directory is `0001-one-wrapper-archive-root.patch`. On 2026-12-02 this commit was the tip of the fork's `libretro` branch. The official `mkxp-z/mkxp-z` tree, default branch `dev`, has no libretro build. The fork's `dev` branch has diverged from this commit. The pin stays |
| Wine | `Kron4ek/Wine-Builds` | `11.6` asset `wine-11.6-amd64-wow64.tar.xz` | SHA-256 `045549657b513c2fb191734b0434c81000b36ba4d482d1688bf99f80a8ee07a5` in `wine-amd64.hash`. Vanilla `amd64-wow64`, not staging. On 2026-12-02 Kron4ek's newest tag was 11.23, a later development build, with `proton-11.0-3` beside it. 11.6 stays. The Phase 18C non-ASCII path result is unchanged. The prefix path stays `/storage/.config/nextui/my355/wine-prefix` |
| Box64 | `ptitSeb/box64` | `2f130fab1d6e1a4ee8a71dc60cfdfcc839ad192a` (v0.4.4) | `BOX64_VERSION`. `BOX32=OFF`. That commit is the v0.4.4 tag, published 2026-08-02, and it was still the newest release on 2026-12-02 |
| Box86 | `ptitSeb/box86` | `bb716a2a6576cc06da811bf55e31e2f6f03b7596` | `BOX86_ARMHF_VERSION`. MIT. ARMHF `ARM64=ON`, `ARM_DYNAREC=ON`, `NOGIT=ON`; no binfmt, config, or bundled x86 libraries. Source SHA-256 `474bf47f4f03d40f0c664578c9eee90f29eaf3d25f5d86ffe4e50c603a44eaa6`, license SHA-256 `56215a2e982c1fde0f63afcdeff6c0f44826711f17e9c87a4c1d2cfb1694a789`. On 2026-12-02 this commit was still the `master` tip, dated 2026-10-20. Tag v0.3.8 is older. The ARMHF runtime was not rebuilt |
| ARMHF PortMaster libraries | Buildroot `2026.08.2` packages | SDL2 `2.32.10`, OpenAL Soft `1.24.3`, FreeType `2.14.3`, bzip2 `1.0.8`, PulseAudio `17.0` client | Built by `configs/zlyme_my355_armhf_defconfig` into `/usr/lib/zlyme-armhf`. Zlib, LGPL-2.0+, FTL or GPL-2.0+, bzip2, LGPL-2.1+. GameMaker's 32-bit `gmloader` needs the first three, and the `libzip.so.5` it bundles needs bzip2. SDL2 takes the board SDL2 patches. PulseAudio is built without its daemon. Its recipe also selects libsndfile `1.2.2`, GLib, and libltdl (LGPL-2.1+), plus libffi (MIT) and PCRE2 (BSD-3-Clause). Not taken from another distribution |
| GL4ES ARMHF | `ptitSeb/gl4es` | `2037865590d410bcd7b8d1f22b841472ed6d39ac` | `GL4ES_ARMHF_VERSION`. MIT. Isolated under `/usr/lib/zlyme-armhf/gl4es`. Source SHA-256 `eaee3043a95eab40570539592f3f85f23d855286418dfacd961fa91d5211560d`, license SHA-256 `69a3049c77abd88658f6ad7cf6a5b6ceb5cf03b80e60f7c4657d90322cfab7bd`. Not the AArch64 ROCKNIX pin |
| ROCKNIX | `ROCKNIX/distribution` `next` | `a55d58a1209b35e287dd55a3aad67a5543b467ce` | carries gpSP `8d268a6bb2cd799f8f2791ebb544a7ef550cfc6f`, the `package/emulators/libretro-gpsp` pin |
| KNULLI | `knulli-cfw/knulli-linux` `knulli-main` | `6a23957a19a1df18989ac6aa5e9fff003ae611ed` | carries the older gpSP `d6decfa3`; compared, not adopted |
| SpruceOS | `spruceUI/spruceOS` | `2b7bc4a79359de14ea4d4f00da9801a937e2846d` | Recorded CPU floor table in `package/system/zlyme-session/governor.sh`. Also the Miyoo Flip emulator-selection and handheld-configuration reference. This commit is the governor import, not a review of the whole tree |
| ROCKNIX | `ROCKNIX/distribution` | `fe127fad01f6006bea1734ebde87d1c02cc6d256` | RK817 patch `001`, applied as local `0003`; `002`, `005`, `008` not adopted |

The Phase 14 Box/runtime comparison is a dated review, not a new
authority or a request to follow those branches. It used Batocera
master `cac5b73176de87ec6670f9a7f0d7306a75a969fb`, KNULLI
`knulli-main` `57afa662009641d181f57241bcc480119b131530`
with Batocera submodule `487014d91147610ebdd62f870009d4563ac61763`
and Buildroot submodule
`c2d7985b7528db04c783851db36a5c83ad848c0e`, and ROCKNIX `next`
`8b70f693b87464efb2ad0febe570db8eb67b6563`. Batocera's AArch64
RK3568 selects Box64 with BOX32 and has no Box86 package. KNULLI's
AArch64 RK3566 target selects neither system Box package; one
game-local Box86 directory is not that support. ROCKNIX selects Box64
for AArch64 and Box86 in its enabled 32-bit RK3566 side, with matching
32-bit libmali. Zlyme uses these as packaging evidence only. The
adopted implementation is its own ARMHF Buildroot target, private
glibc and Mesa/Panfrost userspace, explicit runners, and no binfmt
registration. Detailed evidence is in
`docs/research/phase-14-portmaster-capability.md`.

Zlyme uses the ROCKNIX-carried gpSP revision, the newer of the two pins compared above, and does not follow current libretro gpSP HEAD. The recipe records that pin's default sound rate. The RK817 dispositions are in `docs/OPERATIONS.md` and `docs/research/phase-06-deep-suspend.md`. ZcrapeGoat's import is recorded below.

### Phase 12B1 emulator source pins

These replaced the GCC 15 and glibc 2.44 build patches added for the 2026.08 release. The Buildroot, Mesa, Linux, and U-Boot pins above did not move.

Flycast standalone moved from tag `v2.5` (`5f4eefab5852d1c832ad8ffdf514fef8c217f1ac`) to v2.7, pinned by commit `5aa091fde632fb332c8d8c34e280d62dc951954c` (19 August 2026). The removed patch, 0001-glslang-cstdint.patch, lived in `package/emulators/flycast`. It added `<cstdint>` to glslang `SPIRV/SpvBuilder.h` at submodule `76b52ebf77833908dc4c0dd6c70a9c357ac720bd`. The v2.6 and v2.7 submodule is `fc9889c889561c5882e83819dcaffef5ed45529b`, which already includes that header. The recipe still builds the standalone SDL2 binary, not the libretro core: host SDL2, GLES with OpenGL left on, Vulkan when the loader is selected, and DirectX off. v2.7 also compiles the bundled DreamPicoPort client. Lua, libao, PulseAudio, and MiniUPnPc were absent from the sysroot, so those backends stayed off. ALSA and libzip stayed on. The install path is still `/usr/bin/flycast`, and `DC.pak/launch.sh` is unchanged. The recipe uses that commit because upstream has both a tag and a branch named v2.7. Batocera packages tag `v2.7`. ROCKNIX packages libretro Flycast `c3763d8fc4208dd6f8f0bc456383543b8406a8a0` with its own GCC 15 patch. That is a different source line and was not adopted. KNULLI `knulli-main` at `57afa662009641d181f57241bcc480119b131530` packages libretro `flycastvl` `4a913e063c95d1fae98afc64645831de0bcad57e`, not standalone Flycast.

MAME2003-Plus moved from `3bfa9f89ab1ff4ac73a94e8ed1a9a7dbeb18d564` (27 February 2024) to `5da0428c7f9536577febfa092543c98d3b5767b4` (15 September 2026). The removed patch, 0001-glibc-narrow-math-names.patch, lived in `package/emulators/libretro-mame2003-plus` and macro-aliased `fadd`, `fsub`, `fmul`, and `fdiv` in `src/machine/model1_machine.c`. The upstream fix is `4a9aec73e59df9ed7399c2825fa8905cce5169d0`, "fix build with gcc 15 (#1900)", by Rudi Heitbaum. It renames those helpers to `l_fadd`, `l_fsub`, `l_fmul`, and `l_fdiv` and updates the function-table entries. That commit is 369 commits after the old pin. The selected revision is the Batocera pin, which contains the fix and is 266 commits after it. ROCKNIX `packages/emulation/libretro-mame2003_plus` pins `5373e38e1091eb28f075513ecdc2575bafc8a5e3` (2 May 2026). ROCKNIX `projects/ROCKNIX/packages/emulators/libretro/mame2003-plus-lr` pins `a045126dad33d70ce555e7e7fe22a69d3a1efcc7` (24 August 2026). Both are ancestors of `5da0428c`. Upstream `master` was `e05caba0aa33cae580d104c45c6caa6406617e3b` (9 October 2026), 20 commits newer, and was not taken because no compared distribution had integrated it. The installed names stay `mame078plus_libretro.so` and the `mame2003_plus_libretro.so` symlink. Metadata still lands in `/usr/share/batocera/datainit/bios/mame2003-plus`, including samples. The Makefile `-O3` to `-O2` rewrite remains. The UI-text substitution for "to continue" no longer matches the pinned source and was removed. KNULLI does not package this core. Its arcade core is `mame2003-xtreme` from `KMFDManic/mame2003-xtreme` at `ca7712a5488b27ab7fdec1c51a17a8edf21f9f23`.

Mupen64Plus-Next moved from `c7cd8edcd015ddcbd4a2e984573c9c1d1ddd0b6e` (19 July 2024) to `6752836de8b224febfd5708444755b77712ac939` (11 September 2026). The removed patch, 0001-hires-cstdint.patch, lived in `package/emulators/libretro-mupen64plus-next`. The upstream fix is `916c7cfa57def1d83c6bd5a42effc27c1af61856`, "GLideN64: fix a build error by adding the missing #include <cstdint>", by pstef. The selected revision is 9 commits after that fix and is the Batocera pin. It built with the existing Zlyme flags: aarch64 dynarec, `FORCE_GLES3=1`, `EGL_NO_X11`, and `-lmali` when libmali is selected. Batocera also passes `-std=gnu17`, `-Wno-error=incompatible-pointer-types`, `-Wno-error=implicit-function-declaration`, `-Wno-error=int-conversion`, and `-include stdint.h`. Those were not copied. The installed names stay `mupen64plus-next_libretro.so` and the `mupen64plus_next_libretro.so` symlink. 000-makefile.patch was removed. It added platform stanzas for s905gen2, s905gen3, rk3326, h5, h616, and odin. The Flip passes platform `unix arm64`, which takes the upstream unix block: `ARCH=aarch64` selects the aarch64 dynarec and `FORCE_GLES3=1` selects GLES3. ROCKNIX `packages/emulation/libretro-mupen64plus-nx` pins `47eb46ea8dbaacf3e1d817e3d0869dad8a91d863` from `kodi-game/mupen64plus-libretro-nx`. That history has diverged from the official fix (2 ahead, 3 behind) and still carries a local `<stdint.h>` patch. ROCKNIX `projects/ROCKNIX/packages/emulators/libretro/mupen64plus-nx-lr` pins official `f275caf4b2bfa1e6d1c51636746ea793f3d80320`, which is an ancestor of the selected revision and already contains `916c7cfa`. KNULLI does not package this core. Its N64 core is `parallel-n64` at `1b57f9199b1f8a4510f7f89f14afa9cabf9b3bdd`.

### Phase 12C USB file transfer

uMTP-Responder 1.8.1 is the 2026.08 `umtprd` package. The recipe downloads the tag tarball from `viveris/uMTP-Responder` and installs `/usr/sbin/umtprd`. Zlyme does not fork that repository, vendor the source, or carry a patch. `zlyme-usb-transfer` starts it with `umtprd -conf` and a configuration written under `/run/zlyme/usb-transfer`. The product defconfig selects `BR2_PACKAGE_UMTPRD`. The minimal defconfig does not.

ROCKNIX `next` packages uMTP-Responder 1.6.8 and a multi-board gadget script, `usbgadget`, that can start MTP, mass storage, and several network functions. The 12C comparison used that script's MTP FunctionFS order: create the `ffs.mtp` function, mount FunctionFS, start the responder, then write the UDC. Zlyme also sets `max_speed` to `high-speed` for the same reason that script does: the responder's FunctionFS descriptors have no SuperSpeed set, and a SuperSpeed-capable DWC3 stalls the host on the missing descriptor. The rest of that script was not copied. Zlyme does not pick the first UDC name, call `killall`, sleep before bind, switch USB role, or start ECM, RNDIS, or NCM.

ROCKNIX `usbgadget` is GPL-2.0. Its `usb_trigger` documents that binding an RK3566 gadget with the cable unplugged logs `dwc3 fcc00000.usb: failed to enable ep0out` and that the host then cannot enumerate. It recovers by writing `disconnect` or `connect` to the UDC `soft_connect` file, using the USB2 PHY extcon: SDP and CDP are data-capable, and DCP is not. A udev rule runs that trigger on extcon changes. Zlyme does not install that script or that rule. `zlyme-usb-transfer` keeps the same `soft_connect` sequence inside the MTP session: one soft-disconnect while SDP and CDP are clear, one soft-connect when either is set, and no further write until the cable changes. The session ends the watcher. Debugfs is not required. That sequence was host-tested and, on 2026-10-12, hardware-exercised on `fcc00000.usb`. Both sysfs writes were accepted and the host did not enumerate the gadget, so the ROCKNIX sequence is not treated as a fix. Linux 7.3.7 still has the UDC `soft_connect` attribute and the 2020 DWC3 endpoint-command timeout of 5000 polls (`dwc3_send_gadget_ep_cmd`). That timeout does not cover a PHY that is powered off because VBUS is absent.

The USB id is `1d6b:0100`, the Linux Foundation PTP gadget id in the uMTP 1.8.1 sample configuration. It is not assigned to Zlyme. It is also not Miyoo's vendor id `2207` and not the Rockchip MASKROM id `2207:350a`. The serial string is the constant `zlyme`, so the gadget does not publish a board serial. Two uMTP devices on one host can collide on `1d6b:0100`.

`src/fs_handles_db.c` in that tag follows symlinks. `fs_entry_stat` uses `stat64`, and `entry_open` uses `open` without `O_NOFOLLOW`. A link inside a share is followed, including one created after the session starts. Zlyme does not patch the responder for that. The latest GitHub release is still tag `umtprd-1.8.1`. Unreleased `master` adds `src/mtp_sanitize.c` `check_realpath` and a `build_full_path` check. Both call `realpath` and then compare a string prefix. The prefix loop in `check_realpath` does not advance its index, and a prefix comparison accepts a sibling directory whose name starts with the share path. `realpath` followed by `open` is also a path-replacement race. That revision was not adopted and the package stays 1.8.1 with no Zlyme patch.

Filesystem roots are exported because `/usr/sbin/zlyme-usb-enter` (`package/system/zlyme-usb-transfer/zlyme-usb-enter.c`) puts the responder in a private mount namespace. The kernel already has `CONFIG_NAMESPACES`. Landlock is not enabled and was not turned on. User namespaces are not enabled. The helper walks each export with `O_NOFOLLOW`, clones that mount with `open_tree` without `AT_RECURSIVE`, and `pivot_root`s away the old root before exec. A directory on the cloned filesystem, including a hidden directory on `/storage`, is visible. A symlink to a path that was not cloned is not. A nested mount is not copied. Kernel exFAT and VFAT are exported the same way. A read-only volume uses the responder's `ro` option and is not remounted. NTFS, FUSE, and the other types stay mounted and are not shared. The card is not reformatted and not unmounted. `/boot` is not an export.

### Phase 0 comparison snapshot

| Role | Remote | Revision seen |
| --- | --- | --- |
| Hardware wiki | `Zetarancio/Miyoo-Flip-Mainline-Linux-Reverse-Engineering` | `b08e335` |
| Archived ROCKNIX fork | `Zetarancio/distribution` (`flip`) | `d249b09bd9` |
| SpruceOS | `spruceUI/spruceOS` | `90a10ed1a` |
| NextUI | `LoveRetro/NextUI` | `ae652648` |
| BaseOS | `apommel/baseos-my355` | `85b67b4` |
| KNULLI | `knulli-cfw/knulli-linux` | `0b1fd94` |

The SpruceOS row is the Phase 0 snapshot. The governor table uses `2b7bc4a` above. The longer Phase 0 notes, including which tip each clone was behind, stay in `docs/archive/NOTES.md`.

## Safe agent request

A maintainer can ask:

> Check whether `<package>` has a newer stable upstream version. Compare Zlyme's current recipe with KNULLI `knulli-linux`, ROCKNIX `distribution`, and Batocera. For a Miyoo Flip emulator choice, also compare SpruceOS. For an RK3566 kernel or board change, start with ROCKNIX's relevant board and SoC commits. Do not modify anything yet. Report versions, relevant patches, build-option changes, license changes, and what you would update in Zlyme. Say which interval was reviewed and which components stay unchanged.

Then, after reviewing the report:

> Apply the `<package>` update following `AGENTS.md`, `docs/ENGINEERING_PRINCIPLES.md`, and `docs/UPSTREAMS.md`. Preserve Zlyme's direct KMS path and the one PipeWire graph: WirePlumber, `pipewire-pulse`, ALSA as the hardware backend, the BlueZ monitor for A2DP, and `zlyme-audio` for routing. Do not import unrelated distro integration.

This two-step workflow is safer than telling an agent to "update everything".

## Art Book wallpapers

`package/system/zlyme-artbook` downloads Art Book Next commit `d772d07109701d9bd7c9fda305bfef6601105ab8` as `d772d07109701d9bd7c9fda305bfef6601105ab8.tar.gz`, SHA-256 `430110584bafa614b7a3f4af1891c675e58de60e6658e3758d0724554f77ebd3`. License CC BY-NC-SA 2.0, stated in that repository's README. The host composes transparent 640×480 system overlays from `_inc/systems/artwork` and `_inc/systems/logos` and installs them into the squashfs. They are firmware assets, not a runtime download. The ten Tool backgrounds are original illustrations supplied for Zlyme. RPG Maker XP is a Zlyme drawing. `resources/system-art-mask.svg` is that commit's `resources/artwork-masks/system-art-mask.svg`, viewBox 453×1080. `resources/system-art-alpha.png` is the shared alpha of the Tool backgrounds, 454×1080, not an SVG raster. The upstream image set is not vendored. Pico-8 and fake-08 share `pico8`. There is no bundled list wallpaper. Theme Manager is not shipped. The retired Timothy Bueno pack `f5fe9929148748d0d5039b993c4815818fbb921a` is recorded in `docs/research/phase-14-nextui-theme-manager.md`.

## ZcrapeGoat

Vendored source, not a git submodule and not a patch stack.

```text
upstream: https://github.com/Helaas/nextui-scrapegoat-pak
tag: v2.3.0
commit: c52f749eae21a4c02c767e485fef2abbb773f2d7
license: MIT
tree: package/system/zcrapegoat/src
record: package/system/zcrapegoat/src/UPSTREAM
```

Zlyme modifications after that import are ordinary commits in this repository. ZcrapeGoat now builds with Zlyme's standalone MIT SDL2 UI (`package/system/zcrapegoat/src/src/zg_ui.{h,c}`) rather than NextUI Apostrophe headers. A later update compares a new pinned upstream revision with this tree and imports that revision. Do not follow upstream HEAD.

## Music Player and Moonlight UI

`package/system/music-player` builds `nborodikhin/nextui-music-player` v1.17.0 (MIT) against Zlyme's standalone MIT SDL2 adapter (`package/system/music-player/zlyme_shim/`), removing its build and runtime dependency on NextUI SDK objects and `libmsettings`. The native helper `zlyme-music` links the same `player.c` engine and SDL2_image so embedded MP3 and M4A artwork can be written for the native page. That link resolves `SDL2_image`, `sdl2`, `samplerate` and `opus` through pkg-config and stops if the query fails. The package selects and depends on Opus so that library is staged before the helper link. `0003-embedded-art-bounds.patch` keeps the remaining M4A cover bytes after the data-atom header and rejects an oversized cover before decode. `0004-downloader-use-transport-errors.patch` removes the ICMP prerequisite from explicit search and helper-update requests. Automatic queue resume still uses `Downloader_checkNetwork`. Certificate verification, cancellation and transport timeouts stay. Network artwork fetch stays stubbed in that helper.

Moonlight streaming uses `package/emulators/moonlight` (`moonlight-embedded` commit `a6bf7154a743d4f74a1b377e730f188352a1b80c`, GPL-3.0), storing pairing keys in `/storage/.config/moonlight/keydir`. Native Zlyme sessions launch the source-built MIT SDL2 UI `package/system/zlyme-moonlight-ui` (`/usr/lib/zlyme/moonlight/zlyme-moonlight-ui`, UI preferences in `/storage/.config/moonlight/ui.conf`). Retained NextUI coexistence sessions keep the MIT prebuilt `package/system/nextui/paks/Tools/Moonlight.pak/moonlight-pak` (SHA-256 `064dcf4003b6410d633e26b46663e0f8748f7016b115dab3068bcc8fd0f61869`, rebuilt from `richieszemeredi/nextui-moonlight-pak` v0.1.0 + Apostrophe at commit `a9879b7d`) until 21J1 retirement.
