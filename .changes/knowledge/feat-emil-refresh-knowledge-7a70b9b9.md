---
bump: minor
---

### Added

- **`distill`: a corpus skill can review your own draft.** The skill it writes names that use in its description and reports each gap against a cited principle and what the corpus does not cover. It rewrites the draft only when you ask.
- **`distill`: an origin that limits requests is left alone.** When a page still comes back unread after HTTP 429, or 503 with `Retry-After`, nothing more is fetched from that origin until the time it gave has passed. A wait the run cannot hold leaves those pieces unread and named in the progress file and the report. A page that was read but carries a limit still to run stops its origin too.
- **`distill`: your own notes go to `/playbooks:skill-authoring`** (if enabled), since they are not a book or a published corpus to distill.
- **`distill`: asking to refresh a skill built from an author's work now triggers it.** A refresh also fetches again, and notes again, a piece the index shows as changed. For a talk with no transcript at hand, it looks on the event's own site before giving up.
