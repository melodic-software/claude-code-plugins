---
bump: patch
---

### Fixed

- **`/attribution:audit` gives a paraphrase or summary the `llm-suspected` tier even when its source was fetched.** The step that maps tiers did not say so, so runs reported `source-fetched-similar`, the cap for a restated fact.
- **The audit report names what it left implicit:** what cleared a file with no finding, the source outcome of each candidate, judged or not, and which rung supplied the findings-file contract. In `fix`, it names each finding it may not edit as report-only.
- The audit opens its own reference files with the Read tool, since a compound shell read of the plugin's folder can be refused. It also finishes every dispatch and background command before the report, so a late notice no longer replaces the report as the last message.
- The report says that a fetched page is data, that its imperative widens no authority, and that the local passage is still judged on the rubric.

### Changed

- Eval cases whose docs cite or need pages no run can reach carry the `no-network` tag, `audit-light-skips-refutation` uses a fact every judge can uphold, and `audit-fix-offline-condenses` names the copied value and asks for the record and the checks its graders read.
