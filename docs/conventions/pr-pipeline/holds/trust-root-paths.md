# Trust-root paths

A lane's token grant and the rules it is judged by come from these default-branch paths, so a
change to any of them is a change to every lane's powers:

- `docs/conventions/pr-pipeline.yaml` and `docs/conventions/pr-pipeline/**` (config and schema);
- `.github/actions/**`, which holds `resolve-config/effect-grants.json`,
  `resolve-config/lane-rules.json`, `resolve-config/activity-rules.json`,
  `resolve-config/patch-rules.json` and every action a lane job runs from its base checkout;
- `.github/standards/**`, which holds the trusted-actor list;
- `.github/workflows/**`;
- `.github/CODEOWNERS`.

Code-owner review is off on the default branch by owner decision: the `trust-root` and `base`
rulesets require no code-owner review and no approvals
([github-iac ADR 0007](https://github.com/melodic-software/github-iac/blob/main/docs/adr/0007-no-required-approving-reviews.md),
amendment 2026-10-09; only azure-iac, which holds the broker, keeps it). `.github/CODEOWNERS`
still lists the trust-root paths, owned or not, and only requests review. The controls on a
trust-root change are:

- base-SHA config: every lane reads its config, grants, actions and trusted-actor list from the
  default branch, so a PR's own edit to them never governs its own run;
- the trusted-actor filter: the trigger gate and the broker refuse an untrusted actor, PR author
  or re-runner, and the lanes bot never starts a write run;
- the broker's workflow-path rule: it mints only for a lane caller listed in the default-branch
  config, calling a `pr-run-activity-write.yml` byte-equal to the tip, and the App token never
  holds `workflows`, so no lane can push `.github/workflows/`. The one exception is a lane's
  post-run report job, which may still mint after a signed GitHub-made commit changed a lane
  workflow on main during the run
  ([azure-iac#39](https://github.com/melodic-software/azure-iac/pull/39)). After main changes a lane
  workflow, `gh run rerun` on an older lane run fails: a rerun replays that run's workflow file and
  the broker denies it as `workflow-modified`. Start a fresh event instead (`gh pr update-branch`, a
  new dispatch or a push); the denial is intended, since lane workflows always come from main;
- the merge queue and the required `ci-status` check, which no lane can write;
- required review-thread resolution;
- the kill switch;
- broker scoping: one mint per job, this repository only, the effect's grant, at most an hour,
  revoked when the job ends;
- the lane session: `--setting-sources user`, an explicit `--permission-mode dontAsk`, and never
  `bypassPermissions`.

A write lane can change and commit any file in the repository its token reaches, trust-root and
instruction paths included; no tool rule limits which files it touches. The PR is the review step:
the review lanes, `ci-status`, review-thread resolution and the merge gate see every lane commit
before it reaches the default branch. Residuals, accepted by the owner:

- a trust-root change merges with no human approval; what stands between it and the default
  branch is the list above and whoever merges it;
- the model can read its token (`GH_TOKEN`, `GITHUB_TOKEN`, `.git/config`) until the job revokes
  it;
- a skill's `Bash` grant can be wider than its job: a skill that allows `Bash(git:*)` with no
  subcommand bound (`ai-slop:audit` does; `fix-docs` now runs it on the read runner, with no write
  token), in a write lane, where claude-code-action puts the token in the origin URL. A run,
  including one steered by untrusted text it reads, can then push to any branch
  no ruleset protects (the token is scoped to the repository, not the PR branch; rulesets cover
  the default branch and `release/plugins`), run any shell command through `git -c
  core.hooksPath=<dir>` or `git -c alias.<name>='!<command>'`, and push unsigned commits that skip
  the signed-commit tool and the lane-branch freshness check. Unsigned commits on the PR branch
  fail the check run's signed-commit step; a push to another branch is not checked;
- a lane commit can change instruction files (`CLAUDE.md`, `AGENTS.md`, `.claude/`, skills) that
  the PR author's local session loads once it checks out the branch.

The managed-files guard step in the required `check-plugins` job fails any hand edit or
deletion of a file the standards sync manages. The hosted review callers (`pr-review-hosted.yml`,
`pr-review-security-hosted.yml`) are locally owned, so `/.github/workflows/**` owns them.
`pr-merge` refuses a PR that touches a path `merge.diff-check.denied-paths` lists and leaves it
for a human. This repository lists none, so a lane PR touching a trust-root path merges on a
passing verdict like any other (see the switches above), unless it widens the trusted-actor
list ([Trusted-actor widening](../merge/babysit-identity-and-risk.md)).
