# Converge: explicit scope consolidation

`converge` is the **only** action that can rewrite a committed `.claude/settings.json`, and only
after an explicit per-plugin confirm. [sync-install-enable.md](sync-install-enable.md) Step 5 keeps it that way by reporting a
`project`-scope enable gap instead of filling it. It never runs implicitly from `sync`: that report
only names the `converge` command, and the user runs it explicitly.

## Contents

- [Autonomous-session abort](#autonomous-session-abort-run-this-check-first-before-any-preview-work)
- [V1 scope: version divergence only](#v1-scope-version-divergence-only)
- [Step 1: Detect](#step-1-detect)
- [Step 2: Preview per-plugin intent](#step-2-preview-per-plugin-intent)
- [Step 3: Confirm, one batch per path](#step-3-confirm-one-batch-per-path)
- [Step 4: Execute](#step-4-execute)
- [Step 5: Surface the resulting diff](#step-5-surface-the-resulting-diff)
- [Non-interactive execution](#non-interactive-execution)

## Autonomous-session abort (run this check first, before any preview work)

`converge` is destructive-tier (it can uninstall a scoped plugin install and rewrite committed
settings). Per this repo's existing convention (`repo-hygiene`'s `clean` skill, preflight §1.5):
**abort immediately** on a session that fails the autonomy test (SKILL.md, "The autonomy test"),
and report why and that `converge` can be re-run interactively.

## V1 scope: version divergence only

`converge` resolves entries in `fleet-state.sh`'s `divergences[]` with `versionsMatch: false`. The
filter rule is defined once in
[scope-semantics.md](scope-semantics.md#divergence-is-not-automatically-actionable); this action is
one of its consumers, not a second statement of it. It does **not** resolve, and cannot detect, an enable-state mismatch
(a plugin `true` in one scope's `enabledPlugins` and `false` in another). `fleet-state.sh` exposes
the merged effective value (`enabled`) and, per project/local record in a present path, that path's
raw `.claude/settings.json` entry (`projectEnabledEntry`), but not the raw local or user maps, so
never claim the report surfaces a mismatch, and never hand-parse a settings file to work around the
gap. `projectEnabledEntry` exists because the CLI's plugin list reports a project-level explicit
`false` and no entry alike (Basis: the
[decision record, Q3](https://github.com/melodic-software/claude-code-plugins/issues/7458#issuecomment-6547672521)),
and Step 2 needs the difference.

## Step 1: Detect

Run the planning script for the default marketplace, the named one, or the current invocation's
target. It calls `fleet-state.sh`, takes `divergences[]` filtered to `versionsMatch: false`, and
applies Step 2's rules to every lagging pin:

```bash
"<skill-dir>/scripts/converge-plan.sh" [--marketplace <name>]
```

It prints one JSON object: `counts`, and `groups[]` of `{projectPath, rows[], question_calls}`
sorted by path, `question_calls` being Step 3's questions grouped per call. A
group whose `projectPath` is `null` holds the user-scope rows, which take no `cd`. Each row carries
`id`, `scope`, `version`, `highest`, `class`, `strategy`, `command`, `default`, `warning` and `why`.
The script is read-only and never runs a `claude plugin` command. Its `class` field is Step 2's
verdict, so report it as printed and never re-derive it:

| `class` | Meaning | `command` |
|---|---|---|
| `actionable` | The strategy can run | The exact command |
| `worktree` | Linked worktree: update is not offered | The uninstall command, or `null` when no uninstall would bring the row current |
| `blocked-absent` | `projectPath` is not present on this machine | `null` |
| `blocked-home` | `projectPath` is a user home directory | `null` |
| `blocked-catalog` | The catalog reads below the highest installed version | `null` |

`blocked-*` rows are reported and never offered (Step 2 holds each one's reason). A `worktree` row
is reported with the pointer to `/source-control:worktree cleanup`: removing the worktree reaps its
records, which converging its pins does not. The invocation forms and exit codes are in
[script-contracts.md](script-contracts.md).

## Step 2: Preview per-plugin intent

Step 2 is the rule record behind `converge-plan.sh`: the script computes the strategy, the command and
the class for every row, and this step says why. Read it to explain a row, never to recompute one.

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
Step 4's read-back reports a misfire.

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
reliable when a sibling worktree holds a record of the same id (Step 4 checks the result). A divergence row can legitimately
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

### Precondition: never emit a command for a projectPath that is a user home directory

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

### Linked-worktree rows: no update strategy

A row whose `scopes[].linkedWorktree` is `true` (the git dir differs from the git common dir;
`fleet-state.sh` reads it from the worktree's `.git` file) never gets the update strategy, proposed or
run. The record behind that decision, and the trigger to recheck it, are in
[scope-semantics.md](scope-semantics.md). Emit it as:

```text
- <id>@<marketplace>: update is not offered here: "<projectPath>" is a linked worktree, and
  its record is at <version>. The uninstall strategy clears it, and edits that worktree's
  tracked `.claude/settings.json` (Step 5).
```

The row keeps the label `fleet-state.sh` gave it, `update ineffective, uninstall clears it`, and stays
in the divergence count. Offer only the uninstall strategy for it, still confirmed per pin; when the
highest version is at `project`/`local` scope and no uninstall would bring the row current, report the
row with this label and offer nothing. When the row also holds a committed enable (the
committed-enable check under Step 2), neither strategy is the default: update is not offered here,
and uninstall would delete the committed entry. Report the row with both reasons and offer
uninstall only as the non-default option with the committed-entry warning, run only on the user's
explicit choice. A main checkout, and a submodule (its `.git` file points into `modules/`, not
`worktrees/`), behave as before.

### Precondition: never emit a `cd` command into a path that is not present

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
not consent to the next. Step 3 batches that confirmation by path, never across paths.

## Step 3: Confirm, one batch per path

Walk `groups[]` in order, one group at a time, and skip nothing silently. A real fleet runs to
hundreds of pins, so first show the `counts` and the number of paths, then confirm path by path.

For each group with at least one row whose `command` is not `null`, present one enumerated batch
headed by its `projectPath`: one line per row with the id, `version` → `highest`, `strategy`, the
exact `command`, and the `why`. A row with a `warning` shows it, and a row whose `default` is `false`
is never marked as the proposed choice. A row whose `alternative` is not `null` also shows that
object's `strategy`, `command` and `warning` exactly as printed; never build or re-derive an
alternative command. Then ask the questions the group's `question_calls` lists: each entry is one
`AskUserQuestion` call and each number in it the index of one runnable row in that group's `rows`,
asked as its own question with its own distinct text (answers are keyed by it): **approve** (apply
the proposed strategy), **choose the other strategy** (only where `alternative` is not `null`: run
its `command`, shown with its `warning`), or **skip**. Every call stays inside that path's batch.

A group with no runnable row (every row is `blocked-*`, or a `worktree` row with `command: null`) is
reported in one line per class, with no question.

Never offer a single approval that covers several paths, a "yes to all", or an "approve the rest"
option, whatever the count. Consent to one path is not consent to the next, and a skipped or
unanswered row is skipped. When the user wants to stop, stop: the rows not yet reached stay
unconfirmed, and the report names how many.

## Step 4: Execute

Run only the confirmed commands, one row at a time, in the plan's order. Re-read `fleet-state.sh` state immediately
before each mutation. Do not act on a snapshot taken during Step 1 if meaningful time has passed or
another mutation already landed.

`converge` genuinely is per-**mutation** here, where [sync.md](sync.md) draws its re-read boundary at
the **step**. That is a deliberate difference, not a contradiction: this action is confirm-gated and
low-volume (a handful of plugins, each with a human decision between them), so a re-read per mutation
costs nothing and the elapsed time between confirms is real. `sync`'s Step 3 loop issues dozens of
calls back to back with no pause, where the same discipline would buy only redundant work.

**After each `update -s project`/`-s local`, check that the intended record moved.** The CLI can
update a sibling worktree's record of the same id instead of the cwd's
([scope-semantics.md](scope-semantics.md)), and exit `0` either way.

1. Read the scope path the CLI printed and compare it with the row's `scopes[].projectPath`. A
   different path is a misfire. A missing or unparsable path decides nothing, so go on to the next check.
2. Re-run `fleet-state.sh` and read the record for `(id, scope, projectPath)`. Its `version` must equal
   the version the update was expected to install (the catalog version). Also compare every other record
   of that id in the report's `installed` list with the read taken just before this mutation, and name
   any whose `version`, `gitCommitSha` or `installPath` changed. `fleet-state.sh` reports no
   per-record update time, so a sibling record the CLI rewrote in place with all three unchanged (same
   version, no git SHA, same cache directory) cannot be seen by this check: unless check 1 already
   caught it from the printed path, that case is reported as "did not move".
3. Report a misfire as its own row, never as success, and do not retry the same command (it can hit the
   same sibling again):

```text
- <id>@<marketplace>: MISFIRE: the CLI updated "<other path>" instead of "<intended path>".
  The intended record is still at <version>.
```

A record that did not move and no other record that did is a **failure**, never "ok": report it as
"did not move", with the CLI's output, and count it with the failed rows. Do not retry a "did not
move" row with the same command either: it may be an in-place sibling misfire that check 2 cannot
see, so tell the user to check sibling worktrees' records first. This holds whatever the CLI
printed, including "already at the latest version" and `updated from X to Y`, because the exit status
and the CLI's line are not evidence that the record changed. The re-read is the only evidence.

## Step 5: Surface the resulting diff

After all confirmed mutations run, `git diff` (or the equivalent status check) any project's
committed `.claude/settings.json` that `-s project` mutations touched, every one of them, not only
the ones expected to change. Per [scope-semantics.md](scope-semantics.md), `claude plugin uninstall
-s project` (the mechanism for a pin the tracked settings do not mirror) **always** writes that file: it removes the id's
`enabledPlugins` entry, leaves `"enabledPlugins": {}` when that empties the map, writes the key even
into a file that never had one, and rewrites the whole file in Claude Code's key order. A clean tree
after an uninstall is the surprising outcome, not a dirty one. Never predict "no diff" from the
absence of an `enabledPlugins` key and skip the check on that basis.

Classify each diff before showing it, because the two cases warrant opposite advice:

- **Inert**: only an empty `"enabledPlugins": {}` added and/or sibling keys reordered. No behavior
  changes. Say so and recommend discarding it, so a tracked, team-shared file does not carry churn.
- **Substantive**: an actual `enabledPlugins` entry removed. That is a real change to what the
  project enables for everyone who checks it out. Show it and leave the decision to the user.

Never commit either. The user reviews and commits (or discards) through their own git workflow.

## Non-interactive execution

What `-y` skips on `uninstall` is read live from
[plugins CLI reference: plugin uninstall](https://code.claude.com/docs/en/plugins/cli-reference#plugin-uninstall),
and this
action's `uninstall` calls never pass `--prune`. Do not add `-y` here: Step 3's per-plugin confirm is the
required gate, and `-y` would only ever bypass a different (unused) prompt, never that one.
