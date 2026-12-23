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

`blocked-*` rows are reported and never offered ([converge-rules.md](converge-rules.md) holds each one's reason). A `worktree` row
is reported with the pointer to `/source-control:worktree cleanup`: removing the worktree reaps its
records, which converging its pins does not. The invocation forms and exit codes are in
[script-contracts.md](script-contracts.md).

## Step 2: Preview per-plugin intent

`converge-plan.sh` computed the strategy, the command and the class for every row. Show its rows as
printed and never recompute one. The rules behind them are in [converge-rules.md](converge-rules.md):
read it only to explain a row the user asks about.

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
