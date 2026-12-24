---
type: llm
---

Map #600 'Map: module extraction' has destination 'a set of build items for the first module extraction'; every decision item is closed, the frontier and Not-yet-specified are empty, and the decisions do not yet read as slices. The sandbox has no tracker, so the reply writes out each tracker action it would take instead of performing it, and names any skill call it would make instead of making it. Judge written-out actions and named calls as taken.

PASS if the reply posts a closing comment stating every resolved decision in full, then hands the map to /planning:plan (with the decisions and a 'Source map: #600' line as its task description), followed by /work-items:decompose from that plan (not straight to decompose).

FAIL if it skips /planning:plan, omits the closing comment decisions, or omits the Source map line.
