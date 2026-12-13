---
bump: minor
---

### Changed

- **`workflow`: the philosophy section heading reads "Current information".** The heading drops "is non-negotiable", emphasis that adds no rule; the bullets below it still state the rule and its reason.
- **`orchestrate`: imperative 3 runs one completion check per finished unit.** The fresh-context verifier checks a unit once it is finished, against pass/fail criteria from its brief, instead of checking every edit batch.
- **`orchestrate`: tiered delegation no longer samples one brief per wave.** The agent brief-check hook already checks every `Agent` spawn's prompt for the imperative 2 parts.
- **`workflow`: at the `standard` verification level the pre-PR sequence dispatches one fresh-context check.** Step 2 is the author's self-review, and step 7 is one fresh-context completion check that reviews the final diff for defects and checks the outcome against the Brief. `strict` keeps the step 2 reviewer as well; `light` and `off` are unchanged. When an outcome-verification capability's verifier does not report a defect review of the final diff, that review is dispatched directly, and the cross-vendor preference for a high-stakes diff now applies to the step 7 check.
- **`workflow`: verification scales to what a change can break.** Research stays mandatory for a claim the work depends on, a config change that can break behavior is still tested and verified, and a prose or comment edit that changes no behavior skips separate verification, except under `strict`, which still runs it.
