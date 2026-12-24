# Cross-lane PR hold: notes

- **Record the reason.** The explanation comment carries one line `<!-- pr-hold reason=<reason> -->`,
  a lowercase kebab-case word (`superseded`, `eval`). A hold waiting only on eval evidence of no
  loss ([skills and agents](../../../docs/review/skills-and-agents.md)) uses `reason=eval`, and the session
  that posts the paired result adds a line
  `<!-- eval-pair verdict=no-loss validity=VALID head=<40-hex head SHA> -->` when the run is VALID
  and shows no loss. `pr-run-plugin-evals.yml`'s compare mode posts the same line, with
  `<!-- eval-pair-run id=<run id> -->` beside it, as `github-actions[bot]`. No workflow adds or
  removes the eval hold: the person who added `do-not-merge` removes it when
  [evals](../../../docs/review/evals.md#scope-execution-and-credentials) lets the PR merge.
