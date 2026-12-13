---
bump: minor
---

### Changed

- **One fresh-context verifier at completion by default.** `/implementation:implement-dispatch` and `/implementation:implement` keep the build/test gate at every phase boundary, and by default run the fresh-context verifier once at completion, over the diff no per-phase verdict covers (post-phase source commits included), against those phases' acceptance criteria. A phase gets its own verifier at its boundary only when the plan tags it (or the whole plan) `Verify: per-phase`, when `verification` resolves `strict`, or when `verify_mechanical_phases` resolves `true`. `light` and `off` skip the completion verifier too, unless `verify_mechanical_phases` is `true`. The `verify_mechanical_phases` option title is now "Verifier on every phase".
- **Autonomous runs honor the plan's routing.** In an autonomous run, `/implementation:implement-dispatch` runs main-window phases inline and dispatches worker-routed ones; a worker pays for independent parallel phases, a phase large enough to repay a worker's start-up reading, or a different model/effort route. Security-surface and routed `frontier` phases still always dispatch. `/implementation:implement` no longer chains to `/implementation:implement-dispatch` because a run is autonomous; it chains when the plan routes phases to workers or `code_writing` resolves `dispatch`.
