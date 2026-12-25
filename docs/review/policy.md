# Repository review policy

Repository-level review policy for `melodic-software/claude-code-plugins`, layered over [`standards/review/policy-defaults.md`](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md) and [`REVIEW.md`](https://github.com/melodic-software/standards/blob/main/REVIEW.md). Review and merge-risk lanes read this file strictly from the trusted default branch (`BASE_SHA`), never from an untrusted PR head.

## System scope

Public Claude Code plugin marketplace shipping repo-agnostic skills, hooks, and agents under `plugins/` (`.claude-plugin/marketplace.json`), shared helpers under `lib/`, and GitHub Actions automation in `automation.json`. `.claude/` is repo-local and ships to no one. Designated `@main` canary consumer of `melodic-software/ci-workflows`.

## Risk

A token or secret that could leak, an account that could be compromised, and anything that can bill the owner (public repo: paid/larger runners, storage/retention past free quota, metered billing) stay full-severity findings in every lane; nothing here narrows them. This section narrows only ceremony guarding against the owner's own actors, applying standing direction sections 3 and 10 in [When work stops for the owner](../../lib/references/loop-lane/README.md#when-work-stops-for-the-owner) and [#20188](https://github.com/melodic-software/claude-code-plugins/issues/20188):

- **Friction holds:** Weakening, narrowing, or removing one is no finding and sets no hold: path holds (only a `diff-check.floor-paths` row, with its generated copies, or a `diff-check.denied-paths` entry in `docs/conventions/pr-pipeline.yaml`), trust-path holds, person-approval holds, bot-author holds, and pin/repin ceremony (section 10). The rest of the merge gate is never a friction hold and is judged in full: code that evaluates holds or decides a merge, with its tests and built-in floor rows, including `.github/scripts/pr-merge/`, `.github/workflows/on-pull-request-merge.yml` and the hold and verdict steps in `.github/workflows/pr-require-checks.yml` with the scripts they run, and `babysit_merge*.py`, `babysit_verify_evidence*.py`, and `diff_risk.py` under `plugins/source-control/skills/babysit-prs/scripts/`; and every other `merge` setting in `docs/conventions/pr-pipeline.yaml` except `pin-hold`, so `lane-source-hold` is judged in full.
- **Trust holds:** Holds on untrusted provenance or an untrusted spec are kept security controls, not friction holds, and are judged in full ("Trust holds").
- **Takeover set:** A hold or hold path on these paths is never a friction hold (guards tokens, secrets, lane triggers, the kill switch, trusted actors, or untrusted text reaching a credentialed lane):
  - [`check-trusted-trigger`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/check-trusted-trigger/action.yml), [`check-kill-switch`](../../.github/actions/check-kill-switch/), [`request-lane-token`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/request-lane-token/action.yml), and [`install-subprocess-isolation`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/install-subprocess-isolation/action.yml) (formerly `setup-runner-isolation`) under `.github/actions/`
  - [`stage-output.sh`](../../.github/scripts/upstream-apply-changelog/stage-output.sh) and [`verify-staged.sh`](../../.github/scripts/upstream-apply-changelog/verify-staged.sh) under `.github/scripts/upstream-apply-changelog/`
  - [`trusted-actors.mjs`](../../.github/scripts/lib/trusted-actors.mjs) and any copy under `.github/standards/trusted-actors/`
  - `CODEOWNERS`, `.gitmodules`, and any submodule (gitlink) entry
- **Retained stops:** Issue-triage prompt-injection (`needs-human`, [#10517](https://github.com/melodic-software/claude-code-plugins/issues/10517)), trusted-actor widening (`trust-gate:trusted-actors`), and `files-capped` listings ([#11020](https://github.com/melodic-software/claude-code-plugins/issues/11020)).
- **Policy self-edits:** Any PR modifying `docs/review/**`, `**/REVIEW-POLICY.md`, `REVIEW.md`, or `CODEOWNERS` sets `policySelfEdit: true`. The [organization defaults](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md) say who merges it.

## Architecture

- **Plugin isolation:** Zero sibling-plugin file imports ([`plugin-philosophy.md`](../plugin-philosophy.md#design-boundary)).
- **Shared helpers (SSOT):** Edit in `lib/` and propagate via `scripts/sync-shared-copies.sh`; never edit a synced copy directly.
- **Check-script contract:** Preserve `scripts/check-*.sh` exit codes (`0` clean, `1` findings on stderr, `2` env/usage on stderr) per [`scripts/README.md`](../../scripts/README.md#the-check-script-contract).
- **Canary boundary:** Keep `standards`-managed callers on `ci-workflows@main`; keep concern-specific review rules split across [`docs/review/README.md`](README.md).

## Decisions

Escalate (`needs-human` / `needs-owner-decision`) only for the three standing stops in [`policy-defaults.md`](https://github.com/melodic-software/standards/blob/main/standards/review/policy-defaults.md#owner-stop-contract): (1) intent/vision changes or is unanswered, (2) midstream finding alters intent/vision or primary design, or (3) real HIGH/CRITICAL security or billing risk. Settle local means from evidence.

## Break-glass

Scoped relaxation of non-security ceremony applies only to verified active incidents labeled `break-glass` (red-`main` recovery/revert PRs and urgent security-patch fixes) verified against trusted default-branch rules. Never waives takeover-set protections, credential/secret checks, untrusted-provenance holds, billing gates, or policy self-edit enforcement.
