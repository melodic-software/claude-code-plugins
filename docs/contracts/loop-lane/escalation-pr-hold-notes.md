# Cross-lane PR hold: notes

- **Record the reason.** The explanation comment carries one line `<!-- pr-hold reason=<reason> -->`,
  a lowercase kebab-case word (`superseded`, `eval`). A hold waiting only on eval evidence of no
  loss ([skills and agents](../../review/skills-and-agents.md)) uses `reason=eval`, and the session
  that posts the paired result adds a line
  `<!-- eval-pair verdict=no-loss validity=VALID head=<40-hex head SHA> -->` when the run is VALID
  and shows no loss. `pr-run-plugin-evals.yml`'s compare mode posts the same line, with
  `<!-- eval-pair-run id=<run id> -->` beside it, as `github-actions[bot]`. work-resolve-issue opens a lane PR whose issue carries `eval-gated` with
  `do-not-merge` and a `reason=eval` comment in the same step; a lane PR it holds for a person gets
  a `reason=person` line too, eval-gated or not, so no eval evidence releases it. The same pr-merge step that releases
  the hold also adds it, label first, to any open PR that closes an `eval-gated` issue, whoever
  opened it, unless the PR already carries `do-not-merge`, was held for eval before, or its newest
  record names its head. pr-merge's scheduled run or sweep dispatch (one with no `pr` input) then
  removes `do-not-merge`, after a comment naming the record and the head, when that record is the
  newest since the label went on and names the current head, the record is by a listed human or
  is a compare record whose cited run reads back as a successful dispatch of that workflow on the
  default branch with this PR and this head in its run name and its Compare Record job run to
  success (the author alone counts for nothing),
  the reason line by a listed human or the lanes App, both on a
  line of their own outside a quote or fence, no other reason stands, and the label is the eval
  hold's own: the newest label event and an eval reason line are by the same listed human or by the
  lanes App, the line posted within 10 minutes after the label. A label anyone else added stays
  ([`release-eval-hold.mjs`](../../../.github/scripts/pr-merge/release-eval-hold.mjs)). With no
  record at the head, the same step also removes it when, for every plugin whose skill, agent or
  context text the PR changes (or, when it changes none, every plugin it changes), the newest compare run naming this PR, its head and that plugin as
  its target reads back the same way but ran its `Compare Cannot Start: <cause>` job to success
  instead, the run's own record that compare mode refused the PR (`compare-refused`) or that every
  deterministic case in the plugin's whole suite needs a tool compare mode does not grant
  (`compare-tool-not-granted`), or that the evals key is off, empty or at its credit stop for arms
  that may not move to the subscription token (`compare-key-stopped`; a run whose selected cases
  alone need an ungranted tool records
  `compare-selection-not-granted`, which releases nothing);
  its comment carries `<!-- eval-hold-released head=<sha> cannot-start=<cause> run=<run ids> -->`,
  and the PR merges first and owes the default-branch run in
  [evals.md](../../review/evals.md#where-and-on-what). A missing record alone releases nothing.
