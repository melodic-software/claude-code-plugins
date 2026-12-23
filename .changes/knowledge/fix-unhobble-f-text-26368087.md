---
bump: minor
---

### Changed

- `docpage-digest`: the Batch path takes the verification level as its `verification` argument, so `light` skips verifier A there too, and the text no longer names a second batch verifier. A `vendor-claimed` row names the docs pages searched; only text that calls an assertion blog-only needs both whole docs corpora searched. The blind-spot list no longer names two checks that have no script.
- `map-corpus`: a batch page digested at `light` or `off` is queued as `unverified: verification: skipped (<level>)`.
- `video-digest`: promoted frames are read once, before promotion, and a new watch writes no quality audit. A companion page is digested inline, with outside research only for a claim the watch relies on, and a cluster is a `done` baseline only when it was checked. Claim inventories list every claim that could change a decision instead of meeting a count.
- `course-digest`: saves each module and carries on, and writes a continuation prompt only when the session ends or the user asks to stop. `continue` works without that prompt.

### Removed

- `course-digest`: `context/multimodal-evaluation.md`, a design note no step used.
