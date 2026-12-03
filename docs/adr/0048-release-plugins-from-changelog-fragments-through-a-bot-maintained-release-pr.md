# Release plugins from changelog fragments through a bot-maintained release PR

- Status: accepted; amended 2026-10-17 (a failed check on a stale base also starts a rebuild),
  2026-10-20 (a push run never rebuilds, and a release may merge past newer fragments) and
  2026-10-31 (a push run rebuilds unless checks are running) and 2026-12-02 (a stale release
  rebuilds at most once per settle window), see the amendments below
- Date: 2026-10-03

## Context

Every pull request that changes a plugin edits two shared files for that plugin: the `version` in
`plugins/<name>/.claude-plugin/plugin.json` and a new `## [<version>]` entry at the top of
`plugins/<name>/CHANGELOG.md`. The version is the update cache key, so an unbumped plugin never
reaches installed users (`docs/migration-playbook.md:493-496`; ADR 0019 lines 14-20 and 80-82).

Main moves those two files faster than a pull request can merge. Measured on `origin/main` on
2026-10-03 with `git log --since='7 days ago'`:

- 719 of 863 commits touched a `plugins/*/.claude-plugin/plugin.json`.
- The most-bumped plugins were `planning` (87), `claude-ops` (78, since renamed `harness-ops`), `source-control` (74) and
  `disk-hygiene` (72). At 87 a week, `planning` gets a new version about every 1.9 hours, so any
  branch on it that stays open longer than that expects a conflict.
- Successful full CI runs on `pull_request` (the 173 of the last 200 that ran longer than three
  minutes, `gh run list`) took a median of 6.4 minutes and a p90 of 12.7 minutes, before review
  and queue time.

Two concurrent pull requests that bump one plugin conflict on both files. The current repair is
`plugins/source-control/scripts/resolve-version-bump-conflict.sh`, which recomputes the version as
main's version plus one bump at the PR's level and re-heads the PR's changelog entry
(`/source-control:pull-request ready`, "Plugin version-bump collisions"). Four skill documents tell lanes to run it
(`resolve-conflicts/SKILL.md:77`, `babysit-loop/SKILL.md:417`, `babysit-prs/reference/loop.md:334`,
`babysit-prs/reference/orchestration.md:544`). Each conflict still costs a merge of main, a new
commit and a fresh CI run, and the resolver handles only the shape it recognizes; anything else is
left for manual resolution (same section).

A merge queue does not fix this. `ci.yml:48-61` wires the `merge_group` event, and a queue tests
each pull request against the ones ahead of it, so two queued pull requests that bump one plugin
produce a CHANGELOG conflict and the later one is ejected. Main's active rules today carry no
`merge_queue` rule (`gh api repos/melodic-software/claude-code-plugins/rules/branches/main`,
2026-10-03: `pull_request` squash-only, `required_status_checks` on `ci-status` with
`strict_required_status_checks_policy: false`, `required_signatures`, `required_linear_history`).

The gates that enforce today's per-PR discipline:

| Gate | Where | What it requires of a pull request |
|---|---|---|
| `check-changelog-parity.sh --check` | `ci.yml:1312-1315` | Every versioned plugin has a CHANGELOG whose newest heading does not exceed the manifest version |
| `--check-bump` | `ci.yml:1316-1326` | A version change adds a `## [<v>]` entry, strictly greater than base, with a non-repeated body, and the plugin has another changed file (`check-changelog-parity.sh:163`, `check-changelog-parity.sh:561-562`) |
| `--check-preserved` | `ci.yml:1332-1342` | No touched changelog drops a heading it carried at the fork point |
| `--check-order` | `ci.yml:1346-1349` | Every changelog reads newest-first with no duplicate versions |
| `check-vendor-version-bump.sh --check-bump` | `ci.yml:1358-1368` | A `vendor/` change bumps the plugin version |
| `sync-shared-copies.sh --check-bump` | `ci.yml:2100-2369`; `sync-shared-copies.sh` | A shared-library change bumps every carrying plugin |
| `check-stale-base-overlap.sh` | `ci.yml:1274-1302` | No path the PR changed also changed on main since its merge base; every plugin.json and CHANGELOG bump counts as an overlapping path |

`.claude-plugin/marketplace.json` lists 85 plugins and none of the entries carries a `version`, so
the manifest is the only place a version lives. Dependabot cannot write the bump, so
`.github/workflows/pr-bump-plugin-version.yml` writes it on Dependabot pull requests through the
GraphQL `createCommitOnBranch` mutation, which GitHub signs (lines 9-14 and 85-111).

## Decision

Pull requests stop editing plugin versions and CHANGELOG entries. Each one adds a changelog
fragment instead, and one bot-maintained release pull request turns the pending fragments into
version bumps and CHANGELOG entries.

### Fragment format and location

- **Location:** `.changes/<plugin>/<branch-slug>-<suffix>.md` at the repository root, one file per
  plugin a pull request releases. The directory sits outside `plugins/` so fragments never ship
  into an installed plugin's cache copy. `<branch-slug>` is the branch name with `/` replaced by
  `-`, which alone is not unique (`fix/foo-bar` and `fix-foo/bar` map to one slug, and two forks
  can use one branch name), so `<suffix>` is 8 random hex characters. A new
  `scripts/new-changelog-fragment.sh <plugin> <bump>` creates the file with that name and the
  front matter, so a contributor needs no pull request number in advance. A gate still rejects a
  fragment whose path already exists on the base.
- **Format:** YAML front matter with one required key, then a Keep a Changelog body:

  ```markdown
  ---
  bump: minor
  ---

  ### Added

  - **`interview` recommends separate implement and verify effort levels.** ...
  ```

- **Bump level:** `bump` is `major`, `minor`, `patch` or `none`. The body's `###` headings are the
  existing Keep a Changelog section names the CHANGELOGs already use (`Added`, `Changed`, `Fixed`,
  `Removed`, `Security`, `Deprecated`).
- **Opt-out:** a pull request that changes a plugin's shipped files but needs no release adds a
  fragment with `bump: none` and a body of one line saying why. The opt-out sits in the diff, so a
  reviewer sees it; a label would not. A release deletes `none` fragments without bumping or
  writing a CHANGELOG entry for them.
- A fragment may be edited or deleted by a later pull request until a release consumes it.

### The release pull request

- **Workflow:** a new `.github/workflows/release-plugins.yml` with `concurrency` set to one group
  and `cancel-in-progress: true`.
- **Trigger and cadence:** `schedule`, `workflow_dispatch`, and `push` to main filtered to
  `.changes/**`. It does not rebuild on every push to main: at the measured commit rate,
  regenerating on every push would force-push the release branch faster than its CI completes, and
  it would never merge. On each run:
  - With no release pull request open, it builds one from main's current fragments.
  - With one open, it rebuilds it from main only when main holds a fragment the release pull
    request did not consume for a plugin that release pull request bumps, or when the release pull
    request has a merge conflict (a consumed fragment was edited or deleted on main). Otherwise it
    leaves it alone, so its CI can finish. A fragment for a plugin the release does not bump waits
    for the next release; that plugin's version does not move, so its newer code ships under no
    wrong version.
  - A rebuild is the same `createCommitOnBranch` write and ref update described below, so it restarts
    the release pull request's CI. Rebuilds happen only as often as fragments for the plugins in
    the open release land, not on every main commit.
- **Release check:** a `check-changelog-fragments.sh --check-release <base>` step, run only on the
  `release/plugins` pull request, fails when the base holds an unconsumed fragment for a plugin the
  release bumps. Every rebuild re-runs it. The gates recognize the release pull request by its head
  branch alone: CI passes `CHANGELOG_HEAD_REF`, the head branch of a pull request from this
  repository (empty for a fork), and the scripts compare it to `release/plugins`. A path-based
  exemption could not tell a release from a hand-written bump, which is the change the gates must
  reject. That alone does not stop a stale merge: main's status
  checks are not strict (see Context), so a green result from before a fragment landed still allows
  a merge while the push-triggered rebuild is in flight. The merge path closes that gap (next
  bullet).
- **Merge path:** the release pull request merges only through the workflow's own `merge` step,
  never the merge button. The step runs `--check-release` against main's live tip, then queues the
  release head SHA it checked (`enqueuePullRequest` with `expectedHeadOid`; `mergePullRequest`
  with the same pin only when main has no merge queue); a failing check starts a rebuild instead of
  a merge. Main's merge queue went live on 2026-10-03 (ruleset 24422263, squash), so
  `--check-release` also runs on every `merge_group` commit with `HEAD^1` as its base: the tree the
  queued squash commit lands on, which is main plus every entry ahead of it. `merge_group.base_sha`
  alone would miss a fragment queued ahead of the release. A queued commit that bumps no plugin
  with pending fragments passes, so the step needs no release detection there. `--check-bump`
  and `--check-required` run on every `merge_group` commit against `HEAD^1` too, so a hand bump
  or a missing fragment cannot merge through the queue. Their exemptions do need detection: CI
  reads the queued pull request's number from the group's head ref (`pr-<number>-<base sha>`) and
  passes its head branch, author and head commit, read from the pull request, the values a
  `pull_request` run takes from its event.
- **Aggregation**, by a new `scripts/release-plugins.sh` the workflow runs:
  1. Group the fragments under `.changes/<plugin>/`.
  2. The new version is the manifest's current version raised once at the highest `bump` among
     that plugin's fragments. One release is one version, however many fragments it consumes. A
     plugin whose fragments are all `bump: none` gets no new version.
  3. Write one `## [<new>] - <date>` entry above the newest heading, merging the non-`none`
     fragments' bodies section by section, in fragment commit order.
  4. Set `version` in `plugin.json` only. No marketplace entry carries a version, and the bot does
     not add one.
  5. Delete the consumed fragments.

  When no plugin gets a new version (every pending fragment is `bump: none`), the workflow opens
  no release pull request: one titled `release 0 plugins` would only delete files. The `none`
  fragments wait and go with the next release.
- **Token and signed commits:** a GitHub App installation token, not `GITHUB_TOKEN`. Pull request
  events that `GITHUB_TOKEN` causes start no workflow runs or start them waiting for approval
  (`pr-bump-plugin-version.yml:15-20`), and the release pull request needs `ci-status` to run.
  The bot writes its one commit through `createCommitOnBranch` with `expectedHeadOid` (the
  pattern at `pr-bump-plugin-version.yml:85-111`) on a staging branch,
  `release/plugins-next`, cut from main's tip, then moves `release/plugins` to that commit in one
  ref update. A run cut short therefore never leaves the open release pull request with an empty
  head. GitHub signs that commit, which satisfies main's
  `required_signatures` rule.
- **Title and merge:** `chore(release): release <n> plugins`, which passes the Conventional Commits
  title check. Its body lists each plugin's old and new version and the fragments consumed. Until
  the phase 2 pilot proves the merge step, a person starts it by `workflow_dispatch`; after that the
  workflow runs it itself (see Resolved decisions).

### Gates

| Gate | Change |
|---|---|
| `check-changelog-parity.sh --check`, `--check-preserved`, `--check-order` | Kept as they are. They guard CHANGELOG integrity, which now changes only in release pull requests |
| `--check-bump` | Kept for the release pull request. Its "bump without change" rule (`check-changelog-parity.sh:561-562`) counts a consumed fragment as the change. For a plugin in fragment mode, any other pull request that changes its `version` or adds a CHANGELOG heading fails with a message pointing at `.changes/` |
| New `check-changelog-fragments.sh` | Validates every added or modified fragment: path names an existing plugin, front matter has a valid `bump`, the body has at least one known `###` section (a `bump: none` fragment needs only a non-empty reason line instead), and an added fragment's path is new on the base |
| New `check-changelog-fragments.sh --check-required <base>` | For each fragment-mode plugin whose shipped files (anything under `plugins/<name>/`) the pull request changes, requires an added or modified fragment for that plugin, `bump: none` included. Only the release pull request's own writes (the root `CHANGELOG.md` and a version-only `plugin.json` edit) are exempt; the same edits in any other pull request need a fragment. A pull request that `dependabot[bot]` opened, whose every commit Dependabot authored, GitHub committed and GitHub verified (read from the commits API), needs none: its fragment is written after the merge (the `dependabot-fragments.yml` row). The same holds for a commit `melodic-automation-lanes[bot]` authored with the trailer `Lane-Activity: pr-unblock/review-dependency`, which GitHub committed and verified: the dependency lane's pin sync, which the squash commit carries into that fragment. The one other commit it may carry is `pr-bump-plugin-version.yml`'s verified `github-actions[bot]` bump, touching only the `plugin.json` and `CHANGELOG.md` of plugins not in fragment mode (removed in phase 5) |
| New `check-changelog-fragments.sh --check-release <base>` | Runs on the release pull request only. Fails when the base holds an unconsumed fragment for a plugin the release bumps (see The release pull request) |
| `check-vendor-version-bump.sh` and the `sync-*.sh --check-bump` steps | One shared predicate in `scripts/lib/` replaces "manifest version moved" with "manifest version moved, or a fragment for that plugin with a `bump` other than `none` was added". The version-moved branch stays so legacy plugins pass during the dual mode. `check-vendor-version-bump.sh` exempts a verified Dependabot change set as `--check-required` does, through the same `changelog_fragments::dependabot_only` |
| `check-stale-base-overlap.sh` | Unchanged. It stops firing on version files because pull requests no longer touch them |
| `pr-bump-plugin-version.yml` and `scripts/dependabot-plugin-bump.sh` (removed in phase 5) | Commit nothing for a plugin the base lists in fragment mode. Any commit this workflow pushes to a Dependabot pull request is made with `GITHUB_TOKEN`, which holds every run on it at `action_required` (#5786), and the owner declined a dedicated App for it. Legacy plugins keep the bump commit until they are listed |
| New `dependabot-fragments.yml` and `scripts/dependabot-fragments.sh` | On a push to main that changes `plugins/**`, and hourly, write a `patch` fragment (`### Changed` with the pull request title and its dependency lines) for each fragment-mode plugin a merged Dependabot pull request changed, and land them through one pull request, `release/dependabot-fragments`, opened as the release App and armed to auto-merge. A fragment is named `dependabot-<pr>-<merge sha8>.md` and skipped once main's history ever added it, so a rerun writes nothing twice and a release that ran first loses nothing: the fragment lands later and the next release takes it |
| `resolve-version-bump-conflict.sh` | Kept in the `source-control` plugin, which other repositories install and which may still bump per pull request. This repository stops calling it once every plugin is in fragment mode, and the four skill documents above say it applies only to repositories that bump per pull request |

### How installed users see updates

Nothing changes on the consuming side. The manifest `version` stays the update cache key, and a
plugin's version changes only when a release pull request merges, so installed users receive
changes in release-sized batches at the release cadence. A plugin with pending fragments on main
still carries its last released version.

## Alternatives considered

- **Changesets as-is.** `changesets/action` keeps one "Version Packages" pull request updated from
  pending changesets and can commit through the GitHub API so commits are signed
  (<https://github.com/changesets/action>, fetched 2026-10-03). Rejected as a dependency: it reads
  versions from `package.json` workspaces, and these plugins are not npm packages. Its model is the
  one adopted here: per-change fragment files carrying a bump level, and a single release pull
  request. Recheck when changesets/action reads versions from something other than `package.json`
  workspaces.
- **Towncrier.** Fragments named `<id>.<type>` in a news directory; `towncrier build` writes them
  into the changelog and runs `git rm` on them, with a documented monorepo layout
  (<https://towncrier.readthedocs.io/en/stable/tutorial.html>, fetched 2026-10-03). Rejected as a
  dependency: a fragment declares a change type, not a semver bump level, and it needs a Python
  toolchain in the release job. The fragment-per-change layout is the same idea. Recheck when the
  towncrier tutorial documents a fragment type that carries a semver bump level.
- **release-please (manifest mode).** Tracks per-package versions in
  `.release-please-manifest.json` and computes the bump from Conventional Commits since the last
  release, with one combined release pull request or one per package
  (<https://github.com/googleapis/release-please/blob/main/docs/manifest-releaser.md>, fetched
  2026-10-03). Rejected: this repository squash-merges and writes one Conventional Commits title
  per pull request, often spanning several plugins, so the title cannot carry a per-plugin bump
  level or per-plugin release notes, and the hand-written CHANGELOG prose would be lost. Recheck
  when the release-please manifest docs describe per-package bump levels taken from outside
  Conventional Commits titles.
- **Omit `version`.** With `version` absent from both the manifest and the marketplace entry, a
  relative-path plugin in a Git-hosted marketplace takes "the commit SHA of the installed
  directory" as its version (<https://code.claude.com/docs/en/plugins/loading#how-claude-code-computes-the-version>,
  fetched 2026-10-03). Deferred: it removes the race entirely, but the docs do not say whether that
  SHA is the last commit touching the plugin directory or the marketplace HEAD. If it is HEAD,
  every merge to main would refresh all 85 plugins for every user. The probe under Resolved
  decisions settles it before phase 2. Recheck when the loading page states which commit the SHA
  version comes from.
- **Compute the version at merge time.** A post-merge job bumps on main. Rejected: main requires a
  pull request for every change, so a direct push needs a ruleset bypass for the bot, which widens
  who can write to main without review.
- **Status quo with the resolver.** Rejected: it repairs each collision after it happens, costs a
  merge, a commit and a CI run per collision, leaves unrecognized shapes to a human, and cannot run
  inside a merge queue.

## Consequences

- Pull requests in fragment mode no longer conflict on `plugin.json` or `CHANGELOG.md`, and no
  longer trip `check-stale-base-overlap.sh` on those files.
- Release latency rises from "at merge" to "at the next release merge". A fix waits for the
  release cadence before installed users get it.
- Between releases, main's plugin files differ from what the released version string describes. A
  user who installs or reinstalls a plugin from main in that window gets main's files in a cache
  directory named after the last released version, and a later release replaces them. Today every
  merge bumps, so this window does not exist.
- One GitHub App, its secret and the release workflow become new infrastructure to keep running.
  If the bot stops, changes still merge but stop reaching users, with nothing failing visibly; the
  release workflow needs an alert on a stale open release pull request or on fragments older than a
  threshold.
- Contributor instructions change: `AGENTS.md:19-21` ("shared version bump and CHANGELOG line"),
  `docs/migration-playbook.md:493-496`, ADR 0019's bump wording (lines 14-20, 101-103) and the
  four resolver references all describe the per-PR bump and need rewording for fragment mode.
- The standards sync writes `plugins/guardrails/lib/path-detection/machine-path-patterns.sh`
  (the standards repository's `sync-manifest.yml`). Once `guardrails` is in fragment mode, a sync
  pull request that changes that file fails `--check-required` with MISSING FRAGMENT until a
  maintainer adds one on the sync branch with `scripts/new-changelog-fragment.sh guardrails patch`.
  Having the standards sync write that fragment itself is a follow-up in the standards repository.

## Rollout

Each phase has its own rollback, and no phase removes the previous path until the next one is
proven.

1. **Tooling, no plugin opted in.** Land `release-plugins.sh`, `new-changelog-fragment.sh`,
   `check-changelog-fragments.sh` with its `--check-required` and `--check-release` modes, the
   shared bump predicate and their tests, with an opt-in list `scripts/fragment-plugins.txt` that is
   empty. Rollback: revert the commit; nothing reads the list yet.
2. **Pilot one plugin.** Add one low-traffic plugin to the list, create the GitHub App, and run the
   release workflow by `workflow_dispatch` only. Done when one release pull request merges with a
   signed commit, a green `ci-status`, and a bumped version that `claude plugin update` picks up.
   Rollback: remove the plugin from the list and hand-write any pending fragments into its
   CHANGELOG with a normal bump.
3. **Dual mode, high-traffic plugins.** Add the ten plugins whose `plugin.json` changed most in
   the 7 days to 2026-10-04: `planning` (102), `source-control` (92), `disk-hygiene` (80),
   `guardrails` (65), `testing` (63), `session-flow` (61), `harness-ops` (57, plus 73 as
   `claude-ops` before its rename to `harness-ops`), `playbooks` (53), `instruction-placement` (53)
   and `context-usage` (50). Turn on the schedule and the `.changes/**` push trigger; those runs
   merge a current, green release pull request themselves. Switch `pr-bump-plugin-version.yml`
   to fragments for listed plugins, because `harness-ops` takes Dependabot updates. Convert
   open pull requests that hand-bump a newly listed plugin with
   `plugins/source-control/scripts/convert-bump-to-fragment.sh`. Legacy plugins keep the per-PR
   bump and the resolver. Rollback: as in phase 2, per plugin. On 2026-10-07 eight more joined,
   because their `plugin.json` and `CHANGELOG.md` caused every merge conflict among that night's
   parallel pull requests while no listed plugin conflicted. Their `plugin.json` changes in the 7
   days to 2026-10-07: `discovery` (37), `harness-config` (35), `knowledge` (32),
   `plugin-quality` (23), `evals` (19), `multi-agent` (19), `discipline` (13) and
   `harness-memory` (11).
4. **Fleet.** Add every remaining plugin, let `new-changelog-fragment.sh` write one fragment for
   every plugin that carries an edited shared library, update `docs/migration-playbook.md` and
   ADR 0019, and update the contributor instructions listed under Consequences. Rollback: empty
   the list; Dependabot and the per-PR gates fall back to the bump for listed-out plugins. On
   2026-10-09 the remaining 68 plugins joined, so the list names all 87. In the 7 days to
   2026-10-09 their `plugin.json` changed 845 times on main, led by `review` (34), `work-items`
   (33), `rate-limits` (27) and `animation` (22). The carrier fragments
   (`new-changelog-fragment.sh --carriers-of`), the ADR 0019 amendment, `docs/migration-playbook.md`
   and `AGENTS.md` already key on the list, so they needed no change; phase 5 rewords them for
   "all plugins". On 2026-10-18 `developer-experience`, `display-redaction` and `user-experience`
   joined, because they were added after the bulk move (all three carry synced shared-lib
   copies), so a shared-lib change still bumped their `plugin.json` and `CHANGELOG.md` directly.
5. **Retire the per-PR path in this repository.** Replace the opt-in list with "all plugins", drop
   the version-moved branch of the shared predicate, and reword the resolver references. Rollback:
   revert this phase's commit, which restores phase 4. On 2026-10-18 the three plugins added
   since phase 4 (`developer-experience`, `display-redaction`, `user-experience`) joined, so the
   list names all 90 plugins under `plugins/`, and `pr-bump-plugin-version.yml` and
   `scripts/dependabot-plugin-bump.sh`, which committed nothing once every plugin was listed, were
   removed, along with `--check-required`'s exemption for that workflow's commit. The list stays,
   and nothing yet fails a new plugin left off it, which is how these three were missed.
   `--check-bump` now applies its per-PR rules only to the release pull request, on its own run
   and in the merge queue, where they keep released versions monotonic. The version-moved branch of the shared predicate
   (`check-vendor-version-bump.sh`, `sync-shared-copies.sh`, `check-standards-contract-bump.sh`)
   and the resolver references in the `source-control` plugin are not yet changed, and the
   Dependabot merge gates still admit the removed workflow's commit (#8217).

## Resolved decisions

1. **Release pull request merging.** The workflow's `merge` step merges it automatically once the
   phase 2 pilot proves that step. Until then a person starts the step by `workflow_dispatch`, never
   the merge button.
2. **Cadence.** The schedule fires every 3 hours.
3. **Fragment scope.** Every change to a plugin's shipped files needs a fragment. A change that
   needs no release opts out with a `bump: none` fragment, and `--check-required` enforces both.
4. **GitHub App.** A new dedicated release App, separate from the standards-sync App. The pilot
   still confirms that main's `require_extra_approval_for_unattributed_changes: true` does not
   block the bot's pull request.
5. **Version-omission probe.** Run it before phase 2: a disposable Git marketplace with two
   relative-path plugins and no `version` anywhere; install both, commit a change to one, run
   `claude plugin update` for each, and see which reports a new version. If only the changed
   plugin updates, revisit this ADR before continuing.

## Amendment (2026-10-17): a failed check on a stale base starts a rebuild

The open release pull request is also rebuilt from main when its head's base is behind main's tip
and its latest `ci-status` concluded `failure`. A re-run of the check runs on the same stale base,
so without a rebuild such a failure never clears. A `ci-status` failure on a current base still
only warns.

The statement under Trigger and cadence that rebuilds happen only as often as fragments for the
plugins in the open release land no longer holds: while main keeps moving, a failing release pull
request, from a flake or from its own content, is rebuilt on every run.

## Amendment (2026-10-20): a push run never rebuilds, and newer fragments ride the next release

A run started by a push of a fragment to main only queues the open release pull request when it is
current and green, and builds one when none is open; it never rebuilds an open one. Every rebuild
that Trigger and cadence and the 2026-10-17 amendment call for happens on the scheduled and
`workflow_dispatch` runs instead, and a fragment that lands between scheduled runs rides the next
one. A push run also no longer cancels a running one, so it cannot cancel a scheduled rebuild it
would not redo.

Each rebuild pushes a new head to `release/plugins`, which cancels the release pull request's
running checks. On 2026-10-20, with fragments landing on main faster than those checks finish,
push-triggered rebuilds cancelled them run after run (`pr-require-checks` runs
[39375083134](https://github.com/melodic-software/claude-code-plugins/actions/runs/39375083134) and
[39375176650](https://github.com/melodic-software/claude-code-plugins/actions/runs/39375176650)), so the release pull request never reached a green `ci-status` and never merged.

"Current" also changes. A release pull request is current when no file it changes, meaning a
fragment it consumed, a `CHANGELOG.md` or a `plugin.json`, has changed on main since its build base,
the main commit the release was cut from (its merge base with main, since the build job cuts it as
one commit on main's tip). `check-changelog-fragments.sh --check-release` compares each such path's
blob on main with its blob at the build base, so a consumed fragment edited or removed on main, or a
plugin's `CHANGELOG.md` or version changed there, still starts a rebuild on the next scheduled run.
A fragment main added after the build no longer does, for any plugin: the merge leaves it untouched
and it rides the next release. The release bullets under The release pull request that rebuild or
eject a release for an unconsumed fragment no longer hold. In the merge queue the check compares
`merge_group.base_sha` with the queued pull request's head (`CHANGELOG_PR_HEAD`), and refuses when
either is missing. While fragments keep landing, the
previous rule made every release stale before its checks finished, so each scheduled run would
rebuild it and cancel them as the push rebuilds did in the 2026-10-20 runs above. The release and
pull-request-merge owner decided this rule in an owner-session committee decision on 2026-10-20.

## Amendment (2026-10-31): a push run rebuilds unless checks are running

A push run now rebuilds an open release pull request on the same conditions as a scheduled run,
unless its checks are running: its GitHub Actions `ci-status` reads pending (`ci-status.sh`: no run
yet, or one not completed), or any GitHub Actions check run on the head has not completed
(`ci-status.sh --unfinished`). While either holds the push run defers to a later run, as every push
run did under the 2026-10-20 amendment. That rule's "never rebuilds" clause no longer holds; its
"current" rule stands. Scheduled and dispatched runs rebuild regardless of running checks, as
before, and are the escape valve for a stuck check.

A conflicted head gets no `pull_request` run
([events that trigger workflows](https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows)),
so its `ci-status` stays pending with nothing behind it. On a merge conflict a push run defers only
on an unfinished check run.

A failed `ci-status` on a base behind main starts no rebuild, on any event, while the release pull
request holds a label the merge lane's `labelHolds` lists: a rebuild cannot clear a label's red, and
it changes held content. `pr-verify-failed` is left out, since a pass at a new head removes it.

`ci-status` alone cannot show a full run in flight: it has no run from that full run until the lanes
finish. The release build's own pull request edit starts a contract-only run, whose `ci-status` can
fail with `superseded by full run` at its yield ceiling, so a completed red can stand on the head
while the lanes run. The release token reads the check-run list already: the queue step reads this
endpoint with it.

Advisory lanes count, since the read takes every GitHub Actions check run, so a slow one such as
`pr-test-windows.yml` also defers a rebuild. Between two jobs of a run a head can show no unfinished
check run for some seconds. A push read landing there rebuilds; the accepted worst case is one
cancelled run per such gap.

The 2026-10-20 rule existed because a rebuild cancels running checks. With every check run
completed there is nothing to cancel, yet a release ejected from the queue waited up to three hours
for the next scheduled run. A running check still defers, so fragments landing faster than the
checks finish cannot cancel them run after run. A failed read in `decide-rebuild.sh` stops the run.
The owner decided this on 2026-10-31.

The 2026-10-17 amendment's "every run" now includes every fragment push: while main keeps moving, a
failing release pull request is rebuilt by each fragment push that finds its checks finished, so
these rebuilds run no faster than the checks.

Pushes still wait for a running run, and a scheduled or dispatched run still cancels one. Since a
push run can now write, that cancel can land between its head write and its pull request edit,
leaving a new head under the old title and body. No later run corrects them when that head stays
current, so they can merge as they are. The released content is correct; only the description of
it is stale, and nothing reads it. This risk is accepted: the window is the seconds between two
steps, and a run must start inside it.
Refreshing the body from the merge job would need the release report only the build job produces,
and a rebuild for a stale description would cancel checks to correct text.

## Amendment (2026-12-02): a stale release rebuilds at most once per settle window

When main changed a file the release pull request changes, a scheduled, push or `workflow_run` run
rebuilds it only once its head commit is at least `settle_minutes` (120) old, read from that
commit's committer time in `decide-rebuild.sh`; a younger head is deferred (`rebuild=false`,
`deferred=true`) and the first run after the window rebuilds it. Main takes about 157 merges a day
(median gap 4.4 minutes, p90 16.7, over the 7 days to 2026-12-02), and the release pull request got
45 heads in one day, each restarting its gate, `pr-verify` and both review lanes. Two hours bounds
rebuilds to about 10 a day and stays under the three-hour schedule, so a deferred rebuild waits at
most for the next fragment push or scheduled run after the window. A merge conflict, a failed
`ci-status` on a base behind main, and a dispatched run still rebuild at once, as before; a dispatch
is a person asking for the build now.
