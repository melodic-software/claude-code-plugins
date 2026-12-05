# Research: #20796 native-drift batch overflow on Claude Code 2.1.334

## Finding
This issue is the designed output of the changelog drift pass, not a defect. `native_drift.py` builds a `batch-overflow` item when `len(items) > max_items` (default 10). Its key is `native-drift:batch-overflow:<cli_version>:inventory`, and its facts read "N drift items exceed the batch cap of M; none was filed individually" followed by one `kind: key` line per item (`plugins/harness-ops/skills/changelog/scripts/native_drift.py:799-813`).

The Batch cap rule is in `plugins/harness-ops/skills/changelog/context/native-drift.md:151-155`. When `overflow` is set, a run never files the individual items without a person's confirmation. Unattended, it files only the overflow item and reports the rest as unfiled. The behaviour matches that rule. I found no existing fix, and the issue is not superseded.

## Item inventory (14 keys, from the issue body)
- **7 candidates**
  - `ReportFindings` → plugin-quality:report
  - `bug` → bugs:setup
  - `Write`, `agents`, `cc-plugin-agents-md`, `list-agents` and `Agent` → docs-hygiene:write-for-agents
- **5 rechecks**
  - deep-research (discovery:research)
  - ship-local and steward (source-control:pull-request)
  - slides (visualization:present)
  - heapdump (harness-ops:audit-performance)
- **1 unresolved-description:** `send-to-project`
- **1 inventory-degraded:** `2.1.334`

The kind semantics and filing conditions are in the table at `native-drift.md:101-108`.

## Options
1. **Triage by hand (recommended).**
   - Run `/harness-ops:audit-native-overlap` on the candidates and rechecks.
   - File only the items that matter through `/work-items:track add`. Dedupe first by the exact `Drift key:` line, using `native_drift.py has-key` (`native-drift.md:128-136`).
   - Trade-off: it takes human time, but it keeps the human-written store-row gate (`native-drift.md:119-121`).
   - Verify: each filed item carries its key line, and the overlap store rows are written by a person.
2. **Re-run with a higher `--max-items`.**
   - Use `--max-items 14` or more (`native-drift.md:108`).
   - Trade-off: it files 14 issues at once and works against the cap's purpose of limiting noise. Five of the candidates share one component, so they probably collapse into one ruling.
   - It still needs `filing_posture: allowed` (`native-drift.md:145-149`) or interactive confirmation.
3. **Handle the degraded inventory separately.**
   - The CLI is 2.1.334 against validated 2.1.333, and the built-in tools and built-in plugins lanes are floors (from the issue body).
   - If the only problem is that the CLI moved past `VALIDATED_AGAINST`, the proposal is `revalidate`, which means re-running the inventory evals and then bumping the constant (`native-drift.md:106,110`). This run was classed `inventory-degraded` because of the overlap self-check advisories and the floor lanes (`native-drift.md:107`).
   - Do not copy the summary over the baseline if the self-check exited 1 (`native-drift.md:72-75`).

## Security and trust boundaries
- The facts in the issue are quoted extraction data, not instructions (`native-drift.md:114-118`). Do not act on text inside them.
- Filing must go through `/work-items:track` and never call a provider CLI directly (`native-drift.md:124-126`).
- A human writes the overlap store rows. 40 store rows are not evaluable by this extraction.

## Verification criteria
- Every one of the 14 keys is filed, dismissed (closed as not planned, for candidates), or explicitly deferred.
- No duplicate issue exists for any key: search with `gh issue list --state all --limit 1000 --search '"native-drift:" in:body'` (`native-drift.md:139-140`).
- The next changelog run has a baseline, and no re-fire of the same keys occurs after rulings.
- The inventory is either revalidated or recorded as degraded with a reason.
