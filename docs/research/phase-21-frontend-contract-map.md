# Frontend contract review map

Status: proposed. This branch is not merged. No paragraph in `docs/ARCHITECTURE.md` section 6 was deleted.

Compared with production `main` at `952944097a51880ab8f6033c702ae1dd08561e7e`, where section 11 still says the frontend is NextUI and does not describe `zlyme-ui`.

The edit on this branch replaces the opening of section 11. It does not retire section 6.

| Clause | Surviving fact | Destination if a later retirement is accepted | Evidence | Git identity of the current text |
| --- | --- | --- | --- | --- |
| Section 11, "NextUI is the frontend" | Production boot still starts NextUI | Kept, as the released default, not as the only frontend | `zlyme-session` boot path | `952944097a51880ab8f6033c702ae1dd08561e7e` |
| Section 11, "zlyme-ui has not been run" | The binary is built and host-tested. It is not the boot frontend and not hardware acceptance | Replaced by the five-role opening | Host suites on `phase-21` | `d22e5023b3f42187508f473ded15c1f4a01f5a48` |
| Section 6 dated shell notes from the layout, preference, icon, and recents work | Current behavior is the native shell contract in section 11: parent-relative layout, Tabler masks, `prefs.tsv`, `recents.tsv`, and exec confirmation | Do not copy the notes into the phase plan. A later retirement may drop the chronology after the facts are only in section 11 | Source and host tests. Not a device acceptance | Commits on `phase-21` through `d22e5023b3f42187508f473ded15c1f4a01f5a48` |
| `ra-run` installed by `nextui.mk` | Shared RetroArch launch path. Callers are the Emus paks. Legacy NextUI still uses it. Intended owner is the session package, at 21J1, not a second installed copy | Stay installed once, from the session package, when that move is tested | `package/system/nextui/nextui.mk` installs `/usr/bin/ra-run` | Current tree |
| Stale "preferences and recents are not written" in `docs/MAINTENANCE.md` | Both files exist. The older bullet is history | Disposition in the debt index, not another copy of the checkpoint | `prefs.cpp`, `recents.cpp` | `d12213b4` |
| `docs/ROADMAP.md` still sequences 21D, 21E, and 21F as open | They are open | No change in this review | Roadmap | Current tree |

Other canonical documents were not rewritten. `docs/DEVELOPMENT.md`, `docs/OPERATIONS.md`, `docs/UPSTREAMS.md`, `docs/DEVICE_PORTING.md`, and `docs/USER_GUIDE.md` do not currently say that `zlyme-ui` has never been run. The next documentation unit waits for review of this one.
