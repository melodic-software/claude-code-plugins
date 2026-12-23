# Worktree `audit`: configuration health checks and findings presentation

`<scripts-dir>` is the scripts directory resolved in SKILL.md. This file is read as raw bytes, so substitute that resolved absolute path for `<scripts-dir>` before a command reaches Bash.

Full detail for `/source-control:worktree audit`. SKILL.md carries the headline and Step 1 (run `status` internally); this file carries the Step 2 configuration-health checklist, Steps 2b and 2c, and the Step 3 findings presentation.

**Outside a repository**, Step 1 runs `status` in its cross-repository mode ([status.md § Outside a repository](status.md#outside-a-repository-cross-repository-mode)), keeping the `worktree-discover.sh` rows. Run Step 2's per-repository checks once for each `repo` row whose linked count is above 0, with `<repo>` set to it (the `.worktreeinclude` check reads that repository's root). Step 2b's "resolved worktree root" is every `root` row. Step 2c runs once per `root` row, with `--root <root>` and every `repo` row as a `--repo-dir`. Present findings grouped by repository.

## Step 2: Check configuration health

| Check | How | Expected |
|-------|-----|----------|
| `delete_branch_on_merge` | Read the repository's `delete_branch_on_merge` setting ([GitHub](../../../reference/providers/github/README.md#branch-rules)) | `true` recommended: remote branches auto-delete on merge, so cleanup only handles local branches |
| Worktree root convention | `bash "<scripts-dir>/worktree-root-doctor.sh" --repo-dir <repo>` | Exit 0. The doctor makes the `worktreeroot.path` / `includeIf` silent-failure classes loud (misfiring conditions, missing include files, parse-order shadowing, a root inside a repository) and names which rule supplied this repository's root; report each `warn:`/`error:` line as a finding. Convention: [reference/worktree-root-convention.md](../../../reference/worktree-root-convention.md) |
| Gitignored-file propagation | Check whether a `.worktreeinclude` file exists at the repo root | Optional. Suggest when the project keeps local secrets/config in gitignored files (e.g. `.claude/settings.local.json`). Under this plugin's `WorktreeCreate` hook the copy is the hook's job, and `worktree-create.sh` does it. Pointer: [worktrees: copy gitignored files into worktrees](https://code.claude.com/docs/en/worktrees#copy-gitignored-files-into-worktrees) |
| Project worktree hooks | If the project registers `WorktreeCreate` / SessionStart setup hooks in its settings, confirm they are present as its docs expect | Per project convention. Skip when the project has none |
| Stray main `commondir` | Check whether the main checkout's `.git` directory holds a `commondir` file. The main checkout is the first row of `git -C <repo> worktree list`; a linked worktree's own git dir holds a `commondir` by design, and that file is not this check's | Absent. While it exists, `EnterWorktree(path:)` fails with `fatal: not a git repository: '/dev/null/not-a-git-repository'` and `worktree-create.sh` refuses (exit 4). Report the path and the fix: confirm `git worktree list` runs, remove the file, confirm the list still runs |
| Stale metadata | `bash "<scripts-dir>/lib/worktree-facts.sh" list <repo>` shows `prunable=no` on every row | Clean. Otherwise suggest `git worktree prune` via `/source-control:worktree cleanup` |
| Worktree nested in another repository | The `worktree-root-doctor.sh` run above: for each registered worktree it walks up from the path and emits an `error:` line when an ancestor is the work tree of a repository with a different git common dir | No such `error:` line. A worktree inside its own repository's tree, or under the resolved worktree root, is not flagged; a missing or unreadable ancestor ends the walk without failing the audit. The line names the owning repository, the containing repository and the `git worktree remove` command; report it and emit the command, never run it |
| Claim liveness | `bash "<scripts-dir>/worktree-claim.sh" report --repo-dir <repo> --root <resolved worktree root>` | Exit 0. Every linked worktree carries a lock reason (a claim other agents can read). Exit 1 lists each `UNCLAIMED` path: a plain `git worktree add` that bypassed `worktree-create.sh`. Claim with `worktree-claim.sh claim <path>` or leave it reported; do not rewrite an existing helper reason. The final stderr line, `N unclaimed outside the worktree root <root>`, is the placement count to report beside the unclaimed total |
| Unregistered directories under the worktree root | `bash "<scripts-dir>/worktree-root-scan.sh" --repo-dir <each canonical repo>`, reported per Step 2c | Zero rows with `proposed` = `yes` |
| Orphaned plugin install records | `claude plugin list --json`, project- and local-scope records grouped by `projectPath`, classified per Step 2b (which requires a **liveness** test, not just registration in this repository, since the worktree root is shared across repositories) | Zero paths in the `candidate orphan` bucket |

## Step 2b: Orphaned project- and local-scope plugin install records

`cleanup` reaps these at teardown, but only for a teardown it performs. A worktree Claude Code
removes itself (a `--worktree` session exit, `ExitWorktree`, a background-session delete) is reaped
by this plugin's `WorktreeRemove` hook (`hooks/worktree-remove-gate.sh`), which leaves the worktree
on disk when it has uncommitted or untracked work or the reap fails. Subagent and workflow-agent
worktrees are not: Claude Code keeps them and runs no `WorktreeRemove` hook, so they stay until
`cleanup` removes them. Pointer: [hooks: WorktreeRemove](https://code.claude.com/docs/en/hooks#worktreeremove).
Every worktree removed any other way left its records behind, and they accumulate indefinitely
because nothing else reaps a record whose path is gone. Audit makes them visible.

**Read-only. This step reports; it never removes a record.** A project-scope record for a live
repository on an unmounted network share or detached external volume is indistinguishable from a dead worktree to a bare existence check, so nothing here may act
on path non-resolution.

Collect (enumeration is cwd-independent, measured in [fixtures/README.md](../fixtures/README.md)
§ `project-scope-reap-probe.sh`):

```bash
claude plugin list --json | jq -r '
  (if type=="object" then (.installed // .plugins // []) else . end)
  | map(select(.scope=="project" or .scope=="local"))
  | group_by(.projectPath)
  | map({path: .[0].projectPath, count: length, scopes: ([.[].scope] | unique), marketplaces: ([.[].id | split("@")[1]] | unique)})
  | .[] | [.path, (.count|tostring), (.scopes|join("+")), (.marketplaces|join(","))] | join("\t")' | tr -d '\r'
```

**Precondition: check this first, and stop the step if it fails.** Confirm the resolved worktree
root itself exists as a directory right now. If not, the volume holding every worktree is detached
or unmounted, and *every* path under it would classify as orphaned on identical evidence. Report
"orphaned-record check unavailable: the worktree root `<root>` does not resolve" and offer nothing.
A merely empty root differs from an absent one; only the absent root poisons the whole
classification.

Classify each path into exactly one of four buckets, and never merge them:

| Bucket | Test | Reported as |
|---|---|---|
| **live here** | the path is in **this** repository's `git worktree list`, compared *normalized*: the record spells the path natively (backslashes on Windows) while `git worktree list` prints forward slashes, so unify separators and fold case on Windows, exactly as `scripts/reap-project-plugin-records.sh`'s `norm_path` does | not a finding |
| **live elsewhere** | the path resolves to a directory **and** `git -C <path> rev-parse --is-inside-work-tree` prints `true` | **not a finding.** Count it and move on |
| **candidate orphan** | under the resolved worktree root, **and** both tests above failed | reported, with the gated remedy below |
| **other project records** | not under the resolved worktree root | listed, labeled *not this plugin's lifecycle*; a path that does not resolve gets the same gated remedy, with the caveat below |

**The `live elsewhere` bucket is not optional, and it is the one an implementation drops.** The
worktree root is shared: `create` places worktrees at `<root>/<owner>-<repo>-<slug>`, one root
serving every repository on the machine ([reference/worktree-root-convention.md](../../../reference/worktree-root-convention.md) owns the root key;
`scripts/worktree-create.sh` owns the `<owner>-<repo>-<slug>` naming). So most paths
under that root belong to **other repositories' live worktrees**, and "not in *this* repository's
`git worktree list`" is true of every one. Classifying on that test alone would report another
repository's active worktree as dead and hand it a destructive remedy. The registration test is
scoped to one repository; the liveness test is not, which is why both are needed.

The fourth bucket exists because this plugin owns worktree lifecycle and nothing more. A record for
another project's checkout may be current, including one whose volume is not mounted right now,
so this skill never judges it dead: it offers the gated remedy for a path that does not resolve
only so the person can confirm it, with the caveat that an unmounted volume looks the same.

**What the `candidate orphan` bucket cannot tell you, and must say so.** It is reached by two
failures, not positive evidence of death. Three different live things fail both tests exactly as a
deleted worktree does, and every row must carry all three as its caveat, never "these are dead":

- a path on an **unmounted network share** or a **detached external volume**;
- **another lane's live worktree whose main clone has been moved, deleted, or unmounted**: it still
  holds all its work and still carries its `.git` file, but `rev-parse` fails, which is the case
  [cleanup.md](cleanup.md) Step 4a guards against;
- any directory whose contents nobody has accounted for.

So before confirming a row, check it as `cleanup` does. **Strip every trailing separator from
the path first**, then: not a symlink, no `.git` entry, empty. The normalization is required:
`test -L "<path>/"` resolves through the link and answers about its target, so one trailing
character turns the symlink check into a silent pass ([cleanup.md](cleanup.md) Step 4a carries the
measurement). Strip every trailing separator the platform recognizes, as `cleanup` does, never a
single `${path%/}` pass; off Windows a trailing `\` is a legal filename byte and must
survive, or the checks and remedy point at a different sibling path:

```bash
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*) while [[ "$path" == */ || "$path" == *'\' ]]; do path="${path%?}"; done ;;
  *)                    while [[ "$path" == */ ]]; do path="${path%?}"; done ;;
esac
```

Require the user to confirm each path individually before anything is run.

**The remedy, emitted for the user to run, never inline.** No audit recreates a path; the user
runs the remedy on each confirmed path. The remedy must run from the recorded directory, as
measured for project scope in [fixtures/README.md](../fixtures/README.md) under
`project-scope-reap-probe.sh`; `-s local` is unmeasured and treated the same.
For the uninstall command's scope flags and options, see
[plugin uninstall](https://code.claude.com/docs/en/plugins/cli-reference#plugin-uninstall). The remedy:

```bash
# Only paths the user has individually confirmed are dead worktrees — not another
# repository's live worktree, not an unmounted share, not a detached volume.
bash "<remedy>" "<path>" ["<path>" ...]
```

**Substitute `<remedy>` with the resolved absolute path** to
`scripts/reap-orphaned-plugin-records.sh` before presenting this, and pass only the confirmed
paths, in the order to reap them, using the resolved path rather than emitting
`${CLAUDE_PLUGIN_ROOT}` here: that variable is set for the tooling that runs this skill, not in the
user's shell, so a pasted command carrying it expands to `/scripts/…` and exits 127. Pointer:
[plugin manifest reference: where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves).

For each path, in order, the script runs: plain `mkdir`,
`cd` into it, `scripts/reap-project-plugin-records.sh --worktree-path <path> --dry-run`, the same
call without `--dry-run`, removal of the path's `.claude`, back out, and `rmdir`. It prints a result
per path and stops at the first failure, naming the path and the step. Its guards:

- Plain `mkdir`, never `mkdir -p`: it **fails** if the directory already exists, the one mechanical
  stop left if the classification above was wrong; `-p` would no-op on a live directory and carry
  on into the reap. A path whose parent is missing fails here too, with a message
  pointing at #7461.
- If the reap exits non-zero, whether some record survived (exit 1) or the CLI was unavailable
  (exit 3), the directory is **left in place**, since deleting it would put the surviving records
  back out of reach. The `--dry-run` pass runs first and prints what the second call will remove.
- It removes only the directory it created.

The helper refuses unless the directory it is standing in is the one named, and it never touches
`installed_plugins.json` directly.

## Step 2c: Unregistered directories under the worktree root

Run the scan with one `--repo-dir` per canonical repository whose worktrees share the root, so a
directory another repository owns classifies as `live` instead of a proposal. Exit 3 means the root
does not resolve (an unmounted drive): report "root scan unavailable" and offer nothing.

```bash
bash "<scripts-dir>/worktree-root-scan.sh" [--root <root>] --repo-dir <repo> [--repo-dir <repo> ...]
```

Report each row (`<path>`, `<class>`, `<proposed>`) by class:

| Class | Meaning | Handling |
|---|---|---|
| `empty` | no entries | proposed for removal through [cleanup.md](cleanup.md); the user confirms each path |
| `husk` | `.git` file naming `<common>/worktrees/<name>`, that admin dir gone while `<common>` is still a repository: git dropped the registration | `proposed` `yes` (the `.git` file is the only entry): proposed for removal through cleanup, after the file-lock release in [cleanup.md](cleanup.md) Step 4a. `proposed` `no` (other content, possibly uncommitted work): reported only |
| `foreign` | content and no `.git` | reported only |
| `live` | inside a live work tree, usually another repository's | reported only |
| `symlink` | a symlink | reported only |
| `unknown` | a directory that cannot be listed (no read permission), or any other `.git` entry: its gitdir exists but `rev-parse` fails, or `<common>` is gone (main clone moved, deleted or unmounted: a live worktree, recoverable with `git worktree repair` from the recovered clone) | reported only |

Read-only: neither the scan nor this step removes anything.

## Step 3: Present findings

```markdown
## Worktree Audit

### Infrastructure
| Check | Status |
|-------|--------|
| delete_branch_on_merge | OK (enabled) |
| Worktree root convention | OK (worktreeroot.path supplied by includeIf "gitdir/i:~/work/") |
| .worktreeinclude | SUGGEST: gitignored local settings exist but no .worktreeinclude |
| Stale metadata | OK (none prunable) |
| Nested in another repository | OK (none) |
| Claim liveness | 2 unclaimed, 1 outside the worktree root |
| Unregistered root directories | 2 proposed for cleanup (1 empty, 1 husk); 1 foreign reported only |
| Orphaned plugin install records | 108 records, 8 marketplaces, 1 candidate-orphan path (0 live elsewhere, 0 other project paths) |

### Worktree Health
- 3 worktrees total
- 1 stranded (4 commits at risk): push before any cleanup
- 0 unproven (Work axis unavailable)
- 0 in-progress: cleanup refuses (sequencer / conflict state dies with the directory)
- 0 dirty: cleanup refuses (uncommitted edits, or status unreadable)
- 1 stale (> 14 days, no PR): consider `/source-control:worktree cleanup`
- 0 prunable

### Recommendations
- Push the stranded worktree's branch: `git -C <path> push -u origin HEAD`
- Create `.worktreeinclude` with your local-settings pattern for automatic propagation
- Run `/source-control:worktree cleanup` to remove the stale worktree
- 108 plugin install records name `<candidate-orphan-path>`: under your worktree root, not registered
  here, and not a live work tree of any repository right now. That is two negatives, not proof of
  death. Confirm it is not an unmounted share or a detached volume before acting. `cleanup` reaps
  records only at a teardown it runs; these came from a removal it did not run. Removing them needs the directory recreated. The
  commands are in Step 2b, and they are yours to run, not the audit's.
```

Every stranded row contributes its unpushed commits to "commits at risk", including `superseded` and `unknown` rows, so the count and the figure cover the same rows; a row whose `unpushed` is `?` is named as unknown, never added as zero. Stranded and unproven counts lead the health list and are reported even when zero: a class shown only when non-zero is indistinguishable from one never measured, and "the Work axis could not be computed" is exactly what an audit must not swallow. `in-progress` and `dirty` follow for the same reason: `/worktree cleanup` refuses both, and `in-progress` is invisible to `git status --porcelain`, so nothing else in the audit surfaces it unless named here.
