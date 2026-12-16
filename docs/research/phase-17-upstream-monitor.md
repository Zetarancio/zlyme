# Phase 17 upstream monitor

Status, 2026-11-04: ROCKNIX was then a partial scan. 17G2 records the KNULLI and Batocera tips and a two-recipe pilot. 17G3 records the LoveRetro tip. 17G4 records the BaseOS tip. 17G5 compares Linux 7.2.10 with tag v7.2.15. At that date every reviewed-through cursor was unknown. The checkpoint table is the current cursor. This file does not move a pin, apply a patch, or authorize a build or a device test. Policy stays in `docs/UPSTREAMS.md`.

## Checkpoint fields

Each source has two cursors. They are not the same value.

| Field | Meaning |
| --- | --- |
| Last observed HEAD | The tip read from that source. Not a review. |
| Observed at | UTC time of that read. |
| Reviewed through | The last commit whose interval was fully enumerated and whose relevant candidates were triaged. Enumeration plus that triage is the review. It does not mean every package diff was read. Unknown until that happens. A checkpoint is not a future source pin. |
| Triage date | UTC date of that complete triage. Blank when the cursor is unknown. |
| Scope | What the review covered, and what it did not. |
| Outstanding | Candidates not accepted and not rejected. |

A failed or partial scan does not move "Reviewed through". A rewritten upstream history is reported. It does not silently reset the cursor. A later scan separates new commits since the last observed HEAD, unresolved candidates already recorded, and the unreviewed backlog. It does not repeat a candidate investigation whose evidence is still valid and which upstream has not superseded. Zero commits after a verified base are evidence of no new candidate. They are not an audit of the history before that base. The Phase 0 snapshot in `docs/UPSTREAMS.md` is historical. The Compared revisions table records specific comparisons, including pins the current tree still uses. Neither table is one of these cursors.

## Checkpoints

| Source | Last observed HEAD | Observed at | Reviewed through | Triage date | Scope | Outstanding |
| --- | --- | --- | --- | --- | --- | --- |
| ROCKNIX `ROCKNIX/distribution` branch `next` | `1f458414f03e0ae6ce946c742f1580d1421c93b8` | 2026-12-01T20:25:47Z | `1f458414f03e0ae6ce946c742f1580d1421c93b8` | 2026-12-01 | `f2148e8061e38a44d1b71bac3efeddb0c9385084` through that tip. 637 commits were enumerated. Relevant kernel, GPU, MMC, memory, and input candidates were triaged. Other package diffs were classified from subject and path, not read in full. History before the start was not reviewed. | CPU OPP voltages are a development candidate in the kernel tree, not accepted policy. Still deferred: CMA size, GPU genpd clocks, watermark boost, `RT_GROUP_SCHED`, upstream ATF. InputPlumber v0.82.0 is in source. On this 2026-12-01 checkpoint the product WirePlumber pin was still 0.5.14. The 2026-12-02 update below records 0.5.19. SD resume retry removed from the kernel integration. |
| KNULLI `knulli-cfw/knulli-linux` branch `knulli-main` | `57afa662009641d181f57241bcc480119b131530` | 2026-11-03T01:09:51Z | Unknown | | PPSSPP and standalone Yabasanshiro recipes at that tip. Not a repository interval. | No PPSSPP version change. Standalone Saturn patches do not transfer. |
| Batocera `batocera-linux/batocera.linux` branch `master` | `a89288d0979cdf578b2ce69d686a823c06c29d32` | 2026-11-03T01:09:51Z | Unknown | | PPSSPP and libretro Yabasanshiro recipes at that tip. Not a repository interval. | PPSSPP v1.20.4 is unverified. The libretro pin is a proposal. |
| LoveRetro `NextUI` branch `main` | `b6ec1343c0a2636ddaf2502fde52cff237c67377` | 2026-12-02T14:21:35Z | `b6ec1343c0a2636ddaf2502fde52cff237c67377` | 2026-12-02 | One commit after `5291344b3aceae5fa197437a70824afb41e2d338`. Status drawing. The pin already calls `PLAT_btIsConnected`. History before the ancestor was not re-audited. | No source change. The pin stays `3aff9c42777bf69ff476601b7011b05f753ba8cd`. |
| apommel `FlipBase` branch `main` | `5ff26457be7eb60988facd832297868e659dde04` | 2026-12-12T20:56:18Z | Unknown | | Seven commits after `5667a0c176eb3533f0dcee2ff09967866e72029f` enumerated. Boot docs and the I2C, preboot, and splash candidates at `v2.0.0` (`6a5021da679206e71b073e5882a071008588c806`) were read. Not a whole-repository review. History before that checkpoint was not line-reviewed. | PMIC I2C 400 kHz and `my355 cpu 1104` in preboot were adapted. 1800 MHz decompression, the fbdev commit patch, zstd, and the installer were not imported. |
| Selected Linux | Tag `v7.2.15`, peeled `497791a0a96b866d90add64041c47acdff49cae6`. Not a branch | 2026-11-04T09:10:56Z | Unknown | | This row compared pin 7.2.10 with v7.2.15. The product pin is now 7.3.7. That comparison is in the phase-20 plan, not in this row. The commits between v7.2.10 and v7.2.15 were not fully reviewed. | The 7.2.15 comparison stays deferred. It does not select the pin. |

Update, 2026-12-02. PPSSPP v1.20.4 is the product pin. The emulator and compatibility dispositions are in [phase-20-plan.md](phase-20-plan.md). The LoveRetro cursor moved to the one commit after `5291344`. The other cursors in the table did not move. The product WirePlumber pin is 0.5.19. That does not change the ROCKNIX cursor.

`f2148e8061e38a44d1b71bac3efeddb0c9385084` is the start of the ROCKNIX interval. Its subject is a DuckStation AppImage change, committed 2026-09-30T01:47:46Z. History before that SHA was not reviewed. The reviewed-through cursor for ROCKNIX is `1f458414f03e0ae6ce946c742f1580d1421c93b8`, recorded in the checkpoint row and in the closing section below. The other sources in this table still have no reviewed-through cursor.

## ROCKNIX observation, 2026-11-03

`git ls-remote` of `https://github.com/ROCKNIX/distribution.git` `refs/heads/next` returned `ca1093d0ae055453fcdd67f5f9515a214230de2c` at 2026-11-03T00:30:47Z. A local shallow clone of that tip contained the same SHA. `f2148e8061e38a44d1b71bac3efeddb0c9385084` is an ancestor. `git rev-list --count` of the range is 415. First-parent count is 178. The 415 includes merges. This observation's diff coverage was not complete. The 2026-12-01 closing section enumerates the combined range.

The clone's `git log --name-only` listed a subject and the changed paths for every commit in the range. The ten named candidates were diff-read. So were `ebacdb002920ea51ab373c9ec99d9e55626fddca` (Mali package cleanup; it does not delete the workqueue patch) and `b51c126c09c407d5a62ca8c419270a7de3eae897` (RK3566 config deletions for SCSI, PPP, USB touch, PTP, and camera options). Most path entries are under `projects/`. Other-SoC ports, emulator and package bumps, documentation, and GitHub workflow edits were not diff-reviewed. The RK3566 InputPlumber series beginning at `a1ea79474bb44b2cda7a0445ba7bc55db2941dcc`, and the `3ab675ddbd5c2bdc1ebbc706961b3418e937780f` port of RK3566 to Linux 7.2.7, were seen by subject only. Zlyme was on 7.2.10 at this observation, so that 7.2.7 port was behind the pin. It was not patch-reviewed.

## Candidates

The words below are this record. They map to the classes in `docs/UPSTREAMS.md`: already present covers a fix Zlyme already has, and already upstream covers a fix in the selected upstream; potentially adaptable means suitable to adapt; distribution-specific stays that class; inapplicable means inappropriate; needs more evidence means unverified. None of these commits is an accepted Zlyme patch. No device test was run. Times on the candidates are committer dates in UTC.

### `142df62157b2aa0a868942abd1e4d3bc7ffe5b08`

2026-10-02T23:51:06Z. [Commit](https://github.com/ROCKNIX/distribution/commit/142df62157b2aa0a868942abd1e4d3bc7ffe5b08). Adds the same SD resume patch under the RK3326 and RK3566 linux patch directories, and a `rocknix-automount` restart in `99-automount.rules`. No later commit in the range reverts the patch file. The patch retries `mmc_sd_init_card` once, after `mmc_power_cycle`, when an old suspended card fails to read its CID.

The patch is inside `mmc_sd_init_card`. A failed CID read, and a later failure that reaches the same label, power-cycles the host once and retries when the old card is still suspended. `rk3566-miyoo-flip.dts` sets `keep-power-in-suspend` on `sdmmc0` and `sdmmc1`. The DTS comment says a UHS 1.8 V switch on slot 1 drops the card in the other slot because the slots share `vqmmc`. The resume patch's power cycle is not that switch. Later udev commits change the automount rule and do not revert the kernel patch. That rule is distribution-specific and inapplicable. The 2026-12-01 closing section is the disposition: the patch was removed, and it adds no hardware test.

### `be4ef46474d7624195f84d3a20fcdb2903f0b17a`

2026-10-04T19:55:26Z. [Commit](https://github.com/ROCKNIX/distribution/commit/be4ef46474d7624195f84d3a20fcdb2903f0b17a). Sets `# CONFIG_RT_GROUP_SCHED is not set` in the RK3566, RK3576, RK3588, and S922X configs. No later commit in the range restores it. Zlyme's `board/my355/linux/linux.config` has `CONFIG_RT_GROUP_SCHED=y`. The 2026-12-01 closing section keeps that setting. It adds no hardware test.

### `636c3f98ab2103477c5b701b271ef4448b0692c6`

2026-10-14T20:49:44Z. [Commit](https://github.com/ROCKNIX/distribution/commit/636c3f98ab2103477c5b701b271ef4448b0692c6). Sets `CONFIG_CMA_SIZE_MBYTES=32` and deletes `0666-cma-region.patch`, which had added a 256 MiB default CMA node. Superseded for the config value by the next CMA commit. Inapplicable as a current candidate. Zlyme's fragment records 128 MiB for Panfrost and KMS scanout, and `linux.config` has `CONFIG_CMA_SIZE_MBYTES=128`.

### `bc486ad0cb384555f8fb23a785b182ad52b2e905`

2026-10-30T21:18:01Z. [Commit](https://github.com/ROCKNIX/distribution/commit/bc486ad0cb384555f8fb23a785b182ad52b2e905). Sets the RK3566 config from 32 to 48 MiB. No later CMA commit in the range. Needs more evidence before any reduction from Zlyme's 128 MiB. No Flip test is proposed for a smaller CMA.

### `98a9f5cc37ab81400b8ad5b9c6726af7aeb890f3`

2026-10-14T20:49:44Z. [Commit](https://github.com/ROCKNIX/distribution/commit/98a9f5cc37ab81400b8ad5b9c6726af7aeb890f3). Sets `HEAP_NAME=system` for RK3566 in ROCKNIX's `vulkan-wsi-layer` package. Zlyme has no such package. Graphics are direct KMS, with libmali or Panfrost. Distribution-specific. Inapplicable. No device test.

### `c803640655497a862188f22905b1d90b04fcb130`

2026-10-18T10:47:19Z. [Commit](https://github.com/ROCKNIX/distribution/commit/c803640655497a862188f22905b1d90b04fcb130). Moves the RK3566 and RK3576 linux package from 7.2.7 to 7.2.11, and moves S922X from 7.2.9 to the same version. At this observation the tip had RK3566 and RK3576 at 7.2.11. A later commit, `996c03e706c1c03e1ff6b982603345a3abd117ce`, was not patch-reviewed. At that tip, S922X was 7.3.1. Zlyme was on 7.2.10, so the 7.2.11 change was not a patch to copy. The product pin is now 7.3.7, and the ROCKNIX RK3566 package at the reviewed tip is 7.3.5. Neither fact comes from this commit. No build or Flip test is authorized by this note.

### `1598dcb6ed71efcb3cbe52bed7e4aa5648e895f8`

2026-10-21T17:47:07Z. [Commit](https://github.com/ROCKNIX/distribution/commit/1598dcb6ed71efcb3cbe52bed7e4aa5648e895f8). Lowers the typical voltages in `rk3566.dtsi` and `rk3568.dtsi` for 1.416, 1.608, and 1.800 GHz toward the named 6.12 levels. The maximum stays 1.150 V. No later OPP commit in the range reverts it. The 2026-12-01 candidate note is the disposition.

### `cd5d66e44e6bd29928b69300c45fddf3dcaaff25`

2026-10-28T01:22:36Z. [Commit](https://github.com/ROCKNIX/distribution/commit/cd5d66e44e6bd29928b69300c45fddf3dcaaff25). Adds `WQ_PERCPU` to six `alloc_workqueue` calls in the Mali Bifrost midgard tree, and defines the flag as 0 before 6.17. `ebacdb002920ea51ab373c9ec99d9e55626fddca` changes that package's make path and does not delete this patch. Zlyme's `package/drivers/mali-kbase/mali-kbase.mk` pins `rocknix/mali_kbase` `39da994bb6fc8819e5e8c1873907dd21d17e53c1`. That pin's `version_compat_defs.h` does not define `WQ_PERCPU`. Potentially adaptable after the six call sites in that pin are diffed. The next check is a host module build, not a Flip run. The module would have to be rebuilt with the kernel.

### `e48ea0f5b525076e733dd5e01082440a5d2c28f5`

2026-10-21T17:48:27Z. [Commit](https://github.com/ROCKNIX/distribution/commit/e48ea0f5b525076e733dd5e01082440a5d2c28f5). Exports `PAN_I_WANT_A_BROKEN_VULKAN_DRIVER=1` in the libmali branch of the RK3566 UI script. Superseded by the next commit, which moves that export to the other branch. Inapplicable as written.

### `9f76176e85db0cd9d8b142491d8d0d191fc5dbb3`

2026-10-26T19:40:06Z. [Commit](https://github.com/ROCKNIX/distribution/commit/9f76176e85db0cd9d8b142491d8d0d191fc5dbb3). Moves the PanVK export to the non-libmali branch and does the same for RK3576. Zlyme already exports that variable only when the saved GPU choice is `panvk`, in `board/my355/fsoverlay/etc/zlyme-gpu-env.sh`. The product defconfig builds Mesa's Panfrost Vulkan driver. The minimal image does not. Already present for that choice. PanVK stays experimental in the existing records. No new device test.

## What this scan did not review

The other commits in the 415 were not patch-reviewed in this observation. That includes the RK3566 InputPlumber series, non-Flip board ports, and ordinary package bumps. `ca1093d0ae055453fcdd67f5f9515a214230de2c` was the observed tip on that date. The checkpoint row is the current cursor.

## Package pilot, 2026-11-03

`git ls-remote` at 2026-11-03T01:09:51Z returned the KNULLI and Batocera tips in the table. Archived `knulli-cfw/distribution` was not used. The pilot read two recipe families at those tips. It did not enumerate either repository's history, so both reviewed-through cursors stay unknown. Classes below are the names in `docs/UPSTREAMS.md`. No package was changed, downloaded, or built.

### PPSSPP

Zlyme `package/emulators/ppsspp` is standalone PPSSPP, tag `v1.19.3`, commit `e49c0bd8836a8a8f678565357773386f1174d3f5`, from `hrydgard/ppsspp`. There is no local patch. The recipe keeps `HEADLESS` off, turns `USING_EGL` off, selects Vulkan only when the loader is present, uses `USE_VULKAN_DISPLAY_KHR`, and installs `/usr/bin/PPSSPPSDL`. License field `GPL-2.0`.

KNULLI's recipe at the observed tip uses the same tag and the same upstream. Batocera's recipe uses tag `v1.20.4`, commit `fa50bb1976065c4f8b1b47af227d367fe9771555`, published 2026-05-16. That tag is 2523 commits after `v1.19.3`. Those commits were not reviewed. KNULLI did not take the bump. The component upstream is the version authority.

The tag bump is unverified. It is the only PPSSPP change that could later be suitable. A package build has to keep Zlyme's flags. Upstream CMake in `v1.20.4` still turns `USING_EGL` on for an ARM device, and it still links `SDL2_ttf::SDL2_ttf`, so Zlyme's EGL override and `CMAKE_DISABLE_FIND_PACKAGE_SDL2_ttf` stay necessary. There is no Zlyme patch to conflict with. Do not rename the installed binary. Saves stay on the paths in `package/system/zlyme-session/ppsspp-binds.sh`.

Proposed check, not run: build the `ppsspp` package with the tag changed and the current options kept. Acceptance is a built `PPSSPPSDL` and the same options in the recipe. Rollback is `v1.19.3`. The 2523-commit range stays unreviewed. A later device check is justified only after that build, because Panfrost display acquisition is already a recorded limitation. It is not authorized here, and it is not a full image rebuild as the first gate.

These patches are not candidates:

- `001-batocera-path.patch` and the save-state name patches hard-code `/userdata`. Distribution-specific. Inappropriate for Zlyme's storage contract.
- `003-fullscreen_drm.patch` replaces `SDL_WINDOW_FULLSCREEN_DESKTOP` with `SDL_WINDOW_FULLSCREEN`. `v1.20.4` still has the desktop flag. It does not address Zlyme's recorded EGL blank display. Unverified, and not proposed.
- `005-reduce_vulkan_checks.patch` forces Vulkan availability true. Inappropriate without a measured load-time defect.
- `002-cmake-arm-conversion-fix.patch` adds `-flax-vector-conversions`. It is not in the upstream CMake at `v1.20.4`. The current Zlyme pin does not use it. Unverified.
- `006-cmake-sdl2-ttf-fix.patch` changes the imported SDL2_ttf target. Zlyme already skips that find. Not needed.
- `007-disable-home-pause.patch` is Batocera-only. It drops the guide button's pause mapping. Inappropriate.
- Both trees set `HEADLESS` on, which builds the extra `PPSSPPHeadless` target. Zlyme leaves it off. Not needed.
- Both trees install `wqy-microhei.ttc` over a Roboto filename. The comment cites wenq.org. No license file was in the recipe directory. Do not import it.
- Batocera sets `ARM_NO_VULKAN` on for AArch64 except its Pi boards. That contradicts Zlyme's Vulkan display option. Inappropriate.

### Yabasanshiro

Zlyme `package/emulators/libretro-yabasanshiro` builds the libretro core from `libretro/yabause` branch `yabasanshiro` at `39535a6abcad5abf9f71c8b2a7975f005ee12ed6`, committed 2024-05-23. The recipe comment says June 2023. The commit date is the pin. AArch64 selects platform `odroid-c4` so the unix platform does not pick desktop GL. `000-makefile.patch` adds Pi 5 and RK3588 stanzas and corrects RockPro64. The selected platform is `odroid-c4`, so those stanzas are not the Zlyme build. License field `GPLv2`.

Batocera's corresponding package is `package/batocera/emulators/retroarch/libretro/libretro-yabasanshiro`. It is the same core at `09ed8e5b2e97e7a848ea2514545c34c7b809e399`, committed 2026-08-23. That commit is 14 commits after Zlyme's pin, and the pin is an ancestor. Batocera's `000-makefile.patch` is the same file as Zlyme's, and Batocera applies it on the newer pin. Its RK3568 selection also uses `odroid-c4`. Its generic AArch64 selection uses `unix`, which Zlyme avoids. `001-makefile-add-sm8250.patch` is another SoC. `002-makefile-respect-arch.patch` exists because that unix path takes `uname`. Neither patch applies to Zlyme's selected platform.

The 14-commit diff was read. `0c72d2e506ffb1c4e5efb3efb0c06bdb2fb55201` adds a prototype for `SH2DynShowSttaics` in `yabause.c`. Zlyme currently compiles that call with `-Wno-error=implicit-function-declaration`. That prototype is suitable to adapt by moving the pin to `09ed8e5b2e97e7a848ea2514545c34c7b809e399`. The other diffs are Apple guards, webOS, CI, or the unix dynarec path. They do not change the Linux GLES `odroid-c4` build. Proposed check, not run: build `libretro-yabasanshiro` at that pin with the current patch and confirm `odroid-c4` is still selected. Acceptance is a built `yabasanshiro_libretro.so`. No device test is justified for a prototype and Apple guards. Rollback is the current pin. The build was not run.

KNULLI `package/emulators/yabasanshiro` is standalone. `YABASANSHIRO_VERSION` is the branch name `pi4-update` on `sydarn/yabause`, not a commit. That branch tip was `a40dace1ae0af3ebd45848549fdf396f40e3930f` at 2026-11-03T01:09:42Z. The recipe builds the `retro_arena` SDL binary with EGL, libcurl, Boost, and GLFW. It is not the libretro core. Its patches do not transfer: `001` and `011` are its libchdr external project, `002` is an EmulationStation path, `003` is an SDL audio normalizer, `004` through `009` are that port's NanoVG, menu, FPS, affinity, and CPU flags, and `005` is a SIGUSR1 handler in `thr-linux.cpp`. The libretro interval touches `thr-rthreads.c`, not that file. Batocera has no standalone Yabasanshiro recipe. `libretro-kronos` is a different core and was not compared.

No shared Saturn behavior fix was found in the KNULLI standalone tree. The one transferable source change is the libretro prototype above.

## NextUI pilot, 2026-11-03

`git ls-remote` at 2026-11-03T01:58:45Z returned LoveRetro `NextUI` `main` as `5291344b3aceae5fa197437a70824afb41e2d338`. That is the same SHA as the `UPSTREAM` file in `NEXTUI_VERSION` `f595d7862d8f5dac722aaa9960307609be903db8`. The GitHub compare of that base with itself is identical, so there are zero newer LoveRetro commits. No upstream import is recommended. Nothing in either NextUI repository was edited, and the pin was not moved.

The same read returned `Zetarancio/NextUI` `zlyme` as `f595d7862d8f5dac722aaa9960307609be903db8`, which is the pin. Its subject is a my355 Quickswitcher change, committed 2026-10-27T02:12:55Z. On that fork, the pin is 99 commits ahead of `5291344b3aceae5fa197437a70824afb41e2d338` and zero behind, so the embedded base is an ancestor of the pin. Those 99 commits were not reviewed. They are fork history, not a new LoveRetro interval.

`Zetarancio/NextUI` `main` was `a0628cdc0cee8e173a9bb94144f5c8baa22ab8e7` at the same time. That branch is not the pin, not `zlyme`, and not LoveRetro `main`.

Reviewed-through stays unknown. A zero-commit comparison does not audit LoveRetro history before `5291344b3aceae5fa197437a70824afb41e2d338`. The ROCKNIX survey and its candidate results are unchanged.

## BaseOS pilot, 2026-11-04

`git ls-remote` at 2026-11-04T08:47:43Z returned `apommel/baseos-my355` `main` as `a5c0a03af843afa93d05a601ab0154fe57befb5d`. The GitHub compare from installer pin `e09d37bb0f03c34e564d61bd02164f332d8515a8` is 20 commits ahead and zero behind. The earlier observation `e4504495057e21d2a63883ad6f8420a4963ccd32` is inside that range, not the tip. Two commits follow it. `docs/boot-chain.md` exists at the tip and was not in the diff. History before the installer pin was not reviewed. This scan does not close the open general BaseOS comparison in `docs/UPSTREAMS.md`. No source was edited. Recommendations use: investigate, adapt later, already present, or do not import.

Zlyme's U-Boot pin remains 2026.01. `board/my355/uboot/patches/uboot/006-cmd-add-my355-boot-helpers.patch` has `my355 mark`, `log`, `cpu`, and `fg`. It has no `my355 charge` command. The DDR/TPL and BL31 filenames in `configs/zlyme_my355_defconfig` were not compared with BaseOS and were not changed. Current pin, 2026-12-02: U-Boot is 2026.10. This paragraph is the 2026-11-04 observation.

### U-Boot and boot image

`4a6d9e7c4c094095f9abfeaec2aa78caa62a9e40`, 2026-10-20T19:55:20Z, changes `tools/uboot/patches/0001-cmd-add-my355-boot-helpers.patch`, `src/pwrkeyd.c`, and docs. The U-Boot charge loop's long-press constant moves from 2000 ms to 500 ms, matching the PMIC cold-boot `PWRON_ON_TIME`. `pwrkeyd` stays at 2000 ms so power-off remains a longer hold. Hardware-critical. Zlyme has no charge command to receive that constant. Selected U-Boot 2026.01 was not the source of this board command. Do not import.

`363b27d560cdc58db8549c4c4540af3fa6c63b33`, 2026-10-22T19:52:08Z, changes that same U-Boot patch so `my355 charge` writes a 2500 mA input limit instead of 1500 mA, with a 4.5 V floor. The patch comment says a weaker port receives 2500 mA as well because charge mode does not detect the charger type. Hardware-critical. Zlyme's helper does not contain `my355_charge_limits`. Do not import.

`da8a16a2c3116af5f29f42676e0c10dbc1a4994a`, 2026-10-07T19:54:31Z, adds `disable_wifi_ohci` in `tools/rkbootimg.py` and calls it from `tools/mkfit.py`. It sets vendor-tree node `usb@fd8c0000` to disabled and says the upper-port companion `usb@fd840000` must stay. Zlyme's `rk3566-miyoo-flip.dts` already disables `fd8c0000` and keeps `usb_host0_ohci` at `fd840000`. That is the mainline DTS, not a rewrite of a vendor FIT. Already present for that behavior. Do not import the Python rewriter. Copying it would be hardware-critical because it edits a boot DTB.

### Not Zlyme's boot chain

`18f65964111bf7b75bb6e724d32054066337ab4a`, 2026-10-23T18:27:16Z, stops writing `wifi_bt_vbat` in `overlay/usr/sbin/wifibt-power`. The note says that sysfs file has no `WIFI,vbat_gpio` on this tree. This is BaseOS userspace. Do not import.

`7ea517f2fdae3cc147828ebbfb01e6c55393aebd`, 2026-10-18T07:31:52Z, makes `src/fatdirty.c` return 3 when the FAT device is busy, and `mount-frontend` uses that to skip a repair. This is the BaseOS boot FAT tool. Do not import.

`898590462020249395358ab4f18758275e76979d`, 2026-10-16T15:29:15Z, changes `overlay/usr/sbin/baseos-update` so an update writes and flips only the A/B regions whose image changed. The rootfs is still always written. This is BaseOS's updater, including raw slot reads. It is not Zlyme's reconstruct path. Hardware-critical if transplanted. Do not import. The existing HDMI note in `docs/UPSTREAMS.md` is a tree snapshot at this revision. This commit's diff is the updater, not a U-Boot or plane-mask patch. That note stays as written.

`9c516da7e428476da5b7a580ce5ce2bb01a6e120` adds a SpruceOS harvest manifest, `mke2fs.conf`, and `shells`. `de44a122668544c9d9f000edd73adace039363e7` edits BaseOS `rcK`. `5b70e24efd689078bfd62522b7f17e081da21744` adds EGL and GLESv2 symlinks in `build-rootfs.sh`. The other commits are release versions, checksums, and docs. Do not import. Their bodies were not line-reviewed, so the reviewed-through cursor stays unknown.

## OHCI clarification, 2026-11-04

The 17G4 note says `rk3566-miyoo-flip.dts` already disables `fd8c0000`. The board file's comment says that. The file has no `&usb_host1_ohci` node and does not set that node's status. No patch under `board/my355/linux/patches` names the node. In `rk356x-base.dtsi` at tags v7.2.10 and v7.2.15, `usb_host1_ohci` is `usb@fd8c0000` with `status = "disabled"`. The effective status is that upstream default. The 17G4 recommendation not to import the BaseOS DTB rewriter is unchanged. The DTS was not edited.

## ROCKNIX observation, 2026-12-01

`git ls-remote` of `https://github.com/ROCKNIX/distribution.git` `refs/heads/next` returned `1f458414f03e0ae6ce946c742f1580d1421c93b8` at 2026-12-01T12:30Z. `ca1093d0ae055453fcdd67f5f9515a214230de2c` is an ancestor. The compare API reports 222 commits in that range, including merges. Subjects were read for the whole range. Diffs were read for the RK3566 kernel, CMA, MMC, Mali, and OPP candidates below, and for the later revert of the MMC clock patch. This observation did not finish the earlier 415-commit range. The closing section below is the review that sets the cursor. `e1ccfe503e722df800d8d5cc47280d4f9916739b` is a merge inside this range. It is not a kernel pin.

ROCKNIX's RK3566 linux package at that tip is `7.3.5` (`projects/ROCKNIX/packages/linux/package.mk`). That version does not select Zlyme's kernel.

- `84cdb9c1f92e`, 2026-11-04, sets `CONFIG_CMA_SIZE_MBYTES=0`. Rejected. Zlyme keeps the 128 MiB config value and the 256 MiB reserved-memory node.
- `89967541de84`, 2026-11-05, adds a watermark-boost sysctl. Deferred. It is not a kernel patch and there is no Flip measurement.
- `17413af431bb`, 2026-11-05, edits the RK3566 kernel config by hundreds of lines. Rejected as a block. It is another image's config, not a Flip defect fix.
- `bc4758ccb52a`, 2026-11-06, adds a dw_mmc CIU clock patch. `35484bc7ca69`, 2026-11-16, deletes that file. Rejected. The later commit is the revert.
- `0008-mmc-sd-retry-a-failed-resume-after-a-power-cycle.patch` is still in the RK3566 patch directory at the tip. It was copied and then removed. The closing section records why. Authorship stays Jacob Cook's.
- `0001-rk356x-set-higher-cpu-opps-to-6.12-level.patch` lowers 1.416, 1.608, and 1.800 GHz voltages in `rk3566.dtsi` and `rk3568.dtsi`. Deferred. There is no Flip measurement for those voltages.
- `001-mark-per-cpu-workqueues-wq-percpu.patch` marks six Mali workqueues `WQ_PERCPU`, and defines that flag as 0 before 6.17. Adopted on the existing mali-kbase pin. The call sites match. The pin was not moved.
- `1012-pmdomain-rockchip-let-mali_kbase-own-the-rk3568-GPU-clocks.patch` drops `GENPD_FLAG_PM_CLK` for the RK3568 GPU domain. Deferred. It changes clock ownership for both Mali kbase and Panfrost, and this pass did not establish which owner the Flip should keep.
- `8cc216390df7` adds an RK817 OCV fallback on the 6.12 patch stack for uncalibrated RK3326 coulomb counters. Inapplicable. It is not in the RK3566 7.x patch directory.
- Board DTS, joystick calibration, charge-current, and IMU changes for other RK3566 devices were not copied.

## ROCKNIX interval closed, 2026-12-01

A local clone of `ROCKNIX/distribution` `next` was fetched at 2026-12-01T20:25:47Z. `git ls-remote` returned the same tip, `1f458414f03e0ae6ce946c742f1580d1421c93b8`. No commit on `next` is newer than the December observation. `f2148e8061e38a44d1b71bac3efeddb0c9385084` is an ancestor of `ca1093d0ae055453fcdd67f5f9515a214230de2c`, which is an ancestor of that tip. `git rev-list --count` is 415, then 222, and 637 for the combined range. The 637 includes 252 merge commits. Those merges add no tree of their own. Their parents are inside the range.

`git log --name-only` listed a subject and the changed paths for every non-merge commit. Diffs were read for the Flip-relevant kernel, GPU, MMC, memory, and input candidates named below, including a generic Bluetooth change that sits in the RK3566 patch directory. Sixty-eight commits touch only another SoC's device directory. They were classified from the subject and the path. Other-board RK3566 DTS, joystick, charge-current, and IMU commits were classified the same way. Emulator, documentation, and workflow commits were classified as later package or documentation work. They were not imported, and those package diffs were not read in full. History before `f2148e8061e38a44d1b71bac3efeddb0c9385084` was not reviewed. The reviewed-through cursor is the tip, because this interval was enumerated and the relevant candidates were triaged. That is not a claim that every package diff was read.

The SD resume patch is byte-for-byte the Jacob Cook patch from `142df62157b2aa0a868942abd1e4d3bc7ffe5b08`. Linux 7.3.7 `_mmc_sd_suspend` calls `mmc_power_off`. System resume re-enables runtime PM, and `_mmc_sd_resume` power-ups the card on that runtime resume. `keep-power-in-suspend` sets `MMC_PM_KEEP_POWER`, and the SD bus ops do not consult that flag. The block queue is suspended before the host resume and stays suspended until that runtime resume finishes, so the retry is not in the middle of a write. `mmc_power_cycle` still disables and re-enables `vqmmc`. The rail is always on, so the voltage set is the effect. Both Flip slots use `vccio_sd` for that supply, and slot 0 can switch it to 1.8 V. The retry can therefore change the other slot's signalling voltage during resume. No recorded Flip failure is the CID miss this retry targets. The patch was removed from the Zlyme tree. It is deferred. It does not add a hardware test.

`cd5d66e44e6bd29928b69300c45fddf3dcaaff25` is the Mali `WQ_PERCPU` patch. No later commit in the interval deletes it. It stays on the existing mali-kbase pin.

`1012-pmdomain-rockchip-let-mali_kbase-own-the-rk3568-GPU-clocks.patch` drops `GENPD_FLAG_PM_CLK` for the RK3568 GPU domain. The file predates this interval and was only rewrapped inside it. Mali kbase does `clk_prepare_enable` on the GPU clocks. Panfrost's `arm,mali-bifrost` data does not. It leaves clock gating to genpd. Dropping the flag would fix the double owner for Mali and take that gating away from Panfrost. Deferred. No Flip suspend log shows the double-owner failure.

The 256 MiB `linux,cma` node is the default CMA region. `CONFIG_CMA_SIZE_MBYTES=128` applies when that node is absent. ROCKNIX deleted its node and then set the config to 32, 48, and finally 0 (`84cdb9c1f92e`). Zlyme keeps the node. The zero setting was not imported.

`1598dcb6ed71efcb3cbe52bed7e4aa5648e895f8` lowers the 1.416, 1.608, and 1.800 GHz typical voltages. The candidate note below is the later disposition.

`89967541de84a444b269e802cebafad58cb78358` sets `vm.watermark_boost_factor=0` for a 1 GiB RK3566 image. Zlyme has no matching sysctl and no measured kswapd fault. Deferred. It is not a performance run.

`17413af431bb` removes 256 config lines and adds 68, mostly netfilter, media, and DVB options. It does not change DRM, CMA, USB, MMC, or suspend. Rejected as a block. `5f56cd51507a` turns off `CONFIG_RAID6_PQ_BENCHMARK`. That boot-time skip can be reconsidered in Phase 20E. It is not part of this kernel pin.

`be4ef46474d7624195f84d3a20fcdb2903f0b17a` clears `CONFIG_RT_GROUP_SCHED` on several SoCs. Zlyme leaves it enabled. The image is not systemd and does not put PipeWire in a child cgroup. No realtime denial is recorded. The setting stays. It does not add a hardware test.

The InputPlumber series from `a1ea79474bb44b2cda7a0445ba7bc55db2941dcc` is device YAML for Anbernic and Powkiddy pads. ROCKNIX builds tag `v0.82.0`. Tag `v0.85.0` was added and reverted by `06c4da6cb0ba`. `2dae3042d09de959307461f45abd5af9d4bdbddf` centers an evdev axis on the value read when the device opens. Zlyme's pad is the UART gamepad and its own capability map, pin `ea60d873cca17edd1cb655ede26f557108135252`. The YAML set and the autocenter patch were not copied. A later package comparison can look at 0.82.0. WirePlumber `11fac1b0be7d` moves ROCKNIX to 0.5.15. When this kernel interval was closed, Zlyme was still on 0.5.14. That sentence is the 2026-12-01 evidence. It is not the product pin. Current pin, 2026-12-02: InputPlumber is v0.82.0, commit `d951ef9df713a3ad3a88645a8c07b79ea5592274`. v0.85.0 was not selected. ROCKNIX pull request 3690 says `06c4da6cb0ba` restores 0.82.0 because in-game input failed on RK3566. WirePlumber is 0.5.19. The comparison is in `docs/research/phase-20-plan.md`.

`bc4758ccb52a` added the dw_mmc CIU clock patch and `35484bc7ca69` removed the file. It is not at the tip. Rejected. `8cc216390df7` remains the RK817 OCV fallback on the 6.12 stack for uncalibrated RK3326 counters. Inapplicable.

`5dfbed851b0b` switches RK3566 to upstream ARM Trusted Firmware, and `ab72083f7549` bumps rkbin. Zlyme's U-Boot pin stays `2026.01` with the current rkbin pair. Those two commits are the next bootloader comparison. An OTA does not install U-Boot, so that comparison needs its own boot-medium check when it is done. Current pin, 2026-12-02: U-Boot is 2026.10 with the same TPL and BL31. That comparison is recorded in `docs/research/phase-20-plan.md`. It is not boot acceptance.

## CPU OPP candidate, 2026-12-01

The maintainer requested the RK3566 half of `1598dcb6ed71`. Linux 7.3.7 has one CPU OPP table and no `opp-supported-hw` selector, so the three typical voltages apply to every bin. The RK8600 limits can supply 0.900 V, 0.975 V, and 1.050 V. That is not a stability result. The patch is a development candidate. The public release keeps the upstream voltages if the spare-card check in `docs/MAINTENANCE.md` is not done. The RK3568 hunk was not imported.

## FlipBase boot review, 2026-12-12

Repository `apommel/FlipBase`, branch `main`. Observed HEAD `5ff26457be7eb60988facd832297868e659dde04` at 2026-12-12T20:56:18Z. Release `v2.0.0` peels to `6a5021da679206e71b073e5882a071008588c806`. The boot-review interval is after `5667a0c176eb3533f0dcee2ff09967866e72029f` through that HEAD: `4020d4fc2516d2cc6a94b8a950f8dcc8c1fce259`, `cfb694d39b51dc75dedbed7a5c5e7e5af5f022c5`, `ffb2de9faf7664021c95bc5ad63a89ea126f6ab9`, `2cfad524c1998796563d05a1d32d15279bcbe99f`, `6a5021da679206e71b073e5882a071008588c806`, `719748cc82a781986d91b6b64bb33fbb54b8f7bd`, `5ff26457be7eb60988facd832297868e659dde04`. Subjects and paths were listed. The U-Boot patch change in that interval is a comment on the SDMMC divider. The executable correction matches Zlyme. The left-slot SD wait is FlipBase's frontend session. Buildroot, the toolchain, the Wi-Fi patch, panel rates, and the version commit were not imported.

The 400 kHz PMIC bus and the 1104 MHz preboot were already in the FlipBase tree at `v2.0.0`. They were compared with Zlyme's DTS and `my355 cpu` and adapted. That is not a line review of every commit before `5667a0c1`. The whole-repository reviewed-through cursor stays unknown. The installer pin stays `e09d37bb0f03c34e564d61bd02164f332d8515a8`. The integration is [Phase 20F2](phase-20-plan.md#phase-20f2-flipbase-boot-2026-12-12).
