# Gating CI on a plugin eval suite

Read when wiring the command into a pipeline, or when a green pipeline is suspected of hiding a
failure.

## Contents

- [The recipe](#the-recipe)
- [Exit codes](#exit-codes)
- [The parser](#the-parser)
- [Keeping a trend honest](#keeping-a-trend-honest)
- [What the job needs](#what-the-job-needs)

## The recipe

```bash
claude plugin eval . \
  --trust-plugin \
  --json results.json \
  --threshold 0.8 \
  --model <full agent model ID> \
  --judge-model <full judge model ID> \
  --no-publish \
  --max-cost-usd 20
```

- `--trust-plugin` is mandatory in practice. Without it a job whose checkout is untrusted is refused
  with exit 1 where there is no terminal, and waits at the prompt where the runner allocates one.
- Pin **both** models so a model rollout is not read as a plugin regression and rubric verdicts stay
  comparable. Pin each by its full model ID, never an alias, per the CI pins row under the
  hub's [Sources](../SKILL.md#sources). The pinned values are the operator's choice and carry their
  own refresh cadence: review them whenever the provider retires or renames a model, and record the swap alongside the
  trend so a step change in scores has a cause.
- To follow new versions, put the family name in the job's setting and fill both flags with
  [`model_id.py`](../scripts/model_id.py) when the job starts: `MODEL=$(python3 model_id.py sonnet)`,
  then `--model "$MODEL"`. It asks the installed Claude Code without a model call, and the flag still
  gets a full ID. Compare scores only when the model and the judge are the same.
- `--threshold 0.8` rather than the default (read it at the Command options pointer under
  **Exit codes**). A threshold that demands a perfect case score makes every stochastic near-miss
  a red build, and exit 1 stops carrying information.
- `--no-publish` keeps the HTML report local. It is a single self-contained file that makes no
  external requests, so attach it to the job.
- `--max-cost-usd` is the ceiling the job cannot exceed. Prefer it over tight per-run limits.
- `claude plugin eval init` needs a terminal; in CI use `init --bare <name>` for a blank template.

## Exit codes

The gate never reads pass or fail from the exit code alone. One non-zero code covers several
unrelated causes, and a partial run still writes its JSON, so the parser below decides from the
document. A typo in `--case` is one of the causes that shares a code with a real failure.

- **Pointer**: when mapping an exit code to a cause, or relying on a flag default, fetch
  [Run evals in CI](https://code.claude.com/docs/en/plugin-evals#run-evals-in-ci) and
  [Command options](https://code.claude.com/docs/en/plugin-evals#command-options) live.
- **As of**: 2026-10-11
- **Recheck trigger**: a release note touches `plugin eval`, `claude plugin eval --help` no longer
  matches those sections, or a code's causes change. Then re-derive the parser's order.

The untrusted-directory refusal under `--trust-plugin` and the cost-ceiling behavior were also
reproduced locally on 2026-09-12; the recipe's bullets above rest on that run.

## The parser

Because exit 1 is overloaded and exit 2 still writes a document, the gate reads the JSON. Order
matters: `partial` first, then run health, and only then any score.

```bash
jq -e '
  if .partial then
    "PARTIAL: \(.partialReason)" | halt_error(2)
  else . end
  | [ .cases[]
      | select( any(.arms[][]; .skippedPaidGraders or (.error != null)) )
      | .name ] as $tainted
  | if ($tainted | length) > 0 then
      "NOT COMPARABLE: \($tainted | join(", "))" | halt_error(2)
    else . end
  | [ .cases[] | select(has("aggregates") and (.aggregates | has("delta") | not)) | .name ] as $nodelta
  | if ($nodelta | length) > 0 then
      "NO DELTA: \($nodelta | join(", "))" | halt_error(2)
    else . end
  | .aggregates.meanDelta
' results.json
```

This parser is the two-arm comparability gate, layered on top of the CLI's own threshold check,
which sets the exit code; the parser adds what the exit code cannot carry. A one-arm lane
(`--ablation none`) gates on `aggregates.casesPassed == aggregates.casesTotal` and drops the last
clause.

Three rules the parser encodes, each of which a naive reader gets wrong:

- A case with no `delta` is unscored, never a zero: the parser stops on it rather than let `jq`'s
  `//` operator turn the absence into a passing zero.
- A run with `skippedPaidGraders: true` is unscored, never a low score.
- A run with a non-null `error` is one this parser treats as unscored, never a zero and never a
  regression.

The record behind those three rules:

- **Pointer**: when deciding what an absent `delta`, `skippedPaidGraders` or a non-null `error`
  means, fetch [JSON result](https://code.claude.com/docs/en/plugin-evals#json-result) live.

## Keeping a trend honest

- Exclude every `partial: true` document and every run carrying `skippedPaidGraders` or a non-null
  `error`.
- Hold the ablation mode fixed across the runs of one trend, and never put two-arm and
  `--ablation none` points on one line. For what each mode runs, see the `--ablation` row of
  [Command options](https://code.claude.com/docs/en/plugin-evals#command-options).
- Record `claudeVersion` and `suite` (`ablation`, `threshold`, `concurrency`, `caseFilter`) with
  each point, so a step change has somewhere to be attributed.
- Commit `mocks/.replay/` so agent mocks replay without a model call. It is the one lever that makes
  MCP-touching cases deterministic.

## What the job needs

- A Claude Code install at or above the version floor, and credentials in the environment.
- A sandbox backend on the runner if any case grants a tool that runs sandboxed; which grants do,
  and what a Linux runner installs for the backend, is the Grant tools record in
  [case-authoring.md, Frontmatter bounds](case-authoring.md#frontmatter-bounds) (it has no heading
  of its own). Without one, each granting run is refused rather than run unconfined.
- Budget awareness: the command has no free mode, so an every-commit lane should use deterministic
  graders only, and the expensive judge lane should run on a schedule or on demand.
- A fallback plan for the server-side switch. The command can answer
  `plugin eval is currently unavailable` while Anthropic has it switched off, which can change at
  any time and may depend on the account or context; nothing on the runner fixes it, so a required check built
  on this command can block merges for reasons no one in the repository controls.

  - **Pointer**: for what the message means, see
    <https://code.claude.com/docs/en/plugin-evals#troubleshooting>, the "plugin eval is currently unavailable" entry.
  - **As of**: 2026-10-02
  - **Recheck trigger**: that troubleshooting entry changes or is removed.
