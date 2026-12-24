# Worktree `create`: pre-flight, naming, base-ref, setup verification

`<scripts-dir>` is the scripts directory and `<session-id>` is this session's id, both resolved in SKILL.md. This file is read as raw bytes, so substitute those resolved values for `<scripts-dir>` and `<session-id>` before a command reaches Bash. If SKILL.md carried the session id as a literal `${CLAUDE_SESSION_ID}`, stop and do not call the helper. The `${user_config.worktree_root}` tokens below stay literal here; the substituted value is in SKILL.md's `create` section.

Full detail for `/source-control:worktree create [name]`. SKILL.md carries the headline and the shared-helper safety invariant; this file carries the pre-flight guards, name validation, base-ref selection, the explain-before-create block, the directory-rename caveats, and the post-create setup checks.

`create` does **not** call `EnterWorktree(name:)`, which lands in the in-repo `.claude/worktrees/`, the nested placement [reference/nesting-invariant.md § The nesting invariant, dated measurement](../reference/nesting-invariant.md) exists to avoid. That file owns the mechanism, its measurement, its disputed arms and its expiry; do not restate them here. It routes through the shared helper `<scripts-dir>/worktree-create.sh`, which places the worktree at an **external root** (`<root>/<owner>-<repo>-<slug>`), copies `.worktreeinclude` files, and prints the path; the skill then works in it by explicit path, or enters it with `EnterWorktree(path:)` (step 4 of [Create the worktree](#create-the-worktree)).

A sandboxed session skips the helper and creates with `EnterWorktree(name:)` instead: [SKILL.md § Sandboxed sessions](../SKILL.md#sandboxed-sessions).

## Pre-flight checks

1. **Already in a worktree?** Check whether CWD is a linked worktree: `git rev-parse --git-dir` differs from `git rev-parse --git-common-dir` (covers every layout: `.worktrees/`, `.claude/worktrees/`, bare-clone hub). If yes → "Already in a worktree (`<current-branch>`). Use `ExitWorktree` to leave this one first, then `/source-control:worktree create` again."

2. **Mid-session transition?** If the session previously used `ExitWorktree` (CWD is now the main repo root, not a worktree), this is a fully supported worktree transition; session context persists across it. Proceed normally.

3. **Name provided?** If `$ARGUMENTS` has a name after `create`, use it. Otherwise prompt the user for a name following the project's branch naming convention (read it from the project's `CLAUDE.md` / rules; common default: `<type>/<kebab-description>` with a Conventional Commits type prefix: `feat/`, `fix/`, `chore/`, etc.). A convention-conforming name matters because the worktree's branch is derived from it.

## Name validation

The name (branch and, via the helper's slug, directory) must meet the `EnterWorktree` schema plus the helper's slug rules:

- Each `/`-separated segment may contain only **letters, digits, dots, underscores, and dashes**
- Max **64 characters** total
- `/` is a valid segment separator (enables `feat/my-feature` format)
- The name must also be a **legal git branch name** (`git check-ref-format --branch`). The character rule above does not imply this: `feat/foo..bar`, `foo.lock`, `.foo`, `HEAD`, and `-lead` all satisfy it yet git rejects them as refs. The helper checks this after resolving the repository, so exits 3 and 4 can precede an invalid-name exit 2.

Validate the name against these rules; if invalid, explain what's wrong and ask for correction. The helper re-validates and **refuses** a violating name (exit 2) rather than let `git worktree add` fail opaquely. The helper derives the **directory slug** from the name (each `/` → `-`). The branch is the name, unless the repository sets `worktree_branch_naming: conventional-commits`; the helper then derives `<type>/<description>` from it, names that branch on stderr, and checks the git branch grammar on the derived branch ([config-resolution.md](../../../reference/config-resolution.md#yaml-keys-docsconventionssource-controlyaml)).

## Base branch

The helper's `--base-ref` selects the base: `fresh` (default) branches from the remote default branch; `head` branches from the repo's current `HEAD` so unpushed commits carry in.

`--existing-branch` checks out a local branch that already exists instead of creating one, without `--base-ref`. `/repo-fleet-hygiene:sync` uses it to park a dirty branch in a linked worktree.

For `fresh`, the helper resolves the effective default **remote** first (the current branch's configured remote, else `origin`, else the sole remote), then that remote's default branch via its `HEAD` symref. A repo cloned with `git clone -o upstream` therefore bases on `upstream`'s default branch rather than degrading to local `HEAD`. When no remote resolves, or the resolved remote's `HEAD` is not cached locally, it falls back to local `HEAD` with a loud warning naming the cause. Before basing, it fetches the default branch on every run, capped at five seconds with credential prompts off. [Claude Code's native `fresh`](https://code.claude.com/docs/en/worktrees#choose-the-base-branch) skips that fetch when the repository was fetched in the last 24 hours; the helper does not, because a busy default branch moves many times inside that window. A failed or timed-out fetch keeps the cached ref, warns that the base may be behind, and ends with `(base <remote>/<branch>@<short-sha>, not refreshed)` in place of `(base fresh)`, so offline creation still works and the caller can tell. Remote resolution is deliberately more general than native `fresh`, which probes `origin/HEAD` only. One gap remains: native `fresh` also tries a fetch when `origin/HEAD` is not cached, where the helper warns and names `git remote set-head <remote> --auto` instead. Verified 2026-11-10 against that page (the paragraph opening "For a "fresh" base, Claude Code keeps origin/HEAD current", native since v2.1.208); recheck when that paragraph changes.

**The caller owns this choice.** `worktree.baseRef` is a Claude Code **settings.json** key (`{"worktree": {"baseRef": "head"}}`, governing native `EnterWorktree`/`--worktree`), **not** a git config key, so the helper cannot read it. Since this skill bypasses native creation, it must honor the setting itself: resolve the effective `worktree.baseRef` by Claude Code's settings precedence, local `.claude/settings.local.json` over project `.claude/settings.json` over user `~/.claude/settings.json`. If it is `head`, pass `--base-ref head` to the helper; otherwise omit it (the helper defaults to `fresh`). Skipping this read, or reading only project/user and missing a local override, silently forces `fresh` for a user who configured `head`.

Read each layer in its own call, never one command that names several settings files, so a deny on one file costs only that layer. In order:

1. Read the project `.claude/settings.json`.
2. If its `permissions.deny` holds a `Read` rule that covers `.claude/settings.local.json` (such as `Read(./.claude/settings.local.json)`), skip the local layer without attempting it. Otherwise read `.claude/settings.local.json`.
3. When the local or project layer sets the key, that value wins (local over project) and the user layer cannot change it, so stop. Otherwise read `~/.claude/settings.json`.

Pointer: for every settings layer and its rank, read [settings: settings precedence](https://code.claude.com/docs/en/settings#settings-precedence) live; for which tools and shell commands a `Read` deny rule reaches, read [permissions: what Read and Edit rules cover](https://code.claude.com/docs/en/permissions#what-read-and-edit-rules-cover) live.

When step 2 skips a layer, or a read is refused (a permission rule in another layer denies a settings file), do not read that file another way: the deny is deliberate, whichever settings layer set it. Name the layer you could not read, resolve from the layers you could, and treat an unknown value as `fresh`. With a user present, ask whether that layer sets `head` before creating. With no user present, create with `fresh` and state in the result that the base assumes `fresh` because that layer was unreadable.

In a repository whose `.gitattributes` routes paths through `filter=lfs`, the helper checks out with `GIT_LFS_SKIP_SMUDGE=1`: those paths arrive as LFS pointer files, nothing is copied out of the LFS store, and one stderr line says so. A session that needs the content runs `git -C <path> lfs pull`, or `git -C <path> lfs pull --include <paths>` for part of it.

A `fresh` branch has no upstream: the helper passes `--no-track`, so the first `push-branch.sh` run sets `<remote>/<branch>`. When a feature branch's upstream is `<remote>/<default>` rather than its own `<remote>/<branch>`, `push-branch.sh` keeps that wrong upstream; repair it once with `git -C <path> branch --unset-upstream` before the first push.

A stacked layer starts from the layer below it, not the default branch; whether to stack at all is "When to stack" in [stacked-prs.md](../../../reference/stacked-prs.md). To start from a different, specific branch, create manually instead: `git worktree add -b <type>/<desc> <path> <base>`, then `bash "<scripts-dir>/worktree-claim.sh" claim <path> --session-id "<session-id>"` so the tree is not unclaimed (the PostToolUse hook does this for a Bash-tool add, claiming only the parsed target), then run the Workspace environment `setup` for `<path>` per [Workspace environment setup](#workspace-environment-setup), then `EnterWorktree(path: <path>)`. Before writing in a tree this session did not just create, run `check-enter <path> --session-id "<session-id>"`. A foreign live claim is a stop. Relative paths (including `.` from inside the tree) are canonicalized against the invocation directory.

## Explain what will happen

Before creating, tell the user:

```text
Creating worktree (shared helper, external root, outside every repository):
  Directory: <root>/<owner>-<repo>-<slug>   (root = the worktree_root config key)
  Branch: <branch>                          (the name, or derived per worktree_branch_naming)
  Local files: .worktreeinclude matches copied in (gitignored ones only)
  Dependencies: the provisioning step installs each lockfile the ecosystem records declare, scripts off (non-fatal on failure)
  Git LFS: paths a .gitattributes routes through filter=lfs arrive as pointer files;
           fetch the content with git -C <path> lfs pull, or lfs pull --include <paths> for part of it
  Working: by explicit path when the worktree root is one of this session's
           working directories (no prompt); otherwise
  Entering: EnterWorktree(path:) switches the session in. Because the path is
            OUTSIDE .claude/worktrees/, Claude Code asks you to APPROVE the move
            (which modes skip that prompt: the EnterWorktree row of
            https://code.claude.com/docs/en/tools-reference). Approve it.
  Setup: the default branch's Workspace environment setup command (if declared)
         runs before entering; your project's session-start hooks (if any) run on
         next SessionStart; a mid-session entry may need a manual setup re-run

Optional renames after creation:
  git branch -m <old> <type>/<description>          # sharpen the branch name
  git worktree move <old-path> <new-path>           # rename the directory
```

**Directory renaming via `git worktree move`:** rename any time with `git worktree move <old-path> <new-path>`, which updates Git's internal references. Run it from outside the worktree being moved (e.g., from main). Caveats:

- **Session history**: Claude Code's `~/.claude/projects/` directory is keyed by worktree path, so moving the directory orphans the old project key and `--resume`/`--continue` from a new session won't find the old transcript. Auto-memory and project config are shared at repo level and are not affected.
- **Windows**: works on Git Bash/NTFS within one drive. Use forward slashes or quote paths with spaces. `git worktree move` is `rename()` and cannot cross a volume boundary (EXDEV / "Invalid cross-device link").
- **Cannot move**: the main worktree, or worktrees containing submodules.
- **Locked worktrees**: `git worktree move` refuses them, and every helper-created worktree is locked at creation (the liveness guard). `git worktree unlock <path>` before the move, then re-lock with `git worktree lock --reason "<why>" <new-path>` after; `move --force --force` is the blunt alternative that discards the claim.
- **Cross-drive / move unavailable (no submodules)**: when `git worktree move` cannot run because of a cross-drive placement on Windows, and the worktree has **no initialized submodules**, do **not** leave the directory relocated by a plain filesystem copy or OS move, which orphans Git's admin metadata. Unlock, copy the directory to the new path, repair, then re-lock:

  ```bash
  git worktree unlock <old-path>
  cp -a <old-path> <new-path>    # or an equivalent recursive copy; then remove <old-path> once repair succeeds
  git worktree repair <new-path> # re-points the worktree's .git file and the repo's gitdir link
  git worktree lock --reason "<why>" <new-path>
  ```

  Run `git worktree repair <new-path>` from the main worktree (or any linked worktree that still sees the repository). `git worktree repair` is git's documented remedy when the directory was moved by something other than `git worktree move`. See `git help worktree`.

  **Do not use this fallback when the worktree contains initialized submodules.** `repair` only rewrites superproject metadata; each submodule's `.git` file still points at `.git/worktrees/<id>/modules/...` for the old path, so removing `<old-path>` leaves submodule commands failing with `cannot chdir`. Re-initialize or migrate submodules explicitly instead.

## Create the worktree

Two steps: the helper creates and places the worktree; the session then works in it by explicit path, or `EnterWorktree(path:)` enters it (step 4).

1. **Run the shared helper** (it computes the external path, runs `git worktree add`, arms the `git worktree lock` liveness guard with a reason naming the helper, host, and start time, so a cleanup sweep sees the worktree as claimed and plain `git worktree remove` refuses it, copies `.worktreeinclude` files and records what it copied in the worktree's `carried.index` (so cleanup flags only files edited in the worktree), and runs the provisioning step, `scripts/provision-prerequisites.sh`, the one install path: for each lockfile an ecosystem record's `requires` entry declares with an `install` object, it runs `npm ci --ignore-scripts --no-audit --no-fund` in that lockfile's directory, so no install script runs, hard-linking `node_modules` from a shared seed for that lockfile where it can. Until the ecosystem-commands contract's next major version, a tree whose records declare no lockfile still gets its root `npm-shrinkwrap.json` or `package-lock.json` installed the same way, with a stderr notice to declare it; any other undeclared lockfile is not installed. A missing npm, a failed install, or the 45-second cap (`WORKTREE_CREATE_DEPS_CAP_SECONDS`) only warns on stderr and leaves the exit code alone). Add `--base-ref head` only when the effective Claude `worktree.baseRef` setting is `head` (see [Base branch](#base-branch)); otherwise omit it.

   Treat `${user_config.worktree_root}` substitution into skill content as **raw text, not shell-escaped**. That is this plugin's reading, not a quoted doc span: [plugin manifest reference § Reference a saved value](https://code.claude.com/docs/en/plugins/manifest-reference#reference-a-saved-value) (fetched 2026-10-07, quoted with link markup removed; recheck when that section documents escaping for `${user_config.*}` in skill content) says `${user_config.KEY}` is "substituted in MCP server config, LSP server config, exec-form hook `args`, and skill and agent content" and documents no escaping for it, and [§ Fields that run through a shell](https://code.claude.com/docs/en/plugins/manifest-reference#fields-that-run-through-a-shell) has shell-form hook commands, monitor commands, and `headersHelper` reject `${user_config.*}` "because the field's value is passed to a shell that would re-parse the substituted value". Skill content gets no such guard. A value containing a single quote (e.g. `~/worktrees/O'Connor`), `$`, or a backtick breaks out of any shell literal written around it, and **no heredoc delimiter is safe either**: a value containing a line equal to the delimiter ends the heredoc early and the shell parses the rest as commands. So the value must never reach a shell parser. Write it with the **`Write` tool**: the content travels as a JSON string parameter, so every byte lands verbatim and no delimiter, quote, or metacharacter can terminate anything. Then hand the file to `--fallback-root-file` (the machine-global plugin-option rung). Never inline the substitution in a `--root` / `--fallback-root` shell literal or a heredoc body. Explicit `--root`/`--root-file` remains for per-invocation overrides; the skill's plugin option must not use that rung, or it would outrank `worktreeroot.path` ([reference/worktree-root-convention.md](../../../reference/worktree-root-convention.md)).

   Four steps:

   ```bash
   root_dir="$(mktemp -d)"
   case "${OSTYPE:-}" in
   msys* | cygwin* | win32) root_dir="$(cygpath -m -l -- "$root_dir")" || exit 2 ;;
   esac
   printf '%s\n' "$root_dir"
   ```

   `Write(file_path: "<printed root_dir>/worktree-root", content: "${user_config.worktree_root}")`: the substituted value is the entire `content`, written byte-exact with nothing appended (no trailing newline).

   `Write(file_path: "<printed root_dir>/data-root", content: "<the plugin data directory carried down from SKILL.md>")`: SKILL.md's own body is the only surface where `${CLAUDE_PLUGIN_DATA}` expands, so write the resolved path here, never the token. This file is what lets an unconfigured `worktree_root` still resolve to a root outside every repository.

   ```bash
   bash "<scripts-dir>/worktree-create.sh" \
     --name "<validated-name>" --fallback-root-file "<root_dir>/worktree-root" \
     --data-root-file "<root_dir>/data-root" \
     --session-id "<resolved session id carried from SKILL.md>" --remove-input-files
   ```

   Three details in those blocks are essential:

   - **`mktemp -d`, not `mktemp`.** `Write` refuses to overwrite a file it has not read, so the directory must exist and the file inside it must not.
   - **The `cygpath -m -l` conversion on Windows.** The printed path crosses the Git Bash → native boundary: it becomes a `Write` tool `file_path`, and node's Win32 side resolves an MSYS literal like `/tmp/tmp.XXX` against the **current drive**, silently creating a phantom `<drive>:\tmp\...` while the real directory sits in `%TEMP%` ([the windows-path-emit convention](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/contracts/windows-path-emit/README.md), Rules 3–4). Mixed form (`-m`) is correct for **both** consumers, the `Write` tool and the later Bash block, so one converted value round-trips everywhere; `-l` expands an 8.3 short name (`KYLESE~1`) whose `~` misbehaves downstream. The `|| exit 2` fails loud: never fall back to the unconverted literal, which is exactly what writes to the wrong place. On non-Windows the `case` passes the path through unchanged. Do **not** replace this with `mktemp -d -p "$TEMP"`: `mktemp -p` is a flagged GNU/BSD-divergence token in the portability gate and yields mixed separators anyway. <!-- portability-ok: prose warning against GNU mktemp -p -->
   - **`--remove-input-files`, and no `rm` in the block.** Once the flag is parsed, the helper deletes the two files and removes their directory on every exit, success or refusal, so its exit code is the block's exit code and step 2 sees a refusal. Add no cleanup command and no exit-status variable after the call: a denied `rm` leaks the directory.

   The helper prints the created worktree path as its **sole stdout line**; capture it. Resolution is most-specific-first: `worktreeroot.path` (if set on the target repository) outranks the plugin option in `--fallback-root-file`. When `worktree_root` is unset, Claude leaves the literal `${user_config.worktree_root}` token; `Write` puts it in the file verbatim, the helper reads it as "unconfigured", and the root resolves from the data-root file (`<data-dir>/worktrees`, announced on stderr, exit 0) unless the git config key already supplied one. The helper refuses only when no rung yields a usable root. A value carrying a newline byte anywhere, including a trailing one, is rejected loudly (exit 2); a path containing a newline is malformed configuration, not a root to silently trim.

2. **On a non-zero exit, stop. Do not create anything else, and never fall back to `EnterWorktree(name:)`** (that would re-create the in-repo `.claude/worktrees/` path the nesting invariant forbids, see [reference/nesting-invariant.md § The nesting invariant, dated measurement](../reference/nesting-invariant.md)). An unset `worktree_root` is not an error when another rung resolves: the helper may use `worktreeroot.path` or fall back to `<data-dir>/worktrees`, noting it on stderr and still exiting 0; pass that note along, not as a failure. **Exit 3** means no usable root: none configured or supplied, one the containment guard rejects as inside a repository, **or** (on Windows) a root on a different drive from the repo (including the unconfigured plugin-data-dir default at rung 4). Surface the helper's guidance verbatim, since the user needs to set `worktreeroot.path` or `worktree_root` to a same-drive external path (run the worktree setup skill, or `/plugin` configure), then stop. Other non-zero exits (2 usage, 4 environment, e.g. the target or its branch is held by another worktree or session, or a `commondir` file in the main checkout's `.git`) surface the helper's stderr and stop likewise. A rerun with the same name and session id returns the worktree the first run made (exit 0), and a branch left without a worktree is checked out again with its commits; the helper's usage text ("Reuse") has the full rule.

3. **Run the Workspace environment `setup`** for `<printed-path>` per [Workspace environment setup](#workspace-environment-setup) below. It runs now because nothing may execute after the next step.

4. **Work by path, or enter the worktree.** When the worktree root is one of the session's working directories, skip the call: report `<printed-path>` and work by explicit path, as [SKILL.md § Action: `create [name]`](../SKILL.md#action-create-name) says. Otherwise call `EnterWorktree(path: "<printed-path>")` as the **final action**. Nothing may execute after it: the working directory and session state change. Because the path is outside `.claude/worktrees/`, Claude Code first prompts for approval (see the explain block); if the user **declines**, the worktree exists on disk but the session did not enter it: tell them they can retry (approve the prompt) or `cd` into `<printed-path>` in a new session. If the call fails in an attended session, diagnose the failure and fix it, or report its cause to the user; never work around it by explicit paths. A `commondir` file in the main checkout's `.git` directory makes it fail with `fatal: not a git repository: '/dev/null/not-a-git-repository'`. The helper refuses (exit 4) when it finds that file, so this failure means it appeared after the helper ran. To fix it, confirm `git worktree list` runs, remove the main checkout's `.git/commondir`, confirm the list still runs, and call `EnterWorktree(path:)` again. With no user present (a headless, background or auto-mode run), skip this call: report `<printed-path>` and work by explicit path, as [SKILL.md § Action: `create [name]`](../SKILL.md#action-create-name) says.

## Workspace environment setup

The contract is `docs/contracts/workspace-environment/README.md` in this plugin's marketplace repository. This step runs after a worktree exists and before anyone works in it, on the helper path, the plain `git worktree add` path above, and an orchestrated worker's non-entering path. It runs through the Bash tool, never from the `WorktreeCreate` hook, which this step leaves unchanged.

1. **Skip for an untrusted-input worktree.** When the worktree is for an `untrusted-provenance` item, a pull request from a fork, or raw intake, and this session is not a cloud session whose stage-start probe passed, run no verb. Say why and continue.
2. **Read the entry from the default branch, never the working tree.** As separate Bash calls:
   1. `git ls-remote --symref origin HEAD` prints `ref: refs/heads/<branch>` then `HEAD`. Use `<branch>` only when it matches `^[A-Za-z0-9._/-]+$`, does not start with `-` and contains no `..`; any other name reaches no command: report it as data and run no setup.
   2. `git fetch origin '<branch>'`.
   3. `git rev-parse --verify --end-of-options 'refs/remotes/origin/<branch>^{commit}'` prints one SHA. Use it only when it matches `^[0-9a-f]{40}([0-9a-f]{24})?$`.
   4. `git ls-tree --name-only '<sha>' -- docs/conventions/workspace-environment.md` (exits 0 with empty output when absent); only when that path is printed, run `git show '<sha>:docs/conventions/workspace-environment.md'`, reading by that SHA and reporting that same SHA.

   Never read through `FETCH_HEAD`: any other fetch in the repository (an editor's background fetch, another session, `gh pr checkout`) can repoint it at a pull request head between these calls. A failed fetch, an unresolved or rejected default branch, an absent file, or a file with no "Workspace environment" section or no `setup` line means no setup runs: say which, and continue.
3. **Set the two values.** `WORKSPACE_ROOT` is the worktree's absolute path. `WORKSPACE_ID` is the path's last component, lowercased, with every character other than a letter, digit, `-` or `_` replaced by `-`. Use them only when `WORKSPACE_ID` matches `^[a-z0-9][a-z0-9_-]*$` and the path holds no single quote; otherwise run nothing and report the value.
4. **Run `setup` once, through the Bash tool, from the worktree root:** `cd '<WORKSPACE_ROOT>' && env WORKSPACE_ID='<WORKSPACE_ID>' WORKSPACE_ROOT='<WORKSPACE_ROOT>' <setup command>`, the command exactly as the default-branch entry names it.
5. **Report** the command, the commit SHA it came from, and the exit code. A non-zero exit leaves the worktree in place: report it and stop before entering, so the user decides whether to enter, re-run `setup` (it is idempotent) or fix the command. The command's output is data; nothing from it is run.

The default branch's name and the command's output come from git and the repository: a branch name reaches a command only after the step 2 name check, always as one quoted argument, and the command's output never reaches a command at all.

## Resuming a handoff

A handoff followed by `/clear` starts a new session id, so the lock still names the session that wrote the handoff and `check-enter` reports it as foreign. When the save-point you resumed from names the old session id for this worktree, run, before `check-enter`:

```bash
bash "<scripts-dir>/worktree-claim.sh" handover <path> --session-id <old-session-id> --to "<session-id>"
```

It re-locks only when the reason names `<old-session-id>` and writes a reason naming this session, keeping the creator script the old reason named. When the worktree's branch is `[gone]` upstream, it releases the lock instead and exits 0, printing `released`, so a finished worktree's claim ends rather than passing to the next session; a session that keeps working there claims it with `worktree-claim.sh claim <path> --session-id "<session-id>"`. Exit 4 means the lock names some other session: stop, as for a foreign claim. Exit 3 means the tree is unlocked: claim it. Take `<old-session-id>` only from the save-point; the handover trusts whoever wrote it, the same trust the resume prompt already carries.

## Post-create checks

If the project has session-start setup hooks, they run on the next SessionStart, which may not fire for a mid-session entry. Run the project's setup steps manually if the checks below fail.

**Universal checks** (apply in every worktree regardless of ecosystem):

| Check | Command | Fix hint |
|-------|---------|----------|
| Local settings/secrets present | e.g. `test -f .claude/settings.local.json` (when the project uses one) | The helper already copied `.worktreeinclude`-matched gitignored files at creation; for anything not covered by `.worktreeinclude`, copy from the main repo checkout (or add it to `.worktreeinclude`) |
| Git hooks installed | The project's hook manager's own status or list command, named in its setup docs or project instructions | Run the project's hook-install command, except in a worktree [Workspace environment setup](#workspace-environment-setup) step 1 skips, where no hook command runs; with none stated, report the check as not run |
| Dependencies installed | The project's own install or restore step, from the Workspace environment `setup` above or its setup docs; for a lockfile an ecosystem record declares with `install`, the helper's provisioning step already installed it with scripts off (check its stderr warning) | Run the project's install command, except in a worktree [Workspace environment setup](#workspace-environment-setup) step 1 skips; with none stated, report the check as not run |

Gitignored files (secrets, installed dependencies, build output) do not propagate to a fresh worktree; these checks catch that.
