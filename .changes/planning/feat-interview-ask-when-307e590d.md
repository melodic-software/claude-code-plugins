---
bump: minor
---

### Added

- `ask_when` interview setting: `decision` (default, every choice with a live alternative is asked, as before) or `stop-list`, which asks only the stop list in the interview's first Gate and decides every other choice from evidence. Each decided choice shows in the round as one `Q<N>, <topic>: <answer> (<fact>, <source>)` line you can reopen by its id. Terminal lane only.
- Round 1 restates a problem and goal the request states on its first line, in place of a question that would only confirm them.

### Changed

- The terminal confirmation recap lists each agent-decided row on its own Decided line; only self-answered facts stay a count.
- An asked question's alternatives carry their gains and costs on one line each; the recommendation's own cost goes in its `Why:` line, and it has no `Gains:` or `Costs:` line.
- Pacing, round cap and citation-link settings print a line only when not at their default.
- A returned fact reopens an answered question only when it contradicts the fact the answer rests on.
