# Changelog

What changed for people who run Zlyme. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Zlyme does not use Semantic Versioning: `zlymeNN` is a baseline release, and `zlymeNN.M` is a point release on that same baseline. Writing rules are in [docs/WRITING.md](docs/WRITING.md).

Earlier development builds were published as GitHub prereleases. Their history is in the [2026-11-17 roadmap snapshot](docs/archive/roadmap-2026-11-17.md) and [docs/LOGBOOK.md](docs/LOGBOOK.md), not here. The current phase index is [docs/ROADMAP.md](docs/ROADMAP.md).

## [Unreleased]

### Changed

- Zlyme moves to Linux 7.3.7. The fresh card image includes U-Boot 2026.10. An ordinary update stages the new bootloader but does not write it to the card's bootloader regions. The separate bootloader update is not yet validated.
- PlayStation 2 changes from AetherSX2 to the open-source ARMSX2 3.0.2 libretro core. Amiga changes to Amiberry 8.5.0 libretro, and GameCube and Wii change to Dolphin libretro. These backends use RetroArch rather than their old standalone emulators. The Amiga launcher now lists `.m3u` and `.m3u8` playlists; disc switching still needs a device check. See the [user guide](https://github.com/Zetarancio/zlyme/blob/main/docs/USER_GUIDE.md#systems-and-emulators) for the save and BIOS locations. Gameplay on the new backends still needs to be checked.
- Nintendo DS uses DSperate 4.2.0. Existing DSperate saves and settings stay on the card. PSP uses PPSSPP 2.0 with SDL3 and the new IR-based JIT, Flash uses Ruffle Handheld 6.0, and RPG Maker 2000 and 2003 use EasyRPG 0.8.1.1.
- Laserdisc games use Hypseus 3.0.2, now on SDL3. ScummVM is updated to 2026.4.0, and ColecoVision to Gearcoleco 1.8.2. These updated emulators still need a device launch.
- A broad refresh of the other libretro cores covers Atari, Nintendo, Sega, NEC, PlayStation, arcade and other systems. The list still contains 54 supported systems. Newer cores do not guarantee that a game runs faster or that a previous compatibility problem is fixed.
- InputPlumber 0.82.0 retains the virtual Xbox 360 controller layout. PipeWire 1.6.12, WirePlumber 0.5.19 and BlueZ 5.88 update the existing audio and Bluetooth stack. Speaker, headphones, HDMI and Bluetooth audio still share one mixer and saved volume; a Bluetooth controller is not an audio device.
- SDL 3.4.22 is available to games and ports. SDL 2 remains available.

### Fixed

- PortMaster's location setting selects both its own installation and the destination for new ports. The PortMaster screen lists the ports installed in that location. Launching a port from another SD card uses that game's own directory and the PortMaster installation you selected. Older games and PortMaster installations stay where they are. Keep the selected card inserted and install any required runtimes there. A USB library was not part of that check.
- The zlyme44.6 update writes its bootloader once after the new system is in place, then reboots. If that exact bootloader is already recorded, it is left alone. A later bootloader in a zlyme44.6 update is not blocked by an older record. A failed write of the same bytes is not repeated. Later updates do not write the bootloader.
- The power-management bus runs at 400 kHz. U-Boot asks for the existing 1104 MHz CPU step before it loads Linux, and leaves the slower clock in place if the CPU regulator does not answer. These follow apommel's FlipBase measurements. Zlyme has not timed the result.

### Known limitations

- PPSSPP 2.0 is in ordinary use with OpenGL, including on HDMI. The Panfrost setting stays OpenGL ES. Vulkan belongs to the Mali driver or the separate experimental PanVK option. Optional XMB and expanded firmware emulation require user-supplied PSP firmware.

- The replacement PlayStation 2, Amiga, GameCube and Wii backends have been built but not played on a Flip. Keep backups of your saves before trying them. PlayStation 2 BIOS files still belong in `Bios/PS2/`, and memory cards in `Saves/PS2/`; compatibility with existing AetherSX2 memory cards has not been established. New PlayStation 2 savestates belong in `Saves/PS2/armsx2/`. Old standalone emulator settings are not imported, and old savestates should not be assumed compatible. PlayStation 2 uses OpenGL ES in this build, not Vulkan. PanVK remains experimental.
- Some Chinese characters may not appear in the game list, and a name stored in an older character encoding may be shown incorrectly.
- A Windows program whose filename contains a non-ASCII character may fail to start. Non-ASCII folder names have not been tested separately. An ordinary ASCII path continues to work.

## [zlyme44.5] - 2026-11-21

### Added

- System logs can be enabled under **Settings → System → Advanced → System logs**. After a restart, recent boot diagnostics and logs from launched games and tools are available in `/storage/.logs`. The setting is off by default on a fresh installation.

### Changed

- Nintendo DS games run in DSperate instead of DraStic. DSperate is the open-source emulator by [@beebono](https://github.com/beebono) and the [DSperate contributors](https://github.com/beebono/DSperate). MENU opens DSperate's pause menu. MENU+START still leaves the game. Saves and settings DraStic already wrote stay on the card. DSperate does not import them, so a game starts with a new save of its own.
- Settings → System → Time zone is one row. Left and right move through representative zones. A zone you already saved stays selected, including one that is not on that list. System → Reset to defaults returns the clock to UTC.
- The Wi-Fi and Bluetooth marks in the status pill follow those radios. Turning a radio off hides its mark.

### Fixed

- Updates with an invalid SquashFS system-image header are rejected before installation.

### Known limitations

- The Game Boy Advance ZIP games that were tried still start. Some Chinese characters may not appear in the game list, and a name stored in an older character encoding may be shown incorrectly.
- A Windows program whose filename contains a non-ASCII character may fail to start. A folder name with those characters may fail too. An ordinary ASCII path continues to work.

## [zlyme44.4] - 2026-10-27

### Added

- PortMaster has broader compatibility with older game libraries and native 32-bit ARM games. The private runtime includes the graphics, sound and font libraries those ARM games need without replacing the system's 64-bit libraries. Compatibility still depends on each port and its own data.
- System and Tools lists gain built-in Art Book artwork, including a Recently Played picture that does not need a folder on the card. Your `.media` pictures and `/storage/bg.png` still take priority, and an update keeps a custom Recently Played picture from zlyme44.3.
- SDL 3.4.12 is available to games with KMS, OpenGL ES and Wayland support. SDL 2 remains available.

### Changed

- Games, HDMI and Bluetooth headphones now share one PipeWire mixer. Audio returns to the speaker after HDMI or Bluetooth disconnects, saved volume and mute state continue to apply, and wired headphones still follow the jack.
- Wi-Fi now owns the lifetime of SSH, Samba and Syncthing. Turning Wi-Fi off stops those services without changing their individual switches, and the enabled services return when Wi-Fi is turned on.
- PortMaster uses Zlyme's own platform integration while keeping an installation and downloaded runtimes you already updated. Runtime mounts and game processes are cleaned up before NextUI returns; if ownership cannot be proven, Zlyme avoids starting a second graphics client.
- Game and interface management is more complete. Delete game removes that game's matching saves, artwork, per-game choices and Recently Played entry, while Orphan game preferences removes choices for ROMs that no longer exist. Choices on a temporarily absent card are kept.
- Tools → USB Transfer is the new name for the file-copy tool. An update removes the old stock entry only when it is unchanged; a copy you edited is preserved outside the Tools list.

### Fixed

- RetroArch uses the udev controller driver when the built-in pad is the only Xbox-style controller, and player 1 is that virtual controller rather than the physical pad underneath it. The general input path stays SDL. If another controller with the same name is connected, or the virtual controller cannot be placed in the joystick list, that session keeps the SDL controller driver instead of guessing which pad is player 1. Thanks to [@bair82](https://github.com/bair82) for the detailed audio and performance investigations in [#2](https://github.com/Zetarancio/zlyme/issues/2) and [#3](https://github.com/Zetarancio/zlyme/issues/3). Their measurements helped isolate RetroArch's SDL2 joypad slowdown and led to the udev implementation.
- PPSSPP's face buttons follow the PlayStation layout on the built-in pad: Cross is the south button and Circle is the east button, in the menu and in play.
- The Quickswitcher controls stay visible, including when an older saved setting had hidden them.
- Orphan game preferences now reads "Remove settings for games that no longer exist."
- Long game names scroll inside the selection, rows reserve the right amount of room for artwork and status icons, and opening another game list no longer restores the previous system's picture.
- Bluetooth discovery lists nearby devices whose type is not known yet, without connecting until you choose Pair or Connect.
- Volume changes update the on-screen level immediately and are applied when the mixer is ready. Paired audio headsets are requested once after BlueZ has registered them instead of being retried continuously.

After you update to zlyme44.4, Settings → Game → Reset RetroArch configuration and Reset standalone settings are there if you want the new default controller and button mappings. Each one replaces the emulator preferences it owns. Games and saves stay. Skip both when you want to keep the settings you already chose. Those configurations remain valid.

### Known limitations

- During normal HDMI use, the internal display remains on.
- Flycast still places Dreamcast A on the east button. A replacement map would have to replace the stick and shoulder mapping as well, and that is deferred.

## [zlyme44.3] - 2026-10-16

### Added

- Tools → RetroArch opens RetroArch with no game. Quitting that menu returns to the list, and closing a game from inside it stays in RetroArch. Closing a game you started from the list returns to the list.
- Settings → Game → Reset RetroArch configuration restores the stock RetroArch file. Core options, cores, saves, and BIOS stay.
- Tools → USB File Transfer shares the data card as SDCARD1, a mounted second card as SDCARD2, and a USB stick that is already mounted as OTG, on the lower USB-C port. Details are in the [user guide](https://github.com/Zetarancio/zlyme/blob/main/docs/USER_GUIDE.md#usb-file-transfer).
- The separate PanVK setting can load Mesa's experimental Vulkan driver. The Panfrost setting remains OpenGL ES, and PPSSPP still uses the Mali driver by default.

### Changed

- Settings → About shows the SSH, Samba, and Syncthing account and password status, then the IP address. A Samba password you changed, and the Syncthing password, are not shown.
- Syncthing stays off until you turn it on. The first web login is username `zlyme` and password `zlyme`. Change it in Syncthing's own page. A login you already set stays. Recovery is in the [user guide](https://github.com/Zetarancio/zlyme/blob/main/docs/USER_GUIDE.md#network).
- Samba stays off until you turn it on. It shares `/storage` as `zlyme`, and the first password is `zlyme`. Change it under Settings → Network → Samba Password. An empty entry leaves the saved password. If Samba cannot start, the switch goes back off. The [user guide](https://github.com/Zetarancio/zlyme/blob/main/docs/USER_GUIDE.md#network) has the Windows address.
- Closing the lid sleeps the same way as a short press of the power button, in the list and during a game. Opening the lid wakes the Flip.
- On a new RetroArch configuration, quitting from the menu writes a savestate and the next launch loads it. A configuration you already saved stays. Hardcore RetroAchievements leaves that state unloaded, and MENU+START still leaves immediately.
- Included libretro cores are copied to the card once, about 213 MiB, before the list appears. A reboot leaves a core you replaced. An update replaces each included file. A core the image does not include stays. The file is a native program and has to come from a source you trust.
- On a new Flycast configuration, quitting writes a savestate and the next launch loads it. A configuration you already saved stays. MENU+START does not write that savestate.
- A new RetroArch setup uses the Classic Orange menu. A theme you already saved stays. The menu text stays small.
- FinalBurn Neo looks for a BIOS archive in the game folder, then `Bios/fbneo/`, then `Bios/`. MAME 2003-Plus reads ROM and BIOS zips from the game folder.
- The boot splash uses the circle-above-word mark. Update progress uses the stars loop.
- At 10% battery or below, the red LED stays on and flashes about once a minute. Two 0% readings in a row, with the charger offline, shut the Flip down. That shutdown has not been confirmed on a Flip.
- SSH stays on with an empty root password until you set one. A password you set is kept.
- After the menu is up, the clock can set itself from the network. The first picture does not wait for that.
- Update says an install may reboot more than once, and it shows a recent transfer rate.
- Flycast is v2.7.
- The kernel is Linux 7.2.10.
- A fresh card image gives the data partition the Windows basic-data type. The filesystem is still exFAT, labeled ZLYME. A card already in use keeps its partition type.
- Tools → Files uses VTree's own words for commands such as copy and cut. A theme or a hidden-file setting you already chose stays.

### Fixed

- Leaving PortMaster adds a port's cover or screenshot as that port's artwork on the same card. A JPEG stays a JPEG. Artwork you already chose stays.
- Leaving a PortMaster game removes a filesystem that game mounted through Zlyme when that filesystem is still the one at its path. Anything else mounted inside storage stays, and USB File Transfer will not start while it does.
- With System logs off, PortMaster keeps its transcript off the card. An error on screen still comes from that transcript.

Thanks to Icy_Mammoth1805 for the RetroArch menu-quit, Samba, lid-sleep, and arcade BIOS suggestions.

## [zlyme44.2] - 2026-10-11

`zlyme44.1` was not published on its own. Its fixes are in this release.

### Added

- A fresh card includes `miyoo355_fw.img`. Stock runs it and patches this unit's preloader so the Flip can boot from the card. An update does not copy that file and does not touch the preloader.
- Beside the card image are `miyoo355_fw-multiboot.img`, `miyoo355_fw-maskrom.img`, and `miyoo355_fw-restore.img`, each with a checksum. Stock only runs a file named `miyoo355_fw.img`, so rename the one you need. A fresh image contains only the multiboot installer. An update contains none of them. Restore works only while stock still boots, and it is not how you leave an armed recovery preloader. The helpers refuse a preloader that fails their checks.
- Settings → System → Advanced → Recovery shows preloader status, arms or disarms MASKROM recovery, or restores the stock preloader. Each write asks twice and starts on Cancel. Arm installs a recovery preloader. A bootable card in the right slot still boots. With none, startup enters MASKROM. Disarm writes back the image saved when recovery was armed. Restore uses this unit's saved original when that backup is there.
- Settings → Network → Proxy sends online services through HTTP or SOCKS5. It is not a VPN, and it has no username or password.

### Changed

- PortMaster runs from the library you choose. The first launch unpacks it there, and a PortMaster update you install stays when Zlyme is updated. Reset PortMaster removes PortMaster and its downloaded runtimes and keeps installed ports.
- After the new PortMaster opens, an older `/storage/PortMaster` can be deleted. `Roms/Ports (PORTS)/PortMaster` from another layout is unused and can be deleted. Do not delete `Roms/Ports (PORTS)` or the games in it. Old runtimes are not carried over.
- After a verified Recovery write, Settings offers shut down or a normal restart, and that choice does not write the preloader again until Settings is opened again. Restart does not enter MASKROM. To enter MASKROM after arming, shut down, take out the right-hand bootable card, and power on.
- A failed stock restore, or a failed erase, rolls back to the preloader that was installed before the attempt. Erasing the preloader does not by itself enter USB MASKROM while a bootable card is inserted.
- The bootloader no longer waits for a key at startup.
- OpenBOR keeps saves in `Saves/OPENBOR`.
- RPG Maker opens a project in one top folder of a `.zip`, `.7z`, or `.mkxpz`, and still opens a project that already sits at the archive root.
- Windows games use the bundled Wine under Box64. The prefix is files on the card. An update removes the old `wine-prefix.ext4`.
- Update can reinstall the release you are already running.
- Suspend no longer sets a 24-hour RTC wake alarm. An alarm you set on purpose stays.

### Fixed

- PortMaster's first launch unpacks its fonts.
- LÖVE 11.5 ports can load the Theora decoder they were built against.
- The selected setting's description stays above the button hints.
- The standalone MASKROM and restore helpers no longer reboot after a verified write. Power the Flip off before you change cards.
- An update is rejected when the archive is truncated or missing a required file.
- 32-bit Windows programs can load Wine's libraries from the card prefix.
- `zlyme-update uboot` writes the bootloader only on the right-hand card, and only when that card is the boot disk it can prove.
- Boot and the first-boot resize use the right-hand card, confirmed by the `ZLYMEBOOT` and `ZLYME` labels. A second card with those labels is left alone.
- The second SD slot stays at high-speed signaling, so it does not drop the other card.
- A game started right after boot, or right after an update, keeps that game's CPU profile.

### Removed

- Tools → Preloader Recovery. Recovery is Settings → System → Advanced → Recovery.
- Reboot to MASKROM. Use Arm and Disarm on the Recovery page.
- The unused mergerfs package. Each card stays its own library.

## [zlyme44] - 2026-10-04

The first stable release.

### Added

- Zlyme's gamepad driver: sticks, buttons, calibration, a deadzone, and rumble. Settings → System → Joysticks has the tests and the tuning.
- Games see a virtual Xbox 360 pad for the built-in controls and for each external controller. External controllers come first.
- Deep suspend from the power button, with the logic rail switched off.
- Per-system CPU floors. A governor you pick with MENU+Y still wins.
- BIOS files and existing saves are found on any mounted card. The game's own card wins a duplicate BIOS.
- Settings → System → Storage can create game folders, eject a card, format a second SD or USB disk, and choose where PortMaster installs.
- Delete game, from MENU+Y on a ROM.
- Music Player, and Flash games through Ruffle.
- Time zone, Wi-Fi country, and System → Advanced: GPU, CPU undervolt, ZRAM, USB OTG, HDMI, the second SD slot, logs, Reset Settings, and Factory Reset.
- Updates are checked before they install. A smaller delta is used only when the installed system matches its base. This release ships no delta.

### Changed

- The version is `zlyme44`. The build date sits beside it and in update file names.
- gpSP is the faster Game Boy Advance build.
- A system appears only when a library has a game it can launch.
- ScrapeGoat is now ZcrapeGoat. Enter your ScreenScraper account again. Old ScrapeGoat settings are not carried over. Cheats stay under `/storage/Cheats`.
- PortMaster uses its default theme with a Zlyme color scheme.
- Native PICO-8 uses the runtime you put in `Bios/PICO/` on any library. Fake-08 is its own system, and MENU+Y switches a Pico-8 game between them.
- Boot and updates use the graphical splash.

### Removed

- Artwork Scraper. ZcrapeGoat replaces it, and an update deletes the old copy from the card.
- The Autocal tool. Calibrate sticks in Settings → System → Joysticks.
- The Weston test pak.

### Known limitations

- The Miyoo Flip is the only supported device.
- Closing the lid while a game runs blanks the screen and stops the radios. It does not deep-suspend. Use the power button.
- Sleep can still set a 24-hour RTC wake alarm. That is this release's software, not a hardware limit of the Flip.
- Replacement Switch-style sticks have not been tried.
- CPU undervolt stays off unless you turn it on.

[Unreleased]: https://github.com/Zetarancio/zlyme/compare/zlyme-44857224770...HEAD
[zlyme44.5]: https://github.com/Zetarancio/zlyme/releases/tag/zlyme-44857224770
[zlyme44.4]: https://github.com/Zetarancio/zlyme/releases/tag/zlyme-40439819817
[zlyme44.3]: https://github.com/Zetarancio/zlyme/compare/zlyme-38098037074...zlyme-38828679802
[zlyme44.2]: https://github.com/Zetarancio/zlyme/compare/zlyme-37164297221...zlyme-38098037074
[zlyme44]: https://github.com/Zetarancio/zlyme/releases/tag/zlyme-37164297221
