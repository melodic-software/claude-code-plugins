---
bump: patch
---

### Fixed

- Disputing an observer finding now says it is not reported again until `observer_list_max` (default 50) other findings are disputed, which is when the capped disputed list drops it; the observer reference no longer says a dispute lasts for good.
- The observer reference names the skills that read its running-retro ledger findings (`/session-flow:orient` and later `/session-flow:running-retro` checkpoints, with `/session-flow:tidy-work` reading the issues and pull requests a ledger names) instead of retro and `/corrections:codify`, and says a finding's status is the latest line appended after its `Status: open` line, noting that auto-send marks a sent finding only if the band still shows it when the delivery lands, and a batch only by its last finding. `/session-flow:running-retro` lists auto-sent among those statuses.
- The `observer_turn_end_check` description and the observer reference give the turn-end check's measured cost (a median 7.5 s per turn-end check, a mean 413k cache-read tokens per check, 17.5% of turn-end checks stale) instead of "off until measured", and say checks per hour is still unmeasured.
- The `observer_auto_note` description and the observer reference say to keep the lead's first sentence word for word, because session-flow's friction scan attributes a refused command to the observer by that sentence; a test now fails if the shipped lead stops opening with it.
- The observer reference says that a gate finding that refuses nothing is recorded only and never delivered, that a check running before the repository layer finishes loading uses the user's options alone, and that a batched `auto_sent` usage row names only its last finding.
- The README's observer summary names the band's current hotkeys, `5` to `9`.
