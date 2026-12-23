---
description: "Capture a prior baseline or compare an improvement delta ('cannot quantify' without one) for performance (time, memory, allocations, throughput, latency) or metrics (complexity, coverage, coupling). Use when 'is it faster', 'before/after', 'did complexity go down'. Not for intent: /verification:confirm; or noisy-host timing: /performance:snapshot."
user-invocable: true
argument-hint: "[performance|metrics] [baseline|compare]"
disable-model-invocation: false
metadata:
  workflow-stage: verify
  summary: Verify an improvement claim against a pre-change baseline
---

# Measure

**Arguments.** `[performance|metrics] [baseline|compare]`. e.g., `/verification:measure performance`, `/verification:measure metrics baseline`

## Purpose

Verify a measurable-improvement claim (before -> after delta) against a baseline captured **before** the change. Distinct from `/verification:confirm` (which confirms intent/outcome: for plan-vs-implementation or "did we build everything" questions, do not invoke it; reply naming `/verification:confirm` for intent confirmation and reserving this skill for performance or metrics improvement deltas against a baseline) and review gates (absolute design quality).

**Core rule:** never claim improvement without a pre-change baseline, and never fabricate numbers or capture a post-change "baseline". When no baseline exists, report plainly: `"Baseline not captured. Current measurement: X. Cannot quantify improvement."`

## Two-phase model

| Phase | When | Action |
|---|---|---|
| `baseline` | Before the change (planning time) | Capture pre-change measurements -> store in `<memory_dir>/<slug>/baselines/` (default `.work/`, never committed; [`${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`](${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md)) + record values & target in `PLAN.md` (never cite machine-local baseline path in plan) |
| `compare` (default) | After the change | Re-measure under identical conditions -> compare against stored baseline -> surface comparison table in `/verification:confirm` report, plan, and PR body; surface `DEGRADED`/`NOT CONFIRMED` immediately to fix or withdraw claim |

Behavior baselines (pre-rewrite outputs for `/verification:confirm refactor` differential evidence) use the same `baselines/` storage and pre-change rule. Use the project's existing measurement harness; do not add one speculatively.

## Mode dispatch

Parse family first, then phase (`baseline` | `compare`, default `compare`). If no family argument, infer from claim (runtime resources -> `performance`; code shape -> `metrics`); ask if ambiguous ("more efficient").

| Signal | Family | Read |
|---|---|---|
| `performance`, "is it faster", wall time, memory, allocations, throughput, latency | **performance** | [context/performance.md](context/performance.md) |
| `metrics`, "is it simpler/cleaner", complexity, coverage, CRAP, coupling, duplication | **metrics** | [context/metrics.md](context/metrics.md) |

## Prerequisite. Green mechanical state (both phases)

Confirm mechanical checks are green before measuring (reuse current-conversation `/toolchain:check` (if enabled) or `/verification:confirm` Stage 1 if nothing changed, else invoke `/toolchain:check` (if enabled) or project build/test).

## Record the verdict for the head it judged

After a final `compare` verdict on a clean working tree (skip and state why if dirty; `baseline` records nothing; advisory, report non-zero exit):

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/confirm-verdict.sh" record --of measure --head <sha> --verdict '<verdict>' --claim '<claim>'
```

- `<sha>`: full `git rev-parse HEAD` (standalone call).
- `<verdict>`: `CANNOT QUANTIFY` whenever no pre-change baseline existed (replacing `NOT CONFIRMED`/`INCONCLUSIVE`); otherwise the family's verdict word.
- `<claim>`: one-line improvement claim judged.

## Next

- Confirm outcome (carries comparison table as evidence): `/verification:confirm`.
- Drifting host requiring qualified interleaved runs: `/performance:snapshot`.

## Gotchas

- **Same conditions & noise floor first:** condition drift invalidates deltas; if expected gain sits inside run-to-run variance, surface that before optimizing ([context/performance.md](context/performance.md)).
- **Drifting host:** if host wall-clock spread makes duration comparisons meaningless (bimodal no-op spawn, non-interleavable arms, no drift-immune counter), route to `/performance:snapshot` (if enabled).
