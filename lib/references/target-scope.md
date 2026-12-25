# Target scope: one target by default, several repositories on request

Owner doc for **what an improvement, maintenance or cleanup skill runs over**: one path or
repository by default, or a set of repositories when the user asks for one. One home per the
[convention registry](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md#convention-registry); an adopting skill cites this doc and
states only what differs for it.

## Boundary

This doc owns the target forms, how repository paths resolve, how a multi-repository run fans out
and merges, the signals only a multi-repository run has, and the rule that writes stay per
repository. It does not own:

- **What a skill hunts, how it ranks, or what one repository's pass does.** Each adopter's own body
  decides that; a multi-repository run repeats it per repository.
- **Repository hygiene across a machine** (merged branches, worktrees, sync), which
  `/repo-fleet-hygiene:audit` owns with its own scope ladder.
- **How big a pull request may be**, which the
  [PR scope budget](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/pr-scope-budget.md) owns, per repository.

## Target forms

A bare run, or a run given one path, covers the skill's own single target: that path, else the
skill's default, which for most skills is this checkout. A run covers several repositories only
when its arguments or the user's request name them. The flags reuse `/repo-hygiene:clean`'s
repository selection (its SKILL.md §8, "Repo sources"), so the same words select the same set
everywhere.

| Form | Selects |
|---|---|
| *(none)* or `<path>` | The skill's own single target: the path, else its default rung |
| `--repo <path or owner/name>` | That repository; repeatable |
| `--repos-from <file or ->` | One path or `owner/name` per line, such as `ghq list -p` output |
| `--owner <owner>` | Every local clone whose origin is `<owner>/*` |
| `--fleet` | Every local clone (`ghq list -p`) plus the dotfiles source (`chezmoi source-path`) |
| `--skip <entry>` | Drops a repository from any form above; repeatable |
| `--sort-by activity` | Opt-in: orders the resolved multi-repo set by 30-day non-merge commit count on `origin/HEAD`, descending |
| `--top-active <N>` | Opt-in: implies `--sort-by activity` and keeps only the `<N>` most active repositories (`<N>` is a positive integer) |

A request in words ("across all our repos", "in api and web") maps to the same forms; say which
form it became before the run starts.

## Resolving repositories

- **`owner/name` to a path**: `<ghq root>/github.com/<owner>/<name>`, the root from
  `git config --path --get ghq.root`. A repository kept elsewhere, such as dotfiles under
  `chezmoi source-path`, is found by its origin URL.
- **Identity**: a repository is its origin `owner/name`. Two clones of one origin count once; keep
  the first that is not skipped, as `--fleet` does in `/repo-hygiene:clean`.
- **Missing clone**: report it as `not cloned` and leave it out. Never clone during a run.
- **Read state**: read each repository at `origin/HEAD` after one `git -C <root> fetch origin`, not
  its working tree, unless the repository is the session's own checkout and the skill reads the
  working tree there. Another session's main checkout can be dirty or behind.
- **Count first**: state the number of repositories, and list them, before any fan-out.

### Activity ordering and `--top-active`

Activity ordering is **opt-in**: bare `--repo`, `--repos-from`, `--owner`, and `--fleet` runs
preserve their existing input order so wave scheduling stays backward-compatible. Pass
`--sort-by activity` or `--top-active <N>` when high-churn repositories should lead the waves:

- **Metric**: count non-merge commits reachable from `origin/HEAD` in the last 30 days using
  `git -C <root> rev-list --count --no-merges --since="30 days ago" origin/HEAD`, sorting in
  descending order with ties broken stably by input order.
- **Truncation (`--top-active <N>`)**: implies `--sort-by activity` and keeps only the first `<N>`
  repositories from the ordered list (`<N>` must be a positive integer; any non-integer or `< 1`
  value is a usage error).
- **Shallow-clone and unreadable-history fallback**: before counting, check
  `git -C <root> rev-parse --is-shallow-repository`. When a clone is shallow (`true`) or
  `origin/HEAD` cannot be resolved or counted, do not fail the run: keep those repositories in
  their original input order **after** all ranked repositories and record an explicit `gap:` line
  naming each repository and reason (for example `history-shallow`, `origin-head-unreadable`, or
  `repo-path-missing`).
  When `--top-active <N>` truncates the list, ranked repositories fill slots ahead of unranked
  fallbacks.

## Fan-out

One subagent per repository, each running the skill's single-repository procedure with its root
anchored: `git -C <root>` for every git call and file reads under `<root>`, so no evidence comes
from the invoking repository. Each subagent reads that repository's `AGENTS.md` at `origin/HEAD`
and follows its conventions. Dispatch follows the repository's
[delegation mechanics](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/plugin-philosophy.md#delegation-mechanics), and a stage
running more than one agent follows the
[fan-out guard](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/multi-agent/reference/config.md#the-fan-out-guard). With more
repositories than the session's concurrency, run in waves. A skill whose single pass already fans
out per area keeps that inside each repository's subagent.

## Merging findings

- Every finding carries its repository (`owner/name`) beside its path.
- Rank all findings on one scale, the skill's own; a repository never ranks higher for being
  listed first.
- The same finding in several repositories is one row listing each repository, because one fix in
  an owner may close all of them.
- Report the repositories that failed or were skipped, with the reason, so a short list is never
  read as a clean one.

## Cross-repository signals

These exist only when two or more repositories are in scope:

- **Exact copies**: one file blob tracked in two or more repositories.
- **Diverged copies**: one file name in two or more repositories with differing content, ranked by
  how similar the variants are. A near-identical pair is a copy that drifted.
- **Cross-repository coupling**: one repository naming another's internal paths, branch names or
  unversioned files instead of a released contract.

A copy that a mechanism already owns is not a finding: a sync manifest's destinations, a vendoring
registry's copies, and files whose header says they are generated. Read each in-scope repository
for such a mechanism and exclude what it declares. A managed copy that differs from its source is
still a finding, owned by that mechanism. `/coupling:reduce` ships the measurement as
`scripts/cross-repo-dups.py`; another adopter that needs these signals runs that skill, never a
copy of the script.

## Writes stay per repository

Read-only runs write nothing to any repository. A run that changes files works one repository at a
time, by that repository's rules:

- one worktree per repository, created by that repository's convention; never the main checkout;
- one pull request per repository, sized by the PR scope budget;
- per-repository state (ledgers, cursors, findings files) stays in that repository's working-docs
  root, never in the invoking one.

A cross-repository finding is fixed in the repository that owns the source. The copies then point
at it, in their own pull requests.

## Adopters

The adopters are registered in `scripts/plugin-bundles.d/contracts.txt`, one row per adopting plugin
(`<plugin>.md`, a table of its skills), kept outside this file so that adding an adopter changes no
plugin-shipped copy and no file another adopter edits. An adopting plugin adds its own file, or a
row to it; never a shared table.

## Plugin-shipped copies

An installed plugin cannot read this repository's `docs/`, so an adopting plugin carries a
byte-identical copy at `plugins/<plugin>/reference/target-scope.md`, generated by
`scripts/sync-shared-copies.sh` from this file and registered in `scripts/shared-copies.txt`, at
the copy's alphabetical place among this file's lines there, so that two adopters rarely edit the
same spot. Edit this file, never a copy, then rerun the script.

## Named readers

Bundled into multi-repo skills (`scripts/plugin-bundles.d/contracts.txt`) and cited by `lib/references/candidate-handoff.md`.

Bundled plugins (20): `ai-slop`, `architecture`, `attribution`, `bugs`, `code-metrics`, `code-tidying`, `codebase-health`, `coupling`, `discipline`, `docs-hygiene`, `docs-naming`, `harness-config`, `harness-memory`, `improvement`, `instruction-placement`, `mutation-testing`, `overengineering`, `repo-hygiene`, `testing`, `work-items`.
