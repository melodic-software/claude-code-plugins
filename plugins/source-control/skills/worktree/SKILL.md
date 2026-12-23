---
description: "Manage git worktrees for parallel work: create, enter existing, status, cleanup, audit, review kept (use ExitWorktree keep to leave if EnterWorktree/ExitWorktree resolves in this session). Use on main before editing: 'create worktree', 'worktree status', 'clean up worktrees', 'orphaned worktrees'. Not for PRs: /source-control:pull-request."
user-invocable: true
disable-model-invocation: false
argument-hint: "[create|status|cleanup|audit|review] [args]"
metadata:
  workflow-stage: session
  summary: Create, inspect, and clean git worktrees for parallel sessions
---

# Worktree

**Arguments.** `[create|status|cleanup|audit|review] [args]`. Examples: `/worktree create feat/my-feature`, `/worktree status`, `/worktree cleanup [<path>...] [--dry-run]`, `/worktree audit`, `/worktree review`, `/worktree review release <path>`.

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch: `git branch --show-current`
- Worktree inventory: `git worktree list | head -30`
- Git dir: `git rev-parse --git-dir`
- Git common dir (differs from git dir inside a linked worktree): `git rev-parse --git-common-dir`

Accepted body-time/subagent Bash shapes live in [reference/gather-block.md](reference/gather-block.md). On a refused compound command, rewrite as plain separate commands (never work around with PowerShell; [isolation docs](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).

## Purpose

Front-half git worktree lifecycle (create, status, cleanup, audit, review); `/source-control:pull-request` owns the back-half. Worktrees live at an external `worktree_root` (`<root>/<owner>-<repo>-<slug>`, outside every repository and clear of repo-discovery roots like ghq; default `<plugin-data-dir>/worktrees`), never nested inside a repo tree ([reference/nesting-invariant.md](reference/nesting-invariant.md)).

## Adapting to your environment (graceful degrade)

Runs on plain `git` plus optional forge CLI ([GitHub provider reference](../../reference/providers/github/README.md)). Read consuming project `CLAUDE.md`/rules/hooks before creating or removing worktrees.

## Arguments

`$ARGUMENTS` (first token = action):

| Action | Use case |
| --- | --- |
| *(empty)* | Smart default: detect state and suggest next action |
| `create [name]` | Validate name, create at external root, run setup, work by path or `EnterWorktree(path:)` |
| `status` | Inventory all worktrees with PR status, staleness, and stranded-work axis |
| `cleanup [<path>...] [--dry-run]` | Prune orphans, remove safe/merged/stale worktrees with confirmation (named paths restrict scope) |
| `audit` | Run `status` + verify config health, orphaned plugin records, and unregistered root dirs |
| `review [release <path>]` | Judge reap `review` rows (`release`/`keep`/`publish` per `worktree_review_publish_mode` and `worktree_review_publish_owners`; never deletes; [context/review.md](context/review.md)) |

## Action: Smart Default (empty args)

1. Check `git rev-parse --is-inside-work-tree` (outside repo → note `status`, `cleanup`, and `audit` still work cross-repo).
2. Detect branch (`git rev-parse --abbrev-ref HEAD`) and linked worktree (`--git-dir` ≠ `--git-common-dir`).
3. Guide: on default branch → suggest branch or `/source-control:worktree create`; in worktree/feature branch → show branch, commit, and associated PR (suggest next `/source-control:pull-request` phase).
4. Check `bash "${CLAUDE_PLUGIN_ROOT}/scripts/lib/worktree-facts.sh" list <repo>` for prunable/merged worktrees → suggest `/source-control:worktree cleanup`.

## Action: `create [name]`

Full procedure: [context/create.md](context/create.md). Safety invariants:

- **Use shared helper, never `EnterWorktree(name:)`** (in-repo `.claude/worktrees/` violates [nesting-invariant.md](reference/nesting-invariant.md)). Write `${user_config.worktree_root}` and `${CLAUDE_PLUGIN_DATA}` via `Write` tool to temp files (never shell-parse raw `${user_config.*}`) and pass `--fallback-root-file` + `--data-root-file` ([context/create.md#create-the-worktree](context/create.md#create-the-worktree)). On non-zero helper exit (e.g. exit 3 = unusable/in-repo/cross-drive root), surface guidance and stop; never silently fall back to `EnterWorktree(name:)`.
- **Substitute placeholders in `context/` files:** `<scripts-dir>` = `${CLAUDE_PLUGIN_ROOT}/scripts`, plus literal `${CLAUDE_PLUGIN_DATA}` and `--session-id "${CLAUDE_SESSION_ID}"` (Pass this session's id on every direct helper invocation. Stop if `${CLAUDE_SESSION_ID}` or `${CLAUDE_PLUGIN_DATA}` is unexpanded; [manifest reference](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves), [probe records](reference/native-worktree.md#probe-records-behind-the-create-and-sandbox-rules)).
- **Run Workspace environment `setup`** from fetched default branch through Bash inside the new worktree (`WORKSPACE_ID`, `WORKSPACE_ROOT`; skip for untrusted input; [context/create.md#workspace-environment-setup](context/create.md#workspace-environment-setup)).
- **Explicit path vs `EnterWorktree(path:)`:** if the worktree root is already in session working dirs (`additionalDirectories`), or headless/background/auto-mode, work by explicit path (`git -C <path>`) without `EnterWorktree` ([docs](https://code.claude.com/docs/en/worktrees#ask-claude-to-create-a-worktree)). Otherwise call `EnterWorktree(path: "<printed-path>")` as the final action.
- **Orchestrated provisioning:** resident orchestrators (`/work-items:work` (if enabled)) never call `create` (`EnterWorktree` moves the orchestrator); workers run `worktree-create.sh` directly with the full interactive flag set (`--session-id "${CLAUDE_SESSION_ID}"`, `--fallback-root-file`, `--data-root-file`, plus `--repo-dir <toplevel>`, and `--base-ref head` if `worktree.baseRef=head`) or `git worktree add` + `scripts/worktree-claim.sh claim <path> --session-id "${CLAUDE_SESSION_ID}"`, then run `setup` and work via `git -C <path>`.
- **Claim gate before writing in an existing worktree:**

```bash
bash "${CLAUDE_PLUGIN_ROOT}/scripts/worktree-claim.sh" check-enter <path> --session-id "${CLAUDE_SESSION_ID}"
```

Exit `0` = owned/non-worktree; exit `3` = `UNCLAIMED` (`claim <path> --session-id "${CLAUDE_SESSION_ID}"`); exit `4` = `FOREIGN CLAIM` → stop (after a handoff/`/clear`, run `handover` per [context/create.md#resuming-a-handoff](context/create.md#resuming-a-handoff) first).

## Action: `status`

Collect facts with `bash "${CLAUDE_PLUGIN_ROOT}/scripts/lib/worktree-facts.sh" list <repo>` (never parse porcelain by hand), forge PR status, last-commit dates, and `${CLAUDE_PLUGIN_ROOT}/scripts/landed-work.sh`, then classify per [context/status.md](context/status.md) (`worktree_stale_days`: `${user_config.worktree_stale_days}`, default 14; `worktree_reap_after_hours`: `${user_config.worktree_reap_after_hours}`, default 48). Outside a repo: [cross-repository mode](context/status.md#outside-a-repository-cross-repository-mode). Classify the **Work** axis first: unpushed unlanded commits = `stranded` (`unknown` is treated as `stranded`, never safe).

## Action: `cleanup [<path>...] [--dry-run]`

Full 5-step procedure and unattended one-script bulk cleanup (`${CLAUDE_PLUGIN_ROOT}/scripts/worktree-cleanup.sh`, sharing settings, lock, 4-source in-use check, age, 14-day `worktree_stale_days` aged-removal rubric with recovery ref + tracked/untracked archive, and recovery retention with `worktree-reap.sh`): [context/cleanup.md](context/cleanup.md) (`--dry-run` mutates nothing; explicit `<path>` restricts scope; removal deletes the worktree folder including ignored files; a bare `cleanup` in a session that created, entered, or merged a PR from one worktree asks target worktree vs whole repo per [context/cleanup.md#scope-explicit-paths-or-the-whole-repository](context/cleanup.md#scope-explicit-paths-or-the-whole-repository)). Safety invariants:

- **Stranded-work guard:** Never remove a worktree, and never run or emit its `git branch -D`, while its work is stranded (or `unknown`). Offer `git -C <path> push -u origin HEAD` first; override requires explicit per-worktree `--acknowledge-stranded` (never bare `--force`). Unattended `worktree-reap.sh` / `worktree-cleanup.sh` apply the owner-approved `worktree_stale_days` (default 14d) aged-removal policy only after writing a 90-day `refs/reaped/*` recovery ref and 30-day tracked+untracked archive, stay inside configured roots unless `--repo-dir` widens scope, and archive aged non-empty unregistered folders and loose files under roots (30-day retention) before removal.
- **Lock respect:** helper-created worktrees are locked; propose a locked worktree only when `worktree-claim.sh stale <path>` exits 0 (reap age never overrides live locks; never `--force --force`).
- **Step 4a teardown order (only after confirmation + guards clear):** stop worktree-rooted file-lock processes/build servers → run default-branch Workspace environment `down` → reap project-scope plugin install records via `${CLAUDE_PLUGIN_ROOT}/scripts/reap-project-plugin-records.sh --worktree-path <path>` (only on active teardown, never on bare path non-resolution; never `-s user`, `--prune`, or hand-editing `installed_plugins.json`; report non-zero exit without escalating) → remove worktree (never swallow stderr with `2>/dev/null`) → verify physical deletion. Orphaned-directory removal applies strictly to verified `empty` or `husk` (`.git` file pointing to gone `<common>/worktrees/<name>` under live `<common>`, nothing else); live trees with moved main clones stay `unknown`.
- **Step 4b `git branch -D` + self-removal:** run inline on Linux/macOS after confirmation + guard pass; emit for the user on Windows or when a hook blocks (never bypass hooks).

## Action: `audit`

Periodic infrastructure health check ([context/audit.md](context/audit.md)): Step 1 runs `status` (leading with stranded work); Step 2 checks config health (`delete_branch_on_merge`, `worktreeroot.path`, gitignored-file propagation); Step 2b reports orphaned plugin install records across 4 buckets (*live here*, *live elsewhere*, *candidate orphan*, *other project records*, **report-only, never reaps**; test both repo registration and `git -C <path> rev-parse --is-inside-work-tree` so other repos' live worktrees under the shared root are never mislabeled orphans); Step 2c runs `${CLAUDE_PLUGIN_ROOT}/scripts/worktree-root-scan.sh` (`empty`/`husk` go to `cleanup`; others report-only).

## Sandboxed sessions

When Bash runs sandboxed ([reference/native-worktree.md](reference/native-worktree.md)), this section overrides the `create`/`cleanup`/Boundary rules prohibiting `EnterWorktree(name:)` or `ExitWorktree(action: "remove")`:

- **Require a git repo** (else stop).
- **Create:** resolve `worktree.baseRef` (stop if `head` is needed; hook uses `fresh`), follow [context/create.md](context/create.md) name validation + explain block, call `EnterWorktree(name: "<validated name>")` (`WorktreeCreate` hook creates/claims at external root; [WorktreeCreate](https://code.claude.com/docs/en/hooks#worktreecreate), [reference/native-worktree.md](reference/native-worktree.md)), then run Workspace environment `setup` (report failure without retrying).
- **Commit** from inside the entered worktree, never `git -C <worktree>` from main ([reference/native-worktree.md](reference/native-worktree.md)).
- **Remove** only the worktree this session created via `EnterWorktree(name:)`: run read-only stranded-work + carried-file guards → `down` → `ExitWorktree(action: "remove")` (`WorktreeRemove` hook reaps/removes; skip Bash reap; [WorktreeRemove](https://code.claude.com/docs/en/hooks#worktreeremove), [clean up worktrees](https://code.claude.com/docs/en/worktrees#clean-up-worktrees)). If guard keeps it and push fails in sandbox, leave via `ExitWorktree(action: "keep")` and report. Report other candidates and sandbox-refused `git branch -D` for an unsandboxed session.

### The nesting invariant, dated measurement

Worktrees are never nested inside any repository's tree. Measured basis and expiry live in [reference/nesting-invariant.md](reference/nesting-invariant.md).

## Boundary, the built-in `EnterWorktree` and `ExitWorktree` tools

When built-in worktree tools resolve in this session, a request to "make a worktree" can reach
either a tool or this skill.

- **`EnterWorktree` (built-in tool)**: creates an in-repo worktree by name or enters one by
  `path` ([EnterWorktree tool behavior](https://code.claude.com/docs/en/tools-reference#enterworktree-tool-behavior)).
  The model invokes it; the person does not.
- **`ExitWorktree` (built-in tool)**: leaves a worktree session; Routing below says which `action`
  this skill passes. What `remove` deletes, when it asks first and when it keeps a worktree another session uses:
  [clean up worktrees](https://code.claude.com/docs/en/worktrees#clean-up-worktrees).
- **This skill (marketplace plugin).** Creates the worktree at an external root through the
  shared helper, then works in it by explicit path or enters it with `EnterWorktree(path:)`;
  checks the session claim before writing in an existing worktree; owns `status`, `cleanup`, and
  `audit`.

**Routing.** When `ExitWorktree` resolves in this session, use it with `action: "keep"` to leave a
worktree. Use this skill to create a worktree, and never `EnterWorktree(name:)`, which places it
inside the repository (see the nesting invariant above). Entering a worktree that already exists
also goes through this skill: run the claim gate above (`check-enter`), then work in it by
explicit path when the worktree root is a working directory of the session, else, when
`EnterWorktree` resolves in this session, call `EnterWorktree(path:)` as the final action.
Removing a worktree is `cleanup`: this skill enters by `path`, and `ExitWorktree` will not remove
a worktree entered that way.

**Mutation gate.** `EnterWorktree` and `ExitWorktree` change the session's working directory, so
each is the final action of its step. `ExitWorktree` with `action: "remove"` deletes a worktree
and its branch, so this skill never passes it. Only `cleanup` deletes a worktree, under its own
confirmation.

**Availability is never assumed.** This section states what to do when a tool resolves in this
session, never that it is present. The four-part records live in
[reference/native-worktree.md](reference/native-worktree.md).

## What this skill does not do

- Does not merge/close PRs (only pushes stranded branches or `review` `publish` PRs; `/source-control:pull-request` owns back-half).
- Does not commit/stage code (`/source-control:commit`) or run CI/build/test/lint.
- Does not delete remote branches or touch `-s user` / `--prune` / `installed_plugins.json`.
- Does not enforce branch naming (surfaces repo convention, default `<type>/<kebab-description>`).

## Integration Points

- `/source-control:pull-request merge` transitions worktrees without removing them; `cleanup` removes merged worktrees.
- `/source-control:pull-request create` suggests `worktree create` when on default branch.
- Recurring maintenance items can run `/source-control:worktree audit`.

## Related

- Back-half PR lifecycle once work is on the branch: /source-control:pull-request.
- Commit changes in the worktree: /source-control:commit.

## Graceful Degradation

- **Forge CLI unavailable:** `status`/`cleanup` use git-only data noting "Forge API unavailable. PR status unknown."
- **Outside a git repo:** `status`/`audit` run `${CLAUDE_PLUGIN_ROOT}/scripts/worktree-discover.sh --project-dir "${CLAUDE_PROJECT_DIR}"`; `cleanup` groups by owning repo behind one confirmation via `git -C <owning-repo>`; `create` exits "Not in a git repository."
- **Invalid/unexpanded config:** `worktree_stale_days` defaults to 14, `worktree_reap_after_hours` to 48.
- **No worktrees:** `status` reports "No linked worktrees found."; `cleanup` reports "Nothing to clean up."
