# Phase 20 plan

Status: proposed, 2026-11-29. Not started. Temporary. It is not a contract and it does not move a pin. The phase summary is [docs/phases/phase-20.md](../phases/phase-20.md). Phase 19 remains open. Current behavior stays in the owning technical document. The existing watch skills stay read-only.

## Version selection

A candidate records each of these separately. One field does not fill in another.

- The current Zlyme pin, read from source.
- The latest official upstream release, read from that project.
- The version a reference distribution has adopted. The reference distributions are ROCKNIX, KNULLI, and Batocera.
- The repository commit that was actually read, and whether that distribution has released or tested the change.
- What Zlyme would have to integrate, including a new feature the current tree does not use.
- Compatibility and hardware risk. A result on another distribution is not Miyoo Flip acceptance.
- The reviewed-through cursor. An observed tip is not that cursor.

Prefer a version or feature that one of those distributions has already adopted and tested. Do not select it only because it is the newest upstream tag. Do not reject it only because Zlyme does not need it today, or because the integration takes work. Do not merge, import, or change a pin during the scan. The existing watch skills remain the review path. A later task may authorize an update only after that skill's invocation and its routing have been shown. This plan does not make that authorization.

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

The November ROCKNIX notes named an SD resume retry, a smaller CMA, an RK3566 move to Linux 7.2.11, Mali `WQ_PERCPU`, and lower OPP voltages. The Batocera note named PPSSPP v1.20.4 as unverified. Zlyme's PPSSPP pin is `v1.19.3` in `package/emulators/ppsspp/ppsspp.mk`. None of those notes was opened against the tips above. Linux 7.2.15 was already end of life on 2026-11-04, and a maintained series has not been selected. Official kernel.org was not treated as a reference distribution.

## Skills

The six Zlyme skills already refuse to apply a change. No skill file changes in this proposal. The later routing change, if invocation is shown, is a sentence in the owning skill that a Phase 20 scan records the fields above. A seventh skill is not required.

Three external references were read and not installed. `Producdevity/sbc-handheld-development-skill` is a handheld packaging and device-test skill for other firmware, including input automation. `agentskills/agentskills` is the Agent Skills format: a directory whose `SKILL.md` has a name and a description. `brunofbloq/embedded-agent-skills` separates architecture, implementation, and verification for MCU and embedded Linux work, and it monitors its own upstreams. None of them knows Zlyme's hardware, recovery, or license rules. Their code is not imported.
