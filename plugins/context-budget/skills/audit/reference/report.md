# Report contract

The audit's default deliverable: what the report must contain, in what order, and the framing
rules that keep it honest. The report is read-only and is the durable asset. The fix path, when
it exists, is a separate explicitly-invoked override.

## Framing: light zone, not dollars

The report leads with **reclaimed reasoning space**: the share of the context window the fixed
payload occupies and what measured trims would return to the model's working room. Cost per
million tokens is never the lead and never a required line. When the `context-usage` plugin is
enabled, its zone vocabulary (light/moderate/heavy bands) may frame the headline; absent it,
report the payload as a percentage of the measured window (`totalTokens` / `maxTokens` in sdk
mode; the displayed fraction in cli-parse mode).

## Section order

1. **Stamp.** Binary path and version, measurement mode and precision, `sessionKind: headless`,
   the session model, the working directory measured from, and the UTC timestamp. On a cloud or
   container surface, one added sentence: these numbers describe this container's binary and
   settings, not the operator's machine. When the state key is `nonrepo` (the working directory
   is not a git checkout), project settings, `.mcp.json`, and `CLAUDE.md` discovery are outside
   the measured tree, so the reported total is a floor for a session opened inside a project.
2. **Headline.** Fixed payload as tokens and as a share of the window; one sentence of light-zone
   framing. The deferred pool is stated beside it as *recurring request weight outside the
   window*. That dual-ledger sentence appears exactly once.
3. **Category totals.** The measured category table from the baseline snapshot, as measured.
   Never reconciled to any external figure, never supplemented from memory.
4. **Ranked per-tool attribution.** From the attribution record: one row per measured tool,
   carrying `savedTokens`, split into `prefixDelta` / `deferredDelta`, with the `comparable`
   flag. Rows the engine marked incomparable appear with their reason instead of their
   numbers. If the
   additivity check ran, state its verdict per bucket, one line each, and report a null verdict as
   not measurable rather than as not additive. Unmeasured tools (candidates this run
   that were not priced) are listed as unmeasured, not omitted. Silence reads as "measured
   zero". Some tools exist only in an interactive session; [`interactive-only-tools.json`](interactive-only-tools.json)
   names them, plus the interactive-only MCP server class. These are listed as
   **known-uncovered**, a distinct category from unmeasured-but-candidate, because they were
   never candidates in this headless sweep. The names come from the attribution record's
   `knownUncovered.tools` (product-level surfaces) plus `knownUncovered.notes` (the
   interactive-only MCP class). A name that appeared in this run's candidate list is not
   repeated as known-uncovered. A name in `knownUncovered.deniedAbsent` is absent because the
   operator bare-name-denied it (`--operator-deny`); say that, and do not call it structurally
   unreachable.
5. **Lever findings.** One entry per applicable catalogue lever
   ([`levers.json`](levers.json)): current detected state, honesty category (with the condition's
   measured resolution where the row has one), the measured or measurable delta, the exact
   emitted config, and the official citation. A row with `saving: "runtime-resolved"` does not
   print its stored category as the saving; print the measured resolution, including an explained
   zero when the listing cap is saturated; what the cap counts is read at
   [skills § Skill descriptions are cut short](https://code.claude.com/docs/en/skills#skill-descriptions-are-cut-short).
   A row with `measurementScope: "unmeasurable-in-this-session-kind"` is its own group,
   "unmeasurable in this session kind", and is not reported as a measured zero. Grouped by
   category, `removes-weight` first. Postures bind: `never-recommend` rows appear under a
   "priced, not recommended" heading; `report-only` vendor weight closes the group as the honest
   floor.
6. **Routes.** The catalogue's route-outs (`/skill-doctor` and `/doctor`, both of which the
   operator runs; what each covers is read at their rows in
   [commands § All commands](https://code.claude.com/docs/en/commands#all-commands); memory
   files, hooks, live occupancy to their owners), each in one line. The two user-only commands
   follow the SKILL.md `native_suggestions` rule: left out with nothing in their place when it
   resolves `off` (`--unattended` included), and a withheld line each when it is `on` under
   `--unattended`.
7. **Degradations and caveats.** Every `caveats[]` entry from the records used, plus anything the
   engine could not measure and why. The attribution record already merges the baseline with
   each deny run and the combined additivity run, so a deny-run disclosure is in that list and
   is reported, not dropped. An audit that hit rung 3 reports the structured error's
   remediation here and stops claiming numbers it does not have.
8. **Next steps.** The last lines of a bare audit that prints an edit, also when the request asked
   you to apply it. A `fix` reply follows the Fix path in SKILL.md instead.
   - **No offer to write it.** Do not ask "Should I write this?" or offer to edit on a yes. Only `fix`
     takes an approval, and only for a project edit.
   - **The edit is for a project settings file:** "To have it applied one lever at a time, with your
     approval, run `/context-budget:audit fix`." Leave this out for a user-global edit, which `fix`
     only prints too.
     For a project edit, `.claude/settings.local.json` included, keep it also when this session has
     no editing tool, because the person can run `fix` in a session that has one.
   - **This run took a baseline snapshot:** "After the edit, ask me to re-measure: I compare a new
     snapshot with this run's baseline and add the before/after row to the ledger."
   - **It took none, as with a pasted record:** "Before the edit, run `/context-budget:audit` to take
     a baseline. After the edit, ask me to re-measure: I compare the two snapshots and add the
     before/after row to the ledger."

## Rules

- **Nothing appears that was not measured this audit** (or explicitly labeled as unmeasured,
  known-uncovered, or a route-out). No figure from documentation, training data, this plugin's
  own development history, or a previous audit enters the report body; previous audits live in
  the ledger section, labeled with their own stamps.
- **Zeros are findings.** A lever that measured zero is reported with its zero and the category
  that explains it. A lever marked unmeasurable in this session kind is not one of those zeros.
- **Precision is carried, not dropped.** `display-rounded` numbers are presented as approximate
  (`~`); exact integers plain. Never mix the two in one comparison.
- **The report is persisted** to `<data-dir>/reports/<UTC-timestamp>-audit.md`, one file per
  run, never overwriting an earlier report. The ledger's latest rows are summarized
  just before the next steps when any exist (each with its own stamp).

## What the report never does

- Recommend a lever whose category is undetermined for this configuration.
- Present a deferral as a request-weight saving, or merge the two System tools buckets.
- Reconcile its numbers to any external source's arithmetic. A mismatch with someone else's
  table is reported as this machine's measurement, full stop.
- Apply anything. Emitted config is printed for the operator; the measure-toggle-remeasure loop
  verifies whatever they choose to apply.
