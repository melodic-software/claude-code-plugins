# Sync Steps 4–6: install/enable, cache content check, and report

Companion to [sync.md](sync.md) (execution model, concurrency, downgrade guard, version capture,
run journal, marketplace scoping, and id projection) and
[sync-update-sweep.md](sync-update-sweep.md) (Steps 1–3: marketplace refresh and update sweeps).

## Contents

- [Steps 4 and 5: install and enable](#steps-4-and-5-install-and-enable)
- [Step 5b: Cache content check](#step-5b-cache-content-check)
- [Step 6: Report](#step-6-report)

## Steps 4 and 5: install and enable

**Take a fresh live re-read first, and gate on that report, never on Step 1's.** Step 4 is a
mutating step, so the concurrency rule already requires its own re-read; it is taken here, before
either step decides whether it has anything to do, and saved as `pre-install.<mp>.json`.

The script takes that read on every pass and projects the digest's `install_gap` and `enable_gap`
from it, so the gaps reflect state as of Step 4, not Step 1. **Read
[sync-install-enable.md](sync-install-enable.md) only when a block's `install_gap` or `enable_gap`
is non-empty, or its `install_enable_deferred` is true.** Both gaps are empty on an
already-current fleet, which is the common case, and then both steps are no-ops with nothing to
load.

**Step 5 still takes its own re-read.** Step 4 mutates in between, installing and normalizing
the user-scope `enabledPlugins` map, so `pre-install.<mp>.json` is stale by the time Step 5 runs and
cannot stand in for `pre-enable.<mp>.json`. The two are never collapsed.

**Step 4 stops for the `ask` policy.** When `install_new` renders as `ask` and the install gap is
non-empty, the script reports the gap, groups it into `install_offer`'s questions, and issues no
install: the prompt belongs to the model, which asks those questions and re-enters with `--only-install <the chosen ids>` against the same run
directory. The digest says so in `stopped_before_install`, so a gap left unresolved is a reported
state rather than a silent skip. Under `all` the gap is installed, except under `--all`, where the
script stops the same way and sets `install_held: "all-target"` (kept on the re-entry's blocks);
under `none` it is reported and Step 5 still runs.

- **Step 4: install new catalog plugins.** Installs the `missing_from_user_install` ids at `user`
  scope per the configured `install_new` policy, then normalizes the user-scope `enabledPlugins`
  key order the install just disturbed.
- **Step 5: `enabledPlugins` completeness.** Enables the `missing_from_enabled` ids at `user` and
  `local` scope, and reports rather than writes at `project` scope.

When Step 1's refresh failed for this marketplace, both steps are deferred rather than run: the
spoke carries what to say about that; see [sync-update-sweep.md](sync-update-sweep.md#step-1-marketplace-refresh) for why.

## Step 5b: Cache content check

Read-only, runs after Step 5's enables and before the report, and is the same call in `sync` and in
`audit`. It is not gated on a finding: an unchanged manifest version is exactly the case in which
every earlier step reports success, so a check that only ran when something else looked wrong would
never fire on the condition it exists to catch. The one gate is the `ask` stop: when the first pass
stops before Step 4, this step is skipped there and runs on the `--only-install` re-entry, after
that re-entry's installs and enables, so the picks are what gets checked. A first pass that did not
stop writes the report, and a re-entry reuses it. The checker runs once per marketplace across the
two invocations.

**One call per marketplace.** `cache-content-check.sh --marketplace "$mp" --scope user` writes its
JSON to `cache-content.<mp>.json`, and the stale ids come out of that same JSON, CR-stripped in the
shell the way every id list in this algorithm is. A second call for the id list would recompute a
byte comparison over every user-scope install the first call already did, which is the most
expensive read in the run.

**The check covers user-scope installs only.** Project- and local-scope records, including the
repo the run stands in, are not compared, so the digest carries `cache_content.scope` and the
rendered row says `user-scope install(s)` rather than implying the whole fleet. The checker has
`--scope project` and `--scope all`, but no filter that limits a project-scope check to one repo;
extending Step 5b to the standing repo's records needs that filter first.

In `sync` that redirect lands in the run journal beside the `fleet-state.sh` snapshots, so Step 6
reads the finding rather than remembering it. In `audit` it lands in the throwaway scratch directory
that run deletes, the same way `audit` handles every other report it writes. When the first pass
stopped before install, no report is there yet and the re-entry's own Step 5b writes it. Otherwise
the `--only-install` re-entry reuses the report already in the run directory rather than checking
again.

The extraction is CR-safe by construction, for the reason [gotchas.md](gotchas.md) gives: on Windows
a `jq -r … | while read` appends a `\r` to every id but the last, so the ids are captured and
stripped in the shell instead of piped. The checker's own `--ids` form is the fallback for a JSON
that could not be produced, never a second pass beside a JSON that was.

**Neither action repairs what this finds, and `sync` is no exception.** The remediation is a
directory removal under Claude Code's own plugin cache, which is outside the boundary the rest of
this skill keeps ([SKILL.md § Scope](../SKILL.md#scope)), and no CLI verb rewrites a cache
directory whose version number has not moved. So both actions report the ids and the remediation
and stop. The render's `cache content:` row carries them, and is absent when the
check found nothing.

The check compares only installs recorded at the marketplace clone's HEAD: the clone is observed
to be shallow and replaced rather than deepened on update, so an install recorded at an older
commit usually has no object in the clone to compare against
([stale-records-cache-content.md](stale-records-cache-content.md#cache-content-reported-never-repaired)).
It never fetches a commit, since that would be a network mutation and would repair the very
condition being reported, so an install recorded at any other commit is reported as `not-at-head`
and counted in `not_checked`, never as a pass and never as unverifiable. The rendered row says
`N not checked (recorded at an older commit)`. A report in which most installs are not checked
has established very little; say so rather than leading with the match count.

## Step 6: Report

The script renders the report from the digest (`render-report.jq`), filling each updated plugin's
`<old> -> <new>` from the sources [sync.md](sync.md#version-capture-for-the-report) fixes. The
digest carries them, resolved from the run journal rather than from memory of the run, and the run
directory it names holds every snapshot behind them. The paragraphs below state which field each
row reads and why the row exists; the exact text of every row and variant is the goldens' under
`scripts/fixtures/render/`, and the model adds nothing. The reasons behind a row stay in these files and out of the render, so a clean run prints none of them.

**Every `<old> -> <new>` pair reaches the report already classified by direction.** Apply the same triple
compare the guard uses (`version_direction` in `scripts/version.jq`), reading each numeric segment in base 10: a pair whose new version is higher, or whose direction the compare cannot
read, goes under `updated:`, with an unreadable one flagged `(direction unknown)`; a pair whose new
version is lower goes under `downgraded:`. A pair whose two versions differ as strings but whose
triples tie, `1.2.3` to `1.2.3-beta`, goes under `updated:` flagged `(direction unknown)` too,
because the compare cannot rank suffixes. This classification is what makes a backward move
unprintable as `updated:` for the ids that still reach the CLI on the guard's fail-open path, the
ones whose catalog version was null or unparsable and so could never be proven a downgrade in
advance. The guard withholds what it can prove; this classification catches what only the outcome
reveals. In the digest that is the split between each block's `updated` arrays, whose rows carry
`direction`, and its `downgraded` array.
The same classification governs the `in-repo:` count: it counts forward moves only, and an in-repo
record that moved backward renders under `downgraded:` with its scope instead of being counted
there.

**Report the catalog regression check.** The render's `catalog regression:` row names the first
snapshot interval in which any id's catalog version moved backward, from the digest's
`catalog_regression` field that `sync-run.sh` computes (see [sync.md](sync.md#run-journal)). It is the signal that names the cause behind every withheld downgrade, so it belongs in the
report even when `--allow-downgrade` moved them anyway.

**Split the Divergences count into pre-existing and run-caused.** A user-scope sweep that moves user
scope ahead of untouched project records *manufactures* actionable divergences, the run's own
correct consequence, not drift it discovered. Reporting the total as a single discovered number
routes the user to `converge` for skew this run just created.

**Attribute it to the right step: that needs three snapshots, not two.** Steps 2 and 3 both mutate
versions, so a single pre-Step-2 / post-Step-3 bracket cannot tell which one created a new
divergence, and labeling the whole delta "the user-scope sweep" is wrong whenever Step 2 caused it.
Concretely: equal project and user records at `v1`, Step 2 updates the project record to `v2`, Step 3's
user update fails. The skew is Step 2's, and a two-snapshot diff blames Step 3. Take the
`divergences[]` read from each of the three `fleet-state.sh` calls the algorithm already makes, the
pre-Step-2 snapshot, the pre-Step-3 re-read the concurrency rule requires anyway, and the post-sweep
re-read, saved as the run journal's `pre.<mp>.json`, `mid.<mp>.json`, and `post.<mp>.json`, then
attribute each new row to the interval it first appeared in. No extra call is needed; this is
bookkeeping over reads that already happen.

**The names carry the marketplace, and in `all` mode there is one set per marketplace.** Steps 2–5
are the per-marketplace loop body, so a three-marketplace run leaves three `pre.<mp>.json`, three
`mid.<mp>.json`, and three `post.<mp>.json` files in one `run_dir`. Do the attribution split per
marketplace against that marketplace's own three snapshots; a cross-marketplace diff compares
unrelated fleets.

The render shows the split under the count it sums to: the pre-existing part, the part this run
created, and, only when the run created any, that part split by step. A new divergence on an id the
run's snapshots show moved during the run (`moved_during_run[]`, see "Concurrency") is attributed
to neither step and counted as its own unattributed part, so the parts still sum to the run's
total. The total, the pre-existing count and the `converge` remedy do not change. A here-count is a
part of the machine-wide count, never a separate remainder, because the count covers every repo.
When a snapshot was missed the split cannot be computed, and the render says so rather than
assigning the whole delta to one step.

**Split the same count by what can be done about each row.** `converge` can act only on a pin whose
path is present, and removing a worktree is the right fix for a pin inside one, so a single
`run converge` pointer over the whole count sends the operator at rows converge marks BLOCKED. The
digest's `divergences` therefore also carries `actionable_here`, `actionable_elsewhere`,
`in_worktrees` and `blocked`, which sum to `post`. The script classes each version-skewed row by its
project/local pins that differ from the row's `highest` (a pin already at it is not the skew), using
each pin's `class` from the post report
([scope-semantics.md](scope-semantics.md#divergence-is-not-automatically-actionable)), the same
fields `converge` reads: any such pin classed `actionable` or `blocked-catalog` makes the row
actionable (a row with no such pin is actionable too); otherwise any classed `worktree` makes it a
worktree row; otherwise every such pin is `blocked-absent` and the row is blocked. A pin at the
project the run stands in counts as actionable even in a linked worktree. An actionable row is
`here` when its id has a record for the repo the run stands in. Under audit nothing moves, so a pin
sync would forward-update (Step 2 or Step 3a, present, not in a linked worktree, below a readable
catalog version) is read at the catalog version first: work `sync` does is not work for
`converge`. In `sync` the post read already shows those pins moved, and one whose update did not take
stays counted. A scope whose `projectPathIsHome` is
true is not a project ([scope-semantics.md](scope-semantics.md)), so it is dropped before any of this:
it never makes a row skewed or actionable, and a divergence that exists only because of such a record
is in no class and not in `post`. A linked worktree is a scope the post report flags
`linkedWorktree` (`fleet-state.sh`'s rule, bare `.bare/worktrees/` layouts included, the one
`converge` reads too).

Each non-zero class gets its own line because each has its own fix: the actionable count carries
the one `converge` remedy, the worktree count points at removing the worktree or
`/source-control:worktree audit` (if installed), and the blocked count points at the stale project
records section. Why a path can be absent is
[stale-records-cache-content.md](stale-records-cache-content.md)'s to explain, not the render's.
The interval split above divides the same total a second way, so it follows the classes.
`divergences[]` is not filtered (`projectPathPresent` stays advisory).

**Name where the skew sits, one sub-line per project path.** A count alone tells the operator how
much to converge but not where. Each record that makes a counted row skewed is
`{id, scope, version, projectPath}`: the project/local pins the class rule above judges, plus a
user-scope record behind a project pin (`projectPath` null). A row whose versions differ only past
the numeric triple has no such pin, so all of its scopes are listed rather than none. The digest's
`divergences.record_count` counts them. `sync` writes them as `records[]` to the run-directory file
`divergences.records_file` names (`divergences.<marketplace>.json`, beside the full per-path list),
not to the digest: on a large fleet they are nearly all of its bytes, and the run prints the digest
into the session. `audit` keeps `records[]` in the digest and names no file, since its scratch directory
is removed on exit; so does a `sync` whose file write fails. `divergences.by_path[]` groups the
records whose `projectPath` is present as `{path, class, count, ids, more}`: `class` is the path's
pin class under the rule above (`actionable` or `worktree`), `ids` holds the first three distinct
ids in sorted order and `more` the number left. The actionable paths come first, then the linked
worktrees, each group with the most records first, so the first path listed is a place `converge`
can run from. The paths that are not present (`blocked`) are counted in
`divergences.blocked_paths` as `{paths, records}` instead, because the stale project records
section already counts each of them, and `sync` writes its full per-path list to the run directory.
The render names each present path with its record count and its capped ids, marks a linked
worktree where `converge` cannot act, and counts the absent paths in one entry that points at the
stale project records section. Three ids per path is a judgment cap (`DIVERGENCE_PATH_IDS` in
`sync-run.sh`). The digest keeps every present path in `divergences.by_path`, since each is one
place the operator acts (`converge` from an actionable path, or a worktree removal); the render
shows three and then points at the rest. `count` counts records and `more`
counts distinct ids, so an id with both a project and a local record at one path is counted twice
and named once.

**Say when `harness-ops` itself moved during the run.** Step 3 sweeps every user-scope candidate,
which can include the plugin providing this skill, and a concurrent update can move it too; the
digest's `self_updated` is true when this plugin's install moved either way, whichever step or
process moved it and in whichever direction. When it did, we treat the algorithm that ran as the
**pre-update** one, read from the `${CLAUDE_PLUGIN_ROOT}` the session loaded (pointer below), so the report describes work done by a version the user no
longer has installed. We treat this as a reporting obligation, not a crash risk. The render emits the self-update note when the digest's
`self_updated` is true, and names the plugin and versions from the digest's `self_update` row, the
record of this plugin the run moved, never from whichever moved row comes first.

- **Pointer**: for which components keep the previous version's path after a mid-session update,
  see the update paragraph under
  [Which marketplaces and plugins auto-update](https://code.claude.com/docs/en/plugins/loading#which-marketplaces-and-plugins-auto-update);
  for how long the previous version's directory is kept, see
  [Cleanup of previous versions](https://code.claude.com/docs/en/plugins/loading#cleanup-of-previous-versions).

**Name the monitors.** The script reads each moved record's own cache directory from the post-sweep
snapshot (`installPath`) and counts the monitors that build declares; `monitor_count_at` in
`sync-run.sh` holds the counting rule. The render lists the ids under `Action needed` and tells
the user to restart the session for them, because we treat `/reload-plugins` as not switching an
updated plugin's monitors.

- **Pointer**: when the counting rule or the restart line is in question, fetch
  [manifest reference, `monitors`](https://code.claude.com/docs/en/plugins/manifest-reference#monitors),
  [How each key combines with its default location](https://code.claude.com/docs/en/plugins/manifest-reference#how-each-key-combines-with-its-default-location),
  and the update paragraph under
  [Which marketplaces and plugins auto-update](https://code.claude.com/docs/en/plugins/loading#which-marketplaces-and-plugins-auto-update)
  live.

**End with the reload guidance when the session needs it.** Each block's `verdict.reload` is true
when the run updated, downgraded, or enabled a plugin (in audit, would update or enable), or when
it installed an active plugin (in audit, would install any plugin, since audit does not run
`install` to observe disabled-by-default status) without a `cli_version` clearing the auto-load
floor in `verdict.jq`; the run's is true when any block's is. The render then closes with a bare
`/reload-plugins` and the `--force` rerun for when it warns, the two-step
[scope-semantics.md](scope-semantics.md#reload-plugins-bare-by-default---force-for-the-mcp-cache-invalidation-case)
explains. Disabled-by-default installs in `sync`, a normalize, a source pull, or an other-path
update alone never set `verdict.reload`, so they print no reload line.

- **Pointer**: when shell-install reload rules are in question, fetch
  [Install from your shell](https://code.claude.com/docs/en/plugins/install#install-from-your-shell),
  [`/reload-plugins`](https://code.claude.com/docs/en/plugins/cli-reference#reload-plugins),
  [2.1.337](https://code.claude.com/docs/en/changelog#2-1-337), and
  [2.1.339](https://code.claude.com/docs/en/changelog#2-1-339) live.
