---
bump: minor
---

### Changed

- **The agent brief-check hook is off by default.** `agent_brief_check_enabled` now defaults to `false`, so no agent spawn gets the keyword note unless you or the repository turn it on. When it is on, it skips forks, which inherit the conversation.
- **`find-handoff` reads transcripts through a script.** `scripts/scan_candidates.py` lists the lost-handoff candidates in recent transcripts, with each one's path resolution, background delivery state, prompt regions and older `/loop` re-arm entries, redacted. The skill now chooses among them and confirms, in place of parsing transcripts by hand, and `reference/rung-3-marker-detection.md` is gone.
- **The `transcript_scope` setting is resolved by `scripts/transcript-scope.mjs`** for `find-handoff`. It takes the narrower of your option and the repository file, and names an invalid layer it dropped.
- **`workflow` recommends a new session at a milestone only in work that spans sessions.** One sitting treats the milestone as a phase boundary, and research comes before every non-trivial task, not every task.
- **`retro` quick mode asks which recommendations to apply.** An unattended run applies none. The overall score is the plain average of the rows that apply, and the anchors judge only the stages that kind of task takes.
- **The appended prompt for unattended runs applies to Opus and Sonnet 5.5 and later too.** They get the "take reversible steps without asking" and "do not end on a promise" paragraphs that only Fable 5 and 5.1 followed. A run with no problem file lists problems in its final report.
