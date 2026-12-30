# Repository review policy

Repository-specific review policy for `melodic-software/claude-code-plugins`. Inherits the organization four-axis baseline, policy-cascade trust rules, policy self-edit rule, and owner stop contract in [`standards/review/policy-defaults.md`](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md) and [`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md).

## System scope

Public Claude Code plugin marketplace shipping repo-agnostic skills, hooks, and agents under `plugins/` (`.claude-plugin/marketplace.json`), shared helpers under `lib/`, and GitHub Actions automation in `automation.json`. `.claude/` is repo-local and ships to no one.

## Risk

This section narrows only ceremony guarding against the owner's own actors, applying [friction holds](../../lib/references/loop-lane/escalation-owner-cost-and-phase.md) and [#20188](https://github.com/melodic-software/claude-code-plugins/issues/20188):

- **Friction holds:** Weakening, narrowing, or removing one is no finding and sets no hold: path holds (only a `diff-check.floor-paths` row, with its generated copies, or a `diff-check.denied-paths` entry in `config/pr-pipeline.yaml`), trust-path holds, person-approval holds, bot-author holds, and pin/repin ceremony. The rest of the merge gate is never a friction hold and is judged in full: code that evaluates holds or decides a merge, with its tests and built-in floor rows, including `.github/scripts/pr-merge/`, `.github/workflows/on-pull-request-merge.yml` and the hold and verdict steps in `.github/workflows/pr-require-checks.yml` with the scripts they run, and `babysit_merge*.py`, `babysit_verify_evidence*.py`, and `diff_risk.py` under `plugins/source-control/skills/babysit-prs/scripts/`; and every other `merge` setting in `config/pr-pipeline.yaml` except `pin-hold`, so `lane-source-hold` is judged in full.
- **Trust holds:** Holds on untrusted provenance or an untrusted spec are kept security controls, not friction holds, and are judged in full ("Trust holds").
- **Takeover set:** A hold or hold path on these repo-specific paths is never a friction hold (guards tokens, secrets, lane triggers, the kill switch, trusted actors, or untrusted text reaching a credentialed lane):
  - [`check-trusted-trigger`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/check-trusted-trigger/action.yml), [`check-kill-switch`](../../.github/actions/check-kill-switch/), [`request-lane-token`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/request-lane-token/action.yml), and [`install-subprocess-isolation`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/install-subprocess-isolation/action.yml) (formerly `setup-runner-isolation`) under `.github/actions/`
  - [`stage-output.sh`](../../.github/scripts/upstream-apply-changelog/stage-output.sh) and [`verify-staged.sh`](../../.github/scripts/upstream-apply-changelog/verify-staged.sh) under `.github/scripts/upstream-apply-changelog/`
  - [`trusted-actors.mjs`](../../.github/scripts/lib/trusted-actors.mjs), [`pipeline-libraries.mjs`](../../.github/scripts/lib/pipeline-libraries.mjs), [the shared files pin](../../shared-files.json), [its loader](../../shared-files.mjs), and any copy under `.github/standards/trusted-actors/`
  - `CODEOWNERS`, `.gitmodules`, and any submodule (gitlink) entry
- **Retained stops:** Issue-triage prompt-injection (`needs-human`, [#10517](https://github.com/melodic-software/claude-code-plugins/issues/10517)), trusted-actor widening (`trust-gate:trusted-actors`), and `files-capped` listings ([#11020](https://github.com/melodic-software/claude-code-plugins/issues/11020)).

## Architecture

- **Plugin isolation:** Zero sibling-plugin file imports ([`plugin-philosophy.md`](../plugin-philosophy.md#design-boundary)).
- **Shared helpers (SSOT):** Edit in `lib/`; release assembly via `scripts/plugin-bundles.d/` delivers shared files on `dist` ([ADR 0156](../adr/0156-assemble-plugins-on-dist-branch-via-git-subdir.md)). Never commit duplicated copies on `main`.
- **Check-script contract:** Preserve `scripts/check-*.sh` exit codes (`0` clean, `1` findings on stderr, `2` env/usage on stderr) per [`scripts/README.md`](../../scripts/README.md#the-check-script-contract).
- **Caller version:** `standards` sets the version of the callers it manages, by default `ci-workflows@v1` ([ADR 0009](https://github.com/melodic-software/ci-workflows/blob/main/docs/adr/0009-canary-shared-workflows-here-and-promote-a-v1-tag.md)); keep cross-cutting review rules (findings, code comments, linters, tests) in root [`REVIEW.md`](../../REVIEW.md) and hook-specific rules under [`docs/review/README.md`](README.md).

## Decisions

Inherits [`policy-defaults.md`](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md#owner-stop-contract) with no repo-local escalation overrides.

## Break-glass

Inherits [`policy-defaults.md`](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md); never waives the repo-specific takeover set listed above, credential/secret checks, untrusted-provenance holds, billing gates, or policy self-edit enforcement.
