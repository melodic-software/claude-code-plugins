# Models: routing

`models` sets the model, effort and turn budget of every model run, so a model change is one edit.
Each profile under `models.profiles` names:

- `model`: an alias (`opus` or `sonnet`), never a full model ID, passed as `--model`.
  `resolve-config` resolves any value outside `haiku`, `sonnet` and `opus` to `opus`, so a
  config that skipped the schema check still never runs `default` or the frontier tier.
- `effort` (optional): `low`, `medium`, `high`, `xhigh` or `max`, passed as `--effort`. Unset
  passes none, so the run takes whatever level the effort resolution order reaches next, the
  model's default when nothing else sets one
  ([model config: adjust effort level](https://code.claude.com/docs/en/model-config#adjust-effort-level),
  as of 2026-11-01; recheck when that section changes the order).
- `subagent-model` (optional, default `inherit`): `opus` or `sonnet`, set as
  `CLAUDE_CODE_SUBAGENT_MODEL` through the run's `settings` env; `inherit` sets nothing, and any
  other value resolves as `model` does. A spawn's own `model` and an agent definition's still win
  ([subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model), as of
  2026-11-01; recheck when that section changes the order or adds an override such as a mod's
  `agent.spawn` hook).
- `max-turns`: the turn budget, passed as `--max-turns`. It counts agentic turns, each one model
  output plus the tool calls it makes, and the final text-only reply takes one more
  ([how the agent loop works](https://code.claude.com/docs/en/agent-sdk/agent-loop), read
  2026-11-21). That is a smaller unit than the [glossary's turn](https://code.claude.com/docs/en/glossary#turn),
  one user message through Claude's whole reply. Recheck when either page or the `--max-turns` row
  of the [CLI reference](https://code.claude.com/docs/en/cli-reference) redefines a turn.
- `escalate-to` (optional): the profile one model rung up. A run resolved at `model-rung` 1
  (resolve-config's `model-rung` input) takes it in place of this one; at most one rung, so the
  target's own `escalate-to` is never followed, and a profile with none refuses `model-rung` 1
  (`no-rung-up`). Only the selected slot climbs, and only fix-ci's retry passes `model-rung` 1.

A role profile names a multi-agent role in place of `model`, and never both: `role`, `workload`
and `effort-role`, plus `max-turns`. It has no `model` or `effort` key, so it can name no model
ID. `resolve-config` reads its model and effort from the role map,
`plugins/multi-agent/reference/defaults.yaml` in the base checkout. The model is `opus` when the
role map gives `inherit`, no alias, or an alias other than `haiku`, `sonnet` or `opus`, and when
the role map is absent or unreadable, so a route never resolves to an empty model, `default`, a
model ID or the frontier tier. `resolve-config` also writes an `applied-by-patch` output, set
only when the selected activity sets `applied-by.patch`.

`models.routes` maps a run to a profile: a skill activity by its name, and a run that is no
activity by its run route: `verify-pr` for the [verifier](../merge/verifier-verdict-trigger-and-spec.md), `merge-risk` for
the [Merge-Risk line](../merge/merge-risk-line-format.md)'s rating, `review-code` and
`review-security` for `pr-review-main.yml`'s code and security reviews (the hosted review callers
run `pr-review-cli.yml`'s default review level), `triage-issue` for intake triage, and
`summarize-reuse` for the read-only pass that describes a lane branch work-resolve-issue reuses
([pr-run-activity.md, Issue mode](../pr-run-activity.md#issue-mode)), and `adjudicate-feedback` for
pr-unblock's read-only judge of a review finding address-feedback disputed
([pr-run-activity.md](../pr-run-activity.md)), on the `review` profile. A run no route names takes `models.default-profile`. The config reader rejects a route or default
naming an undefined profile, and a route that is neither a skill activity nor a run route. A config with no `models` block gives every run the built-in `standard`
profile: model `opus` and 75 turns. `resolve-config` turns the run's profile into its
`claude-args` and `settings-json` outputs, which the runners on claude-code-action pass as
`claude_args` and `settings`, and into `model`, `effort` and `max-turns`, which a run on
`run-claude-cli` ([Funding](funding.md)) passes as those inputs. The values come only from this file on the
base, never from text the run reads.

This repository's profiles, and the route each run takes, are set in
[`pr-pipeline.yaml`](../../pr-pipeline.yaml) (`models.profiles` and `models.routes`).
