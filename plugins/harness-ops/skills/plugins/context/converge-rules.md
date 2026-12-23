# Converge: the rules behind a plan row

What `converge-plan.sh` applies for Step 2 of [converge.md](converge.md). Read it to explain a row, never
to recompute one.

For each actionable divergence, first find which of its `scopes[]` holds the **highest version**:
the report's `highest` and `userHolds`, compared with a semver dotted-numeric compare, not
string/lexicographic ([scope-semantics.md](scope-semantics.md#divergence-is-not-automatically-actionable)).
A pin keyed to a user home never sets `highest`: converge runs no command from a home, so its
version is not a target the other scopes are brought to, and a home pin above the rest leaves no
row behind it. The row class is the report's `scopes[].class`, refined only by the strategy (a
`blocked-catalog` pin whose strategy is uninstall is actionable). Never choose
a strategy from scope identity alone ("does a user entry exist") without this comparison first.
`fleet-state.sh` only proves the scopes *disagree*, never that `user` scope is the newer one. A repo
pinning `project: 0.9.0` against a stale `user: 0.8.0` has the project pin as the newest version
present; uninstalling it to "fall through to user scope" would regress the effective loaded version,
the opposite of bringing the fleet current.

Then decide the consolidation strategy:

- **`user` scope holds the highest version** → the default strategy is to make the *project/local*
  scope fall through to it: `claude plugin uninstall <id> -s project --keep-data` (or
  `-s local --keep-data`) removes the redundant lower-precedence pin, and scope precedence (read live from
  [settings: settings precedence](https://code.claude.com/docs/en/settings#settings-precedence))
  means the project now loads whatever `user` scope has, always current
  from here on without a standing project pin. `--keep-data` is required: this step removes a
  scope pin, never the plugin's `${CLAUDE_PLUGIN_DATA}` directory. This default holds only for a
  pin the tracked settings do not mirror: see the committed-enable check below.
- **A `project`/`local` scope holds the highest version** (including when there's no `user`-scope
  entry at all, only multiple `project`/`local`-scope pins across different repos) → the default
  strategy is to bring every lagging scope, `user` scope included, up to that version:
  `claude plugin update <id> -s <that scope>` for each scope below the highest.

**Before defaulting a `project`-scope row to uninstall, check for a committed enable.**
`uninstall -s project` always removes the id's `enabledPlugins` entry from the project's
`.claude/settings.json` ([scope-semantics.md](scope-semantics.md)), and when that file is tracked
the removal deletes an enable every clone and worktree reads. `update -s project` does not write
that file (the update exemption in the same file). For each `project`-scope row, in the row's own
`scopes[].projectPath` (the precondition below applies first):

1. Read the row's `projectEnabledEntry` from the `fleet-state.sh` report: the raw `enabledPlugins`
   entry for the id in `<projectPath>/.claude/settings.json` (`true`, `false`, `other`, `absent` or
   `unreadable`). `converge-plan.sh` takes it from the report and reads no settings file; the model
   never reads the file either.
2. Run `git -C "<projectPath>" ls-files --error-unmatch .claude/settings.json`. Exit `0` means
   the file is tracked.

When the file is tracked and holds the entry (`true`, `false` or `other`), the default is `update -s project`, even though
`user` scope holds the highest version. Offer uninstall only as the non-default option, marked
with a warning that it removes a committed `enabledPlugins` entry; `converge-plan.sh` emits it as
the row's `alternative`, command and warning included. When the id is absent from the
tracked settings (`absent`), or the file is untracked or missing (a pin that exists only in
`installed_plugins.json`), uninstall stays the default. A check that cannot be read (`unreadable`,
a report without the field, a git error other than "not tracked") decides nothing: treat it as a
committed enable and default to update. Any `enabledPlugins` entry counts, `true` or `false`, since uninstall deletes
either. `local`-scope rows are exempt, since `-s local` writes `settings.local.json`, which is not
tracked. The `update` default still takes the catalog-direction check below. When that check
blocks it, the row is emitted as BLOCKED and uninstall is not offered as a way around it, because
the warned committed-entry removal is the opposite of a safe fallback.

When the settings file is tracked and holds the entry, the uninstall command, whether default or
alternative, restores the file from `HEAD` after the uninstall, unless the file already had uncommitted
edits. Its warning says that only such edits lose the entry. A row whose check could not be read
(`unknown`) gets no restore.

**A sibling linked-worktree record flips that default.** When any linked worktree holds a record of
the id, `update -s project` from a main checkout can update that sibling instead and then report
`already at the latest version` on every later run
([scope-semantics.md](scope-semantics.md#project-scope-the-cli-keys-on-the-cwd-fleet-statesh-matches-on-the-checkout-root)).
For a tracked committed-enable row whose user scope holds the highest version, the default becomes
the uninstall with the restore, so the project falls through to user scope and keeps its committed
entry. Update is the alternative, warned that it can land on the sibling. When a `project`/`local`
scope holds the highest version, no uninstall brings the row current, so update stays the default and
[converge.md](converge.md) Step 4's read-back reports a misfire.

Every preview row states why its default was chosen, in a `Why:` clause, for example:

```text
- <id>@<marketplace> (project, <projectPath>): default `update -s project`. Why: the tracked
  .claude/settings.json has an enabledPlugins entry for <id>, and uninstall would remove it.
- <id>@<marketplace> (project, <projectPath>): default `uninstall -s project --keep-data`. Why:
  user scope holds the highest version and <id> is not enabled in tracked project settings.
```

**Before proposing the update strategy, check the catalog's direction.** We treat
`claude plugin update` as installing the catalog version, never the sibling scope's (see
[plugins CLI reference: plugin update](https://code.claude.com/docs/en/plugins/cli-reference#plugin-update)),
so when the catalog reads below the
highest installed version that strategy rolls the lagging scopes backward instead of forward. Read
the report's `catalog_versions[<id>]` and compare it to the highest `scopes[].version` with the
same dotted-numeric compare this step already uses. When the catalog version is readable and lower,
the update strategy is unavailable and the row is emitted as BLOCKED. A `null` or unparsable
catalog version does not block, the same fail-open rule [sync.md](sync.md)'s downgrade guard
follows. `--allow-downgrade` is a `sync` argument and `converge` has no equivalent opt-in: a
rollback across scopes is never a convergence.

```text
- <id>@<marketplace>: BLOCKED: the catalog reads <catalog> and the highest installed scope holds
  <highest>. `claude plugin update` installs the catalog version, so it would roll every lagging
  scope back. Likely cause: a marketplace source that moved backward. Fix the source and rerun
  `sync`.
```

**Every `project`/`local`-scope command targets its row's own `scopes[].projectPath`, never the
current working directory.** `-s project`/`-s local` have no path/target flag. The CLI is aimed at the *current directory's* `.claude/settings*.json`, though for `update` the aim is not
reliable when a sibling worktree holds a record of the same id ([converge.md](converge.md) Step 4 checks the result). A divergence row can legitimately
belong to a different repo than the one this session is standing in (the "elsewhere on this machine"
rows a bulk report collapses). Never construct the proposed command as a bare
`claude plugin uninstall|update <id> -s project`, only as
`(cd "<scopes[].projectPath>" && claude plugin uninstall <id> -s project --keep-data)` or
`(cd "<scopes[].projectPath>" && claude plugin update <id> -s project)`. Presenting or
running the bare form for a row whose `projectPath` isn't the current directory would silently
mutate, or fail against, the wrong repo's settings. `--keep-data` applies to `uninstall` only:
`update` has no such flag, and the uninstall half is a pin removal, never a data deletion.

Two `git worktree` checkouts of one repository pin independently for `uninstall`, verified on Claude
Code 2.1.228 by uninstalling one id in a repo's main checkout and observing the worktree's record for
the same id survive untouched. They do not behave independently for `update` (see the linked-worktree
section below and [scope-semantics.md](scope-semantics.md)). They share one `.git` and one tracked `.claude/settings.json` yet hold separate
`projectPath` records, so never collapse them into one row and never assume converging one clears
the other: each needs its own `cd`. Per [scope-semantics.md](scope-semantics.md), the CLI keys
`projectPath` on the literal cwd while `fleet-state.sh` matches on the checkout root. That gap is a
blind spot in its own right, recorded in [gotchas.md](gotchas.md).

## Precondition: never emit a command for a projectPath that is a user home directory

Check every `project`/`local` row's `projectPathIsHome` (see [scope-semantics.md](scope-semantics.md))
before any other precondition. When it is `true`, the row's `projectPath` is `$HOME`, a `/home/<name>`,
`/Users/<name>` or `C:\Users\<name>` directory, or the WSL view of a Windows home, <!-- portability-ok: a Windows path in prose, not a regex -->
`/mnt/<drive>/Users/<name>`. Its `.claude/settings.json` is that user's **user** settings, so a
`-s project` command run from there would remove user-scope enables. Emit the row as **BLOCKED**
with the reason and **no command at all**, neither the `uninstall` nor the `update` form, whatever
the strategy and whether or not the path is present:

```text
- <id>@<marketplace>, BLOCKED: projectPath "<projectPath>" is a user home directory. Its
  `.claude/settings.json` is user settings, not project settings, so a project-scope command run
  from there would change user scope. converge emits no command for it.
```

A path under a home (`/home/<name>/repos/app`) is an ordinary project and is unaffected. Do not offer
to remove the record: no `claude plugin` verb removes an install record by path. `sync`
forward-updates a lagging home record with `update` under a settings check (the home-path record in
[scope-semantics.md](scope-semantics.md#a-projectpath-that-is-a-user-home-directory)); its
`user-home project records:` row lists only the records `update` could not move, and its divergence count leaves them out.

## Linked-worktree rows: no update strategy

A row whose `scopes[].linkedWorktree` is `true` (the git dir differs from the git common dir;
`fleet-state.sh` reads it from the worktree's `.git` file) never gets the update strategy, proposed or
run. The record behind that decision, and the trigger to recheck it, are in
[scope-semantics.md](scope-semantics.md). Emit it as:

```text
- <id>@<marketplace>: update is not offered here: "<projectPath>" is a linked worktree, and
  its record is at <version>. The uninstall strategy clears it, and edits that worktree's
  tracked `.claude/settings.json` (converge.md Step 5).
```

The row keeps the label `fleet-state.sh` gave it, `update ineffective, uninstall clears it`, and stays
in the divergence count. Offer only the uninstall strategy for it, still confirmed per pin; when the
highest version is at `project`/`local` scope and no uninstall would bring the row current, report the
row with this label and offer nothing. When the row also holds a committed enable (the
committed-enable check above), neither strategy is the default: update is not offered here,
and uninstall would delete the committed entry. Report the row with both reasons and offer
uninstall only as the non-default option with the committed-entry warning, run only on the user's
explicit choice. A main checkout, and a submodule (its `.git` file points into `modules/`, not
`worktrees/`), behave as before.

## Precondition: never emit a `cd` command into a path that is not present

Before emitting any `(cd "<projectPath>" && …)` command, check that row's `projectPathPresent` (see
[scope-semantics.md](scope-semantics.md)). When it is `false`, the `cd` fails and every command this
step could construct for that row is unrunnable, so emit the row as **blocked**, with the reason,
instead of as a runnable command:

```text
- <id>@<marketplace>, BLOCKED: projectPath "<projectPath>" is not present on this machine.
  converge cannot act on it: `-s project`/`-s local` have no path flag, so the command must cd into
  that directory. Nothing here is safe to run.
```

Ephemeral checkouts make this a bulk condition rather than a curiosity. One removed worktree can
block every row that pointed into it.

**A blocked row is not a resolved row, and `false` is not "dead".** Do not offer to "clean up" the
record: no `claude plugin` verb removes an install record by path (re-verified on Claude Code 2.1.261),
and hand-editing `installed_plugins.json` is outside this skill's boundary. Do not silently drop the
row either. The path may simply be an unmounted volume or an offline share, and a dropped row is
drift the user never learns about. Report it and move on.

Present every row's proposed strategy and exact CLI command before running anything. Confirm
**every** pin individually, even when many plugins share the same strategy; consent to one pin is
not consent to the next. [converge.md](converge.md) Step 3 batches that confirmation by path, never across paths.
