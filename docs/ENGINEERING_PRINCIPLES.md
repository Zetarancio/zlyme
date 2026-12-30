# Engineering principles

These are the default software-design principles for Zlyme.

They are intentionally concise. They are inspired by established software-engineering literature, especially *A Philosophy of Software Design*, *The Pragmatic Programmer*, and *Code Complete*, but are adapted to an embedded Linux handheld rather than copied as a generic rulebook.

When principles conflict, use this priority:

```text
hardware safety and correctness
        >
documented Zlyme architecture
        >
simplicity and maintainability
        >
performance proven by measurement
        >
style preferences
```

No principle overrides a device-safety requirement or a documented architecture decision.

This order resolves conflicts among the principles in this file. It does not replace the product order in `AGENTS.md`. Hardware safety, data integrity, and correctness stay first. Reproducibility, predictable frame time, low latency, boot time, and runtime footprint remain product requirements. A marginal gain in one of them does not justify disproportionate permanent complexity. Documented architecture is the current implementation. Changing it still requires the evidence and approval process. This paragraph is not permission to ignore that architecture, and it does not authorize another device.

## Source identity and later maintenance

A published release records one immutable source identity. That identity is what makes that release reproducible. The tree in front of a maintainer also selects exact versions, commits, archives, and patches. Those selections are the baseline a later investigation starts from. An authorized maintenance change can replace them.

A review checkpoint names the interval that was observed or investigated, and how complete that investigation was. A deferred or rejected candidate records the decision and the evidence from that investigation. Later relevant evidence can supersede the decision. Advance a checkpoint only after the corresponding investigation is actually finished.

Permanent requirements are safety, required behavior, reproducibility, architecture, and maintenance cost. A package version is not permanent because a release, a test, a checkpoint, or a dated decision recorded it. Firmware, voltage, hardware topology, storage integrity, and persistent user-data migration keep their stronger evidence bar. `docs/UPSTREAMS.md` owns the investigation procedure. `docs/MAINTENANCE.md` owns an authorized distribution refresh.

## 1. Complexity is the primary design cost

Minimize the amount of system state and special knowledge a developer must hold in their head.

A change that reduces lines but increases hidden coupling is not simpler.

Judge that cost over the life of the project. A larger change is justified when later development, updates, testing, or diagnosis becomes materially easier and the required behavior remains. Fewer lines are not that benefit by themselves. Keeping the current shape is not a goal. A small patch is not preferred when it leaves the expensive design in place. Do not rewrite a working boundary without that benefit. Prefer an existing upstream solution over a mechanism Zlyme would have to maintain alone.

Prefer a maintained upstream implementation that an established distribution already uses. Adapt it to an existing Zlyme mechanism. A Zlyme-only function needs a demonstrated device-specific problem. When a maintained libretro core covers the same function, prefer it. That choice does not require a comparative benchmark, and an online report is not measured performance or device acceptance. Keep the existing standalone or libretro shape when a change has no concrete maintenance benefit, and do not ship two backends. Count the lifetime cost of code that is already written. Existing code is not a reason to keep it.

Prefer designs where a caller can use a component correctly without understanding its internals.

## 2. Prefer deep modules

A good module has:

- a small, stable interface;
- substantial useful behavior behind it;
- implementation details hidden from callers.

Avoid shallow wrappers that merely rename another API or pass every parameter through unchanged.

For Zlyme, commands such as `zlyme-audio` and `zlyme-governor` should expose semantic operations while hiding RK817/RK3566 details.

## 3. Hide information at the correct boundary

Hardware-specific knowledge should live near the hardware implementation.

Examples:

```text
generic caller              hardware implementation
--------------              -----------------------
set volume           ->     RK817 mixer controls
performance profile  ->     RK3566 CPU/GPU/DMC sysfs
shutdown             ->     board-specific power/storage sequence
```

Do not duplicate mixer names, GPIO numbers, DTB names, sysfs paths, or probe-order assumptions across unrelated files.

## 4. Pull complexity downward

If one module can absorb complexity once, prefer that over making every caller understand it.

Examples:

- resolve an ALSA card by stable ID inside the audio layer;
- derive device identity from one immutable metadata source;
- make the updater validate the device instead of requiring every caller to construct a perfect filename.

Do not pull unrelated policy into a low-level module merely to make a caller shorter.

## 5. Different layer, different abstraction

Each layer should add meaning.

Bad layering:

```text
wrapper_a() -> wrapper_b() -> ioctl()
```

where every layer exposes the same concepts.

Good layering:

```text
frontend: "performance profile = heavy"
        ->
zlyme governor policy
        ->
CPU/GPU/DMC hardware controls
```

Pass-through layers require a concrete justification.

## 6. Prefer explicit dependencies

A component should state what it needs.

Do not rely on:
- build order accidents;
- device enumeration order;
- undeclared libraries;
- hidden environment state;
- a service "usually" having started first.

Buildroot dependencies, init ordering, and runtime readiness should be visible.

## 7. Make invalid states difficult to create

Prefer interfaces that prevent mistakes rather than detecting them late.

Examples:

- update packages carry/derive a device identity;
- destructive operations validate their target;
- only documented sink IDs can be saved by `zlyme-audio`;
- board-specific packages cannot be selected for the wrong device.

If a failure mode can be removed by a better interface, prefer that to another warning message.

## 8. Fail fast at build and configuration boundaries

Build failures should be early, specific, and actionable.

Runtime behavior is different: optional hardware should degrade gracefully when possible.

Therefore:

```text
missing required DTB at build     -> fail
wrong update device               -> fail
missing optional Bluetooth device -> continue without Bluetooth
```

Do not silently convert a broken mandatory component into a degraded system.

## 9. Preserve one source of truth

Do not copy mutable facts into several files when they can be derived from one source.

Examples:
- selected device identity;
- NextUI platform name;
- update prefix;
- DTB name;
- patch ordering;
- a native UI length. The stylesheet owns the size. Application code owns the value shown there, not a second copy of the width or the position.

A parent container places its children. Prefer normal flow, flexible layout, and a size relative to that parent. Absolute positioning is for an overlay, background artwork, or an element anchored to its containing box. The production logical composition stays 640×480 until a later display gate, and one future scale belongs to the renderer. Do not also scale the document.

Duplication is acceptable for assertions that deliberately verify another source.

## 10. Avoid premature generalization

Zlyme supports one device today.

Do not build an elaborate device framework for devices that do not exist.

Create extension seams where the current implementation already reveals a natural boundary.

Generalize interfaces, not hypothetical hardware.

## 11. Avoid dogmatic DRY

Two similar pieces of code are not automatically the same abstraction.

Duplication is sometimes cheaper than coupling unrelated subsystems.

Extract shared code when the duplicated behavior has the same reason to change.

## 12. Apply YAGNI aggressively

Do not add:
- unused configuration knobs;
- compatibility layers for imagined devices;
- fallback paths that cannot currently be exercised;
- framework features with no current caller.

A future requirement can justify a future abstraction.

Before adding a persistent helper, script, test, document, CI gate, or option, use one that already has that responsibility. When the authorized work meets its acceptance criteria, stop.

## 13. Design important interfaces twice

Before committing a new long-lived interface, consider at least two plausible shapes.

This is especially important for:
- board/runtime contracts;
- update formats;
- PAK metadata;
- service command-line APIs;
- input abstraction;
- frontend/emulator lifecycle.

Choose the interface that exposes the least implementation detail while remaining easy to debug.

## 14. Prefer reversible decisions when uncertainty is high

When hardware behavior is uncertain, make the experiment easy to back out. That bar covers a bootloader, storage write, voltage change, and user-data migration. An ordinary package update is reversible source and does not wait for the same evidence.

Examples:
- keeping the old joypad module selectable while the new one was proven;
- optional Weston runtime rather than a permanent compositor;
- starting InputPlumber after the first frame instead of putting it on the boot path.

Do not make five irreversible architecture changes in one experiment.

## 15. Use tracer-bullet integration for risky features

For a large feature, first prove the complete minimal path.

Examples:

```text
Weston starts -> one app renders -> exits -> NextUI recovers
```

before integrating Wine, Xwayland, PortMaster policy, gamepad routing, and settings UI.

Likewise:

```text
new joypad module -> buttons + sticks + rumble -> suspend/resume
```

before replacing the old driver everywhere.

## 16. Separate mechanism from policy

Kernel drivers should expose hardware mechanisms.

Userspace should own policy where practical.

Examples:
- input driver reports input; InputPlumber defines composite-controller policy;
- kernel/devfreq exposes frequency control; `zlyme-governor` chooses gaming profiles;
- DRM exposes display; launcher policy decides when a temporary Weston session is used.

Do not push frontend policy into a kernel driver.

## 17. Keep resource ownership obvious

At any moment it should be clear who owns:

- DRM master / seat;
- ALSA PCM/mixer routing;
- input grabs;
- mount points;
- update staging;
- radio power;
- kernel-module binding.

Ambiguous ownership produces intermittent embedded bugs.

Lifecycle transitions must have an explicit acquire/release path.

## 18. Prefer event-driven behavior

Use kernel/device events, file-descriptor readiness, inotify/uevent/evdev/ALSA events, and real readiness checks where appropriate.

Avoid:
- busy loops;
- frequent polling;
- fixed sleeps used as dependency management.

Polling is acceptable when the subsystem offers no reliable event and the cost is measured/controlled.

## 19. Keep the boot critical path intentionally small

Every operation before first frontend frame spends part of a finite startup budget.

For every new startup task ask:

1. Does the frontend require this?
2. Can it start after first frame?
3. Can it start on demand?
4. Can the application tolerate the resource appearing later?

Do not make a daemon Class A merely because it is useful.

## 20. Optimize after measurement

Do not accept "faster" based on intuition.

Performance work requires a baseline and a repeatable comparison.

Prefer:
- p95/p99 frame time;
- input/audio latency;
- underruns;
- sustained clocks;
- temperature/throttling;
- power;
- boot first-frame time.

Compiler flags are not architecture.

## 21. Keep experiments separate from production decisions

Research may explore many alternatives.

Production architecture records only decisions that survived validation.

Do not make an AI treat every note, abandoned patch, or historical workaround as current truth.

## 22. Remove code only after proving it is unused

"Looks unused" is not enough in an embedded distribution.

Before deleting a file/patch/package:
- search references;
- inspect generated/build-time use;
- inspect init/udev/module loading;
- build without it;
- run the relevant hardware test.

Deletion is a behavior change when the dependency graph is not proven.

## 23. Comments explain intent and constraints

Useful comments answer:
- why is this unusual?
- what hardware bug does it avoid?
- what upstream behavior does it compensate for?
- what breaks if it is removed?

Do not narrate obvious syntax.

## 24. Strategic fixes beat repeated tactical patches

A tactical fix is acceptable to restore functionality quickly.

When the same complexity appears repeatedly, stop adding local exceptions and repair the boundary that causes them.

Do not turn every small problem into a large refactor. The strategic fix must have a clear payoff.

## 25. Keep changes reviewable

One conceptual reason per change whenever practical.

Do not mix:
- dependency upgrades;
- formatting;
- architecture moves;
- behavior changes;
- performance tuning

unless they are inseparable.

Small diffs make hardware regressions easier to bisect. That does not keep an expensive design in place merely to make the diff small.

## 26. Validate contracts, not just compilation

Compilation proves syntax and link compatibility.

For hardware-facing work, test the contract:
- device appears;
- suspend/resume survives;
- resources release correctly;
- frontend returns;
- OTA accepts/rejects the correct artifact;
- audio/input routing behaves as specified.

A feature is not supported merely because it builds.

The requirement comes before the test. A maintainer-approved behavior, the architecture, and the hardware contract decide what the software does. An existing test is a regression guard. It is not a requirement by itself. A test may be written first when it states that requirement. It is not a reason to keep an obsolete store, helper, or environment variable, or to add a production branch that only a fixture uses. When a regression assertion changes, the requirement it protected stays covered, including a meaningful negative case. A host test, a compilation, and acceptance on the Miyoo Flip are different evidence.

A regression test stays when it can fail for a distinct reason. The same safety-critical behavior may be checked again at a different layer or failure boundary. Prefer a small, deterministic, isolated check, and keep a device, a network, or a clock out of a host test unless the contract requires it. A hardware or recovery check stays manual when CI would need a device, a destructive path, or a result that is not deterministic. Do not add a test that fails only for a reason an existing test already catches, or whose only failure is a wording preference. Keep the test in proportion to the behavior it protects. Deleting one is a behavior change. A deliberate interface change keeps a meaningful negative test: the test is updated to the new contract and still fails when that contract is broken. A failing test is not a reason to weaken the contract it protects. The evidence required first is in [Regression checks](AUDITING.md#regression-checks).

A test belongs to the contract it protects and to the subsystem that owns that contract, not to the phase that added it. It asserts behavior that a user, a caller or a stored file can see. Unrelated contracts stay in separate tests, even when they share a fixture. Each important failure path keeps its own assertion. A check that could not run says so and is not a pass. How the tests are arranged and run is in [Test organization](DEVELOPMENT.md#test-organization).

## 27. Make replacements incremental, then contract the old system

Use [Branch by Abstraction](https://martinfowler.com/bliki/BranchByAbstraction.html) (Martin Fowler) and [Parallel Change](https://martinfowler.com/bliki/ParallelChange.html) (Danilo Sato) for substantial replacements. Adapt these patterns to the product rather than introduce an abstraction solely to follow a pattern.

- **Expand:** identify the actual consumers, persistent state and runtime owners. Establish the smallest common contract, move shared behavior into one owner, and prove a complete minimal path through the replacement.
- **Migrate:** switch consumers in independently testable steps. Keep one authoritative writer for each state. Give transitional adapters an explicit owner, consumer, acceptance gate and removal condition. Keep a recoverable, pinned source baseline instead of maintaining two indefinitely diverging implementations.
- **Contract:** as soon as the replacement satisfies the required contracts of the development baseline and no live consumer needs the old implementation, remove obsolete implementation, adapters, tests and current documentation. Preserve shared regressions, necessary migration readers and fixtures, licenses, provenance and indispensable evidence. Apply principle 22 and WRITING; do not make a passing obsolete test a reason to keep an obsolete interface.

Separate development cutover from production cutover when the released system is independently recoverable and the new development tree can build, run and be tested in isolation. Full feature parity need not precede development cutover; required data integrity, recovery, resource ownership and applicable hardware gates do. Keep the product release and device-install authorization separate. Do not equate an archived source ref with rollback of migrated user data. Plan the contraction at the start of the migration, and update the current contract when ownership changes, not at the end of the project.
