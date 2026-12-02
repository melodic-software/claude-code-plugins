# Keep the security review lane that runs no pull request code

- Status: accepted
- Date: 2026-11-30
- Related: [`security-reviewer.md`](../../plugins/review/agents/security-reviewer.md);
  [`pr-review-security-hosted.yml`](../../.github/workflows/pr-review-security-hosted.yml)

## Context

Anthropic's official `claude-security` plugin ships a GitHub Action that scans pull requests in CI.
It overlaps our `claude-security-review` lane, which `/review:security-review` runs on every ready
pull request. The owner rated the overlap during a review of native and Anthropic-published surfaces
against this repository's skills.

What separates the two is the trust boundary, not review depth. Our lane reads the diff and runs
none of the reviewed code (`security-reviewer.md`, "Run none of the reviewed code"). The plugin's
own CI guide, read in `claude-security` 0.13.1, says text in a pull request can steer its scan and
the scan can run the pull request's code, that a review on a public repository can disclose a live
vulnerability, and that it authenticates against a separately billed API workspace. Several of our
repositories are public, and the owner authorizes no charges beyond the subscription.

## Decision

Keep the `claude-security-review` lane as this repository's CI security review. Do not run the
`claude-security` GitHub Action. Sessions may still use the `claude-security` plugin locally, where
it is installed, for a whole-repository scan or to triage another scanner's findings; skills point to
it there as an optional plugin.

## Alternatives considered

- **Adopt the Action alongside or instead of our lane.** Gains its panel of verifier agents in CI.
  Rejected: it lets pull request code run in CI, can publish live vulnerability details on a public
  repository, and adds a billing path.
- **Adopt the Action on private repositories only, with workload identity federation.** Removes the
  stored secret and the disclosure risk. Rejected for now: it still bills an API workspace, which
  the owner has not authorized.

## Consequences

- No change to CI, secrets or billing.
- Our lane does not gain the plugin's verifier panel, SARIF output or patch files; a reviewer who
  wants them runs the plugin locally.
- Re-rule this record when the owner authorizes API workspace billing, or when the Action stops
  running pull request code.
