# Evals

When an eval runs, which cases run, and what the evidence must show. Each rule names the owner
decision behind it (a `Q` id from the 2026-11-22 eval-run-policy interview). How a run works is
the `/evals:plugin-eval` skill's to state;
statistics and grading are `/evals:methodology`'s.

- Eval cases hold no raw session or product transcript:
  [rule](../../.claude/rules/eval-case-transcripts.md).

## Terms

- **Affected case**: a case whose prompt starts with the changed skill's `/plugin:skill`, whose tag
  equals the skill, whose grader checks a call to it, or whose own files changed. A case that only
  mentions the skill is not affected (Q30).
- **Cut**: any removal or rewording of instruction text in a skill's `SKILL.md`, its reference or
  action files, or an agent body, including a verbatim move into a file that loads on demand.
  Added text is not a cut, except a word that flips an existing instruction (`not`, `never`, `no`,
  `only`, `except`, `unless` and their contractions) inserted into it; script changes are covered
  by tests (Q5, Q48). An edit inside a skill's `## Next`, `## Related` or `## See also` section is
  not a cut: those sections name other skills for the person and change no tool call (owner,
  2026-11-24, after #18922; Q2212). Nor is renaming a routing heading (Boundaries, Scope boundary,
  Siblings, Routing, Handoff, Composition, Integration, Workflow position, What this skill does not
  do) to another of those names or to Next or Related (Q2212).
- **Suite run** (`mode: suite`), **label run** (the `eval: run` label, advisory, posts no record),
  **compare run** (`mode: compare`, posts the eval-pair record on a PASS): the three modes of
  [`pr-run-plugin-evals.yml`](../../.github/workflows/pr-run-plugin-evals.yml) (Q62).
- A dispatched suite run grants each tool beyond the validator's `READ_ONLY_TOOLS` that a selected
  case declares in `allowed_tools` (`case.yaml` `execution` or `prompt.md` frontmatter, which wins);
  a case that declares none adds nothing. The `allow-tools` input only adds tools, such as a real
  MCP server's; one that leaves out a declared tool other than an `mcp__` one fails the run before
  any agent runs, naming the case and the tool
  ([`suite-grant.mjs`](../../.github/scripts/plugin-eval/suite-grant.mjs)). With `env-scrub` off,
  a derived grant holding Bash fails too: Bash subprocesses could read the Claude credentials, so
  such a run names its tools in `allow-tools`. A label run and a compare run grant only the
  read-only set.

## When a run is required

- Only for a new case; a grader, prompt, fixture or scaffold change to a case; or a cut. Nothing
  else requires one (Q4).
- A skill `description` or `when_to_use` edit, additive included, runs that plugin's triggering
  and no-fire cases (Q7). An additive-only one merges before that run, which follows on the
  default branch as below; a reworded one is a cut and runs before merge (Q11).
- Except a routing-only `description` or `when_to_use` edit, which runs nothing: with its routing
  clauses removed (a `Not for <case>: /plugin:skill`, `Skip when ... /plugin:skill` or
  `prefer /plugin:skill` clause, added, removed or reworded), a skill token's change of form
  (`plugin:skill` to `/plugin:skill`; a token is a skill when it has the slash or its plugin part
  names a plugin in the repository, so `mode:fast` to `mode:slow` still counts, as does swapping
  in another skill), and decided-term swaps (next rule) removed, the old and new text are equal.
  `select` lists the skill under `no-run-exempt:` with that reason (owner, 2026-11-25, Q2212).
- A decided-term swap or a comment-line deletion runs nothing, wherever `select` looks. A hunk is
  not a cut when it only swaps a term for the word [`docs/glossary.md`](../glossary.md) "Rejected
  terms" decided (or that word's last word, so `--lane` becomes `--area` for **focus area**), in
  either number, so that old and new are byte-identical once each swap is replaced, or only deletes
  lines a comment fills in a code, YAML or shell file (`#` for YAML, shell, Python, TOML and
  PowerShell; `//` and `/* */` for JS, TS, JSONC, Go and C#; `#` or `;` opening a line of
  `.editorconfig`, whose comments only start a line; code before or after the comment
  disqualifies the line, and markdown is excluded because an HTML comment can carry instructions a
  model reads; so is a line inside a shell heredoc or multi-line quoted string, PowerShell here-string, YAML block scalar,
  Python, TOML or C# triple-quoted string, or JS, TS or Go backtick string, where a comment-shaped
  line is content). That holds for a skill body, reference or agent hunk, a frontmatter value such
  as `argument-hint` or `metadata.summary`, an eval case's prompt, `case.yaml`, grader, scaffold,
  fixture or sample, and a renamed file whose path and content differ only by such changes. The
  decided terms are read from the glossary at the merge base, so a row the branch adds exempts
  nothing on that branch. A directive comment (`//go:build`, `// +build`, `/// <reference`,
  `// @ts-ignore`, `# shellcheck`, `# type: ignore`, `# noqa`, `# coding:`, `#requires` and the like) is
  never a deletable comment, nor is any comment in a Go file that imports `"C"` (its preamble is C
  code), nor a `/*` opener whose closing `*/` the same hunk keeps, nor a PowerShell `#>` closer. A
  swap in a skill's `name`, or a rename of a skill or agent, renames what people invoke and runs its
  cases. A script file gets no swap exemption, a change with no hunks is never exempt, and a
  plugin-wide file (hooks, `.mcp.json`, `plugin.json`) is always listed. A hunk with any other
  change keeps the rules above (owner, 2026-11-25, Q2212; comment deletions per ADR 0110). A swap
  may also drop a rejected word left after its decided one (`concern lane` to `concern`), and mix
  number across the two sides (owner, 2026-11-25, Q2217). A comment deletion in an eval case's own
  files (anything under `evals/`) still runs that case, since the model running it may read them;
  a swap there stays exempt (owner, 2026-11-25, Q2218). Except a comment the agent under test
  cannot see, whose deletion runs nothing: a comment line in a case's `case.yaml`, and a shell
  comment line outside any heredoc or multi-line quoted string in a script the case's scaffold
  runs but never copies, prints or writes into the workspace (the `scaffold.sh` its
  `context.scaffold_script` names, and the helper scripts that runs). Fixtures, prompts, graders
  (a judge model reads them), samples, and anything a scaffold copies, cats, installs or writes
  into the workspace keep running their case. `select` decides it statically and keeps running
  the case when unsure: a script counts as hidden only when a case's scaffold runs it, no file of
  a case that reaches it names it, any folder holding it (the evals folder and those above
  included), or a glob or unresolved path that could match it in any other form, and it never
  reads its own source; `case.yaml` counts as hidden only when no file of a case that reaches it
  names its case folder, the evals folder or a folder above, and no script under the evals folder
  that names `case.yaml` holds the deleted comment's text or a quoted pattern matching it, as
  `revert-cases.sh` does for `# confirmed-by: pending` (owner, 2026-11-27, narrowing Q2218: "The
  eval dir itself is hidden from the agent",
  `/evals:plugin-eval`'s case-authoring rule, and a
  probe of 150 scaffolds found none of their non-heredoc comments in any workspace file or git
  history). A trailing comment (a `#` comment after code, the code left byte for byte) in a shell file
  or a `case.yaml` counts like a whole comment line under that rule, in `case.yaml` only when the
  file parses the same without it, and a `case.yaml` edit that drops one is never a
  description-only edit. The static check sets aside only these reference forms: a `plugins: [...]` entry naming the suite's own
  plugin, a `(cd <dir> && bash <script>)` run whose `<dir>` is outside the suite, and `$0` inside an `awk`, `sed`, `grep` or `jq` program. A file that pipes into a shell, runs a string or
  sources a stream gets no quote reading, and a case file that `cd`s or `pushd`es into the suite or
  finds its own folder in an unresolved form keeps the script visible (owner, 2026-11-27, "Go with
  recommendations": extend the tooling so more eval comment deletions are proven hidden, sweep
  what it proves, and bring back the rest with an exact case and run count). A
  `plugins/*/skills/*/evals/` file is not in the plugin's eval directory, the only one a run hides
  ([plugin-evals](https://code.claude.com/docs/en/plugin-evals#how-runs-are-isolated)), so the
  agent can read it with the skill and its comments get no hidden exemption. Deleting whole-line
  `#` or `;` comments from an `.editorconfig` anywhere under an `evals/` folder runs nothing,
  whether or not the agent can see the folder; any other `.editorconfig` edit keeps the rules
  above (owner, 2026-11-27, "Go with recommendations" on: "(a) exempt comment-only deletions in
  `.editorconfig` files under eval folders, so deleting them runs nothing; an editor-settings
  comment can't change what the agent does").
- No run for a description-only case edit, an additive skill edit (added instructions can still
  lower adherence to the rest, so `select` lists its cases as affected but not run, Q8), a restated upstream fact swapped
  for a pointer to its source ([skills-and-agents.md](skills-and-agents.md), C3), or a repair that
  re-points a renamed reference that `/evals:validate` proves resolves (C2, Q6).
- A model release triggers nothing. When a decision rests on a new model, the cases that decision
  cites run under the budget below (Q15).
- No smoke set on every change and no scheduled suite (Q12).
- A new skill ships with at least one deterministic triggering case; a new gate or stop rule ships
  with a case that hits it (Q22).

## Which cases run

- The affected cases of the changed skills, in any plugin, and no others (Q8, Q30). For a cut to
  an agent body, the affected cases of each skill that dispatches that agent (Q61).
- `/evals:plugin-eval select <diff-base>` names them, with the agent-run count; its `cases:` line
  is the eval workflows' `cases` input, so one dispatch runs exactly that set (Q5). No known
  mapping drops an affected case. A plugin-wide file (`hooks/`, `.mcp.json`, `plugin.json`,
  settings) starts no run; `select` lists it for the author to judge (Q9).
- Never a whole suite (C1). A suite run always sets `case`, `cases` or `tag`. The label run runs every
  suite a PR touches, so do not add the `eval: run` label until it runs only the affected cases
  (Q42).
- A legacy `evals.json` set is not evidence. A cut whose skill has only one converts it to
  `case.yaml` cases, or adds a deterministic case, in the same PR (Q38, Q61).

## Where and on what

- In CI only, never on a local machine (Q3, Q7).
- A cut, or a grader, prompt, fixture or scaffold change, runs its affected deterministic cases in a
  compare run before merge, whose PASS releases the eval hold (Q7).
- A compare run's arms also carry the plugin's `context/**/*.md` under the markdown rules
  `select-plugins.mjs` applies to `skills/` and `agents/`; `plugin.json` and `probes/` stay refused
  (owner decision).
- A cut whose only covering cases are judged adds a deterministic case for the changed behavior in
  the same PR (Q45).
- Five kinds of PR merge before their run, once `/evals:validate` passes: one that adds or edits
  cases with deterministic graders only and changes no skill text, because compare mode refuses
  arms that do not differ (Q43, Q56); a cut whose changed behavior cannot be checked without a
  judge (Q45); one that adds or edits a script or a case scaffold and cuts no existing skill
  text, since compare mode never runs a script beside a credential (`select-plugins.mjs`; owner
  decision); a skill rename, since compare mode refuses its
  manifest and probe edits and a renamed skill has no comparable base arm (owner decision);
  and one whose compare run cannot start, because the org API key is off or compare mode refuses
  the PR, where the run that follows decides it as "The session that merged the PR" below says (owner decision).
  Any other cut keeps its compare run before merge. One suite run
  on the default branch, scoped to the affected cases, follows at `runs: 5`.
  For a judged case, the dispatching session posts the
  record by hand under [Graders](#graders).
- Only the compare run's own record that it cannot start counts. A run that passes its
  dispatcher, input and head checks and then finds `compare-arms.sh` refusing the PR
  (`compare-refused`) runs no arm and succeeds its `Compare Cannot Start: compare-refused` job.
  One whose arms may not move to the subscription token, and whose `EVALS_CLAUDE_API_KEY` is off
  (`CLAUDE_API_KEYS_DISABLED`), empty or at its credit stop by the same check the arms run, runs no
  arm and succeeds `Compare Cannot Start: compare-key-stopped`, which releases the hold like a
  refusal; the arms of a PR that may use the token run on it instead.
  Compare arms grant only the validator's `READ_ONLY_TOOLS`, so they drop each case with a
  `tool_used` grader that fails when an ungranted tool is never called, and log the case and the
  tool. When every deterministic case in the plugin's whole suite is dropped that way, decided
  from the after arm's git objects whatever the dispatch selected, the run starts no arm and
  succeeds `Compare Cannot Start: compare-tool-not-granted`, which releases the hold like a
  refusal (agent rule; Basis: the
  [pr-verify finding on #19972](https://github.com/melodic-software/claude-code-plugins/pull/19972)
  that a caller-chosen subset must not lift the hold). When only the cases that `cases`, or a
  `case` with no glob, names are all dropped that way, it succeeds
  `Compare Cannot Start: compare-selection-not-granted`, which keeps the hold. pr-merge's release step lifts the eval hold only when, for every plugin whose skill, agent or
  context text the PR changes (or, when it changes none, every plugin it changes), the newest compare run at the current head since the label was last
  added that names that plugin as its target is such a run, read back under the same checks as a
  compare record; a refusal for one plugin never lifts a hold over another plugin's cut. It comments
  `<!-- eval-hold-released head=<sha> cannot-start=<cause> run=<run ids> -->`. A missing
  record alone keeps the hold, and so do a PR file list that does not read in full and, for a
  plugin, an older run at that head since the label that failed its `Compare Verdict` (a LOSS or
  VOID), is still going, or was re-run
  ([`release-eval-hold.mjs`](../../.github/scripts/pr-merge/release-eval-hold.mjs)).
- The session that merged the PR dispatches that run, states its cost first and watches it, then
  comments each case's with and without scores and the run link on the PR. That comment is the
  case's before-score for the next PR only when the PR stays merged; a reverted PR's comment says
  it was reverted, and the before-score stays the one from before it. A FAIL is a loss, and reverts the PR, when it scores at or below its no-plugin baseline arm or
  below the case's before-score by at least the loss floor under [Reading a result](#reading-a-result)
  (0.40 when both sides ran 5 times, 0.67 against a compare record's 3-run before arm). The before-score is the newest score for that case at or before
  the merge's parent: a compare record's before arm, or a suite run whose score the issue or PR it
  governs quotes with its run link, taken with the same graders. A case the PR adds or whose
  graders it changes has no comparable before-score and is judged against the no-plugin arm alone;
  any other case with no before-score counts a FAIL as a loss. A PR that changes only a case's
  graders, samples, fixtures or scaffold, and no other plugin file, cannot make the skill worse.
  When the failing replies and grader explanations show the skill's own behavior is the cause, a
  FAIL at or below the no-plugin arm in such a case is a defect already on main that the case now
  shows: it keeps the PR and is fixed forward with an issue filed (owner decision; Basis:
  [#20228](https://github.com/melodic-software/claude-code-plugins/pull/20228)). When the PR's own
  case change is the cause, such as a grader that rejects correct behavior, the PR is reverted or
  its case fixed, and its score is never a before-score.
  A FAIL at or below the no-plugin arm whose before-score was also at or below its own no-plugin
  arm, and that is not below that before-score by the loss floor, is a defect already on main too,
  unless the PR's own case change is the cause (above): it keeps the PR and is fixed forward with
  an issue filed (owner decision, 2026-12-03, after
  [#20797](https://github.com/melodic-software/claude-code-plugins/pull/20797)). In that test,
  a before-score from a compare record, which has no no-plugin arm, takes the post-merge suite
  run's no-plugin arm as its own when no merged change, this PR's included, touched the case's
  files after the compare run. That arm loads no plugin, but it still carries the model, eval CLI
  and run-to-run drift between the two runs, which the bare at-or-below test does not absorb
  (owner decision, 2026-12-03, on
  [#20870](https://github.com/melodic-software/claude-code-plugins/pull/20870)). Any other FAIL is
  a gain that misses the threshold: it keeps the PR and is fixed forward, with an issue filed,
  since a revert would throw the gain away (owner standing direction; Basis:
  [#19984](https://github.com/melodic-software/claude-code-plugins/pull/19984) kept at +0.67).
  With no live session, the next session that takes up the PR's
  follow-up does (Q57). The merged PRs that owe their run are those whose comments contain the
  text `cannot-start=compare-`; read comment bodies for it, since GitHub search splits the
  marker into words and matches far more.
- An eval-pair record names one head. A push before the hold releases needs a new compare run (Q58).
- Every eval run reads only the `EVALS` role's secrets, `EVALS_CLAUDE_API_KEY` and
  `EVALS_CLAUDE_CODE_OAUTH_TOKEN`, never another role's and never the fallback token. A dispatched
  run spends the API key's credit first and moves to the subscription token when the key stops
  (unassigned, empty, or at its credit stop), with no input to choose. A compare run moves both its
  passes only for a PR whose author is a human on the trusted-actor list; for any other, a listed
  bot included (a bot's PR can start from public issue text), `compare-prepare` passes no token and
  the arms stay on the key. A suite run moves only on the default branch and only with `case`,
  `cases` or `tag` set; `run-eval-subscription` refuses any other. Each keeps the affected cases,
  the per-run ceiling (a list-price estimate, not a plan-usage cap), `--no-publish`, the kill switch
  and the `CLAUDE_EVALS_DISABLED` switch. A limit stop on the token ends the run. When both halves
  are unassigned or used up, the run fails with an `::error::` naming the `EVALS` role; the owner
  reassigns it through the account rotation tool. The label run and the hill climb run on the key
  alone (Q14, Q53, as amended by the owner decision "Eval runs on a subscription token, case
  pruning, and how #18356 lands", 2026-11-23, extended to suite runs and moved to the `EVALS`
  role, key first, by owner decision).

## Budget

- Count cost in agent runs (cases × runs × arms). State the case list, the agent-run count and the
  list-price estimate in the PR before dispatch (Q11). `/evals:plugin-eval` prices a run before it
  spends; prices themselves are the [pricing page](https://platform.claude.com/docs/en/about-claude/pricing)'s.
- One dispatch per affected plugin per head, within the per-run ceiling the workflow's
  `cost-cap-usd` and `max-cost-usd` inputs enforce (Q11).
- Split an affected set that exceeds one run's ceiling into several dispatches by `cases` list; never
  drop affected cases to fit (Q36). Each passing dispatch posts a record that would release the
  eval hold, so a split PR's hold also carries a `reason=eval-split` line. The release step lifts
  it once every compare run at the head has passed and the cases their records name as graded
  cover the affected set `select-cases.py` names, so nobody removes the label by hand
  ([`release-eval-hold.mjs`](../../.github/scripts/pr-merge/release-eval-hold.mjs)).
- Re-run only on a new head that changes affected files (Q11).

## Reading a result

- The loss floor is two runs' worth of a score: 2 divided by the run count, the arm with fewer runs
  setting it when the counts differ, so one unlucky run is never a loss. It gates both the compare
  verdict, on a case's mean score and on each grader's pass rate, and the post-merge revert
  (`lossFloor` in [`compare-verdict.mjs`](../../.github/scripts/plugin-eval/compare-verdict.mjs)).
  State it beside the verdict: "no loss" means no loss as large as that floor (Q37). A compare
  whose smaller arm ran a case fewer than 3 times is VOID: that floor allows no loss at 1 run and only
  a full collapse at 2.
- A grader whose base pass rate is under the loss floor (one that fails in every base run, or
  passes 1 of 3) cannot show a loss. Fix it before its "no loss" counts (Q25).
- In a compare run, a grader that either arm's `results.json` reports as `cannot pass with the
  granted tools` in that case's `advisories` list, which the eval CLI writes, is VOID: the verdict
  leaves it out of the lost-grader check, the mean-score drop and the count of graders that cannot
  show a loss, and lists it by case and grader name, since it scores calls to a tool the arm lacks.
  The same sentence in a grader explanation, a reply or any other text the arm's model writes voids
  nothing, so the head arm cannot silence its own loss. A case whose every grader is VOID makes the
  compare VOID, which decides nothing
  ([`compare-verdict.mjs`](../../.github/scripts/plugin-eval/compare-verdict.mjs)).
- A suite case passes only when its unscored with-arm graders (`arm: with-only`, a Skill call)
  also pass at the threshold: the score leaves them out to keep `Δ` comparable, so a score alone
  can pass a run that skipped the skill's own action (`summarize.mjs`).
- A dispatched suite run's `eval-browser-<run id>-<attempt>` artifact, kept 3 days, holds each
  run's final reply in `<plugin>/last-messages.jsonl` beside `results.json`, left out when the
  leak scan blocks it (`last-messages.mjs`).
- A compare run's arm artifacts, `eval-hill-climb-pass-compare-before-…` and `…-compare-after-…`,
  kept 1 day, hold the same `last-messages.jsonl` beside `results.json`, under the same leak scan.

## Graders

- Deterministic first: write a grader on the tool call wherever the behavior shows as one (Q16).
- A judged grader's verdict counts only after it agrees with the owner's labels on a few dozen
  calibration samples in the case's `samples/`; an agent drafts the samples for the owner to mark
  (Q39, Q50).
- When a judged case is the evidence, the session that dispatched the run posts the eval-pair
  record by hand after reading a VALID, no-loss result (Q16).

## Upkeep

- A PR that renames, moves or removes a skill updates the cases that name it; `/evals:validate`
  fails a dangling reference in CI (Q21, Q32).
- Coverage means a deterministic triggering case per skill, and a fire and a no-fire case per gate
  or stop rule. No percentage target and no case-count cap (Q23, Q24).

## The master switch

- The org variable `CLAUDE_EVALS_DISABLED` stops every eval path; an eval job runs only while it
  reads exactly `false` (Q52).
- It stays `false`: every eval workflow is started deliberately (dispatch or the `eval: run`
  label), none runs on a schedule. `true` is the owner's emergency kill switch; sessions never
  change it (owner decision 2026-11-24, replacing the reset to `true` after a run). Scoping is
  unchanged: run only the cases the change affects (Q52, Q55).
