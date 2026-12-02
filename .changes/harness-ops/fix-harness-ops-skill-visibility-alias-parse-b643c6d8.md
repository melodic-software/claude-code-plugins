---
bump: patch
---

### Fixed

- `audit-skill-visibility` reads a listing capture that holds an aliased entry, rendered as `- name (alias)` with or without a description. Before, such an entry made the whole capture unreadable ("entry ... is malformed"), so no fit or overflow could be confirmed. An aliased entry whose description was cut counts as name-only. The `(alias)` text counts toward the listing total and toward the length the capture is checked against, so an aliased skill is no longer reported as longer in the capture than in the fleet.
- The `audit-skill-visibility` skill documents the `band-dependent` starvation verdict, the per-row verdicts under `by_band`, and how pinning the window and bytes per token collapses the band.
