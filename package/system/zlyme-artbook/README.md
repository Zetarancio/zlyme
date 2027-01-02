# System and Tool artwork

`compose.py` draws a full-color root and a logo-free Ambient 640×480 RGBA PNG for each system in `systems.txt`, on the build host. The strip comes from Art Book Next `_inc/systems/artwork`, the logo from `_inc/systems/logos`, both at the commit in `zlyme-artbook.mk`. The logo gets a black contour and a shadow and is centered in the artwork region right of the native name column. The rest of the frame stays transparent.

RPG Maker XP uses the upstream EasyRPG strip and its own MKXP-Z wordmark, drawn with the upstream wordmark font. A system that is missing upstream fails the build.

The full-color root PNGs are installed at `/usr/share/zlyme/artbook/system`; Ambient variants are installed at `/usr/share/zlyme/artbook/ambient`. Ambient uses the same illustration canvas before logo composition, preserves alpha, zeros transparent RGB, retains 35% saturation and blends 55% toward #090A0D in straight sRGB. It is not a general ROM-list wallpaper: native Flux draws it only behind matching valid ROM artwork when no explicit user background is selected. The full image and the normal OTA both carry that squashfs. The Flip does not download an artwork pack.

Each bundled Tool PAK in `../zlyme-session/paks/Tools` has a 454×1080 source at `tools/<Exact Pak Name>.pak/background.png`. The compositor clips it to the canonical alpha, fits it in the same right-side region and draws an uppercase wordmark from the PAK name. Missing or extra sources fail the build. ZlymeUI displays the selected bundled Tool's `/usr/share/zlyme/artbook/tools/<Name>.png`. Overlays, user-installed Tools and Recently Played do not require a stock picture.

System artwork and the wordmark font are read at build time and are not stored in this tree. The picture license is CC BY-NC-SA 2.0. The wordmark font is SIL Open Font License 1.1. Both are in `NOTICE.md`. The Art Book mask is in [resources/README.md](resources/README.md).

Regenerate inside the build container:

```sh
./build.sh --config zlyme_my355_defconfig zlyme-artbook
```

The container provides `python3-pil` 11.1.0-5+deb13u4 and `librsvg2-bin` 2.60.0+dfsg-1+deb13u1. Those versions are pinned in the Dockerfile. They are not installed on the Flip.
