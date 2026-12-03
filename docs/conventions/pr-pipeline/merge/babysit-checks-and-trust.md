# The local babysit lane: checks and trust

- `.github/scripts/pr-merge/merge-holds.mjs`, `scripts/sync-hold-floor.py`, which writes the
    floor's copies, and the pr-merge scripts that apply and enforce the holds:

- `enable-auto-merge.mjs`, `superseded.mjs`, `clear-escalations.mjs`, `verifier.mjs`,

- `gate-check.mjs` and `head-ref-map.mjs`.
  - `gate`, a person merges it: the rest of the merge gate's own code, which is the rate guard
    (`.github/actions/log-api-budget/rate-guard.mjs`) with its rate-limit defaults
    (`.github/actions/log-api-budget/rate-limits.json`) and every other script of

- `.github/scripts/pr-merge/`. And the review's own surface (owner direction 2026-10-28): the
    review callers and `pr-review-main.yml` with `.github/scripts/pr-review-main/**`, which run the
    review itself and set the counts the gate reads, and each workflow that holds a credential
    beyond its job's `GITHUB_TOKEN`: a secret other than `GITHUB_TOKEN`, a lane token
    (`request-lane-token`), or an OIDC token (`id-token: write`), `pr-merge.yml` and
    each `pr-unblock-<activity>.yml` among them (owner decision Q11 (A), 2026-10-28: a job token dies with its job
    and cannot push to main past branch protection, while an App key or PAT outlives the run). So
    is ci-status, `pr-require-checks.yml`, which posts the required status and runs the hold step,
    named by file, and each workflow whose job token has `actions: write` (or `write-all`), which
    can dispatch those credentialed workflows, `intake-reenter.yml` and

- `pr-dispatch-feedback.yml` among them: a logic edit inside scopes it already holds trips no
    patch hold, so a model verdict alone never clears it. The gated workflows are listed in the

- `hold-floor GATE_WORKFLOWS` block of `docs/conventions/pr-pipeline.yaml`.

- `scripts/sync-hold-floor.py` derives these rows from the workflow files with

- `diff_risk.gated_workflow`, so a workflow that gains a secret or `actions: write` joins the
    gate, and `--check` fails on a stale table. A workflow whose job token writes other scopes
    only is off the gate: the main-run review binds it, and a gained write scope, trigger, secret
    or model leg holds by its patch. Also what changes
    what agents may do unattended or what later reviews judge against: `**/.claude/**` and

- `**/.claude-lane/**` whole (settings, hooks and the scripts settings registers, skills, agents,
    commands, rules, output styles and memory, under owner decision Q11, which supersedes the
    2026-10-22 direction for rules), `docs/conventions/source-control.yaml` (the babysit loop's
    team layer, trusted bot logins included),

- `docs/conventions/instruction-exception-register/**` and

- `docs/conventions/untrusted-content/**` (the security review's criteria), `**/.mcp.json`, `**/CLAUDE.md`, `**/CLAUDE.local.md`,

- `**/AGENTS.md`, `REVIEW.md` and `docs/standards/**`. On a pull
    request a person on the trusted-actor list opened, a `gate` path only that person's own
    commits touched clears as an `enforcement` path does (owner direction 2026-10-27: such pull
    requests merge without a person's review), on a head pr-verify passed
    (`babysit_merge_policy.author_reviewed_paths`, `diff_risk.Floor.author_review`). A lanes App
    or other bot pull request, a lane's fix commit on a gate path, commits that do not read, and
    a path a `trust` glob or a configured denied path also matches keep the person's hold, so a
    lane changing its own powers is still merged by a person. The review's own surface above
    never takes this lift (`diff_risk._NO_AUTHOR_LIFT` and every workflow row), so it always
    waits for a person. The token-scope files and the lift
    and hold-table code and the scripts that apply the holds are `trust`, never `gate`, so they
    never take this lift: agents commit as the trusted owner, so a pull request that widens a lane
    token's scope, widens the lift, drops a floor row or weakens a hold waits for a person.
  - `enforcement`, a clean security review clears it: every other module the floored scripts
    import (`.github/scripts/pr-unblock/address-feedback.mjs`, `gate-source.mjs` and

- `thread-scope.mjs`, `escalation-routes.mjs` and the routing table `escalation-routes.json` it
    reads, `.github/scripts/work-resolve-issue/report-outcome.mjs` and `limits.mjs`,

- `.github/scripts/lib/retry-fetch.mjs` and `lane-hold-marker.mjs`, and the stop routes

- `report-outcome.mjs` loads, `stop-routes.mjs` and `stop-routes.json`, and `fix-ci-context.mjs`
    with the `.github/scripts/maintenance-reconcile-lost-runs/infra-failure.mjs` it loads), the scripts that act on a pr-unblock
    stop's route (`report-escalation.sh`, which labels a held reason, `adjudicate-feedback.mjs` and

- `publish-feedback.mjs`, which decide and resolve threads, and
