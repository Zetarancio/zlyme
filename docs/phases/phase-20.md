# Phase 20. Proven upstream refresh

Objective: refresh kernel, boot, frontend, and packages from versions and features a reference distribution already ships, and reduce the lifetime cost of maintaining Zlyme. A larger change is allowed when later development, updates, testing, or diagnosis becomes materially easier and the required behavior remains. A reference result is not Miyoo Flip acceptance.

Disposition: active, 2026-11-29. Phase 20B, skill validation, is in progress. No pin has moved. No build, OTA, or device test has been run.

The first task is to validate the six existing skills in Cursor and OpenCode before any skill edit. That check is in progress, and no skill file has been edited. The duplicated current-status sentences once named as the first pilot were given one owner when Phase 19 closed, so that pilot is not repeated. A later maintenance reduction can target a larger source, test, or documentation cost. After the skill check, the order is an upstream survey, approved integration, removal only where that integration shows the old piece is unnecessary, and verification. The plan is [docs/research/phase-20-plan.md](../research/phase-20-plan.md). That plan is temporary sequencing, not architecture.
