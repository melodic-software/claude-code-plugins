# Activities and effects: effects and gating

- `self-checks` (optional, `skill` only): the same shape as `checks`, run and fixed by the skill
  through the same wrapper before it commits or hands its change on, also under `prepare:
  ci-context` (fix-ci) and in a patch skill with `prepare: review-threads` (address-feedback). Advisory: unlike `checks`, no
  runner job reruns them, so a failure the skill cannot fix still opens the PR and is named in its
  report. A script in both lists fails red.

- `verify-scripts` (optional, `skill` only): exact repository-relative paths of scripts, each `scripts/<name>.sh`, `plugins/<plugin>/scripts/<name>.sh` or
  `plugins/<plugin>/skills/<skill>/scripts/<name>.sh`, that the skill may run with any arguments
  but a path outside the checkout. The runner that gives the skill its edit tools runs each from a read-only base copy of its plugin (or of `scripts/`) against
  the checkout, with `GH_TOKEN` and `GITHUB_TOKEN` unset. No Bash process above it holds
  the token either: the read runner's run-claude-cli steps set neither token ([`pr-run-activity.md`](../pr-run-activity.md#skill-activities)). The arguments are the model's, so
  a script that changes files, runs code from the checkout or reaches the network hands the run
  that power: list one only when it limits itself, as `scripts/run-test-file.sh` (one test file
  inside the checkout), `scripts/git-mv-rm.sh` (`git mv` and `git rm` inside the checkout) and
  `scripts/new-changelog-fragment.sh` (new files under the checkout's `.changes/` only) do,
  or when the run may hold that power, as `plugins/skill-quality/scripts/check-skill.sh` (each
  checked skill's `scripts/*.test.sh` and the checkout's markdownlint) does. Those two run checkout
  code, which the read runner's run job may, since it holds neither the lane token nor
  `id-token: write`.

- `web-access` (optional, `skill` only, off when absent): `enabled` and `domains`, either `any` or
  a list of host names (`*.` allowed as a prefix). When on, the skill may search the web, fetch
  those domains, and run the research skills, wherever the runner gives it its edit tools
  ([`pr-run-activity.md`](../pr-run-activity.md#skill-activities)). An activity that turns it on must
  set `reads-untrusted: true`.

- `tidy` (optional, `skill` only, off when absent): the run tidies its own change before its last
  check run. `entry` is the diff-scoped tidy skill, `passes` the other quality skills it may call,
  `turn-share` the percent of the run's turn cap tidy may spend (at the cap the passes left are
  skipped and the change is handed on; tidy never fails the run), and `cutoffs` the one named
  value that decides whether a change is small and single-area enough to tidy in the run:
  `max-files`, `max-lines` (added plus removed), `max-areas` (`plugins/<name>` with its
  `.changes/<name>`, `docs/<dir>`, else the top-level segment) and `shared-paths` (a directory
  ends in `/`). The runner allows the entry and the passes and no other skill. The schema takes
  it only on a `read` skill whose `applied-by` sets `patch` with no `prepare`, and the launcher
  stage only for an issue lane ([`pr-run-activity.md`](../pr-run-activity.md#issue-mode)).

- `permission-mode` (optional, `skill` only): `dontAsk` (the default) or `auto`, the Claude Code
  permission mode of a PR-mode skill on the read runner's launcher; other runners run `dontAsk`.
  The run job fails red unless the CLI reports the mode asked for
  ([`pr-run-activity.md`](../pr-run-activity.md#two-calls-on-one-credential-each);
  [ADR 0049](../../../adr/0049-run-ci-lanes-on-github-hosted-runners-under-trigger-and-token-hardening.md)).

- `effect`: one of `read`, `mutate-branch`, `mutate-tracker`, `mutate-variable`,
  `publish-artifact`, `merge`. `mutate-variable` reads every scope and writes only what its
  lane's `activity-grants` row in `lane-rules.json` adds: repository Variables write, which the
  token broker grants to work-unblock's `publish-lane-level` alone (owner decision Q113 (a)). The
  runner derives ordering from it, takes the token grant from
  [`effect-grants.json`](../../../../.github/actions/resolve-config/effect-grants.json), and fails a
  `read` activity that leaves the working tree dirty unless it hands its change on as a patch. A
  skill's effect is always `read`: the schema and the config reader refuse any other, so no model
  runs beside the lane token. An activity that runs head code (tests, linters, builds) takes effect
  `read`, because a write-effect activity must not execute head code. To change the branch it hands its change on
  to a `prepare: apply-patch` script with no model and no head code, named in its
  `applied-by.patch`, as fix-docs and fix-ci do with `apply-patch`.
