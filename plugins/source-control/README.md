# source-control

A Claude Code plugin bundling the git/GitHub delivery workflow as six
composable skills. Commit mechanics, the single-PR lifecycle, the tiered
babysit fleet loop and its merge lane, worktree lifecycle management, and
convention setup. The PR lifecycle also resolves merge conflicts.

## Contents

- [Skills](#skills)
  - [`/source-control:commit`](#source-controlcommit)
  - [`/source-control:pull-request`](#source-controlpull-request)
  - [`/source-control:babysit-prs`](#source-controlbabysit-prs)
  - [`/source-control:worktree`](#source-controlworktree)
  - [`/source-control:setup`](#source-controlsetup)
- [Hooks](#hooks)
  - [`pr-body-linkage-gate`](#pr-body-linkage-gate)
  - [`pr-linkage-mcp-gate`](#pr-linkage-mcp-gate)
  - [`monitor-poll-background-gate`](#monitor-poll-background-gate)
  - [`worktree-add-claim`](#worktree-add-claim)
  - [`session-end-release-claims`](#session-end-release-claims)
- [Works in any repo](#works-in-any-repo)
- [Install](#install)
- [Configuration](#configuration)
  - [Options reference](#options-reference)
  - [How to set these](#how-to-set-these)
  - [Upstream documentation](#upstream-documentation)
- [Security](#security)

## Skills

### `/source-control:commit`

Builds a commit the safe way: drafts a subject matching the resolved
convention, the layered source-control config (written by
`/source-control:setup`) → the consuming project's own
`CLAUDE.md`/rules/commit-msg hook → Conventional Commits (11-type vocabulary)
as the default. Pre-checks it against the
pattern before git runs, appends a `Co-authored-by: Claude …` trailer, and
feeds the message via Bash heredoc (`git commit -F - --cleanup=verbatim`),
never PowerShell here-strings, never scratch files in `.git/`. Stages
surgically (`git add <path>`, never `-A`), and supports pathspec-limited
commits when the index is shared with a concurrent session. Right after
staging, it fixes the exec bit on newly-added shebang files and runs the
consuming repo's own formatter/linter (when one is discoverable) against the
staged files. Catching what CI's exec-bit and lint lanes would otherwise
catch after the push round-trip.

### `/source-control:pull-request`

Orchestrates the PR lifecycle with two gates, every review finding is
verified before it is presented, and every CI fix rests on an established
root cause:

- **prep**. Review the branch diff (via your review agents/skills when
  installed, inline otherwise), verify findings, simplify, then run the
  project's build+test+lint gate as a hard block.
- **create**. Branch-name check, default-branch update, unrelated-changes
  triage, `Closes #N` derivation from the branch name (validated against the
  live issue), safely-assembled PR body, `gh pr create`.
- **ready**. Updates the branch from its base by the method the shared
  [branch update criteria](reference/branch-update-criteria.md) choose (a team
  can force `merge` or `rebase` on some rows with `pr_update_method` in
  `docs/conventions/source-control.yaml`), and resolves a
  conflicted merge intent-first: it reads the commits behind both sides
  before editing, composes both changes, never picks a side with
  `--ours`/`--theirs`, then sweeps for semantic conflicts the markers don't
  show. `conflicts --ci` is the same discipline for the pr-unblock lane.
- **monitor**. Async event loop over CI checks + review comments. Event
  delivery prefers a push channel when your environment ships one, falls back
  to a Monitor watch re-armed at each deadline (90s REST poll), or polling in
  cloud sessions, which also subscribe to the PR's activity so reviews and
  failed checks wake them early. CI failures are read from complete logs via the
  bundled annotation/ZIP fetch scripts (`gh run view --log-failed`
  truncates); every reviewer comment gets explore → research → classify →
  react → reply → fix → verify-on-GitHub treatment.
- **merge**. 6-Gate readiness re-verification, squash merge, worktree
  reuse/cleanup, post-merge CI health check. Merges or enqueues without
  asking only once the AI review checks pass on the reviewed head commit;
  otherwise merges on approval. Merges with plain `gh pr merge` and the flags
  the repository needs, `--auto` only pinned to the reviewed head; a refused merge is reported, never handed to the user
  or retried in another shape.
- **reassess**. Judges whether one open PR should still land, even when it is
  green and mergeable: `continue`, `rework` or `close`, with the goal, the base
  range and the PRs it searched. Report-only unless `--act` carries it out, and
  it never closes a PR or lifts a label.
- **fetch-logs**. Tiered CI-log retrieval (annotations → full untruncated
  ZIP via the REST API → per-job text).
- **view / list**. Read-only PR reads for other skills: one PR's facts
  (with the repository's visibility) or its diff, and PRs by head branch or
  head-branch pattern, so they need no forge CLI of their own.

### `/source-control:babysit-prs`

Tiered, self-pacing fleet loop over your own open PRs (designed for
`/loop /source-control:babysit-prs`):

- **safe (default)**. Discovers YOUR open PRs under the current repo's
  owner (or the configured watched owners), checks each out, keeps the
  branch fresh, processes every review finding individually with
  GitHub-verified evidence per the plugin-scope shared review discipline,
  finding classification mechanically gated by the bundled
  `babysit-readiness-gate.sh`. Never resolves threads, never merges, an
  engine-backed run reports merge-readiness from a read-only merge-gate
  run; the Python-free degrade has no merge gate and reports it unchecked.
- **worker** (explicit keyword). Everything safe does, plus auto-resolving
  pre-push-outdated bot threads and merging PRs a deterministic gate proves
  100% ready (`mergeStateStatus == CLEAN` plus explicit cross-checks, with
  an expected-head pin carried to GitHub's server-side match-head-commit
  guard). Requires Python 3 (stdlib only).
- **autopilot** (explicit keyword). Maximum autonomy for a solo owner:
  every author under the watched owners, resolves any thread it has
  addressed, merges through the same gate, escalates only what it genuinely
  cannot solve. Requires Python 3.

Cross-tier invariants of the babysit tiers (an interactive
`/source-control:pull-request merge` follows its own merge phase): never an
unprotected force-push, never `--admin`,
never GitHub settings or branch-protection changes, never a repository
outside the watched owners, and dependency-manager-authored PRs
(Dependabot/Renovate-class) are never merged autonomously in any tier. A
merge-capable tier engages only when the invocation names it, the
configured `default_tier` applies to explicitly typed invocations only,
never to auto-routed conversational matches. The two guarded mutations run
only through the plugin's pinned wrappers (`source-control-babysit-merge`,
`source-control-babysit-resolve-thread`), which fail closed without an
owner allowlist and reject unattended unpinned merges.

### `/source-control:worktree`

Git worktree lifecycle for parallel-session isolation: `create` (guided
naming, EnterWorktree, post-create setup checks), `status` (porcelain parse,
batched PR cross-reference, staleness classification, unclaimed-lock
report), `cleanup`
(file-lock-aware removal that never counts a Windows husk as deleted, emits
destructive branch deletion for the user, and reports the disk space freed), `audit` (configuration health,
including linked worktrees with no lock reason).

Supported interface: `scripts/worktree-create.sh --existing-branch <name>` checks out
an existing local branch into a new worktree instead of creating one, and cannot be
combined with `--base-ref`. Exit codes are listed in the script header. Known
consumer: `/repo-fleet-hygiene:sync`. A consumer outside this plugin must locate the
script through the installed plugin root, never a monorepo-relative path.

`python3 scripts/worktree-audit.py [--json] [--root DIR]...` gives every worktree under the
configured roots (`worktreeroot.path`, includes followed) a verdict and lists only the ones that
are dirty or whose HEAD is not in a merged PR's head (a closed, unmerged PR is listed with state CLOSED); untracked `.work/` does not count
as dirty, and detached HEADs are skipped and counted. A branch is `pushed` when origin's branch
equals HEAD, `in-PR-head` when HEAD is the PR head or an ancestor of it (so a squash merge whose
remote branch was deleted still reads as merged), else `NOT-ON-REMOTE`. It reads `gh` and
`git ls-remote` and changes nothing. It runs git with the repository's fsmonitor and hooks
turned off, and runs `ls-remote` on the origin URL from outside every repository, so no
checkout's own `core.sshCommand`, credential helper or askpass runs. A checkout git cannot read, or a PR head that is not in the local object store, is
listed as unresolved; the script then exits 4. A directory under a root that cannot be read is
never skipped: it is reported as its own row with state `UNREADABLE`, its path and the error,
and the script exits 4. It exits 3 when no root resolves.

### `/source-control:setup`

`check` (read-only, default) reports the effective commit-subject / PR-title
convention, one row per key with the config layer that supplied it, and the
babysit-prs `userConfig` surface. `apply` interviews the repo and writes the
convention config. Inferring first from the repo's own `CLAUDE.md`/rules,
commit-msg hook, or git log history before asking, and offering Conventional
Commits (11-type vocabulary) as the recommended default or a custom pattern
(e.g. a ticket-prefix regex) for orgs that don't use Conventional Commits.
Supply `subject_pattern=` to write it non-interactively, and
`layer=user|team|local` to pick which layer receives it (default: the tracked
team file). Re-runnable to reconfigure.

### Prerequisite check

`node "<plugin root>/lib/prerequisites.mjs" check "<plugin root>"` reports whether
`jq` resolves for the plugin's hooks, and `gh` 2.105.0 or later (for `gh event listen`) and the
`gh stack` extension for its skills, with the install route from `prerequisites.json` when one
does not. It never installs.

## Hooks

In a session that loads a mod, don't rely on this plugin's `PreToolUse` hooks alone.

- **Pointer**: when a mod is installed beside this plugin, read
  [where settings hooks run in the order](https://code.claude.com/docs/en/plugins/mods/events#where-settings-hooks-run-in-the-order)
  and
  [precedence among rules, hooks, and mods](https://code.claude.com/docs/en/permissions#precedence-among-rules-hooks-and-mods)
  live for how a mod can skip or override these hooks.

### `pr-body-linkage-gate`

A `PreToolUse` hook on the Bash tool. When a `gh pr create` / `gh pr edit`
carries a PR body the hook can read statically, it blocks the call only when
that body carries a negated closing reference (`does not close #N`), which
GitHub's parser still closes on merge, and names each one with the `Refs: #N`
line to use instead. The rest of the repository's PR-body contract step (a closing line and
non-empty `## Summary`, `## Fix`, `## Verification` and `## Related` sections)
is advisory in CI, so a body missing any of it passes.
`/source-control:pull-request create` already gates its own body; this covers
the calls that bypass the skill.

Enforcement is keyed to the consuming repository's own policy: it runs only
where one of the repo's `.github/workflows/*.yml` / `*.yaml` files matches
`linkage_gate_uses_pattern`, a POSIX ERE naming the line that wires in the
repository's PR-body contract step, set in `docs/conventions/source-control.yaml`
or as the userConfig value of that name (the YAML wins). Unset, the hook gates
no repository. A body the hook
cannot read statically always passes: an unexpanded variable, an absent body
flag, a body flag with no value, an unreadable file, a `--repo`-targeted
invocation, or a call following a `cd`/`pushd` on the same command line, which
moves the directory the workflow scan and any relative `--body-file` resolved
against. Set `pr_body_linkage_gate_enabled` to `false` to turn it off.

The registration is three entries, each with an `if` filter: `Bash(*pr *create*)`,
`Bash(*pr *new*)` and `Bash(*pr *edit*)`. The hook process is spawned only for a command
line whose text carries `pr` and a space, followed later by one of those words (Claude Code checks each
subcommand of a compound command, and runs the hook regardless when it cannot tell what
a command expands to). The leading wildcard is deliberate: the `if` field matches the
command name, so a narrower `Bash(gh pr create*)` never launched the gate for a wrapped call
such as `env GH_TOKEN=x gh pr create`, `sudo gh pr create` or
`bash -c "cd x && gh pr create"`, whose first word is not `gh`. The phrase form also
reaches `gh -R o/r pr create` and the `gh pr new` alias. The space-then-wildcard between
the words is deliberate too: `gh pr  create` (two spaces) still reaches the gate, and the
space after `pr` keeps a bare `*` from matching `pr` and `create` inside unrelated words
such as `cp report.txt prod_create/`; the `if` glob has no word boundaries. A tab or a
line continuation right after `pr` does not match, so that spelling skips the hook, though
the gate's tokenizer would accept it. Every other `gh` call
(`gh pr view`, `gh run list`) does not start the gate, and neither does a plain
`git status`. What the filter cannot see is a `pr create`, `pr new` or `pr edit`
that only appears after a `$()`, a backtick or a `$VAR` expands;
Claude Code spawns the hook regardless for such a command, so the gate still judges
it, and the dotfiles fan-out harness reports those spawns as `RAN(best-effort)` on its
`$()` sample.

#### Measured cost

Its share of the [hook budget](../../docs/contracts/hook-budget/README.md),
counted as kernel process creations rather than wall time: the host that
reported this hook timing out pays 0.3-0.9 s per spawn, so wall time there says
more about contention than about the hook. Counted with
`strace -f -e trace=clone,clone3,fork,vfork,execve`, telemetry sink off:

| Path | clone-family | `execve` |
| --- | --- | --- |
| A `gh` call with no `pr` in it | 7 | 2 |
| `gh pr create` with a readable body (allow or block) | 10 | 4 |
| `pr-linkage-mcp-gate`, an MCP create (allow or block) | 11 | 4 |

Two of each `execve` count belong to [`lib/hook-stdin.sh`](../../lib/hook-stdin.sh) / [`lib/hook-git.sh`](../../lib/hook-git.sh), not to these hooks:
one `jq -e .` validating the payload and one `git rev-parse` resolving the repo
root. The gates themselves spend one batched `jq` over the whole payload, plus,
on the MCP surface only, the `git remote get-url` its origin-match scope guard
needs. A repository whose team YAML names `linkage_gate_uses_pattern` adds one
`awk` that parses it. `hooks/pr-linkage-spawn-budget.test.sh` holds these numbers as ceilings
with no headroom, and proves itself non-vacuous against three mutants.

#### Telemetry (opt-in)

The hook emits one structured
[hook-telemetry](../../docs/contracts/hook-telemetry/README.md) envelope per
run to whatever `HOOK_TELEMETRY_SINK` names. Carrying `status` (`blocked` on a
block, `ok` otherwise), `duration_ms`, and a `data` payload of labels only: the
outcome and which body form was read (`body-literal`, `body-file`,
`stdin-heredoc`, `body-substitution`). Never the PR body, the command, or a
path. Unset `HOOK_TELEMETRY_SINK` → no-op.

### `pr-linkage-mcp-gate`

The MCP-surface sibling of `pr-body-linkage-gate`: a `PreToolUse` hook on the
GitHub MCP server's `create_pull_request` / `update_pull_request` tools, which
is how cloud/remote sessions open PRs: `gh pr create` there is either absent or
refused by the cloud GitHub proxy (see
[docs/cloud-sessions.md](../../docs/cloud-sessions.md#github-mcp-tools-vs-the-gh-cli)). It
covers both the `mcp__github__<tool>` names and the
`mcp__plugin_<plugin>_github__<tool>` names of a plugin-bundled server.
It blocks only the same negated closing reference, under the same authority (a
workflow in the consuming repository's own `.github/workflows/` that matches
`linkage_gate_uses_pattern`), with the same block message. The MCP payload hands over the body as a plain JSON field, so the
Bash sibling's static-readability caveats don't apply here; the scope guards
that remain are the workflow scan above, an origin-remote match on the call's
`owner`/`repo` (another repository's PR is not this repo's policy), and an
`update_pull_request` that carries no `body` field, which changes nothing CI
already validated and passes. A `create_pull_request` with no `body` at all
is judged as an empty body and passes. Set `pr_linkage_mcp_gate_enabled` to
`false` to turn it off.

Telemetry matches the sibling's: one envelope per run (`ok`/`blocked`,
`duration_ms`, and the tool name as its only data label), only when
`HOOK_TELEMETRY_SINK` is set.

### `monitor-poll-background-gate`

A `PreToolUse` hook on the Bash tool. It blocks a Bash call with `run_in_background: true` that
runs the pull-request skill's `monitor-poll.sh` without `--once`. A background Bash command
notifies the session only when it exits, and a PR watch runs until the PR merges or closes, so
the lines it prints sit unread. The block message points at the Monitor tool, with the arming
call's `timeout_ms: 1800000` and the re-arm on the deadline notice, per §3.0.1 of the skill's
`reference/monitor-auto-watch.md`. A foreground call, a call with `--once`, and a `--snapshot` or
`--verdict` run, which exit on their own, pass. The `if` filter `Bash(*monitor-poll.sh*)` spawns
the hook only for a command whose text names the script. Set `monitor_poll_background_gate_enabled`
to `false` to turn it off.

### `worktree-add-claim`

A `PostToolUse` hook on the Bash tool. After a raw `git worktree add` it
claims **the parsed add target** (same tokenizer / `git -C` / wrapper
chdir composition as the containment sibling) with a session-distinct
reason. It does not claim every unlocked tree. Two concurrent adds
must not assign both to whichever hook runs first. `echo git worktree
add` is not a git call. `worktree-create.sh` already locks the trees it
creates; this hook is the route for the adds that bypass the helper.
Existing reasons are never rewritten. The lock is a claim other agents
can read; it does not block concurrent writes (git-worktree(1)). The hook
tells the agent only when the target already carries another session's
live claim; a successful claim adds nothing to the context.

The worktree scripts (`worktree-claim.sh`, `landed-work.sh`, `worktree-facts.sh list`)
require git 2.36.0 or newer for `git worktree list --porcelain -z`; on older git they
fail closed with a message naming the floor and the installed version.

`scripts/worktree-claim.sh report` lists unclaimed linked worktrees;
`check-enter <path> --session-id <id>` surfaces a foreign live claim and
stops; `release <path> --session-id <id>` unlocks a claim this session armed
and refuses a foreign one; `stale <path>` is a read-only test (exit 0) that a
claim's session has no live transcript on this host, which `cleanup` combines
with a merged or landed branch before offering to remove a locked worktree;
`stale --batch --repo-dir <repo>` gives the same verdict for each NUL-delimited path on stdin from
one worktree list and one transcript scan, which is how `cleanup` checks every
locked candidate at once. Set `worktree_add_claim_enabled` to `false` to turn the hook
off; the script remains the documented gate.

This hook and its `PreToolUse` sibling `worktree-add-containment-gate` are registered
with the `if` filter `Bash(*worktree *add*)`: the hook process is spawned only for a command
whose text carries `worktree` and a space, followed later by `add`, so every `git worktree add`
spelling (including `git -C <dir> worktree add`, wrapped forms, and extra
spaces between the words) reaches them, except a tab or a line continuation right after
`worktree`, which skips the hook. Every other Bash call, including
`git worktree list` and a path that merely contains `worktree`, starts neither hook
process. The same best-effort caveat applies: a command containing `$()`, a
backtick or `$VAR` spawns both processes whatever its text, since the filter cannot see
what the substitution expands to.

#### Measured cost

The two Bash-matcher worktree hooks and the `WorktreeCreate` gate, counted as kernel
process creations rather than wall time: the host that reported these hooks timing out
pays 0.3-0.9 s per spawn, so wall time there describes contention more than it describes
the hook. Counted with `strace -f -e trace=clone,clone3,fork,vfork,execve`:

| Path | clone-family | `execve` |
| --- | --- | --- |
| Either Bash hook, a `worktree` command that is not an `add` | 7 | 2 |
| `worktree-add-containment-gate`, an `add` it allows | 18 | 5 |
| `worktree-add-containment-gate`, an `add` it blocks | 18-22 | 5-7 |
| `worktree-add-claim`, a parsed `add` target | 22 | 6 |
| `worktree-create-gate`, before it reaches the placement helper | 13 | 4 |

Four of the seven creations on the not-an-`add` path belong to
[`lib/hook-stdin.sh`](../../lib/hook-stdin.sh) / [`lib/hook-json.sh`](../../lib/hook-json.sh), not to these gates: the
`hook::buffer_stdin` substitution and `hook::json_complete`'s `printf | jq -e .`. The
gates' own share of that path is one `printf '%s' "$INPUT" | jq` field read, 3 creations
and 1 `execve`. That feed is the form the library prescribes and is kept on purpose: a
here-string would cost 1 creation, but bash fills a here-string's pipe itself and
deadlocks at the pipe capacity on Git Bash (#1587), which on a hook is the timeout. The
block-path spread is the ancestor walk: a `.git`-directory target asks `git rev-parse` a
third time, and a block message that names a configured root reads the
`worktreeroot.path` key. `hooks/worktree-gates-spawn-budget.test.sh` holds these
numbers as ceilings, proves itself non-vacuous against seven mutants, one per change, and
fails when a gate feeds its payload to a reader by here-string.

### `session-end-release-claims`

A `SessionEnd` hook. It unlocks every worktree whose lock reason names the ending session (the
ownership test `worktree-claim.sh release` applies), so a claim ends with its session and never
blocks cleanup of a merged worktree. Claude Code gives all `SessionEnd` hooks one shared budget
([SessionEnd](https://code.claude.com/docs/en/hooks#sessionend)), so the hook starts a fixed handful
of processes and releases the session's own repository first. It caches the resolved worktree roots in the plugin data directory, one cache per working directory, until a git config file it read changes, the environment differs, or a day passes; a rebuild removes other directories' caches older than a day. The same script runs in the background at session start and when the working directory changes (`--warm-roots`), building that cache and releasing nothing, so the exit finds it current. It reads the lock files of the session's working repository and of every
repository with a worktree under a worktree root (the `worktreeroot.path` git config, the
`worktree_root` option, or the plugin-data default `<data-dir>/worktrees`), and leaves other sessions' claims
and reasonless locks alone. A crashed or killed session fires no `SessionEnd`; its claim waits
for `worktree-claim.sh stale`, which the reaper and `cleanup` apply. Set
`session_end_release_claims_enabled` to `false` to turn it off.

### `worktree-remove-gate`

A `WorktreeRemove` hook. When Claude Code removes a worktree the `WorktreeCreate` gate created
(a `--worktree` session exit, `ExitWorktree`, a background-session delete, a
`claude remote-control` cleanup), it hands the removal to this hook instead of running git.
The hook runs `scripts/reap-project-plugin-records.sh` for the worktree, so its project- and
local-scope plugin install records go with it, then removes the worktree with plain
`git worktree remove`. It leaves the worktree on disk and exits non-zero for uncommitted or
untracked changes (so `ExitWorktree` with `discard_changes: true` cannot discard them), an
operation in progress, a detached HEAD holding commits no ref holds, submodules, a lock whose
reason names another session, or a reap that exits non-zero; `/source-control:worktree cleanup`
then handles it. The branch is kept. This hook does not handle subagent or workflow-agent
worktrees; `/source-control:worktree cleanup` removes them. For which removals reach this hook,
see [hooks: WorktreeRemove](https://code.claude.com/docs/en/hooks#worktreeremove).

This hook stays beside Claude Code's own removal refusals, by an owner security decision
([#22634](https://github.com/melodic-software/claude-code-plugins/pull/22634)): those refusals do
not cover a lock held by a session that is not running, and Claude Code asks before it removes
unsaved work only in Manual mode
([tools reference: ExitWorktree](https://code.claude.com/docs/en/tools-reference)).

### `worktree-claim-gate`

A `Stop` hook. When the turn's final reply claims something about a whole set of worktrees
(every, all, none of, or no ... worktrees ... clean, pushed, unpushed, merged or unmerged, or
worktrees ... all ... one of those words) and the turn ran no `scripts/worktree-audit.py` through
`python3`, `python` or `py` (by name or by path) without `--root`, it blocks the stop once with
a reason naming that command. Reading or grepping the script does not count as running it. A
claim negated within its own clause (`not`, `n't`, `cannot` between the last `.`, `,`, `;` or
`:` and the claim) is not a claim; a negation in an earlier clause does not cancel it. The audit enumerates every worktree under every configured root and gives each a verdict
(dirty; pushed, in-PR-head or NOT-ON-REMOTE; the PR's state), so the reply can report only the
rows it lists. A claim inside a fenced code block passes, and so does a stop Claude Code is already
continuing for a Stop hook (`stop_hook_active`), so the hook never blocks twice in a row. It reads
the final reply from `last_assistant_message` and the turn's commands from the transcript,
backward from the end to the turn's prompt and at most 8 MiB. A claim worded without those words
("the worktrees look fine") is not caught. Set `worktree_claim_gate_enabled` to `false` to turn it
off.

## Works in any repo

- **Self-contained.** Everything else runs on `git`, `gh` (authenticated), `jq`,
  and Bash scripts bundled under `${CLAUDE_PLUGIN_ROOT}` (Git Bash on native
  Windows); `unzip` is additionally required by the CI-log fetch path
  (`fetch-failed-logs`), which exits with a remediation message when it is
  absent. Transient CI-log scratch goes to `${CLAUDE_PLUGIN_DATA}` (or
  `mktemp`).
- **Graceful degrade.** Adjacent capabilities (review agents, a simplifier,
  a verify skill, a research skill, a work-item tracker, a CI-log-audit
  agent, a GitHub-events push channel) are used when your environment
  provides them and replaced by inline guidance when absent. No phase blocks
  on a missing tool.
- **Reads your conventions, assumes none.** Commit-subject / PR-title
  convention resolves from the layered source-control config (written by
  `/source-control:setup`) first, the tracked team file
  `docs/conventions/source-control.yaml` and a gitignored
  `docs/conventions/source-control.local.yaml` personal override, merged per key,
  then the consuming project's own
  `CLAUDE.md`, rules, and hooks; branch naming, PR template, merge style, and
  bot-identity wrappers also come from the project's own `CLAUDE.md` and
  rules. Defaults (Conventional Commits, squash merge) apply only when the
  project declares nothing.

  Retired `.claude/` paths are not read (`/source-control:setup check` reports a tracked `.claude/source-control.md` as retired). Config locations across all plugins: [config locations](reference/config-locations.md).

## Requirements

- **shfmt v3.14.x (v3.14.1 or later, below v3.15.0)**, which the PR-linkage and worktree gates
  read commands through. Without it the gates deny the commands they read, naming the cause. They
  also read simple zsh words, and refuse other zsh syntax. The
  setup check warns on v3.15.0 and later, which rejects some valid bash
  ([mvdan/sh#1494](https://github.com/mvdan/sh/issues/1494)); use v3.14.x.
- **Node.js** on `PATH`, installed yourself: every hook row launches through
  `node hooks/exec-bash.mjs`, and this plugin does not count on a Claude Code install to provide
  `node`. Without `node` the hooks do not launch and the PR-linkage and worktree gates are not
  enforced. The setup `check` reports whether `node` resolves. For what Claude Code itself
  requires, see [Advanced setup: System requirements](https://code.claude.com/docs/en/setup#system-requirements).
- **The `claude` CLI** on the hooks' `PATH`, for `worktree-remove-gate`: it reaps install records
  through `claude plugin uninstall`, and without the CLI it refuses, so a worktree Claude Code
  removes stays on disk until `/source-control:worktree cleanup` removes it.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install source-control@melodic-software
```

## Configuration

`/source-control:babysit-prs` is configured through the plugin's native
`userConfig` surface, the `/plugin` dialog, or
`claude plugin install --config KEY=VALUE` for headless installs; run
`/source-control:setup` for guided check/apply. Every key is optional:
zero-config behavior is the safe tier over your own PRs under the current
repo's owner.

| Key | Type | Default / absent behavior |
|---|---|---|
| `lane_instance` | string | a random `lane-<hex>` id made once and kept in the plugin data dir, never the hostname (writer identity suffixing `babysit-loop`'s telemetry marker; must be distinct across concurrent lane instances) |
| `lane_app_slug` | string | none (the telemetry write identity comes from the token's user; set it under a GitHub App installation token so `babysit-loop` resolves `<slug>[bot]`) |
| `unattended_merge_owners` | string (multiple) | none: nothing merges after AI review without the user. This and the six keys below are trust and cost settings, read only from user or managed settings (`babysit_merge_settings.py`), never from a repository |
| `review_lane_workflows` | string (multiple) | none: no CI run counts as a review lane, so `review_venue: auto` reviews locally |
| `review_lane_checks` | string (multiple) | none: no check counts as AI review, so the merge gate holds |
| `owner_decisions_record` | string | none: no row link required (verbatim quote only) |
| `free_runner_labels` | string (multiple) | GitHub's standard hosted labels only |
| `model_leg_actions` | string (multiple) | the built-in `run-claude-cli` and `claude-code*` names only |
| `issue_status_app_login` | string | none: only a person's Work status values count |
| `pr_body_linkage_gate_enabled` | boolean | `true` (the PR-body hook above; inert in a repo with no workflow matching `linkage_gate_uses_pattern`) |
| `pr_linkage_mcp_gate_enabled` | boolean | `true` (the MCP-surface sibling; inert in a repo with no workflow matching `linkage_gate_uses_pattern`) |
| `monitor_poll_background_gate_enabled` | boolean | `true` (the background `monitor-poll.sh` hook above) |
| `linkage_gate_uses_pattern` | string (ERE) | unset: neither PR-linkage hook gates any repository; a repository's `docs/conventions/source-control.yaml` value wins |
| `babysit_watched_owners` | string (multiple) | infer the current repo's owner |
| `babysit_self_logins` | string (multiple) | your `gh api user` login (extras add to it) |
| `babysit_default_tier` | string | `safe` (explicit invocations only) |
| `babysit_merge_method` | string (picker) | `auto`: repo convention, then squash |
| `babysit_stacked_prs` | boolean | `false`: a stacked PR layer is held for a human |
| `babysit_review_trigger_phrase` | string | review-trigger module dormant |
| `babysit_review_bot_logins` | string (multiple) | review-trigger module dormant; merge gate's review-settle hold dormant |
| `babysit_review_gate_context` | string | review gate treated as absent |
| `babysit_review_settle_minutes` | number | review-settle hold dormant (pair it with `babysit_review_bot_logins`) |
| `babysit_ci_gateway_context` | string | gateway check unused |
| `babysit_extra_bot_logins` | string (multiple) | structural bot detection only |
| `babysit_extra_dependency_manager_logins` | string (multiple) | built-in dependabot/renovate dependency-manager set only |
| `babysit_approval_downgrade_logins` | string (multiple) | an approval carrying blocking-looking prose is downgraded to ignored structurally (every bot); a named login instead surfaces its own as material. Real APPROVED-state reviews and plain clean approvals are ignored regardless. |
| `babysit_skip_downgrade_logins` | string (multiple) | downgrade heuristic dormant |
| `babysit_max_quiet_recheck_seconds` | number | 14400 |
| `babysit_stuck_check_age_seconds` | number | 1800 (min age before a pending non-required check under UNSTABLE reports stuck) |
| `babysit_advisory_fix_round_cap` | number | 3 |
| `babysit_worker_concurrency_cap` | number | 10 |
| `babysit_worktree_root` | directory | `worktrees/` under the plugin data dir |
| `promotion_evidence_binding` | file | no promotion-evidence bootstrap; every promotable cell stays effective-unpromoted (absolute path to the security binding document, outside the target repository, read-only to the lane; contract: [promotion-evidence-bootstrap.md](skills/babysit-loop/reference/promotion-evidence-bootstrap.md)) |
| `promotion_evidence_root` | directory | no probe evidence root; every promotable cell stays effective-unpromoted (absolute path to the protected `--probe-evidence-root` directory, outside the target repository, read-only to the lane) |
| `promotion_evidence_source` | file | no evidence source; every promotable cell stays effective-unpromoted (absolute path to the operator-published epoch-scoped events file, outside the target repository, read-only to the lane) |
| `promotion_evidence_checker` | file | no checker; every promotable cell stays effective-unpromoted (absolute path to the autonomy plugin's `check-security-binding.mjs` from an install the operator trusts, outside the target repository, read-only to the lane) |
| `promotion_evidence_credential_roots` | string | no `--credential-roots`; an isolation proof resting on a filesystem credential probe stays unproven (comma-separated absolute paths on the probe host, each not a filesystem root, with no `..` segment, not under an ephemeral base (`tmp`, `temp`, `shm`), and outside the target repository) |
| `promotion_evidence_max_age_hours` | string | after a demotion record, no cell re-earns promotion (a positive whole number of hours the events file's `evidence.meta.json` `generated_at` may age before a re-earn read from it fails closed) |
| `worktree_root` | directory | `worktrees/` under the plugin data dir (external root for `/source-control:worktree create`; never inside a repository or a repository-discovery root) |
| `worktree_stale_days` | number | 14 (staleness threshold for `/source-control:worktree status`) |
| `worktree_reap_after_hours` | number | 48 (last-commit age past which `/source-control:worktree cleanup` proposes a safe worktree by default) |
| `leave_merged_worktree_to_reaper` | boolean | `false`: merge step 4.3 deletes the merged local branch. `true` leaves a merged branch checked out in a linked worktree, worktree and all, for `scripts/worktree-reap.sh`; set it only where that reaper runs on a schedule ([config-resolution.md](reference/config-resolution.md#yaml-keys-docsconventionssource-controlyaml)) |
| `fetch_logs_max_bytes` | number | 52428800 (CI-log ZIP size cap for `fetch-logs`) |
| `branch_issue_pattern` | string | deprecated fallback: set the `branch_issue_pattern` key in `docs/conventions/source-control.yaml` or another layer of the source-control config instead, which wins when present. Absent in both: the built-in `<type>/<N>-<slug>` (and `routine-issue-<N>`) branch-to-issue grammar; set an ERE (last capture group = the numeric GitHub issue number) for a scheme that places the number differently, e.g. `^[^/]+/([0-9]+)-` (`alice/1234-slug`) or `-([0-9]+)$` (`feat/add-widget-1234`) |
| `native_suggestions` | string (`off`, `on`) | `off`. `on`: `/source-control:pull-request` and `/source-control:babysit-prs` suggest `/autofix-pr`. A repository's `native_suggestions` in `docs/conventions/source-control.yaml` wins; a personal `docs/conventions/source-control.local.yaml` wins over that |
| `setup_inference_window` | string | `1 year` (`git log --since` window for `/source-control:setup`'s commit-history convention inference; any git-approxidate) |
| `setup_inference_recency_days` | number | 90 (recent-vs-older split boundary in the inference report) |
| `setup_inference_min_commits` | number | 50 (below this many classifiable subjects, inference widens to full history and reports low confidence) |

The commit-subject / PR-title convention is separate: run
**`/source-control:setup`** to interview your repo and write the
source-control config. Idempotent and safe to re-run. `apply layer=team`
appends the recursive `.claude/**/*.local.*` line to your `.gitignore` when it is missing, so the
personal override layer stays out of version control; `layer=local` never edits `.gitignore` and
fails with a recommendation when the personal override is exposed.
Remaining optional environment variables:

| Variable | Used by | Effect |
|---|---|---|
| `FETCH_LOGS_SCRATCH` / `FETCH_LOGS_REPO` | `fetch-logs` | Scratch dir and repo override |
| `GHX_BIN` | the plugin's bash scripts, through [`lib/gh.sh`](lib/gh.sh) | The GitHub CLI binary, a command on `PATH` or a path (a relative one resolves against the directory the script started in); unset, `gh`. A value that names no executable command warns once on stderr and falls back to `gh`. Outside CI (no `RUNNER_TEMP`) every call goes through [`lib/gh-reads.sh`](lib/gh-reads.sh), which runs that binary: one call-log line each, a conditional request for a repeated REST GET (an answered 304 does not count against the rate limit; writes are never sent conditionally or cached), and a cool-down after a rate-limited answer or a server error with a Retry-After, by the rule its header names (calls exit 75 until it ends, or while a hold file does not parse; `GHX_SE_PASS=1` lets a call through a server-error cool-down, never a rate-limit one). Its state lives in `${XDG_STATE_HOME:-~/.local/state}/source-control/` on each host: `gh-calls.v1.log` (thirteen columns, ending ms, host and token key; `gh-reads.sh --budget [resource] [--host H]` answers the last logged remaining quota from it with no request), trimmed to its newest 10000 lines past 20000, `gh-reads.path` (the newest copy's path), `gh-etag/` (entries unused for 24 h removed, held under 128 MiB), `cooldown-<pool>*`, `secondary-last` and `server-error-last`. Every call on a bash older than 4 or with no writable state folder runs plain `gh`; `GHX_ETAG=0` turns off the conditional requests. Still on the `gh` on PATH: the `monitor-poll.sh` event stream, and `target-repo.sh` and `lane-push.sh`, the copies generated from the repository's `lib/` that other scripts here run |
| `SOURCE_CONTROL_PR_EVENT_TYPES` | every `gh event listen` on a pull request, through [`lib/gh.sh`](lib/gh.sh) | Comma-separated event types that replace the default set in `GH_PR_EVENT_TYPES`. `gh` reuses a subscription only for the same resource and event types, so a set that differs from other sessions' opens a second subscription per pull request |

The plugin-scope finding-classification gate accepts extra posting identities via its
`--extra-self` flag (fed from `babysit_self_logins`), added to your
`gh api user` login; its `--self` flag still provides a full override.

### Option details

**`pr_body_linkage_gate_enabled`.** Blocks only a negated closing reference. A missing closing
line or a missing or empty `## Summary`, `## Fix`, `## Verification` or `## Related` section
passes, since CI reports those as advisory. Enforced only in a repository whose
`.github/workflows` carry a workflow matching `linkage_gate_uses_pattern`.

**`pr_linkage_mcp_gate_enabled`.** The MCP-surface sibling of `pr-body-linkage-gate`, covering
cloud and remote sessions that open PRs through MCP tools rather than `gh` (see
[docs/cloud-sessions.md](../../docs/cloud-sessions.md#github-mcp-tools-vs-the-gh-cli)). It blocks
the same negated closing reference, with the same policy scope: enforced only in a repository
whose `.github/workflows` carry a workflow matching `linkage_gate_uses_pattern`.

**`linkage_gate_uses_pattern`.** The POSIX ERE both PR-linkage hooks match against each
`.github/workflows/*.yml` and `*.yaml` file, usually the `uses:` line of the step that checks PR
bodies in CI. A repository's `linkage_gate_uses_pattern` in `docs/conventions/source-control.yaml`
wins over this value. Unset or empty, neither hook gates any repository; a pattern bash cannot
compile, or a team YAML that does not parse, turns both off with a note on stderr.

**`branch_issue_pattern`.** The last capture group must resolve to digits (`Closes #N` honors only
a numeric issue). Set it for a non-default branch scheme that places the number differently, for
example `^[^/]+/([0-9]+)-` for `alice/1234-slug` or `-([0-9]+)$` for `feat/add-widget-1234`.

**`worktree_root`.** When absent, the skill supplies the plugin data dir default explicitly rather
than reading it from the environment (it is not per-plugin in a Bash-tool subprocess). The root is
deliberately outside the repository tree and outside repository-discovery roots such as a ghq root,
which a checkout-relative default would land inside. The in-repo `.claude/worktrees/` default is
never used because the nesting invariant forbids its nested placement; that claim is stated,
measured, dated and given an expiry in exactly one place: `skills/worktree/reference/nesting-invariant.md` "The nesting
invariant, dated measurement".

**`worktree_add_containment_gate_enabled`.** The message names the external root resolved from the
`worktreeroot.path` git config key, then the `worktree_root` plugin option, then the plugin data
dir. The hook blocks only the nesting class: a conforming target passes with no advisory, and a
target it cannot resolve statically (dynamic path, prior `cd`, unreadable payload) always passes.
The nesting invariant's measurement, disputed arms and expiry live in `skills/worktree/reference/nesting-invariant.md`
"The nesting invariant, dated measurement".

**`worktree_add_claim_enabled`.** Only the parsed add target is claimed, not every currently
unlocked linked worktree. Existing lock reasons, including the `worktree-create.sh` helper string,
are never rewritten. The lock is a claim other agents can read, not a write mutex. With the hook
off, `scripts/worktree-claim.sh report` still lists unclaimed plain-add trees and `check-enter`
still surfaces a foreign live claim. The key is an on/off switch only.

**`babysit_self_logins`.** The self set drives self-comment suppression, same-login
classification, readiness-gate classification rows, the merge-gate self-exemption, and the
resolve-thread bot-only test (a self-authored reply to a bot thread does not count as a
disqualifying human participant). Which authors' PRs the queue discovers is `--author`'s job,
independent of this set.

**`babysit_intended_write_identity`.** Example drift: a bot-token mint failed and the write silently
fell back to your personal login; the cycle status surfaces an attribution-drift material finding
instead of proceeding silently. A value that is not actually a posting identity would flag every
write.

**`babysit_default_tier`.** Valid values are `safe`, `worker`, and `autopilot`.

**`babysit_autopilot_merge_tier`.** The autopilot merge tier (#476) needs a genuine approving
review from a distinct bot account. The gate merges only when every criterion holds: issue-linked,
lane-authored, no `do-not-merge` label, distinct-bot approval on the live head, and no human
blocking comment. It ships off as a deliberate operator opt-in.

**`babysit_review_settle_minutes`.** Once the window elapses the gate stops waiting. The value is a
number of minutes, fractions allowed, and must convert to at least one second.

**`babysit_approval_downgrade_logins`.** The one case the structural approval-downgrade reaches is
a review body carrying blocking-looking prose that still parses as an approval verdict (no
CRITICAL/IMPORTANT or required-fix marker). Naming a login opts its own such approvals into the
more conservative `material` bucket. A review already in the APPROVED state, or a plain clean
approval with no blocking-looking prose, is ignored regardless.

**`lane_instance`.** Follows the loop-lane convention's lane-instance identity rule. The marker is
`source-control:babysit-loop@<id>`, so each concurrently running lane instance owns its own comment
and none can overwrite another's durable state. The value must be stable across restarts and
distinct across concurrent instances; two lanes on one machine each need an explicit value. Set an
opaque id if a machine name should not be published in a public tracker.

**`promotion_evidence_binding`, `promotion_evidence_root`, `promotion_evidence_source`,
`promotion_evidence_checker`.** The resolution helper reads each from user or managed plugin
settings only, never from `--settings`, the `CLAUDE_PLUGIN_OPTION_*` mirror,
or any repository file. Contract:
[promotion-evidence-bootstrap.md](skills/babysit-loop/reference/promotion-evidence-bootstrap.md).
The binding is the binding argument of the autonomy plugin's `check-security-binding.mjs`. The
probe root is the protected evidence surface the seam resolves isolation probe transcripts against.
The checker is the autonomy plugin's `skills/setup/scripts/check-security-binding.mjs`; it decides
whether a cell is promoted, which is why it must sit outside the target repository and every lane
worktree. The optional `promotion_evidence_credential_roots`, read the same way, is the checker's
`--credential-roots`: the probe host's trusted credential locations, checked as text because they
need not exist on the lane's host. The optional `promotion_evidence_max_age_hours`, read the same
way, bounds the age of the events file a re-earn after a demotion record is read from.

**`setup_inference_min_commits`.** Still below the threshold after widening, the inference is
reported low-confidence rather than authoritative.

**`native_suggestions`.** Whether skills suggest `/autofix-pr`, a Claude Code command only you can
run (`off` by default). The layers and the invalid-value rule are in
[config-resolution](reference/config-resolution.md#yaml-keys-docsconventionssource-controlyaml). A
run called with `--unattended` never suggests it and, with the value `on`, writes
`Withheld suggestion (unattended): /autofix-pr` instead; with `off` it writes neither.

<!-- BEGIN GENERATED: plugin options. Edit plugin.json, then run scripts/sync-plugin-options-docs.py -->

### Options reference

Generated from this plugin's `.claude-plugin/plugin.json`. For how Claude Code asks for
these and hands them to the plugin, see [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration).

| Option | Type | Default | Description |
| --- | --- | --- | --- |
| `pr_body_linkage_gate_enabled` | boolean | `true` | Blocks a gh pr create or gh pr edit whose statically readable PR body carries a negated closing reference (does not close #N), which GitHub still closes on merge. A missing closing line or section is advisory and passes. On by default. A body the hook cannot read statically always passes. |
| `pr_linkage_mcp_gate_enabled` | boolean | `true` | Blocks a GitHub MCP create_pull_request or update_pull_request whose PR body carries a negated closing reference, covering sessions that open PRs without the gh CLI. On by default. Enforced only for the repository the origin remote names. |
| `linkage_gate_uses_pattern` | string | *(none)* | A POSIX ERE; the two PR-linkage hooks run only in a repository where a .github/workflows file matches it, usually the uses: line of its PR-body check. The repository docs/conventions/source-control.yaml value wins. Unset: neither hook gates any repository. |
| `branch_issue_pattern` | string | *(none)* | Deprecated fallback: set branch_issue_pattern in docs/conventions/source-control.yaml instead, which wins. A POSIX ERE whose last capture group extracts the numeric GitHub issue number from the branch name. Absent: the built-in `<type>/<N>-<slug>` (and `routine-issue-<N>`) convention. |
| `pr_open_state` | string | `"ready"` | State /source-control:pull-request create leaves a PR in. ready (default) runs the ready action's gates and flips it; draft leaves it for ready to flip later. A repository's pr_open_state in docs/conventions/source-control.yaml wins over this value; a request for a draft wins over both. |
| `review_venue` | string | `"auto"` | Who reviews a PR before the ready flip. auto (default) reviews locally only where no healthy CI lane does; local always reviews locally; ci leaves it to the CI lanes; both does both. A repository's review_venue in docs/conventions/source-control.yaml wins over this value. |
| `pr_body_preview` | string | `"post"` | Whether /source-control:pull-request shows a PR body before posting it. post (default) posts it; preview prints the body and waits for a yes, in attended runs only (unattended runs always post). A repository's pr_body_preview in docs/conventions/source-control.yaml wins over this value. |
| `pr_body_refresh` | boolean | `true` | After a push that makes an open PR's body stale (what changed, verification, Left out:), /source-control:pull-request rewrites those sections in place so the body describes the current head. On by default. A repository's pr_body_refresh in docs/conventions/source-control.yaml wins over this value. |
| `native_suggestions` | string | `"off"` | Whether skills suggest Claude Code commands only you can run, such as /autofix-pr. off (default) hides them; on shows them in attended runs. A repository's native_suggestions in docs/conventions/source-control.yaml wins over this value. |
| `fetch_logs_max_bytes` | number, *min 1* | `52428800` | Aborts a CI-log ZIP fetch larger than this many bytes. Default 52428800 (50 MiB). |
| `worktree_root` | directory | *(none)* | External root under which /worktree create places worktrees, as `<root>/<owner>-<repo>-<slug>`, a path outside every repository (on Windows, the same drive as the repo). Absent: the worktrees/ subdirectory of the plugin data dir. Never the in-repo .claude/worktrees/ default. |
| `worktree_stale_days` | number, *min 1* | `14` | Days untouched before /worktree status marks a worktree stale, and before worktree-reap.sh and worktree-cleanup.sh remove idle detached, dirty, unlanded or held-files worktrees and orphaned local branches. Default 14. |
| `worktree_reap_after_hours` | number, *min 1* | `48` | Hours since last commit before /worktree cleanup proposes an already-safe worktree for removal by default. Default 48. |
| `worktree_held_release_days` | number, *min 1* | *(none)* | Optional override for days after the newest held file last changed before worktree-reap.sh and worktree-cleanup.sh remove a held-files or no-manifest worktree after archiving its files. Unset: uses worktree_stale_days (default 14). |
| `worktree_recovery_max_archive_mib` | number, *min 1* | `1024` | Largest recovery archive the daily reaper writes before a removal; a larger one keeps the worktree with reason archive-too-large. Default 1024. |
| `worktree_recovery_min_free_percent` | number, *min 1* | `10` | Free space the recovery archive's disk must keep after writing; below it the daily reaper keeps the worktree with reason low-disk. Default 10. |
| `worktree_review_cap` | number, *min 1* | `25` | Most stranded or carried-edited review rows scripts/worktree-review-lane.sh judges in one run; the rest wait for the next run. Default 25. |
| `worktree_review_recheck_days` | number, *min 1* | `14` | Days a review lane keep verdict stands before the lane judges the worktree again; a change to the worktree re-judges it sooner. Default 14. |
| `worktree_review_publish_owners` | string (multiple) | *(none)* | GitHub owners whose repositories the review lane may push a worktree's unlanded commits to and open a PR in (held draft or ready, per the repository's worktree_review_publish_mode), after a clean secret scan. Empty (default): publishing is off; such worktrees keep reason publish-disabled. |
| `worktree_review_publish_cap` | number, *min 1* | `2` | Most branches the review lane pushes for a PR in 20 hours, failed PR creations included; a further publish answer leaves the worktree unjudged for the next run. Default 2. |
| `leave_merged_worktree_to_reaper` | boolean | `false` | When /source-control:pull-request merges a PR whose branch is checked out in a linked worktree, it leaves that worktree and branch for scripts/worktree-reap.sh to remove instead of deleting the branch itself. Off by default: the merge deletes the branch. |
| `monitor_poll_background_gate_enabled` | boolean | `true` | Blocks a Bash call that starts the pull-request skill's monitor-poll.sh with run_in_background and no --once, pointing at the Monitor tool. On by default. A foreground call, a --once call, and a --snapshot or --verdict run pass. |
| `worktree_add_containment_gate_enabled` | boolean | `true` | Blocks a raw Bash git worktree add whose resolved target lands inside a git repository (a working tree, or a .git or bare directory), naming the configured external root. On by default. A conforming target, or one the hook cannot resolve statically, passes silently. |
| `worktree_add_claim_enabled` | boolean | `true` | After a raw Bash git worktree add, locks the parsed add target with a session-distinct claim (host, session id, timestamp) so concurrent adds cannot steal each other's trees. On by default. Off leaves plain-add trees unclaimed. |
| `session_end_release_claims_enabled` | boolean | `true` | At SessionEnd, releases every worktree lock whose reason names the ending session. On by default. Off leaves a session's claims locked until the stale-lock proof clears them. |
| `worktree_claim_gate_enabled` | boolean | `true` | At turn end, blocks once when the reply claims every, all or no worktrees are clean, pushed or merged and the turn ran no scripts/worktree-audit.py, naming the command. On by default. A claim inside a fenced code block, or a stop already continued by a Stop hook, passes. |
| `babysit_watched_owners` | string (multiple) | *(none)* | GitHub owners (users or orgs) babysit-prs may act under. Absent: the current repo's owner is inferred per run. |
| `babysit_self_logins` | string (multiple) | *(none)* | Extra GitHub posting identities (for example a project bot account) added to your gh api user login to form the self set babysit-prs treats as its own. Not a discovery filter. Absent: your gh login alone. |
| `babysit_intended_write_identity` | string | *(none)* | The single GitHub login babysit-prs's own writes should land under, typically the bot posting identity; a recorded write landing under a different self login surfaces an attribution-drift finding. Set it to one of your self logins. Absent: the check is dormant. |
| `babysit_default_tier` | string | `"safe"` | Tier an explicit bare /source-control:babysit-prs invocation runs. safe (default) checks, fixes, and reports; worker adds resolving outdated bot threads and gate-proven merges; autopilot adds all authors under the watched owners. Never applies to auto-routed invocations. |
| `babysit_merge_method` | string | `"auto"` | Merge method for gate-proven merges. auto (default) uses the repository's declared method, then squash; squash, merge, or rebase forces that method when the repository declares none. |
| `babysit_stacked_prs` | boolean | `false` | Lets the merge gate merge a native stacked PR layer, which lands every open layer below it. Each of those layers must pass the same gate. Off by default: a stack layer is held for a human. |
| `babysit_autopilot_merge_tier` | boolean | `false` | Turns on the autopilot merge tier: a distinct bot account submits an approving review, then the gate merges only when every criterion holds. Off by default; PRs go to the human merge-ready list. Requires babysit_lane_logins, babysit_approver_bot_logins, and babysit_merge_block_labels. |
| `babysit_lane_logins` | string (multiple) | *(none)* | Pipeline-lane logins, for the autopilot merge tier's lane-authored criterion and for resolving outdated bot threads a lane answered on your own PRs. Absent: the merge tier refuses; the thread step uses merge.agent-identity if the PR base commit and default branch agree on it, else resolves nothing. |
| `babysit_approver_bot_logins` | string (multiple) | *(none)* | Bot logins whose approving review satisfies the autopilot merge tier's author-is-not-approver criterion. Absent: the tier (when on) refuses fail-closed. |
| `babysit_merge_block_labels` | string (multiple) | *(none)* | Labels that veto an autopilot-merge-tier merge, for example do-not-merge. Absent and undeclared in the target repository: the tier (when on) refuses fail-closed. |
| `babysit_review_trigger_phrase` | string | *(none)* | Comment phrase that requests an AI re-review (posted and recognized). Read only from this option: a target repository cannot supply it. Absent: the review-trigger module stays dormant. |
| `babysit_review_bot_logins` | string (multiple) | *(none)* | Logins of the AI review bots the trigger phrase addresses, and whose review of the live head the merge gate waits for. Absent: the review-trigger module and the merge gate's review-settle hold stay dormant. |
| `babysit_review_settle_minutes` | number | *(none)* | How long after a head appears a review bot's re-review may still be in flight; the merge gate holds an unreviewed head until the window elapses. Requires babysit_review_bot_logins. Absent: the hold stays dormant. Set it above the reviewer's observed latency. |
| `babysit_review_gate_context` | string | *(none)* | Check or status context name of the AI-review gate. Absent: the gate is treated as absent (degrade). |
| `babysit_ci_gateway_context` | string | *(none)* | Check or status context name of a CI gateway check. Absent: gateway classification unused. |
| `babysit_extra_bot_logins` | string (multiple) | *(none)* | Additional logins to treat as bots when structural detection cannot identify them. Absent: structural detection only. |
| `babysit_extra_dependency_manager_logins` | string (multiple) | *(none)* | Dependency-manager bot logins beyond the built-in dependabot and renovate set whose PRs the merge gate holds unless --allow-dependency is passed, the same as the built-ins. Absent: the built-in set only. |
| `babysit_approval_downgrade_logins` | string (multiple) | *(none)* | AI reviewer logins whose approval carrying blocking-looking prose is surfaced as a material finding instead of ignored. Every bot's such approval is downgraded to non-blocking regardless. Absent: such approvals are ignored for every bot. |
| `babysit_skip_downgrade_logins` | string (multiple) | *(none)* | AI reviewer logins whose skip or no-op review is not treated as an approval. Absent: the downgrade heuristic stays dormant. |
| `babysit_max_quiet_recheck_seconds` | number | `14400` | Longest a quiet PR may go without a worker recheck, in seconds. Default 14400. |
| `babysit_stuck_check_age_seconds` | number | `1800` | Minimum age before a pending non-required check under UNSTABLE is reported stuck (a stuck_queued or never_settling material finding). Default 1800. Orphaned status contexts with no backing run are detected structurally and ignore this threshold. |
| `babysit_advisory_fix_round_cap` | number | `3` | Per-PR cap on advisory-only fix rounds; never caps blocking defects. Default 3. |
| `babysit_worker_concurrency_cap` | number | `10` | Maximum per-PR workers dispatched concurrently in one cycle. Default 10. |
| `babysit_worktree_root` | directory | *(none)* | Root directory for babysit-managed ephemeral worktrees. Absent: the worktrees/ subdirectory of the plugin data dir. |
| `lane_instance` | string | *(none)* | Writer identity for this machine's babysit-loop telemetry, the suffix of its telemetry marker, so concurrent lane instances never overwrite each other. Absent: a random id made once and kept in the plugin data dir. Must match ^\[a-z0-9\]\[a-z0-9-\]{0,31}\$. It appears verbatim in tracker comments. |
| `lane_app_slug` | string | *(none)* | Slug of the GitHub App whose installation token this lane runs under; babysit-loop's telemetry upsert resolves its write identity as `<slug>[bot]`. Absent: the identity comes from the token's user. Must match ^\[a-z0-9\]\[a-z0-9-\]*\$. |
| `unattended_merge_owners` | string (multiple) | *(none)* | GitHub owners whose repositories /source-control:pull-request may merge after AI review without asking (merge phase 4.2.1). User or managed settings only; nothing in a repository supplies it, so a pull request cannot widen it. Absent: nothing merges without the user. |
| `review_lane_workflows` | string (multiple) | *(none)* | Reusable workflows whose runs count as a CI review lane, each as code-review=, security-review= or either= then `<owner>/<repo>/.github/workflows/<file>`. User or managed settings only, never a repository. Absent: no run counts, so every lane reads local. |
| `review_lane_checks` | string (multiple) | *(none)* | AI review lane callers and check names the merge gate accepts, each as claude-review: or claude-security-review: then `caller=<workflow path>`, `status=<check>` or `merge=<check>`. User or managed settings only, never a repository. Absent: no check is AI review, so the gate holds. |
| `owner_decisions_record` | string | *(none)* | Optional record whose line links must accompany a cost decision, as `<owner>/<repo>/<path>`. User or managed settings only; nothing in a repository supplies it, so a pull request cannot widen it. Absent: no row link is required; only the verbatim owner quote is checked. |
| `free_runner_labels` | string (multiple) | *(none)* | Runner label globs the merge gate treats as free besides GitHub's standard labels; * stands for letters, digits and -. User or managed settings only; nothing in a repository supplies it, so a pull request cannot widen it. Absent: only GitHub's standard labels are free. |
| `model_leg_actions` | string (multiple) | *(none)* | Action names besides run-claude-cli and claude-code* that start a model leg, for the merge gate's cost check; adds only. User or managed settings only; nothing in a repository supplies it, so a pull request cannot widen it. Absent: the built-in names only. |
| `issue_status_app_login` | string | *(none)* | The one GitHub App login (`<slug>[bot]`) whose Work status field values the merge gate counts like a person's, when the trusted-actors list also lists it. User or managed settings only, never a repository. Absent: only a person's values count. |
| `promotion_evidence_binding` | file | *(none)* | Absolute path to the security binding document the babysit-loop promotion-evidence seam reads, outside the target repository and lane worktrees, read-only to the lane. User or managed settings only; --settings does not count. Absent: every promotable cell stays effective-unpromoted. |
| `promotion_evidence_root` | directory | *(none)* | Absolute path to the protected --probe-evidence-root directory isolation probe transcripts resolve against, outside the target repository and lane worktrees, read-only to the lane. User or managed settings only; --settings does not count. Absent: every promotable cell stays effective-unpromoted. |
| `promotion_evidence_source` | file | *(none)* | Absolute path to the operator-published, epoch-scoped promotion-evidence events file (--evidence), outside the target repository and lane worktrees, read-only to the lane. User or managed settings only; --settings does not count. Absent: every promotable cell stays effective-unpromoted. |
| `promotion_evidence_checker` | file | *(none)* | Absolute path to the check-security-binding.mjs the seam runs, from an autonomy install the operator trusts, outside the target repository and lane worktrees, read-only to the lane. User or managed settings only; --settings does not count. Absent: every promotable cell stays effective-unpromoted. |
| `promotion_evidence_credential_roots` | string | *(none)* | Comma-separated absolute paths trusted as credential stores (--credential-roots): no filesystem root, no .. segment, none under tmp/temp/shm or inside the repository or lane worktrees. User or managed settings only; --settings does not count. Absent: credential-probe isolation proofs stay unproven. |
| `promotion_evidence_max_age_hours` | string | *(none)* | Positive whole number of hours: after a demotion record restarts the evidence window, a cell re-earns promotion only when the events file's sidecar generated_at is no older than this. User or managed settings only; --settings does not count. Absent: a demoted cell stays effective-unpromoted. |
| `setup_inference_window` | string | `"1 year"` | git log --since window /source-control:setup samples for commit-subject convention inference; any git approxidate, for example 1 year or 6 months. Default 1 year. |
| `setup_inference_recency_days` | number, *min 1* | `90` | Boundary for the recency split in /source-control:setup's convention-inference report: subjects newer than this many days are the recent bucket, weighted as the live convention when its share diverges from the older bucket. Default 90. |
| `setup_inference_min_commits` | number, *min 1* | `50` | Below this many classifiable subjects in the window, /source-control:setup widens inference to full history; still below it, the inference is reported low-confidence. Default 50. |

### How to set these

Set the options above for `source-control@<marketplace>`, replacing `<marketplace>` with the
marketplace you installed this plugin from:

- **In a session or headless:** [`/plugin` in a session](https://code.claude.com/docs/en/plugins/cli-reference#plugin-in-a-session) or
  [`claude plugin configure`](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure). The configure command is the preferred
  headless route in the [plugin-reconfiguration convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/plugin-reconfiguration/README.md), which records its limits.
- **By hand:** under [`pluginConfigs`](https://code.claude.com/docs/en/settings-reference#pluginconfigs) in your **user** settings.

Do **not** uninstall the plugin to reconfigure it: see [What an uninstall deletes and keeps](https://code.claude.com/docs/en/plugins/cli-reference#what-an-uninstall-deletes-and-keeps).
For a Claude Code release without `plugin configure`, see [Plugin install](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install).

### Upstream documentation

- [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration)
- [Plugin configure](https://code.claude.com/docs/en/plugins/cli-reference#plugin-configure)
- [Plugin install options](https://code.claude.com/docs/en/plugins/cli-reference#plugin-install)
- [Plugins and skills settings](https://code.claude.com/docs/en/settings-reference#plugins-and-skills)
- [Settings files and who they affect](https://code.claude.com/docs/en/settings#settings-files-and-who-they-affect)
- [Manage installed plugins](https://code.claude.com/docs/en/plugins/install#manage-installed-plugins)

<!-- END GENERATED: plugin options -->

## Security

- Local hooks only (the ones under [Hooks](#hooks)), no MCP servers, no telemetry
  unless you opt in (see [Telemetry](#telemetry-opt-in)), no outbound network beyond `git` and `gh`
  against the repository the session already targets. The PR-linkage gates read only the
  command or MCP payload they gate, the body file a command names, and the
  repository's own workflow directory; they run only local `git` reads
  (`git rev-parse`, and `git remote get-url` on the MCP surface), never `gh` or a
  network call. The worktree hooks run local `git worktree` commands (a claim lock,
  and in `worktree-remove-gate` unlock and remove) and `claude plugin uninstall`
  through the reap script.
- Writes to GitHub (comments, reactions, thread resolution, PR creation,
  merge) happen only inside the documented `/source-control:pull-request` phases and the
  `/source-control:babysit-prs` loop. `/source-control:babysit-prs` merges only in its explicit
  `worker`/`autopilot` opt-in tiers, and only through a deterministic merge
  gate (expected-head pin, fail-closed owner allowlist, dependency-PR and
  unprotected-repo refusals), the safe default never resolves threads or
  merges, and configuration alone can never grant an auto-routed invocation
  merge authority.
- Bundled scripts are read-only against the GitHub API except where the
  skill body documents a write.
