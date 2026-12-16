# plugin-eval: calibrating a judge

Trust an `llm` grader's scores only after its judge agrees with labeled answers on at least 90% of
runs (SKILL.md "Calibrating a judge"); a pass says nothing about another model. Before the first full run,
calibrate every LLM-judge grader the harness can reproduce (one with labeled samples, judging text);
the default judge is uncalibrated until it passes. Report any other judge grader as uncalibrated,
never trusted silently. Labels are the must-pass and must-fail answers in the case's
`samples/<grader>.json`, set by three agents independently with the user settling every disagreement:

```bash
python3 "<plugin-root>/skills/plugin-eval/scripts/calibrate-judge.py" build --suite <eval-dir> --out <empty dir outside the repo>
claude plugin eval <out> --trust-plugin --ablation none --threshold 0 --runs 3 --judge-model <the suite's judge model> --keep-temp --no-publish --json <out>/results.json
python3 "<plugin-root>/skills/plugin-eval/scripts/calibrate-judge.py" score --manifest <out>/manifest.json <out>/results.json
```

`--threshold 0` keeps the CLI's exit code about errors, since must-fail cases are meant to score 0. On Linux and WSL2 the calibration run gets its own run directory and `env TMPDIR` prefix as in SKILL.md Run step 3, and closes as in SKILL.md Run step 5.

`score` prints a `FAIL grader` line for each grader under 90% and exits 1; fix that rubric, or move
the whole suite to a stronger judge, and calibrate again before reading its scores. Its false
positives and negatives name the samples to read first. A sample with no reproduced run is listed
`untested`, counts toward no agreement, and shows in the verdict line; raise `--runs` or tighten
the prompt before reading the grader's score. What `build` writes and skips, and which runs
`score` leaves out: [case-authoring.md, Calibration samples](case-authoring.md#calibration-samples).

## Recalibrating after a judge model promotion

When `standards/components/model-routing/catalog.json` promotes a new judge model, re-check inter-rater agreement offline over existing labeled holdout pairs (`$0` API spend, no live eval run required) before trusting the promoted judge:

```bash
bash "<plugin-root>/skills/plugin-eval/scripts/judge-promotion-hook.sh" \
  --before-catalog <before/catalog.json> \
  --after-catalog <after/catalog.json> \
  --holdout <holdout-pairs.json> \
  --rubric <rubric.md> \
  --json
```

`recalibrate-judge.py` computes observed agreement (`>= 0.90`), Cohen's kappa (`>= 0.60`, failing closed as `NA` on single-class marginals unless `--allow-single-class`), sensitivity (`>= 0.85`), specificity (`>= 0.85`), Wilson 95% confidence intervals, and `{modelSnapshot, rubricHash}` drift metadata. By default catalog diffs scope to `workload=judge` profiles (pass `--work-type`, `--capability-tier`, `--workload`, or `--all-workloads` to target another slice). Pass `--baseline-holdout` to record per-metric deltas against the prior judge, or `--detect-only` to check catalog promotion status without gating on holdout pairs.
