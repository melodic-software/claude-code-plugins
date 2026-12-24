# changelog apply --ci: the unattended run and its plan

`apply --ci <X.Y.Z | A..B>` runs `apply` with nobody to answer. It asks nothing, edits no tracked
file, creates no branch, commits and pushes nothing, opens no pull request, files no issue, comments
on nothing, and never writes the ledger. It decides each row from evidence alone and writes a plan
that the calling workflow files. Every row becomes a handoff in the plan: never a guess, never a
prompt.

## Range

`--ci` needs an explicit release or range; pasted text and the default range are not accepted. With
none, the run writes no plan (see The plan); when the status script reports the range
`not computed`, the plan is written with status `stopped`. A single release `X` is the range `X..X`.

## Phases under --ci

| Phase | Interactive | `--ci` |
|---|---|---|
| 0 Ingest | as written | Cap exceeded: status `stopped`, one `docs-conformance` handoff carrying the script's `recommend` line. A `warn` line goes to `warnings` |
| 1 Explore, 2 Research | as written | Unchanged. An uncited research claim leaves its row unverified |
| 3 Scope gate | the user picks rows | Skipped: every row is a handoff |
| 4 Hand off | stage skills, user confirms filing | No stage skill runs; the workflow files the handoffs, not this run |
| 5 Pins and probes | effort-pin check, probe list | Behavior probes are listed in `probes` and never run live; the effort-pin lines go to `notes` |

## Order and checkpoints

The run can end at its turn cap or timeout at any step, and the workflow publishes only the plan
on disk. So write the plan with status `planned` as soon as the rows are decided, with a `warnings`
entry saying Phase 5 has not run; then run Phase 5 and rewrite the plan, whole, with its `probes`
and without that warning.

## Handoff kinds

The first kind that fits a row names it:

| kind | Row |
|---|---|
| `security` | The item is a security fix (the rubric's "never skip" class), or the owner surface enforces permissions, guards tool calls, or handles tokens or secrets |
| `adopt` | Any adopt row, defer pending probe included: adopting is a decision |
| `nomination` | A replace row: a person decides to keep or replace the component |
| `docs-lag` | A changelog-versus-docs pair, for `/harness-ops:known-issues` |
| `unverified` | A correct row whose false-versus-true pair lacks a citation for either half (the component's `file:line`, and a docs page stating the true half; a changelog line alone is not one), or that the local verifier did not re-check against the current tree |
| `too-large` | A correct row whose edits leave one owner plugin, or that redesigns a component |
| `correct` | Every other correct row: cited on both halves and re-checked |
| `docs-conformance` | As in the phase table |

## The plan

Written to `<memory_dir>/claude-code-changelog/<A>..<B>/ci-plan.json`, at both checkpoints above. The run's last message ends
with two lines, `ci-plan: <path>` and `status: <status>`. A `no-range` stop has no range directory:
it writes no plan and ends with `ci-plan: none` and `status: stopped`.

Handoff keys derive from the range, lens and owner surface only, so a rerun of the
same release reproduces them and the workflow can skip what already exists. Every handoff `key`
matches `^changelog:\d+(?:\.\d+)*\.\.\d+(?:\.\d+)*:[a-z-]+:[A-Za-z0-9_./-]{1,200}$`, and
both sides of `..` are the release being applied, for example
`changelog:2.1.319..2.1.319:adopt:plugins/source-control/skills/pull-request/SKILL.md`.
The workflow stops the release on any other key. `marker.advance` is
always false: the marker moves in the ledger pull request once every row is in a final state
([decisions.md](decisions.md)), so the next run seeing the same release is expected.

```json
{
  "schema": "changelog-ci-plan/1",
  "status": "planned",
  "stop_reason": null,
  "range": "2.1.284..2.1.284",
  "base_sha": "<40 hex>",
  "warnings": [],
  "marker": { "advance": false, "reason": "--ci never writes the ledger" },
  "handoffs": [
    {
      "key": "changelog:2.1.284..2.1.284:adopt:plugins/mcp-kit/scripts/reconnect-servers.sh",
      "kind": "adopt",
      "owner_surface": "plugins/mcp-kit/scripts/reconnect-servers.sh",
      "lens": "adopt",
      "items": ["2.1.284-003"],
      "required_sentence": "Reconnects failed MCP servers one at a time.",
      "reason": "adopting is a decision",
      "title": "Adopt Claude Code v2.1.284 changelog update on reconnect-servers.sh",
      "body": "..."
    }
  ],
  "notes": [],
  "probes": []
}
```

`status` is `stopped` (no rows were derived; `stop_reason` is `cap-exceeded` or
`range-not-computed`) or `planned` (rows were derived; `handoffs` may be empty).
Handoff bodies carry item ids and the required sentence, never changelog text, matching the ledger
rule in [decisions.md](decisions.md); the workflow drops any other line. The workflow files the handoffs together in one
tracking issue per release, titled by the workflow, with `type: Task` and no labels, and one
checklist entry per handoff opening with its lens and `title`, then its key marker, its `kind`
and `reason`, and its route, followed by its body; a handoff whose key an open
lanes App issue already holds is not filed again. When the batch holds a `nomination` (replace)
row, the whole issue carries a `Hold:` line, since keeping or replacing a component is never lane work; a
`docs-lag` row is named in the run summary and not filed. A `cap-exceeded`
plan is the same on every run for its release, so the workflow also files one stop
notice naming the `stop_reason`, with no handoff and no label, and marks the release done once the
notice and any tracking issue for the release are filed; a filing that fails leaves the release for the next run. A `range-not-computed` plan can pass on a later run (the
changelog fetch failed, or the page lags the tag), so the workflow files nothing and leaves the
release for the next run.

When the task or its environment looks broken (a script or command a step names is missing or will
not start, a tool a step needs is refused, or a fetched page or file is not what the step expects),
add one `warnings` entry that starts `broken:`, names what is broken and the step that met it, and
holds no secret value and no file contents; then go on with the rows it does not block. The
workflow publishes these entries, grouped by text, in the run summary and the release's tracking
issue. Nobody answers during the run.
