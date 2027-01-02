# Phase 21 capability and state record

Status: working record for the Phase 21 gates, from 2026-12-13. It is not architecture. NextUI was the production frontend at the start of this record and remains in published zlyme44.6. On `phase-21` the source retirement is implemented; the December 30 Gate 2 disposition supersedes the earlier consumer inventory. Gate 2 source retirement and current documentation are complete; final closure awaits the native Tools artwork regression. Gate 3 regression verification remains open. 21A3 and 21A4 are accepted as planning. The 21B tracer source does not replace this record's later gates. The [Phase 21 plan](phase-21-plan.md) owns the sequence and the scope principle.

**January 2 Tool artwork correction:** The seven original local Tool illustrations removed when the native shell had no reader are restored under the neutral ArtBook package in `d41b2e29788eff75ccf78ad8e4eda3371a0e1e35`. The native Tools list reads the selected bundled picture. Overlays and user-installed PAKs have no required stock illustration; no retired frontend or special artwork returns. The composition and packed-root fixture passed in [Validation 53293056325](https://github.com/Zetarancio/zlyme/actions/runs/53293056325) at `ed95584a`. Native Tools UI execution is the remaining Gate 2 verification condition and also part of Gate 3's complete host run. This is not a packed firmware or Flip result.

This file is the index of capability IDs, state IDs, open decisions, and the gate that owns each. The detailed matrix and ledgers that produced it are local review evidence. They were derived from firmware `63aae00c8a3078ea7b150286b69082f382a75bea`, NextUI `3aff9c42777bf69ff476601b7011b05f753ba8cd`, and the accepted root `c7d8e16601f5b7d4d6a9a473ee78240ecb119ba687215da80dbb586ca3f6821b`. No card, credential, or device was read for it. A row is a source observation unless it says otherwise.

## Dispositions

Every row has one of these. An omission has to be explained by one of them.

| word | meaning |
| --- | --- |
| keep | Useful behavior stays with the owner it already has. |
| redesign | The purpose stays. The interaction or the implementation changes. |
| consolidate | Two mechanisms for one thing become one. |
| replace | A dependency that is coupled to NextUI gets a neutral owner. |
| app | An independent application stays as it is. |
| retire | Obsolete or ineffective. Not carried forward. |
| n/a | Does not apply to the Miyoo Flip product. |
| open | Not decided. The row names the decision and its gate. |

Exact parity with NextUI is not a requirement. A disposition is a plan, and the gate in the row is where it is accepted or changed.

## Capabilities

### Games and library

| id | disposition | gate | note |
| --- | --- | --- | --- |
| games.library, fe.enum | redesign | 21E | Roots come from `/run/zlyme/libraries`. The shell filters with `zlyme-systems` and does not follow symlinks. |
| games.identity | keep | 21C3, 21E | `zlyme-library.sh` selects library and tag. See `dec.identity`. |
| games.bios-saves | keep; extraction is replace | 21C3 | The mandatory preparation leaves `pak-log.sh`. |
| games.collections, fe.collection | keep | 21E | `<library>/Collections/*.txt`, one path per line, file order. Missing and ambiguous lines are kept as such. Native add and confirmed remove write that same format. Removing a row does not delete the ROM or saves. |
| games.recents, fe.recents | redesign | 21E, 21H | State `st.fe.recents`. |
| games.favorites | redesign | 21E | Favorites are `<library>/Collections/Favorites.txt` in the existing collection format. No separate database. |
| games.resume, fe.resume, fe.autoresume | retire | 21E, 21J1 | Do not maintain or port MinArch `.minui` last-slot files or `/tmp/resume_slot.txt`; MinArch is not built and `ra-run` does not load them. Native resume is absent, not a Phase 21 acceptance requirement. A future real savestate implementation needs a separate design. |
| games.artwork, fe.art | keep | 21E | Art Book `(TAG).png` stays in that package. ZcrapeGoat `.media/<file>.png` stays beside the ROM. The native shell can enable `bglist.png` or `bg.png` beside the selected ROM. |
| games.aliases, fe.alias, fe.ext | keep | 21E | `map.txt` is applied. The launcher tables live in `zlyme-systems`. No new cores. The 2026-12-13 inventory did not wire launch. Correction, 2026-12-14: the host shell can write a `ZLYME1` record and name an installed core in the companion file. That is not a device session. |
| games.playlists, fe.cue | open | 21E | A cue or m3u is one row and its companion disc is hidden. Native Details lists a bounded set of validated m3u members. Launch uses the playlist unless a listed disc is selected; that disc path is the launch identity. |
| fe.empty | open | 21E | The predicate was not read line by line. |
| fe.merged | keep | 21E | Same-tag folders share one shell row. Identity stays the library plus the path. |
| fe.last | redesign | 21E | Runtime state, `st.rt.last`. |
| games.preferences, fe.prefs | redesign | 21F, 21H | State `st.fe.prefs`. MENU+Y is replaced by the new menu. |
| games.launch | replace | 21C1, 21C3 | The shell can write the existing ZLYME1 record. The supervisor still owns preparation and cleanup. A device launch is not accepted. |
| games.vtree-select | app | 21G | VTree is the Files tool. |
| games.search | native source | 21E | X opens name search. Inside Search, X jumps to the first matching initial. Name search folds case and accents and selects the exact result by catalog publication; source and system remain distinct. A launch return restores the query when the catalog identity still matches. No Flip acceptance. |
| fe.select | n/a | none | The quickswitcher screen is replaced. |
| fe.menu | redesign | 21F | The approved Quick Menu. |
| fe.chords | keep | 21F | X resumes, power sleeps, MENU is the brightness modifier. FN1–FN3 do not exist on the Flip. |
| fe.pico, fe.easyrpg | open | 21E | PICO is listed only with `pico8_64` and `pico8.dat`. Splore carts are not listed. An EasyRPG game directory is a row. Correction, 2026-12-15: a host shell run wrote a launch record only after a finished present check, and it did not reuse another cart's or another backend's result. Splore and device acceptance stay open. Correction, 2026-12-15: that script driver is compiled only when `ZLYME_UI_HOST_TEST` is defined. The product binary does not include it. |
| fe.rescan | replace | 21C1 | `SIGUSR1` to the frontend becomes a neutral notification. |
| fe.first | replace; measured | 21C1, 21B, 21I | The boot order is accepted. The new frontend's first frame is measured. |
| fe.hud, status.battery | redesign | 21D, 21I | NextUI's percentage is a setting that defaults to on. The approved default theme always shows it. |

### Quick Menu and status

Seven exclusive controls: five toggles (Wi-Fi, Bluetooth, SSH, Samba, Syncthing) and two adjustments (volume, brightness). Settings keeps the detail pages. Current source, 2026-12-14: the host Quick Menu calls those owners and reports saved flags and command results. A finished command is not hardware readback and is not a connection. Each row keeps its own result. A failed or unrecognized `zlyme-ctl get` does not enable the service. Closing the menu returns to the screen that opened it. This is not device acceptance. Correction, 2026-12-15: opening the menu reads volume, brightness, Wi-Fi association, and the saved flags without changing them. Bluetooth adapter state and the three service processes stay unread because those commands have no read-only status. Navigation inside the menu does not clear an unavailable game. Correction, 2026-12-15: the volume line is the saved percent for the active route. It is not a measured gain. Correction, 2026-12-15: a host press during the opening read was queued, a failed SSH get stayed on that row as `readback failed`, and the volume row kept `volume 40 readback`. That is not device acceptance.

| id | disposition | gate | note |
| --- | --- | --- | --- |
| qm.volume | consolidate | 21C2, 21F | Finding O1. Owner is `zlyme-audio`. |
| qm.brightness | replace | 21C2, 21F | `dec.levels`. |
| qm.wifi, qm.bluetooth | keep | 21F | `zlyme-wifi`, `zlyme-bluetooth`. Enabled is not associated. |
| qm.ssh, qm.samba, qm.syncthing | keep | 21F | `zlyme-ctl` then `zlyme-net-services apply`. Saved and effective differ. |
| status.route | keep | 21F | `zlyme-audio status`; current System → Audio → Active route shows the effective role separately from Output. The redesigned rail does not show the old route-specific glyphs. |
| status.governor | keep | 21C2 | `zlyme-governor`. |

### Settings

The nine approved Appearance removals stay removed: text size, show battery percentage, show menu animations, menu transitions, game art corner radius, game art width, show folder names at root, default view, and show game art. Animations stay on.

| id | disposition | gate | note |
| --- | --- | --- | --- |
| set.g.appearance | redesign | 21A4, 21F | Native control owns theme, two bundled font families, weight, Theme/Zlyme/Night/Paper/Custom palette, Recents, folder backgrounds and prompt style. Night reuses Tokyo Night colors under that MIT notice. Paper is an original Zlyme palette. The 19 NextUI palettes stay unimported under that package's PolyForm notice. Custom colors use the seven semantic roles and the existing contrast checks. API 1 can replace a validated `shell.rml`/`shell.rcss` that keeps the required semantic IDs. The default theme keeps the approved non-Games chrome. Harbor remains a full-shell fixture. |
| set.g.wifi, set.wifi.scan, set.wifi.country | keep | 21F | Native `zlyme-wifi` scan snapshots, link, saved profiles, reconnect/disconnect and a bounded country choice list. A new secured network uses `connect-psk` with the passphrase on stdin. Association is confirmed against the selected SSID. |
| set.g.bluetooth, set.bt.discover | keep | 21F | Native shows paired, connected, discovered and audio-route state separately. Discovery is a bounded scan. Pairing is a separate action and is not claimed cancellable. Quick Menu keeps the radio toggle. Correction, 2026-12-27: the installed helper scan did not set Discovering; a longer `bluetoothctl --timeout` scan did. Native presentation of that scan remains open. |
| set.bt.rate | open | 21F | `dec.btrate`. Candidate to retire. |
| set.g.proxy | keep | 21F | Native Network reads and writes `zlyme-proxy`. Host, port and protocol are shown. A write is confirmed by a later `get`. |
| set.g.passwords | keep | 21F | Native Network sets SSH and Samba passwords on stdin and reads presence from `status`. The password value is not shown. Syncthing GUI labels come from `zlyme-syncthing-gui about`. |
| set.about | open | 21F | `dec.about`. |
| set.g.display, set.hdmi | keep | 21F, 21I | `zlyme-ctl`, `zlyme-hdmi`. |
| set.g.audio | redesign | 21F | Native sink rows call `zlyme-audio set`, read back the saved preference and report the active route separately. |
| set.g.controllers, set.sticks | keep | 21F | Native Controllers shows Values, stick test, deadzone, rumble and reclaim on a bounded worker. Interactive Release is unavailable until a fail-safe recovery exists. Calibration capture still needs the built-in pad. Correction, 2026-12-27: P21-05 was not reproduced on the December 27 Test Sticks retest. The maintainer confirmed that the preview behaves correctly. The virtual-pad trace recorded independent left and right movement. Physical-to-virtual mapping was not observed. Calibration and rumble stay open under 21R2. This is not complete controller or in-game acceptance. |
| set.g.cleanup | keep | 21F, 21H | Native Games calls `zlyme-game-cleanup` for junk, orphan saves, boxart, preferences, Clear Recents and orphan RetroArch configs. Clear Recents empties a valid native `recents.tsv` and the NextUI recent list, then discards a leftover launch receipt. It checks the NextUI list is writable before emptying the native table, and a failed empty-table write leaves the previous table. Invalid, unreadable and newer native tables stay. Orphan game preferences removes a native `prefs.tsv` row whose ROM is missing from a uniquely identified present library, and still edits the legacy prefs file. Options Save and that rewrite share `.zlyme-prefs.lock`. Reset PortMaster calls `zlyme-reset portmaster`. Known issue K2. Host fixtures are not Flip acceptance. |
| set.g.ra, set.ra | redesign | 21F, 21H | Account state leaves the mixed settings file. Q1, `dec.ra-offline`. |
| set.g.storage | keep | 21C3, 21F | Native Storage lists published library roots and volume identity, PortMaster location through `zlyme-portmaster-root`, and Create game folders through `zlyme-library-populate`. Folder creation runs off the frame thread. Format and eject stay unavailable. |
| set.eject | keep, with a fix | 21H | Known issue K1. |
| set.g.format, set.format | keep | 21H | `zlyme-storage-format`. |
| set.g.misc | keep | 21F | Native System can select a packaged timezone and set HDMI, LED, ZRAM and requested boot logs through `zlyme-ctl`. A verified HDMI save then prepares overlays. Sleep policy, time format and haptics remain open. |
| set.sleep | open | 21I | Charging exceptions were not traced. |
| set.g.boot | keep | 21C2 | Native Advanced saves GPU, undervolt, OTG and second SD through `zlyme-ctl`. A verified HDMI, undervolt, OTG or second SD save then calls `zlyme-ctl apply-overlays`. A failed write or readback does not apply. Confirm on an already saved overlay flag retries preparation without rewriting the preference. A missing FDT directive or an unverified publication is a failed preparation. Accepted overlay and log applies wait for the boot writer. GPU takes effect on the next boot. A saved flag is not live hardware state. Successful boot-setting operations report `Saved. Restart to apply.` Native Settings captures `zlyme-bootcfg` on Settings-family entry and asks `Restart to apply changes?` when leaving that family while the snapshot is dirty. Host fixtures are not Flip acceptance. ZRAM and logs stay on their existing pages. |
| set.g.backup, set.backup | redesign | 21H | Native Settings Backup now calls `zlyme-config-backup backup` and requires `backup=staged` from that operation before success. A pre-existing archive does not conceal a failed replacement. Credentials stay in the configuration archive. The archive is not a full-card or ROM-library backup. Staged restore remains blocked. K3 remains until 21H. Host fixtures are not Flip acceptance. |
| set.g.reset, set.reset | keep | 21H | Native Advanced shows Reset Settings and Factory Reset as unavailable. `zlyme-reset` remains the owner. Production reset writes stay gated. |
| set.g.recovery, set.recovery | keep | 21F | `zlyme-preloader`. |
| set.g.update, set.update | redesign of the queued row | 21F | Native Update reads `zlyme-update status`. Cancel stays unavailable until the helper has a lock and refuses a staged pending root. Apply and reboot stay unauthorized here. |
| set.keyboard | redesign | 21F | Text entry in the new frontend. |
| set.appearance.removed | retire | none | The nine controls above. |

### Tools and helpers

| id | disposition | gate | note |
| --- | --- | --- | --- |
| tool.settings | redesign | 21F | A rail, not a Tool tile. |
| tool.usb | redesign the screen; command stays | 21G | Native status, Start and verified Stop over `zlyme-usb-transfer`; existing PAK group and detached reaper stay. Presenter remains for the legacy frontend. Device attachment and teardown still need acceptance. |
| tool.overlays | redesign the screen | 21G | Native Overlays uses `zlyme-overlays` and `zlyme-overlay`. Availability does not depend on the card PAK. The NextUI pak still uses list and presenter and may fall back to insecure TLS. |
| tool.zcrapegoat | app; presentation is replace | 21G | Keep the MIT-licensed tool behavior. Apostrophe presentation retires. Correction, 2026-12-27: the Zlyme standalone uses `zg_ui` with no NextUI or Apostrophe runtime. Native queue prepare, start, stop and restore is a subset of the standalone scraper. Keep the standalone until native execution and data-safety gates pass. |
| tool.moonlight | app | 21G | Engine stays. Correction, 2026-12-27: `zlyme-moonlight-ui` is source-built MIT and does not require NextUI on a native session. Native panel covers saved servers, discovery, pairing PIN, forget and stream settings. Prefer the standalone UI if a supervised stream test retains that functionality. |
| tool.music | app; SDK coupling is replace | 21G | Playback and podcasts stay. Runtime state is `/storage/.config/music-player`. `package/system/music-player/music-player.mk` builds against `zlyme_shim` and records no NextUI SDK or `libmsettings` dependency. The earlier 2026-12-13 finding that the binary still compiled NextUI `api.c`, `platform.c`, `config.c`, `scaler.c`, `palette.c`, `utils.c` and `libmsettings` is dated history. The separate SDL2 screen is not yet a nested ZlymeUI page. Correction, 2026-12-27: the native page is a subset of the standalone player. Keep the standalone until native playback, format and hardware gates pass. |
| tool.files | app | 21G, 21H | VTree state is `/storage/.config/vtree`. A missing neutral folder copies `/storage/.config/nextui/shared/vtree` once under a lock and leaves the old folder. The launcher copy retires when `zlyme-migrate-45` owns the 21H upgrade. |
| tool.portmaster | app | 21G | Engine root and game library stay separate. |
| tool.retroarch | app | 21G | `ra-run` with no ROM. |
| helpers.show | replace | 21C3, 21G | Message display. Native FLASH and first-party Tools errors use the session record when `ZLYME_SESSION_FRONTEND` is `zlyme-ui`. NextUI still calls `show.elf` when it is present. |
| helpers.nextval | retire | 21G | JSON export of NextUI settings. Its consumers need a neutral theme input first. |
| helpers.presenter, helpers.list | replace | 21G | Stock callers use a subset of the flags. Flags no stock caller uses are not a requirement. |
| apostrophe.headers | replace | 21G | ZcrapeGoat compiles against them. |

### Session and lifecycle

| id | disposition | gate | note |
| --- | --- | --- | --- |
| session.drm | replace | 21B, 21C1 | `zlyme-drm-release`; reacquire after every tool is not traced. |
| session.input | keep | 21C1 | `pak-input.sh`, `zlyme-input`. |
| session.return | replace | 21C1 | No uniform return contract exists. |
| session.refresh | replace | 21C1 | With `fe.rescan`. |
| session.mounts | keep | 21C3 | Phase 20 launchers drop their binds. |
| session.services | keep | 21F | `zlyme-net-services apply`. |
| session.update | keep | 21F | `zlyme-update`, including the 44.6 bootloader write. |
| session.power, session.suspend | keep | 21I | `zlyme-halt`; lid and power path. |

### Inherited SDK families

Consumers are `nextui.elf`, `settings.elf`, `minui-presenter`, `minui-list`, and Music Player unless the row says otherwise.

| id | disposition | gate | note |
| --- | --- | --- | --- |
| sdk.gfx | retire with NextUI | 21D, 21J1 | Drawing moves to the new frontend. Presenter, list, and Music Player need their own. |
| sdk.pad | replace | 21D, 21G | Input polling over InputPlumber pads, for the frontend and the three tools. |
| sdk.pwr | replace | 21C2, 21G | Sleep and power hooks. The OS owns lid and sleep. |
| sdk.cfg | replace | 21D, 21G, 21H | Theme and settings read through `config.c`, also by `nextval.elf` and Apostrophe consumers. |
| sdk.plat | replace | 21C2 | The device file. |
| sdk.leds | keep | 21F | `zlyme-led`. |
| sdk.ra | redesign | 21F | `settings.elf` links the offline ledger and can submit pending unlocks. Minarch, the unlock writer, is not built. |
| sdk.audio | keep | 21C2 | `zlyme-audio`, `zlyme-jackd`, PipeWire. |
| sdk.msettings | replace | 21C2 | libmsettings and `/SharedSettings`. `zlyme-keylidmon` is the host and also links the library. `nextui.elf` and `settings.elf` link it too. Do not move the library until that daemon has another host. |

### Architecture contracts

Fourteen contracts were checked against source. None was retested on hardware in Phase 21.

| id | later test | gate |
| --- | --- | --- |
| arch.rcs | Class A list including `S19ubootmigrate`. | accepted for 44.6 |
| arch.firstframe | First frame before `rc.late`. The replacement is measured. | 21B, 21I |
| arch.seed | `zlyme-session` installs `zlyme-stock-seed` and `zlyme-core-sync`. The earlier install was `nextui.mk`. | 21H |
| arch.rootfs-assert | The product gate must not need NextUI. | 21C1 |
| arch.pad | InputPlumber virtual pad. | 21I |
| arch.audio | One PipeWire graph; route readback. | 21F |
| arch.drm | DRM release and reacquire. | 21B, 21C1 |
| arch.queue | PAK launch queue. | 21C1 |
| arch.status125 | Do not restart the frontend. | 21C1 |
| arch.phase20 | PortMaster and PPSSPP launchers. Missing fixtures are not retested. | keep |
| arch.usb | USB gadget. | 21G |
| arch.logging | Log rotation is optional; library setup is not. | 21C3 |
| arch.update | Update and recovery. | 21F |
| arch.armhf | The 2026-12-05 manifests are not proven inside the accepted image. | evidence gap |

Performance is measured, not assumed. The replacement frontend's first frame, idle wakeups, memory, and input-to-frame time are measured at 21B, 21D, and 21I against one baseline capture of the accepted image. That baseline is not captured again at each gate.

## Persistent state

The proposed frontend root is `/storage/.config/zlyme-ui/`. It holds settings ZlymeUI owns and frontend-private state. OS, service, emulator, and tool state stays with its owner. No value gets a second authoritative copy.

| ids | current location | owner after | disposition | gate |
| --- | --- | --- | --- | --- |
| st.cfg.* retained: clock, 24-hour, recents, tools, collections, folder backgrounds, prompt style, screen and suspend timeouts, keep awake on USB, haptics, in-game notification choices | `minuisettings.txt` | ZlymeUI | migrate | 21F, 21H |
| st.cfg.* theme: font, weight, palette, seven colors | `minuisettings.txt` | ZlymeUI theme options | transform | 21A4, 21D |
| st.cfg.ra.*: enable, user name, token, hardcore, notification options | `minuisettings.txt` | ZlymeUI, in its own file | migrate | 21F, 21H |
| st.cfg.ra.password | `minuisettings.txt` | ZlymeUI account file | migrate | Q1 decided. Separate from theme settings. |
| st.cfg.* removed: eight keys of the approved Appearance removals. No key for text size was found at this pin. | `minuisettings.txt` | none | retire | none |
| st.cfg.* quickswitcher layout and switcher curtain | `minuisettings.txt` | none | retire with the replaced screen | none |
| st.cfg.* ineffective on the Flip: power-off protection, switcher scale, save and state format, extracted file name, mute LEDs, FN actions, NTP, notify adjustments, challenge indicators, achievement sort order | `minuisettings.txt` | none | retire | none |
| st.cfg.* second copies: Wi-Fi and Bluetooth enabled, timezone index, authenticated flag | `minuisettings.txt` | the OS owner, or derived | ignore | 21C2, 21F |
| st.cfg.* open: Bluetooth rate limit, Wi-Fi and Bluetooth diagnostics | `minuisettings.txt` | `dec.btrate`, `dec.diag` | ignore | 21F |
| st.hw.brightness, st.hw.speaker, st.hw.headphones | `msettings.bin` | OS | transform | 21C2, 21H |
| st.hw.contrast, st.hw.saturation, st.hw.stubs, st.hw.shm | `msettings.bin`, `/SharedSettings` | none | retire | 21C2 |
| st.hw.jack, st.hw.hdmi, st.hw.audiosink, st.hw.version | `msettings.bin` | runtime facts, or `zlyme-audio` | ignore | 21C2 |
| st.audio.* | `/storage/.config/audio.conf`, `asound.state` | `zlyme-audio`, `S20alsa` | keep | 21C2 |
| st.fe.recents, st.fe.prefs, st.fe.art.recent | `.config/nextui/shared` | ZlymeUI | migrate | 21E, 21H |
| st.fe.prefs.identity | the `rel` field of a preference row | ZlymeUI | transform | 21E |
| st.fe.collections, st.fe.aliases, st.fe.art.media, st.fe.palettes | library and card folders | user content | keep | 21E |
| st.fe.resume.*, st.fe.autoresume, st.fe.switcher, st.fe.simplemode | `.config/nextui/shared/.minui` | none | ignore | 21E; removal 21J1 |
| st.os.flag.* (18 flags), st.os.proxy, st.os.pad.*, st.os.pm.root, st.os.update.*, st.os.preloader, st.os.trace, st.os.overrides | `.config/zlyme`, `/storage/.update` | the same `zlyme-*` owner | keep | 21C1, 21C2, 21F |
| st.os.ssh.*, st.os.samba.*, st.os.syncthing, st.os.wifi.conf, st.os.bt.pairs, st.os.token, st.os.seed | `.config` | the same owner | keep | 21F, 21H |
| st.os.tz | `.config/nextui/shared/localtime` | `zlyme-timezone`, neutral path | migrate | 21C2, 21H |
| st.os.logs, st.os.disable | frontend-named log, hook, and marker paths | neutral session owner | replace | 21C1, 21C3 |
| st.ra.session | `/tmp` session config | launcher handoff | transform | 21C3 |
| st.ra.cache | `.ra/offline/cache` | none | ignore at 21J1 | reconstructible responses |
| st.ra.ledger | `.ra/offline/ledger.bin` | left in place | open | pending unlocks are not reconstructible; `dec.ra-offline` |
| st.app.vtree, st.app.overlays, st.app.flycast, st.app.dolphin, st.app.wine, st.app.pico8, st.app.openbor | `.config/nextui/shared` or `.config/nextui/my355` | the application, neutral path | migrate | 21C3, 21G, 21H |
| st.app.home | `HOME` of 50 stock launchers | per-engine directory | transform | `dec.home` |
| st.app.music, st.app.moonlight, st.app.zcrapegoat, st.app.retroarch, st.app.ppsspp, st.app.armsx2, st.app.ruffle, st.app.portmaster, st.app.saves | their own directories and the libraries | unchanged | keep | 21G |
| st.rt.* | `/tmp/next`, `/tmp/last.txt`, `/tmp/nextui_exec`, power and first-frame markers, `/usr/share/nextui`, exported variables | neutral session contract | replace | 21C1, 21C3 |

The importer reads legacy files and does not write them. A generation commits only when `migration` is written last. A temporary file is never loaded. Switching back to NextUI reads the legacy paths as they are then, which is not a pre-migration snapshot and not the ZlymeUI edits. Removal of the legacy tree is 21J1.

### Ownership findings

| id | finding | gate |
| --- | --- | --- |
| O1 | Volume has two stores: libmsettings speaker and headphone steps, and the `audio.conf` percent. libmsettings pushes its value at every client start. 21C2 makes `audio.conf` authoritative. The my355 settings library no longer writes the step back on init, jack, or sink refresh. Explicit volume changes still write. The legacy file is read once for missing keys and is not rewritten by that import. | 21C2 |
| O2 | Wi-Fi and Bluetooth enabled state is a `zlyme-ctl` flag and a mirror in `minuisettings.txt`. | 21F |
| O3 | Timezone is a TZif file, a zone-name file, and an index in `minuisettings.txt`. Product NextUI still installs the fixture `zone.tab`. A native-only image leaves `/usr/share/zoneinfo/zone.tab` to timezone data. | 21C2 |
| O4 | `zlyme-keylidmon` writes `msettings.bin` under a frontend-named directory. | 21C2 |
| O5 | `zlyme-session` installs the one path `/usr/bin/ra-run`. The script was written in this repository, first commit `ae9164c9`, and is not LoveRetro NextUI source. The earlier install was `nextui.mk`. It calls `zlyme-ra-policy` and does not parse settings. The legacy `minuisettings.txt` fallback, which `zlyme-card-defaults` still edits, retires at 21J1. Architecture section 11 states the file-selection rule. | 21J1 |
| O6 | Readers and writers share one file and `.zlyme-prefs.lock` in that file's directory. The path chosen when the lock is taken is the path written. `ZLYME_PREFS_FILE` wins when set. Otherwise the OS file is used when it exists, and a new write creates it. An existing NextUI `zlyme-prefs.txt` is used only while the OS file is absent. The bytes are not moved in this phase. | 21H |
| O7 | The achievements account, with a plaintext password, shares a file with appearance settings. | 21F, 21H |
| O8 | The Settings backup takes all of `/storage/.config`. See K3. | 21H |
| O9 | Contrast and saturation are stored and then forced to zero at every start. | 21C2 |
| O10 | The timezone, VTree, PICO-8, Wine, Flycast, Dolphin, OpenBOR, Overlays, logs, and hooks live under `.config/nextui` without being frontend state. The stock seed still writes a missing Flycast `emu.cfg` under `.config/nextui/<platform>/.config/flycast`. The Dreamcast launcher reads `$XDG_CONFIG_HOME/flycast/emu.cfg`. Standalone reset deletes the NextUI directory. That write retires when cleanup no longer lists it. | 21C2, 21C3, 21G |
| O11 | `zlyme-emu-paks` installs `/usr/share/nextui/paks/Emus`, including `FLASH.pak`. The tree is PolyForm Noncommercial except `PICO.pak` and `FLASH.pak`, which are MIT. The FLASH launcher and `pak.json` are original Zlyme sources, first commit `ea7dd2d9`. The Ruffle runtime license stays with `ruffle-handheld`. PolyForm pak licenses still name `/usr/share/nextui/NOTICE`. That copy stays while NextUI is installed. `/usr/share/zlyme/emu-paks/NOTICE` is the copy that remains after that path goes. `paks-version.sh` still hashes Emus and Tools together. That combined stamp retires when the Tools tree does. Emus launchers source `/usr/share/zlyme/launch-prep.sh` first. That helper prefers `/usr/share/zlyme/zlyme-library.sh` and sets `library`, `BIOS_PATH`, and `SAVES_PATH`. The FLASH fallback runs only when `library` is still empty after that preparation. `PORTS.pak` re-reads the library helper after preparation. Both prefer `/usr/share/zlyme/zlyme-library.sh` and keep the NextUI compatibility path as the fallback. `zlyme-session` installs that compatibility path as a symlink to the neutral helper. Stock Emus launchers source `/usr/share/zlyme/pak-log.sh`. The NextUI compatibility symlink remains for Tools and other callers. These compatibility paths stay while NextUI remains the product default. | 21C, 21J1 |
| O12 | `zlyme-session` installs `/usr/share/zlyme/ppsspp-binds.sh` and `/usr/share/zlyme/flycast-binds.sh`. `PSP.pak`, `DC.pak`, and `pak-launch` source those paths. There is no NextUI alias. The scripts were written in this repository, first commits `5f778022` and `3d6d1e3b`. | 21C |
| O13 | `nextui.mk` still installs `/usr/sbin/zlyme-game-cleanup`. The NextUI settings menu calls the housekeeping actions. `nextui.c` calls `rom` for a confirmed delete. The native shell does not call it. `recents` clears `.minui/recent.txt`. `orphan-prefs` edits legacy `zlyme-prefs.txt`. Neither action writes the native preference or recents tables. The `rom` action also calls `drop_rom_pref` and `drop_recent` before deleting the ROM and associated files; standalone reset still includes legacy paths. Keep those actions with their existing owner until the shared operation and frontend-specific state effects can be separated with destructive-operation review and tests. The native shell remains the writer of its own tables. Neutral housekeeping is `junk`, `orphan-media`, `ra-cores`, `ra-cfg`, and `ra-rom-cfg`. NextUI-specific state is `recents`, the legacy prefs file, and the NextUI Flycast and Pico-8 paths in `standalones`. `orphan-saves` and `rom` are destructive data-management actions. A missing ROM or an unavailable card does not make a save disposable: `orphan-saves` keeps a save whose ROM is on another listed library, and `rom` refuses an unavailable library. Those readers and writers still prevent retiring NextUI. Correction, 2026-12-29: native Settings now calls the same helper. `zlyme-session` also installs it. Clear Recents empties a valid native table and discards a leftover receipt. Orphan game preferences also edits native `prefs.tsv`. The historical observation above stays. | 21C, 21H |
| O14 | `zlyme-session` installs `/usr/sbin/zlyme-governor` and `/usr/sbin/zlyme-suspend`. Both scripts stay my355 policy. The minimal image does not select `zlyme-session`. There is no second governor file. `/usr/share/nextui/bin/suspend` is a symlink to `zlyme-suspend` and retires with the NextUI adapter. `zlyme-keylidmon` calls the sbin path. A failed mem write is the helper's exit status. NextUI's `PWR_deepSleep` returns failure for that status. The lid policy still consumes the one request, so a closed lid does not immediately retry. The pinned NextUI platform, `zlyme-session`, and `zlyme-ctl` still name the old governor path only as a fallback when the sbin command is absent. | 21C, 21J1 |
| O15 | `zlyme-input` installs one SDL mapping file at `/usr/lib/gamecontrollerdb.txt`. Session, RetroArch, PortMaster, Pico-8, VTree, and the pinned NextUI platform use that path. The former `/usr/share/zlyme/gamecontrollerdb.txt` copy has no consumer and is not installed. The minimal image does not select `zlyme-input`. Miyoo, virtual Xbox, and retrogame lines are Zlyme mappings. The four Switch Pro lines stay the SDL_GameControllerDB entries named in the file. | 21C |
| O16 | `zlyme-input` installs `/usr/sbin/zlyme-gamepad-ff` and owns `ff_gain.c`. `settings.elf` compiles that same file. The helper does not link `libmsettings`. Gain stays `gain=0..100` in `/storage/.config/zlyme/miyoo-flip-gamepad/rumble.config`. The minimal image does not select `zlyme-input`. | 21C |

21C live consumers, 2026-12-21. This is a source inventory, not a retirement.

| helper | live consumers | disposition |
| --- | --- | --- |
| `show.elf` | NextUI session reject/fail toasts; FLASH, Files, PortMaster, Music Player, Moonlight, ZcrapeGoat when the session frontend is NextUI | keep until those NextUI callers retire |
| `zlyme-bcsh` | standalone emulator and Moonlight launchers | keep until DRM/HDMI/panel behavior is accepted on hardware |
| `libmsettings` | NextUI binaries, `zlyme-keylidmon`, minui-list, minui-presenter | keep; native UI does not link it |
| `zlyme-game-cleanup` | NextUI settings and confirmed delete | keep; native UI does not call destructive cleanup |
| compatibility `HOME` | stock launchers; session creates `/storage/.config/nextui/my355` | keep until 21H |
| `minui-list`, `minui-presenter` | NextUI Overlays.pak; USB Transfer on NextUI | keep until those NextUI callers retire |
| Tools seed | `zlyme-session` copies `package/system/nextui/paks/Tools` | keep; do not copy that tree again |

### Known issues kept for their gates

These are shipped behavior, read from source. None was changed in 21A.

| id | issue | gate |
| --- | --- | --- |
| K1 | Eject can ignore an unmount error. | 21H |
| K2 | Orphan detection in game cleanup can be wrong when a card is missing. | 21F, 21H |
| K3 | The shipped backup archives all of `/storage/.config` and restore unpacks over live files. Q3 keeps credentials in the future configuration archive and replaces that unpack. | 21H |
| K4 | About can display service secrets. Whether ZlymeUI keeps that is `dec.about`. | 21F |

## Open decisions

Decided on 2026-12-13. The recommendations that follow this list are superseded.

- Q1. Keep the RetroAchievements username, plaintext password, and token in a frontend account file separate from theme settings. The maintainer accepts the storage risk. Pending ledger unlocks stay.
- Q2. Speaker and wired-headphone levels are independent and owned by `zlyme-audio`. HDMI and Bluetooth stay one route percent. The implementation is the 21C2 audio change. Brightness stays in `msettings.bin` until a NextUI change can stop writing that file. The timezone path stays put until 21H.
- Q3. Configuration backups include credential files and warn that exFAT does not protect them. Restore stays staged. 21H implements it.

Superseded recommendations:

- Q1. Drop the password and keep the user name and token.
- Q2. Two levels, still described then as not approved. `zlyme-audio` stores one percent today.
- Q3. Omit credentials from ordinary backups.

Engineering decisions, each with a recommended default in the review ledger:

| id | decision | gate |
| --- | --- | --- |
| dec.layout | `key=value` text and two tables. Escapes carry credentials. A duplicate key is invalid. The file is never sourced as shell. | 21H |
| dec.theme-colors | Whether the seven color roles and user palettes map into the default theme. | 21A4, 21D |
| dec.levels | Brightness owner, the key daemon, and two volume levels under `zlyme-audio`. One store. | 21C2 |
| dec.idle | Whether idle timers stay frontend settings. | 21C2 |
| dec.handoff | How a launcher receives frontend values without parsing frontend files. | 21C3 |
| dec.home | `HOME` for stock launchers remains `/storage/.config/nextui/my355`. The session creates that directory before a pak starts. `zlyme_before_pak` refuses the pak when that path is not a directory. Moving `HOME` waits for 21H migration. | 21C3, 21H |
| dec.identity | Game identity across cards. | 21E |
| dec.recents | History rows for an absent library. | 21E |
| dec.favorites | Favorites use `<library>/Collections/Favorites.txt`. | 21E |
| dec.resume | Retire the unused MinArch/NextUI resume-slot convention. History is not a resumable state. A future native resume requires a real emulator load contract, cue/M3U identity and durable volume checks; it is not a Phase 21 requirement. | 21E, 21J1 |
| dec.notify | In-game notification choices. | 21F |
| dec.ra-offline | Cache may be dropped at 21J1. The ledger stays until no pending unlock remains, or the user confirms. | 21F, 21J1 |
| dec.diag | Separate radio diagnostic switches. | 21F |
| dec.btrate | Bluetooth sampling-rate limit. | 21F |
| dec.about | Whether About shows a stored secret. | 21F |
| dec.backup | Credential-inclusive configuration archive, staged restore, visible failure. Whole-card copy and live unpack stay out. | 21H |
| dec.legacy-leftovers | Unknown files under the legacy directories at retirement. | 21J1 |

## Evidence limits

No card was read, so nothing here says what a card contains. The trees that emulators create under the legacy `HOME` were not enumerated. Crash behavior of a rename on the storage volume was not tested. Allowed ranges of retained settings were not re-read. The Moonlight UI's real state location and the program that reaches the Bluetooth rate limit were not traced to the end. The unlock writer is Minarch, which this recipe does not build. Whether a card holds a ledger was not read. On 2026-12-14, `zlyme-ui --shell` is an opt-in labelled shell with a read-only grouped system and game list. 21D is not hardware-accepted. The fallback face is the packaged DejaVu Sans named in the phase plan. Its Buildroot license metadata names MIT and Bitstream-Vera. Launch is not implemented. Hosted source CI still sets `ZLYME_UDEV_NAMESPACE=0` and does not run the synthetic udev event. Correction, 2026-12-15: the host shell can write a launch record when a session token is present. That sentence does not accept a device launch. Settings, Appearance, and About are informational host screens. Correction, 2026-12-20: source now opens Tools and the Network, Audio, System, and Update Settings pages. That is not 21F or 21G acceptance. Later the same day, Audio Settings can change the `zlyme-audio` sink preference, and `zlyme-session` installs the Tools seed. USB Transfer, Overlays, and Music Player remain unavailable on a native-only image. Preferences and recents were not written on that date. That sentence is historical. Architecture section 11 is the current contract: both files are written, and launch accounting exists.

## First installed coexistence OTA, 2026-12-21

The maintainer installed the local coexistence OTA built from `f3a56dad7cdd31770e557356e57883d5027aad54`. The device root was not read back, so this records the observation, not a byte identity. ZlymeUI booted. RetroArch, PortMaster, Files/VTree, USB Transfer and representative emulators worked. USB Transfer's native screen did not follow the Games list. Music Player loaded; playback was not tested. ZcrapeGoat and Moonlight menus appeared; scraping, pairing and streaming were not tested. HDMI was not tested. Quick Menu Shutdown did nothing. Overlays stopped accepting movement and needed a reboot. Wi-Fi scan said the snapshot was unavailable. Bluetooth said unavailable. No known access point was in range, and the radios were not diagnosed on the device. These notes do not accept or reject the untested paths. 21F, 21G, 21I and 21J stay open. NextUI remains the offline fallback.

## Local coexistence candidate, 2026-12-26

Source `ff6617a491584e3f5b0eb4cf18823e3d2f335397` packed a coexistence image in `output-coexist`. Version `zlyme21-dev (2026-12-26)`. Root SHA-256 `5f2a45bdb801c38a410275be100fe3ea11d7506042e8c9b7f1b2b39b2f4a4426`. The image is not installed. Host and packed-root inspection are not Flip acceptance. Calibration Save and interactive Release stay unavailable.

## Installed coexistence hardware pass, 2026-12-26

The maintainer installed that candidate. The live root hash matched. This note does not rewrite the 2026-12-21 observation and does not accept 21I. Native Overlays, USB Transfer page open and Back, GBA launch and return, Music folder play/pause/next and helper reaping, and ZcrapeGoat and Moonlight page open and Back ran on the production shell. Wi-Fi scan, Bluetooth adapter presence, archive backup, launch-receipt confirmation, native recents publication, and FLAC embedded artwork failed or stayed unavailable on that image. Visual, audible, cable, suspend, HDMI, and actual Quick Menu shutdown remain open. Calibration Save and interactive Release stay unavailable.

## Shared native presentation, 2026-12-22

That two-list layout was rejected. A setting is now one row: label on the left, only the current value on the right. Left and Right change the value. Confirm saves it. Calibration capture remains unavailable until pad release and reclaim fail closed. Music Player, ZcrapeGoat and Moonlight still draw their own SDL2 screens and are not part of this presentation. No Flip frame of the new layout has been accepted.

Correction, 2026-12-27. Ordinary Settings navigation now uses the same 54 px, 30 px row as Games and Tools. Label-and-value rows stay 22 px. Search keeps 22 px title and 15 px secondary detail. Host captures are not Flip acceptance. The installed coexistence image does not contain this presentation change.

## First-party Tool boundary, 2026-12-22

No nested ZlymeUI Tool page was added. Music Player keeps playback inside `musicplayer.elf` and `zlyme_shim`. ZcrapeGoat keeps its queue, daemon and ScreenScraper client inside the SDL2 program built by `zcrapegoat.mk`. Moonlight keeps server list, PIN pairing and DRM handoff inside `zlyme-moonlight-ui`, which execs `/usr/bin/moonlight` and leaves `keydir` to that client. A nested page would have to own pairing PIN display, process lifetime and display release. That boundary is not a separate command today. USB Transfer and Overlays stay in ZlymeUI. RetroArch, PortMaster and VTree stay external.

## Native ZcrapeGoat queue page, 2026-12-22

ZcrapeGoat now opens a native queue page. `--queue-status` reads the existing daemon queue file, and `--queue-stop` asks a running daemon to stop. The page does not start the SDL2 scraper and does not claim a download. Music Player and Moonlight still draw their own screens. This host page is not Flip scraping acceptance.

## Native scrape start and Moonlight server list, 2026-12-22

`--queue-status` now distinguishes empty, absent, unreadable, malformed and oversized snapshots. A status read does not clean up daemon identity files. The native page can prepare and start the existing queue. Stop requires confirmation. The standalone SDL2 scraper remains a temporary fallback. Remove that fallback only after the retained scrape workflows and the Flip data-safety gates are accepted. Native scrape initiation alone is not that acceptance. Native Moonlight lists saved servers. Pairing PIN display and streaming handoff are not in ZlymeUI. Confirm on that page opens the existing Moonlight UI. These host pages are not Flip acceptance.

## Scraper volume identity and queue decoder, 2026-12-22

Prepare, start and publication now carry the library volume from `library-volumes`. Inspection, restoration and execution share one queue decoder. The earlier note that native scrape initiation alone is insufficient remains in force. These host results are not Flip acceptance.

## Prepare no longer starts scrape workers, 2026-12-22

`--queue-prepare` now leaves items pending. The earlier host observation that prepare produced a terminal error was the worker running before Start. Start against a local synthetic provider published artwork in the headless harness. That is not Flip scraping acceptance.

## Restore keeps scrape volume identity, 2026-12-22

Standalone restoration and failed handoff keep `queue.volume` until the resumed session binds that identity. Execution checks the bound session volume. A rewritten sidecar does not rebind an active session. These host results are not Flip acceptance.

## Native Moonlight and Music Player workflows, 2026-12-22

Native Moonlight can discover, add, pair and list applications through the existing client commands. Streaming still uses the supervised Moonlight session. Native Music Player starts `zlyme-music` against the existing Player engine. The standalone applications remain fallbacks. These host results are not Flip acceptance.

## Current capability status, 2026-12-24

This section supersedes the current-state reading of the tables above. Those tables, the dated notes, and the source identities stay as historical evidence. A row here is a source observation at `phase-21` after the capability-closure batch. Host tests are not Flip acceptance. A menu is not a working action.

| id | current owner | implemented | still missing | hardware |
| --- | --- | --- | --- | --- |
| fe.empty | native scan | Empty systems stay hidden by default. Games settings can show catalog systems that have no launchable game. | Flip acceptance of the toggle. | required |
| fe.pico | native scan | PICO still requires `pico8_64` and `pico8.dat`. Finished Splore carts under the shared BBS path are listed when that path sits on a published library. | Device Splore launch. | required |
| games.preferences | native prefs and Games settings | Per-game emulator and governor choices stay in `prefs.tsv`. Lookup walks ROM, nearest folder, then system, independently for each field. Save, Inherit, Favorite and named-collection actions are on the Y Options page. A launches immediately, including an inherited emulator. Folder Options open from a nested ROM. A merged system asks which library to edit and names each library root. Confirm opens that library and stays on Options. Save, load and screenshot notification flags write `ra-policy`. | Folder-row navigation is not a native Games list. Flip acceptance. | required |
| set.g.misc, set.sleep | Games settings, `zlyme-brightness`, `zlyme-keylidmon` | Clock visibility, 12/24-hour clock, haptics flag, screen timeout and suspend timeout are stored. Screen timeout blanks through `zlyme-brightness`. After that blank, a non-zero suspend timeout asks `zlyme-keylidmon` to run the existing suspend sequence unless the charger is online or USB keep-awake applies. Haptics have no runtime owner and the row says so. | Haptics apply. Flip idle-suspend acceptance. | required |
| set.g.misc keep-awake | `zlyme-keylidmon`, `shell.conf` | Keep awake on USB defaults to on. While that flag is on and a UDC is attached, idle suspend leaves the request and does not enter mem. | Flip USB keep-awake acceptance. | required |
| set.g.ra, sdk.ra | `ra-policy`, `zlyme-ra-account`, native RetroAchievements page | Enable, user name, password and notification flags write `/storage/.config/zlyme/ra-policy`. A first write imports only the intended RetroAchievements keys from `minuisettings.txt`. Changing credentials clears the stored token. A present token is not authentication. Authenticate and Sync call `zlyme-ra-account`. When `ra-policy` is absent those verbs read the inherited `minuisettings.txt` credentials. Sync submits inherited softcore unlocks and keeps unknown or unsynchronized records. RetroArch 1.22.2 does not write a durable offline unlock ledger. | Flip account acceptance. New offline unlock generation. | required |
| set.about | native About | Version, hardware, OS, kernel, IP, BusyBox, and SSH, Samba and Syncthing account and password-presence on the label-and-value list. No secrets. Source windows six rows and scrolls to the last field. Back restores the six Settings rows. Host captures reached the last field and restored Settings. | Flip visual acceptance of those fields and of scrolling. | visual |
| set.g.recovery | `zlyme-preloader status-machine` | Recovery reads preloader status. Arm and restore stay unavailable. | Confirmed recovery writes. | required |
| set.g.update | `zlyme-update` | Status is read. Cancel takes `update.lock` and refuses a staged pending root. A queued tar is renamed to `.tar.cancelled`. Cancel refuses to overwrite an existing cancelled archive. | Download and queue stay with the existing owner. No firmware update was run. | required |
| set.g.controllers | native Controllers | Preview, deadzone, rumble and reclaim stay. Save and interactive Release stay unavailable. Calibration does not release the pad. On 2026-12-27 P21-05 was not reproduced; the Test Sticks preview behaved correctly and the virtual pad recorded independent left and right movement. | Fail-closed capture write, calibration, rumble, in-game acceptance, and the unobserved physical-to-virtual mapping. | required |
| tool.zcrapegoat | native queue page and engine CLI | Prepare loads saved settings, so manuals can queue. Restore, settings status, catalog install and `--roms` exist. | Individual-ROM native queue UI, account editor, mapping and priority editors. Standalone remains the fallback. | required |
| tool.moonlight | native page and `zlyme-moonlight-ui` | Discover, add, pair, retry, forget, stream settings. Keys stay in `keydir`. | Real pairing and streaming. | required |
| tool.music | `zlyme-music` and native page | Folder navigation with actual folder names, podcasts root, playlist engine, embedded MP3 and M4A artwork published only when the track or cover changes, session-owned control files, command acknowledgement off the frame thread. The helper exits on quit, SIGTERM, or parent death, and the page reaps it and removes the session artwork. | Background playback, radio, lyrics, M3U playlist files, network artwork fallback. Standalone remains the preferred interface. Download helpers were absent on the December 28 image. Host diagnosis found no source defect that empty helpers alone would prove. Live helper install and download remain open. | required |

Approved exclusions stay excluded: MinArch resume, unused SDK interfaces, the nine Appearance removals, duplicate Quick Menu controls, inapplicable Flip hardware functions, and exact legacy quickswitcher reproduction.

`zlyme-migrate-45` remains dormant. It writes `shell.conf`, `appearance.tsv`, `ra-policy`, and, when library volumes are published, `prefs.tsv` and `recents.tsv`. A committed migration stays committed after a later user edit. `--resume-identity` merges recovered rows through the permanent parsers and keeps native keys. Timezone runtime still uses the NextUI `localtime` path. The replacement is `/storage/.config/zlyme/localtime` at native-only cutover. Compatibility `HOME` remains `/storage/.config/nextui/my355` until 21J1 can give each application a `/storage/.config/<owner>` directory. Brightness and audio stay with their OS owners. Isolated backup and staged restore exist as `zlyme-config-backup`. Native Settings Backup now calls that backup command. Production restore stays unavailable. The 2026-12-24 Q3 amendment makes that backup directory-based: `/storage/.config` is preserved, unknown files included, and restore stays staged. Restore inspects archive headers before extraction. `zlyme-config-check` uses the Appearance persistence reader and does not link RmlUi. Appearance rows use the inline Settings presentation. The isolated archive fixture does not bypass the live-restore guard.

## 21A4 decisions

These are recommendations. None is shipped, and none is implemented.

| id | decision | gate |
| --- | --- | --- |
| dec.persist | Live file, validated `.ready`, ignored `.tmp`. One generation record. A failed upgrade is visible. | 21A5, 21H |
| dec.rollback | No lossless rollback. A quarantine copy is the candidate mechanism and is untested. | 21H |
| dec.writer | Frontend reset, import, and restore share one writer. | 21H |
| dec.package | One package, `package/system/zlyme-ui/`, in this repository. No private build dependency. | 21A5 |
| dec.import | Per-file license manifest before any private source or asset is copied. | 21A5 |
| dec.tools | Native screens. Apostrophe, presenter, list, and `nextval.elf` retire with the NextUI frontend. `show.elf` stays with the NextUI package until its remaining callers have a replacement. A native `zlyme-session` no longer calls it: a rejected launch or failed pak uses `/run/zlyme/ui-error`. FLASH and those Tools skip it when the session frontend is `zlyme-ui`. NextUI still calls it while that frontend is active. Files, PortMaster, Music Player, Moonlight, and ZcrapeGoat stay on 21G. Settings, USB Transfer, Overlays, and RetroArch Tools paks do not call it. It is not a permanent neutral package. | 21G, 21J1 |
| dec.adapters | Fixed paths and argument vectors over the commands that exist. No shell-string adapter. | 21C1, 21F |

## Parity audit, 2026-12-26

This section records the source-first comparison against pinned NextUI `f0aef33555d64f9ddd3be0e00c1f64a55978d219` and the installed coexistence image. It does not rewrite the tables above. A menu opening is not functional parity. Host tests are not Flip acceptance. Approved removals stay removed: the nine Appearance controls, MinArch resume, FN switch and Assignments on the Flip, duplicate Quick Menu volume, and unsafe restore, format, eject, recovery writes, calibration Save and interactive Release.

### Original Settings

| original | native equivalent | owner | disposition |
| --- | --- | --- | --- |
| Root Network, Game, Appearance, System, Update, About | Root Network, Games, Appearance, System, Update, About | native Settings | redesign of the root labels; host presentation uses ordinary 30 px navigation rows; not on the installed image |
| Network WiFi, Bluetooth, proxy, SSH, Samba, Syncthing | Same Network children | `zlyme-wifi`, `zlyme-bluetooth`, `zlyme-proxy`, auth helpers | keep; 2026-12-28 the maintainer reported Bluetooth discovery and audio-device connection on the installed December 28 image; an idle SSH snapshot showed an A2DP sink; that is not universal Bluetooth audio acceptance |
| Game RetroAchievements | Games → RetroAchievements | `ra-policy` | keep; source moved under Games |
| Game cleanup, Clear Recents, RetroArch resets, Reset PortMaster | Games rows after RetroAchievements | `zlyme-game-cleanup`, `zlyme-reset` | keep; dry-run or ask, then apply; Clear Recents empties a valid native `recents.tsv` and the NextUI recent list, then discards a leftover launch receipt; it refuses an unwritable NextUI list before emptying the native table; Orphan game preferences removes native `prefs.tsv` rows for missing games on a present uniquely identified library and shares `.zlyme-prefs.lock` with Options Save; invalid, unreadable and newer native tables stay; host fixtures are not Flip acceptance |
| Appearance retained controls | Appearance panel | native Appearance | redesign; nine approved removals stay removed |
| System Display, clock, 24h, haptics, timeouts, joysticks, storage, timezone, LED, backup, Advanced | System clock, timeouts, haptics, Audio, Controllers, Storage, timezone, HDMI, LED, ZRAM, panel refresh, HDMI display resolution, Backup now, Advanced GPU, undervolt, OTG, second SD | shell prefs, `zlyme-ctl`, `zlyme-config-backup`, controllers | source saves a flag, verifies readback, then prepares HDMI, undervolt, OTG and second SD overlays through `zlyme-ctl apply-overlays`; a failed write or readback does not apply; a missing FDT directive or unverified publication is a failed preparation; accepted overlay and log applies wait for the boot writer; GPU stays a next-boot preference; panel refresh saves `refresh` then `apply-refresh`; HDMI resolution lists `hdmi-modes`, saves `display_mode`, then `apply-hdmi-mode`; Display brightness stays in Quick Menu; Reset to defaults stays on the NextUI recovery frontend; Backup now requires this operation to finish; format, eject and restore stay blocked; Storage now owns PortMaster location and Create game folders; native Settings asks `Restart to apply changes?` when leaving a dirty Settings family; host fixtures are not Flip acceptance |
| Joysticks Test/Calibrate/Deadzone/Rumble/Values | Controllers rows | built-in pad driver | redesign; preview, deadzone, rumble strength step and test pulse exist in source; Save and Release stay unavailable; 2026-12-27 Test Sticks preview behaved correctly and P21-05 was not reproduced; calibration write and rumble hardware apply stay open |
| Update | Queue status and cancel; see December 29 per-action audit below for the missing online workflow | `zlyme-update` | partial; not parity |
| About Version, Hardware, OS, Kernel, accounts, IP, BusyBox | Same About fields, password presence only | OS owners | keep; source reads helpers on a bounded worker and scrolls the six-row window; host About reaches the last field and Back restores the six Settings rows; Flip visual acceptance remains open |
| Reset Settings, Factory Reset | Advanced rows, unavailable | `zlyme-reset` | gated; native Settings does not run those writes |

### Games and Tools

| original | native equivalent | disposition |
| --- | --- | --- |
| Recently Played at the top of the library | Recents row when `recents.tsv` has rows | keep; 2026-12-28 Recents survived the OTA and a GBA relaunch updated Advance Wars; a PSP launch did not add a row because the standalone launcher execed without naming the image; source now names PSP, Dreamcast, OpenBOR, ScummVM, Daphne, Doom, DSperate and PICO-8 `pico8_64` through `/usr/share/zlyme/exec-emulator.sh`; host tests confirmed those acknowledgement paths; native `PICO.pak` now execs `pico8` so Recents can name `pico8_64`; BBS indexing runs after that pak returns; PORTS, FLASH and WINE keep the shell because unbind, runtime cleanup or Weston supervision still owns the process; the source correction is not on the installed image; the coordinated A/B/A hardware sequence remains open |
| A launch, Y Options, X Search | same | keep |
| Artwork beside the selection | `fit_game_art` | redesign; JPEG size is source-only |
| Tools RetroArch, PortMaster, Files | same external launches | app |
| USB Transfer, Overlays | native pages | redesign; USB data-role and Overlays wake remain open |
| Moonlight standalone UI and native panel | both present | keep the standalone SDL2/KMSDRM UI as the candidate owner; Confirm tries the supervised standalone first and the native panel stays as recovery; Forget server names the selected host; discovery, pairing and streaming stay blocked without a host; after the 2026-12-27 GBA return, ZlymeUI owns DRM and the supervised standalone start was not run; 2026-12-27 source inspection found the standalone UI independent of NextUI on a native session |
| Music Player standalone and native page | both present | keep the standalone player as the preferred final interface; original FLAC playback parses Vorbis comments only, and embedded covers are MP3 APIC and M4A; FLAC cover support is not an original-player feature; 2026-12-28 standalone download failed; helpers live under `/storage/.config/music-player/helpers` and that directory was empty, which is the ordinary pre-install state; packed image has curl, CA bundle, firmware ffmpeg and BusyBox ping/gunzip; firmware ffmpeg has the AAC encoder and M4A muxers used by the patched download command; a host yt-dlp fixture converted synthetic audio without `ffprobe`; explicit search and helper check no longer require ICMP; live helper install and download remain open; Confirm tries the supervised standalone first and the native page stays as recovery until the standalone download gate passes |
| ZcrapeGoat standalone and native queue | both present | keep the standalone SDL2 scraper until native queue execution and data safety are accepted; Confirm tries the supervised standalone first and the native queue stays as recovery; Replace queue warns that unfinished work will be replaced; after the 2026-12-27 GBA return, ZlymeUI owns DRM and the supervised standalone start was not run; 2026-12-27 source inspection found the standalone scraper independent of NextUI and Apostrophe |

December 29 offline checkpoint (provisional integration branch, not installed): the idle `wpctl` observation does not establish linear gain. Source corrects the CLI gain conversion and the explicit Music Player ICMP prerequisites. Isolated checks are recorded in the [Phase 21 plan](phase-21-plan.md); full host and target build validation, independent review, running-emulator audio comparison, helper installation and download stay open. The retained missing Settings actions, controller safety gates, unaccounted wrapper launches and standalone Tool acceptance above remain outstanding. The `5d35a4b9` candidate is reported built but intentionally uninstalled.

December 29 local integration, 2026-12-29: `phase-21` fast-forwarded to the ChatGPT checkpoint after an isolated Git-capable review found no confirmed defect. Local host fixtures then covered the audio CLI conversion, Music helper bootstrap, original Settings cleanup and reset rows, Storage PortMaster and folder actions, the leave-page restart prompt, PICO Recents acknowledgement, and supervised standalone Tool launch records. A later local correction made Clear Recents refuse invalid native tables and moved Create game folders off the frame thread. A further correction made Orphan game preferences edit native `prefs.tsv`, made Clear Recents discard a leftover launch receipt, and installed `zlyme-game-cleanup` from `zlyme-session` so a native-only image still has the helper. A later correction made Clear Recents fail closed on an unwritable NextUI list or a failed empty-table write, made Options Save and native orphan-prefs share `.zlyme-prefs.lock`, and added native Panel refresh and HDMI display resolution. Native panels remain the recovery path when a standalone Tool launch cannot start. Calibration Save, interactive Release, format, eject, restore, Reset Settings and Factory Reset stay gated. Display brightness stays in Quick Menu. Reset to defaults stays on the NextUI recovery frontend. PORTS, FLASH and WINE stay unaccounted. These host results are not Flip acceptance. The coexistence candidate from `a1235023` is built and not installed.

Native Settings entries that were not original root categories are the nested Network, Games, System and Advanced pages. Reclaim on Controllers is a native diagnostic extra. Values is an original joystick Settings action in the pinned NextUI fork.

### December 29 per-action parity audit

Source comparison: `phase-21` at `4c599b6f` and the pinned NextUI `f0aef335` Settings, updater, joystick and Tools sources. The broad keep/redesign rows above record earlier scope decisions, not acceptance. The provisional `phase-21-chatgpt-parity` branch added Update channel/preview/notes and Appearance reset. Later local source completed the remaining ordinary actions recorded below. Neither the December 29 build nor this source has been installed.

| Original action or family | Native source disposition / remaining work |
| --- | --- |
| Wi-Fi enable; scan; connect new/saved; disconnect; country | Quick Menu owns enable; Network owns the other actions, including saved ID and SSID checks. Verify physical association later. |
| Wi-Fi forget; diagnostics | Native source: Forget uses `zlyme-wifi forget-id` with the saved ID and expected SSID, asks first, and reads the profile list again. Duplicate SSIDs do not remove another ID. Diagnostics map Off/On to `wpa_cli log_level WARNING`/`DEBUG`, matching the original NextUI owner. Isolated host fixtures cover forget. Physical association remains open. |
| Bluetooth enable; discovery; pair; connect/disconnect | Quick Menu owns enable; Network owns the other actions and shows paired devices and audio route. Actual pairing, reconnect and emulator audio remain physical gates. |
| Bluetooth forget/remove; diagnostics; sample-rate control | Native source: Forget removes the confirmed paired address through `zlyme-bluetooth forget` and reads the paired list again. Isolated host fixture covers that path. Original Bluetooth diagnostics only changed NextUI log verbosity (`generic_bt.c`). Original maximum sample rate is NextUI SDL `PLAT_pickSampleRate` / `btMaxRate`. Neither has a current PipeWire or BlueZ owner, so native Settings does not expose them. Pairing and Bluetooth audio remain physical gates. |
| Proxy enable, host, port, protocol, test; SSH password set/clear; Samba password set | Existing native actions; verify helper failures/readback and never display or log secrets. Service enable belongs to Quick Menu. |
| Syncthing service and GUI account | Quick Menu enable; native GUI account/password presence only. Do not equate presence with authentication. |
| Games: empty systems; save/load/screenshot notifications; RetroAchievements | Existing game options and notification switches. Game notification duration writes `notifyDuration`, which `zlyme-ra-policy` maps to RetroArch screenshot duration 0/1/2. Reset Games defaults restores empty-system visibility and those notice defaults. Original my355 Game menu had no Reset to defaults; the native row is menu-scoped. |
| RetroAchievements enable, username/password, token presence, notifications | Native preference rows exist. Challenge indicators write `raChallengeIndicators` and `zlyme-ra-policy` emits `cheevos_challenge_indicators`. Progress notifications are Off/On because RetroArch reads `cheevos_visibility_progress_tracker`. Unlock timing stays with RetroArch; the page does not write an achievement duration. Authenticate and offline sync stay unavailable until a neutral account owner exists. A present token is not authentication. Credentials stay out of argv, logs and UI records. Reset RetroAchievements defaults keeps the account. |
| Game cleanup, orphan saves/media/preferences, Clear Recents, per-ROM RetroArch configs, core options/config and standalone resets, Reset PortMaster | Existing source and host fixtures. Re-review later table-integrity/locking corrections; distinguish confirmed destructive actions from menu-scoped defaults. |
| Appearance theme/font/weight/palette/custom colors, Recents, folder backgrounds, prompt style | Existing native controls. Nine previously approved removals remain removed. The native rail always shows Tools, so Show Tools visibility is retired. Quickswitcher is retired; the native shell has no Quickswitcher page. |
| Appearance Reset to defaults | First Confirm stages `ShellAppearance{}`. Second Confirm saves through the existing worker. Back discards the draft. Host fixtures covered a modified theme, a custom palette, cancel without writing, save failure, unreadable or invalid saved state, and selection after reset. |
| Display brightness; refresh; HDMI mode; screen timeout | Brightness Quick-only. Refresh and HDMI mode save, read back, then apply. An empty saved HDMI mode is shown as the first listed mode; Confirm saves that shown mode. `apply-refresh` and `apply-hdmi-mode` fail when no matching connector accepts the write. Reset Display defaults restores screen timeout and panel refresh. HDMI mode stays. Host fixtures are not Flip acceptance. |
| System clock, 24-hour time, haptics, suspend timeout, timezone, audio | Existing native rows. Suspend timeout is stored and shown as owned by the lid and power button; native idle does not consume it. Reset System defaults restores clock, 24-hour time, haptics, timeouts and LED battery. Volume stays in Quick Menu. Time zone stays on the Time zone page. |
| Controllers Test Sticks, range/center calibration, deadzone, Values, rumble strength/test | Native source present. Calibration Save and interactive Release remain gated; rumble and physical input remain unaccepted. Reclaim is an extra diagnostic action. |
| Storage library roots, PortMaster location, Create game folders | Existing native rows and worker. Format, eject and configuration restore remain safety-gated. |
| Advanced GPU, undervolt, HDMI/OTG/SD2, LED, ZRAM, boot logs, restart prompt | Existing source; boot apply and readback ownership stays unchanged. Physical effects not accepted. |
| Advanced recovery, Reset Settings, Factory Reset, NAND recovery writes | Status/blocked actions only. Separate recovery/destructive-operation authorization and safeguards required; not ordinary defaults. |
| Update channel, installed/available release, check, full/delta preview, release notes | Native check uses the shared resolver, public HTTPS metadata, and a bound selection. Host fixtures covered check failure, wrong metadata and notes scrolling. |
| Update download/resume/progress, space/power check, checksum verification, queue and reboot/later | Native source downloads the bound selection over verified HTTPS, resumes a matching `.part`, checks size and SHA-256, then queues through `zlyme-update`. A later latest release does not replace the selection. Development and coexistence images refuse to queue. SD-card OTA and NextUI recovery stay. Host fixtures used synthetic metadata and scratch storage. This is not Flip acceptance. Production online queue on a development image stays restricted. |
| Update queue status/cancel | Existing; provisional branch requires successful status and exact queued=no readback. A staged pending root remains non-cancellable here. |
| About version/hardware/OS/kernel/IP/BusyBox/account presence | Existing scrollable native page; no plaintext credential disclosure. |
| Game library A launch/Y Options/X Search, favorites, collections, Details, Recents, artwork, direction repeat | Existing native implementation; physical checks open. PORTS keeps the shell to unbind `/roms/ports`. FLASH keeps bash `entrypoint.sh`. WINE execs `zlyme-weston-run`, which stays leader and starts wine as a child. The Recents waiter confirms only the pak leader image, so those three stay unresolved without weakening cleanup. |
| RetroArch Tool | Supervised standalone. Tools Confirm writes a native launch record for `RetroArch.pak/launch.sh`, which execs `ra-run`. A missing helper stays unavailable. Session exit handling returns to Tools. Physical menu, configuration and exit stay open. |
| PortMaster Tool | Supervised standalone. The pak requires `/usr/bin/portmaster` and execs it. Native sessions use the session `pak-failed` path instead of `show.elf`. Physical library, bootstrap and installed-port checks stay open. |
| Files Tool | Supervised VTree. The pak seeds `/storage/.config/vtree`, copies a usable legacy NextUI folder once, and refuses a symlink runtime path. Missing `vtree` exits with an error. Physical path operations stay open. |
| Music Player Tool | Supervised standalone preferred. The pak requires `musicplayer.elf`, keeps state in `/storage/.config/music-player`, and disables the in-app updater. If launch-record creation fails, the native Music page opens. After a started Tool fails, Confirm opens that same native page. Real installation, download, formats and playback stay open. |
| Moonlight Tool | Supervised standalone preferred. Native sessions require `/usr/bin/moonlight` and `zlyme-moonlight-ui`. If launch-record creation fails, the native Moonlight page opens. After a started Tool fails, Confirm opens that same native page. Pairing and streaming stay open. |
| ZcrapeGoat Tool | Supervised standalone preferred. The pak requires the catalog and binary, then runs the standalone. If launch-record creation fails, the native queue page opens. After a started Tool fails, Confirm opens that same native page. Queue, resume and media writes stay open. |
| USB Transfer Tool | Native page. Tools Confirm launches `USB Transfer.pak`, and a native session execs `usb-transfer-launch`. Start and Stop use `zlyme-usb-transfer`. MTP/data-role transfer stays a physical gate. |
| Overlays Tool | Native page. Tools Confirm opens the native Overlays page, which uses `zlyme-overlays` and `zlyme-overlay`. Catalogue, assign, preview, download and apply stay physical gates. |
| Standalone Tool recovery | Confirm still tries the supervised standalone first. If launch-record creation fails, the native panel opens. After a started Tool fails, the session writes `pak-failed` and Confirm opens the remembered Music, Moonlight or ZcrapeGoat native page. Library publication may consume `/run/zlyme/ui-return` before that Confirm. Native panels stay until the standalone acceptance gates pass. Supervised Tool execution remains a physical gate. |

December 29 local implementation, 2026-12-29: the dispositions above now record the native updater, Wi-Fi forget, Bluetooth removal, Wi-Fi diagnostics, Appearance reset host fixtures, scoped Games/Display/System/RetroAchievements defaults, and Tool recovery Confirm. Bluetooth diagnostics and maximum sample rate are not native switches because they have no current OS owner. PORTS, FLASH and WINE Recents stay unresolved. Safety-gated operations stay gated. Host fixtures are not Flip acceptance. The December 29 candidates from `a1235023` and `4ecf9f31` stay uninstalled. Production native download uses the fixed helper and stage paths.

December 29 follow-up review, 2026-12-29: an isolated Git-capable reviewer compared checkpoint `25076bac` with the correction worktree and the original baseline `4c599b6f`. The follow-up confirmed no remaining defect in orphan folder/system preference cleanup, empty HDMI Confirm, `apply-refresh`/`apply-hdmi-mode` failure, Tool-failure Confirm recovery, or the Architecture Update paragraph. That review is not Flip acceptance. The earlier Ask Mode reviews could not execute Git and did not accept the change.

### December 30 offline parity follow-up

This section records source after baseline `6e372dae`. It does not rewrite the December 29 rows. Host fixtures are not Flip acceptance. 21R1–21R4 have not passed.

| Original action or family | Native source disposition / remaining work |
| --- | --- |
| Update download cancel, battery, delta hashes, bound checksum | Native download binds `TAR_SHA256` at check, fails closed on missing or invalid battery capacity, treats only `charger/online` as charging, refuses a delta without matching installed and base hashes, and rechecks those facts immediately before queue publication. Cancel before that commit keeps the `.part`. After commit the Settings worker reports the queued state. Host fixtures covered those paths, including real SIGTERM during checksum download, hashing and archive inspection. |
| RetroAchievements Authenticate and offline sync | `zlyme-ra-account` authenticates with token then password, stores a verified token, and syncs inherited softcore ledger unlocks. When `ra-policy` is absent it reads the same inherited `minuisettings.txt` credentials Settings displays, and a first token write imports those RetroAchievements keys. A changed account can authenticate without rebinding a foreign ledger. Sync reports success only when no inherited softcore unlock remains pending. Secrets stay out of argv, status and UI records. Ambiguous or foreign ledger ownership fails closed for Sync. Production helper paths and the API URL are fixed. RetroArch 1.22.2 does not generate new durable offline unlocks. |
| Recents for PORTS, FLASH and WINE | The waiter can confirm a supervised child ELF in the named family after the member start time still matches. Product WINE runs as `box64` of `/usr/lib/wine-amd64/bin/wine`. A script port, wrapper-only start, Weston alone, wineserver, or an unrelated descendant is not confirmation. Accounting failure does not block launch. |
| Suspend timeout, USB keep-awake, haptics | Suspend timeout now requests idle suspend through `zlyme-keylidmon`. The consumer unlinks the request after the charging and USB checks, and it does not enter mem when that unlink fails. Lid, power and idle mem unlink a leftover request. Wake input and shell start also unlink that request. Keep awake on USB is a System row. Haptics stay stored with no runtime owner. |
| Bluetooth diagnostics; maximum sample rate | Proposed intentional retirements. Neither has a current PipeWire or BlueZ owner. Maintainer acceptance is still required. |
| Tools source audit | RetroArch, PortMaster, Files, Music Player, Moonlight and ZcrapeGoat stay supervised standalones. USB Transfer and Overlays stay native. Music, Moonlight and ZcrapeGoat keep native recovery panels until standalone acceptance. Physical Tool execution stays open. |

December 30 local implementation, 2026-12-30: the dispositions above record the updater transaction bounds, the neutral RetroAchievements account owner, supervised Recents confirmation for observable PORTS, FLASH and WINE children, and native idle suspend through the existing power owner. A later correction lets Authenticate use inherited credentials, contains the account curl child, and closes the idle-suspend consume race. Production `zlyme-ra-account` paths are fixed. Safety-gated operations stay gated. The December 28 installed root and the December 29 uninstalled candidates are unchanged. The December 30 coexistence candidate from `dad239cc` is built and uninstalled. This is not 21R1 or 21I acceptance.

Board-conditional options, retired MinArch paths and approved removals are not automatically missing requirements. Any further omission requires an explicit disposition and owner. No source-only or host-only result closes hardware acceptance.

### December 30 Settings hierarchy correction (provisional)

The maintainer identified a presentation and information-architecture regression independently of ordinary action availability. Compare the complete ordered my355 menu tree at NextUI `f0aef33555d64f9ddd3be0e00c1f64a55978d219`, including `zlymemenu.cpp`, `zlymejoystick.cpp`, `zlymeupdate.cpp`, `wifimenu.cpp` and `btmenu.cpp`. Provisional source on the hierarchy branch restores System → Display and the System/Advanced group order, Games → RetroAchievements first, original cleanup order, account action order and About order; the Settings primary label uses 30 px, secondary value 22 px. Restore backup stays unavailable. Display and Games own their own reset scopes. Screen and suspend timeout choices restore the original 5–600 s values, preserving the native Never choice and valid older saved values; Status LED restores Auto, Green, Red, Off order. Network Options, Appearance and other specialist menu order, option domains, visual clipping and all actual interactions still require verification. The existing dated capability rows retain their historical scope. No new hardware evidence, accepted review or build is claimed.

### December 30 ordered Settings comparison

Original: `workspace/all/settings/` at NextUI `f0aef33555d64f9ddd3be0e00c1f64a55978d219`, my355 rows only. FN switch and Assignments belong to other devices. Rows are in original order. Native: source after `df24166aacfda2c641127b57b008b79863cb824f`. "Same" means the same position, choices and purpose. Host results only.

| Original page | Original rows, in order | Native result |
| --- | --- | --- |
| Settings | Network, Game, Appearance, System, Update, About | Same. "Game" is "Games". |
| Network | WiFi | Opens Wi-Fi. The switch is in Quick Menu. |
| Network | Bluetooth | Opens Bluetooth. The switch is in Quick Menu. |
| Network | Proxy | Same. |
| Network | SSH (Off, On) | Quick Menu only. |
| Network | SSH Password | Same. An empty entry is refused; Clear SSH password clears it. |
| Network | Clear SSH password | Same. |
| Network | Samba (Off, On) | Quick Menu only. |
| Network | Samba Password | Same. An empty entry changes nothing. |
| Network | Syncthing (Off, On) | The switch is in Quick Menu. The row opens the account details. |
| Network → WiFi | WiFi (Off, On) | Quick Menu only. The row shows the link. |
| Network → WiFi | Country, two letters, default World (00) | Same. Typed, then checked by `zlyme-wifi country`. |
| Network → WiFi | WiFi diagnostics (Off, On) | Same. |
| Network → WiFi | One row per network | Same, after a native Scan networks row. Saved networks come first. Duplicate SSIDs show the saved ID. |
| Network → WiFi → network | Connected: Disconnect, Forget. Known: Connect, Forget. Open: Connect. Secured: Enter WiFi passcode | Same. Forget asks first. |
| Network → Bluetooth | Bluetooth (Off, On) | Quick Menu only. The row shows the link. Audio route is a native row. |
| Network → Bluetooth | Bluetooth diagnostics (Off, On) | Proposed retirement. It only changed NextUI's own log level. |
| Network → Bluetooth | Maximum sampling rate (44100 Hz, 48000 Hz) | Proposed retirement. Only MinArch read it, and MinArch is not built. |
| Network → Bluetooth | Discovered devices, then paired devices | Same, after a native Scan devices row. |
| Network → Bluetooth → device | New: Pair. Connected: Disconnect, Forget. Paired: Connect, Forget | Same. Forget asks first. |
| Network → Proxy | Proxy, Protocol (HTTP, SOCKS5), Host, Port, Test proxy | Same. |
| Game | RetroAchievements, Clean junk, Orphan saves / states, Orphan boxart, Orphan game preferences, Clear Recents, Reset RetroArch core options, Reset RetroArch configuration, Reset standalone settings, Reset PortMaster, Orphan per-ROM RetroArch configs | Same. Native empty-system, game-notification and Reset Games defaults rows follow. |
| Game → RetroAchievements | Enable Achievements, Username, Password, Authenticate, Status, Show Notifications, Show Challenge Indicators | Same. |
| Game → RetroAchievements | Notification Duration (1–5 s) | Status row. RetroArch owns unlock timing. |
| Game → RetroAchievements | Progress Duration (Off, 1–5 s) | Off or On. RetroArch reads only on or off. |
| Game → RetroAchievements | Sync Offline Unlocks, Reset to defaults | Same, after a native Offline ledger row. Sync sends inherited unlocks; it does not create new ones. |
| Appearance | Font (Next, OG and installed font files) | Same place, after a native Theme row. Choices are Atkinson Hyperlegible and DejaVu Sans, the two bundled families. |
| Appearance | Font style (Normal, Bold) | Same. |
| Appearance | Color palette (Custom and the installed palette files) | Same place. Choices are Theme, Zlyme, Night, Paper and Custom. The NextUI palettes stay unimported because of their license. |
| Appearance | Seven colors | Same order, next to the palette. Shown only with the Custom palette. |
| Appearance | Battery percentage, menu animations, transitions, art radius, art width, folder names at root, Default view, Show game art | Approved removals, with text size. |
| Appearance | Show Recents | Same. |
| Appearance | Show Tools | Retired. The rail always shows Tools. |
| Appearance | Use folder background for ROMs, Input prompt style, Reset to defaults | Same. Reset asks for a second Confirm. |
| System | Display, Joysticks, Storage, Advanced | Same. |
| System | Volume | Quick Menu only. Native Audio, the output choice, takes this place. |
| System | Status LED (Auto, Green, Red, Off) | Same. |
| System | Suspend timeout (5 s to 10 m) | Same choices, plus native Never. Fresh/reset default is 10 m in both; an existing native file missing the key keeps Never. |
| System | Show clock, Show 24h time format | Same. |
| System | Time zone, Left and Right over representative zones | Opens the full zone list. |
| System | Haptic feedback | Same row. Current native pulses at start, restart, power off and wake; no sleep pulse. |
| System | Backup now, Restore backup, Reset to defaults | Same order, after a native Keep awake on USB row. Restore is a safety gate. |
| System → Display | Brightness | Quick Menu only. |
| System → Display | Panel refresh (60 Hz, 50 Hz (PAL), 40 Hz), Screen timeout (Never, 5 s to 10 m), Display resolution, Reset to defaults | Same rows and choices. Fresh/reset default is 2 m in both; an existing native file missing the key keeps Never. |
| System → Joysticks | Test Sticks, Calibrate Left, Calibrate Right, Tune Left Deadzone, Tune Right Deadzone, Values, Rumble Strength, Test Rumble | Same. Calibration does not save (safety gate). Native Reclaim and an unavailable Release follow. |
| System → Storage | Eject library card, when a second library is mounted | Same place and condition. Safety gate. |
| System → Storage | PortMaster location | Same. Cards use the names SD card 1, SD card 2 and USB. |
| System → Storage | Create game folders → library | Same. Asks first. |
| System → Storage | Format removable storage → device → exFAT, ext4 | Safety gate, so the device page does not open. Native library status rows follow. |
| System → Advanced | GPU (Panfrost, mali_kbase) | Same. The second choice is labelled libmali. |
| System → Advanced | CPU undervolt (Off, L1, L2, L3), ZRAM swap, USB OTG (top), HDMI port, Second SD slot, System logs, Recovery | Same. |
| System → Advanced | Reset Settings, Factory Reset | Safety gate. |
| System → Advanced → Recovery | Preloader status, Arm MASKROM recovery, Disarm MASKROM recovery, Restore stock preloader | Status is read only. The three writes are a safety gate. |
| Update | Channel (Releases, Prereleases), Installed, Available, Check for update, Download and queue, Notes | Same. Native queue, restart and SD-card rows follow. Development images do not queue. |
| Update → Notes | Scrollable text, a line or a page at a time | Same. Left and Right turn pages; the original used L1 and R1. |
| About | Version, Hardware, OS, Kernel, SSH Account, SSH Password, Samba Account, Samba Password, Syncthing Account, Syncthing Password, IP, BusyBox | Same order. Passwords are shown as set or not set, never as text. |

Open for the maintainer: accept or refuse the two Bluetooth retirements. Neither has a PipeWire or BlueZ setting that the current OS exposes, so a restored row would do nothing. Remaining host-visible limit: with DejaVu Sans and Bold, the selected `Orphan per-ROM RetroArch configs` label ends in an ellipsis. Its help line names the action.

### December 30 parity completion

This is the Gate 1 record of the [completion gates](phase-21-plan.md#completion-gates-2026-12-30). This table records the December 30 audit before Gate 2. The January 2 correction and Gate 2 disposition below supersede its open or incorrect rows. "Host" means a host test or capture. Nothing here was run on the Flip.

| Area | Result | State |
| --- | --- | --- |
| Settings order, choices, conditions, Back focus | Original order and choices. Retained equivalent descriptions use the pinned original wording where restored; native wording remains where behavior or presentation changed. The January 2 follow-up restores the equivalent Network, Display, System, Games and RetroAchievements help strings and checks them in the Settings tree suite. | host |
| Screen timeout, Suspend timeout | Fresh configuration and reset use the original 2 m and 10 m. An existing file without the keys keeps both off. Migration keeps an explicit Never and uses 120 s and 600 s for an absent legacy key, because `zlyme-card-defaults` filled those keys at every NextUI start. | host |
| Haptic feedback | Pulses at start, restart, power off and wake. The original also pulsed at sleep and skipped HDMI. Sleep has none because the upload could delay suspend. | intentional deviation; feel is hardware |
| Rumble Strength, Test Rumble | The pulse goes through the virtual pads while InputPlumber holds the physical pad. InputPlumber does not forward the gain, so a new strength then applies at the next boot, and Settings says so. | host; motor is hardware |
| Long labels with DejaVu Sans | 26 px labels and 19 px values. The original rows fit in Bold. | host |
| Bluetooth diagnostics, Maximum sampling rate | The first only changed NextUI's log level. The second only set the sample rate of NextUI's SDL output. Recommended: retire both. | maintainer decision |
| Display colour (`zlyme-bcsh`) | No native control. | maintainer decision: keep or retire |
| Eject, Format, Restore backup, Reset Settings, Factory Reset | The commands exist and have host tests. The native rows are unavailable. | missing native caller |
| Preloader arm, disarm, restore | `zlyme-preloader` exists. The native page reads status only. | missing native caller |
| Calibration Save | The range and center preview works. Save is not offered. | missing native caller |
| Reset Settings content | `zlyme-reset` also clears ZlymeUI settings, Appearance and the RetroAchievements options. The account in `ra-policy`, Recents, library choices and themes stay. An account stored only in NextUI's settings file goes with that file, as before. | host |
| RetroArch, PortMaster | Supervised, no NextUI program needed in a native session. RetroArch opened without a game saves second-card games on the OS card. | host; launch is hardware |
| USB Transfer, Overlays | Native pages with neutral commands. The overlay assignment is not written atomically. | host; data role is hardware |
| ZcrapeGoat | Standalone, with the native queue page as recovery. A queue with progress can be restored, and it keeps running when the window closes. Shutdown stops it and saves the unfinished items. A system folder with the same name on two cards is listed once, under the first card. The native page cannot start a restored queue. | host; transfers are hardware |
| Moonlight | Standalone, with the native page as recovery. The menu returns after a stream, and a failed stream is reported. On the native page, a discovered server is not saved, even after pairing; Add server saves a typed address. | host; pairing and streaming are hardware |
| Music Player | Standalone, with the native page as recovery. HTTPS certificates are checked; `test_music_player_tls.sh` covers valid, wrong-host and untrusted certificates and needs the extracted player source. Certificate dates are not checked. The downloaded `yt-dlp`, QuickJS and ffmpeg helpers have no pinned hash. It is absent from the native defconfig. | host; playback is hardware |
| Files | VTree saves its settings in `/storage/.config/vtree`. The launcher copies each bundled theme that is missing there. | host |
| Idle suspend during work | The shell holds the request during music, a scrape queue with or without its page, and running actions. Tools, games and streams run without the shell, so idle suspend cannot start. `/tmp/stay_awake` never had a reader. | host; suspend is hardware |
| RetroAchievements offline unlocks | Inherited unlocks can be synced. New durable offline unlocks do not exist in RetroArch 1.22.2. | documented limit |
| Games: launch, Options, Search, favorites, collections, Recents, artwork, cleanup | Native. Recents records only a confirmed launch. Script ports stay out of Recents. ROM deletion stays unavailable. | host; launches are hardware |
| Quick Menu | Radios, services, volume, brightness and power. Sleep stays on the power button and lid. | intentional; host |

Code scanning at `943275ea`, 17 alerts. MD5 in `zlyme-ra-account.py` is the signature the award request requires. The access-then-unlink in `zlyme-keylidmon.c` uses one fixed path under `/run/zlyme` and is a false positive. Two in `tool_menu.cpp` concern a random launch token in a private 0600 file and are false positives. Thirteen are paths given on the command line of test and developer scripts. No alert is a product vulnerability, and none was suppressed.

### January 2 Gate 1 disposition correction

The December 30 audit missed one original action family and left three rows unresolved or misclassified. The reference is NextUI `f0aef33555d64f9ddd3be0e00c1f64a55978d219`, `workspace/all/nextui/nextui.c` (per-game preferences) and `workspace/all/settings/settings.cpp` (my355 platform predicates). The original table stays as dated evidence.

| Capability | Final disposition |
| --- | --- |
| Delete game | Missed original action, not an approved omission. Native in Gate 2; rechecks the ROM and card identity and preserves unrelated saves and choices. |
| Display colour temperature, contrast/saturation, exposure, calibration | Not applicable to my355: the original platform predicates exclude it. The neutral kernel defaults replace the retired `zlyme-bcsh` writer. |
| Bluetooth diagnostics | Intentionally retired by the maintainer: NextUI-specific logging, no current BlueZ owner. |
| Maximum sampling rate | Intentionally retired by the maintainer: NextUI SDL output policy, no current PipeWire owner. |

The existing functional regressions are `scripts/tests/frontend/test_delete_game_page.sh` (changed file, card generation, Cancel), `scripts/tests/library/test_delete_game.sh` (wrong or duplicate card identity, same-named saves and unrelated choices), `scripts/tests/frontend/test_tools_page.sh` (user PAKs), `scripts/tests/frontend/test_settings_tree.sh` (exact Bluetooth and Display rows, both timeout domains and guarded actions), and `scripts/tests/frontend/test_settings_resets.sh` (reset defaults and scope). The native shell preferences unit test covers fresh and inherited defaults. No test needs the retired source tree. The January 2 amendment adds the missing exact Screen timeout domain assertion; its host execution and independent verification remain Gate 3 work. Hardware-only evidence stays deferred to Gate 5.

### December 30 Gate 2 disposition

This closes the exceptions of the parity completion table above. It is the current disposition of every original my355 function. The reference is the effective behavior of `f0aef33555d64f9ddd3be0e00c1f64a55978d219` on this device. Results are host results. None of these actions has run on a Flip.

| Original function | Disposition | Boundary |
| --- | --- | --- |
| Eject library card | Native, `zlyme-storage eject`. | Ejects every library card, after one question. A card in use is reported and must not be removed. |
| Format removable storage | Native, `zlyme-storage-format`. exFAT or ext4. | The question shows device, size and label. The helper refuses another card than the one shown. The OS card is never listed. |
| Restore backup | Native, through the session. | The archive is checked and staged before anything is replaced. An interrupted restore is finished from its staged copy, and a new backup waits for that. |
| Reset Settings, Factory Reset | Native, through the session. | One question. The RetroAchievements account stays. A failed reset does not arm the PAK refresh. |
| Preloader arm, disarm, stock restore | Native, `zlyme-preloader`. | Prepare before arm, readback, no interruption after the start. After a verified or an unverified write there is no other write until the next boot. |
| Calibration Save | Native, `zlyme-gamepad-cal set-calibration`. | The driver has to accept the values before they are saved. |
| Delete game | Native, on the Options page. | Path and card UUID. One question. Own saves, states, art, options and Recents row only. |
| Tools that a person installed | Listed and started like the stock ones. | A PAK that needs `show.elf` or `minui-list` has to bring it. |
| Bluetooth diagnostics | Retired by the maintainer. | It changed NextUI's own log level only. |
| Maximum sampling rate | Retired by the maintainer. | It set the rate of NextUI's SDL output only. |
| Display colour controls | Not a defect. | The original offers no colour temperature, contrast, saturation or exposure on my355. `zlyme-bcsh` only wrote the neutral value before a launch. The kernel patch attaches the properties with that neutral value (50) as default, so nothing has to write it. The program is removed. |
| RetroArch saves on the second card | Same as the original. | A game launch saves on the card that holds the game. RetroArch opened from Tools has no game, so its menu uses `/storage/Saves`, in both frontends. |

| Native addition | Result |
| --- | --- |
| Music, Moonlight and scrape pages | Removed. The standalone programs do all of it. The `zlyme-music` helper went with its page. |
| Moonlight host discovery | Removed. It existed only on the native page. |
| Bluetooth audio route row, offline ledger row, notification duration row, library status rows, SD-card update rows, Syncthing details row | Removed as repetition of Audio, Status, the notification rows, Storage, Update status and About. |
| Joystick Release and Reclaim | Removed. The session repairs a released pad before each start. |
| Keep awake on USB | Kept. The original has the setting in `minuisettings.txt`, and `zlyme-keylidmon` owns it. |
| Screenshot notification settings | Kept. `zlyme-ra-policy` owns them. |
| Search, favorites, named collections, themes, on-screen display | Kept. Each has one implementation and an earlier approval. |
