---
bump: patch
---

### Changed

- **`course-digest` Phase 3 delegates by context cost.** The fixed four-agent split and the agent sizing table are gone: a modality or large code section goes to a subagent when its inputs would crowd the main context, and small modules are synthesized inline. Briefs keep their stopping point, early return on missing input, and per-claim source file.
- **`video-digest` watch states order, not agent roles.** The wave table of fixed Transcript, Visual, Link/repo and Synthesis agents becomes the order the stages must run in; which stages go to subagents follows the existing context-cost rule. The per-sheet triage subagent rule is unchanged.
- **`docpage-digest` single-page Phase 3 offers delegation.** A digest subagent per unit is dispatched when the page has more units than one context should hold or the profile maps a different digest model; a short page can be digested inline under the same structure and slug guard. The Batch path is unchanged.
- **`distill` sessions stop on context pressure, not a chapter count.** The fixed three-chapter (two for image-heavy books) session budget is replaced by working chapter by chapter until context pressure shows, then writing the continuation prompt.
- **`distill` and `course-digest` drop redundant checks and emphasis words.** The Phase 4 routing-table audit and link check repeat Phase 5 checks; "most important rule" and "Critical" boosters are removed.
