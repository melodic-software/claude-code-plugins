# Sync Steps 1–3: marketplace refresh and update sweeps

Companion to [sync.md](sync.md) (execution model, concurrency, downgrade guard, version capture,
run journal, marketplace scoping, and id projection) and
[sync-install-and-report.md](sync-install-and-report.md) (Steps 4–6: install/enable gate, cache
content check, and report).

## Contents

- [Step 1: Marketplace refresh](#step-1-marketplace-refresh)
- [Step 2: In-repo update (the primary value path)](#step-2-in-repo-update-the-primary-value-path)
- [Step 3a: Forward update in every other present path](#step-3a-forward-update-in-every-other-present-path)
- [Step 3: User-scope update sweep](#step-3-user-scope-update-sweep)

## Step 1: Marketplace refresh

For each target marketplace (the resolved default, the named one, or every marketplace when the
argument is `all`), save that marketplace's pre-refresh snapshot and then refresh it.

**The snapshot is a read, and both actions take it.** It is the earliest link in the catalog
regression check's snapshot chain, and an action that skips it starts that check at `pre` and loses
its first interval. It is saved as `pre-refresh.<mp>.json`. When no marketplace argument was given,
that same read is what resolves the default marketplace's name, so resolution costs no extra process.

**The refresh is the mutation, and it is `sync` only.** `claude plugin marketplace update "$mp"` is
the one call this step replaces with `would run: claude plugin marketplace update <mp>` in an
`audit` report.

The update call attempts to re-fetch from the marketplace's registered source; this skill never re-clones or
performs cache surgery by hand. It does not reliably self-heal: the refresh is known to fail against an
existing non-empty marketplace directory
([anthropics/claude-code#76129](https://github.com/anthropics/claude-code/issues/76129), reported on
macOS and reproduced on Windows), where it reports `Failed to clone marketplace
repository: fatal: destination path '...' already exists and is not an empty directory`. Treat a
successful refresh as the expected case, not a guarantee.

That issue is closed as not planned, so the failure stands unfixed and this step keeps its manual
recovery path. Basis: `gh api repos/anthropics/claude-code/issues/76129`. Verified 2026-09-06
against Claude Code 2.1.263. Recheck when the issue reopens or closes as completed, or when a
refresh against a non-empty marketplace directory succeeds here; route the recheck through
`/harness-ops:known-issues check-all`.

**A refresh that would land the same commit is skipped.** Step 1 skips the refresh of a `github`
or `git` marketplace when `git ls-remote` shows the source's ref already at the clone's HEAD, so a
sync that moves nothing does not pay for a refresh. What `marketplace update` moves such a source
to is in the
[plugin commands reference](https://code.claude.com/docs/en/plugins/cli-reference#plugin-marketplace-update).
So before the call the script runs `git ls-remote
origin` in the clone, asking for `refs/heads/<ref>` when the source pins a `ref` and for `HEAD`
otherwise. It skips the call only
when the source carries no key beyond `source`, `repo`, `url`, `ref` and `path`, `installLocation`
is the clone's root, its `origin` is the recorded source, `git status` lists no modified or
untracked file, a pinned ref is the checked-out branch, and the remote answers with the clone's
HEAD. The
journal and a `refresh: skipped` row in the marketplace block say so, the digest's
`refresh.skipped` holds `{head, ref}` with `refresh.rc` null, and `lastUpdated` keeps the last
refresh's stamp. Every other case runs the refresh: another source kind, a pinned ref that is a tag
or a different branch, an unreachable remote, or one that asks for a credential, since prompts are
off and stdin is closed. The skip rests on the catalog files being the same at the same commit, and
on a refresh that moves nothing doing no other work this skill depends on. To force one, run `claude
plugin marketplace update <mp>` directly.

The snapshot goes first because it is the only read taken while the catalog is still pre-refresh,
which is what gives [sync.md](sync.md#run-journal)'s catalog regression check its first interval. It belongs to
this step's own loop, not to the Steps 2-5 loop body.

What a regression in that first interval means differs by action. In `sync`, a backward move across
the `pre-refresh` to `pre` boundary is this run's own refresh pulling a source that moved backward.
In `audit` no refresh runs, so the same move is the catalog changing under the run: a concurrent
session, or a background `autoUpdate` sweep. Report the interval either way; read its cause per the
action.

In `all` mode, loop this per marketplace name (rather than the bulk no-argument form) so a single
marketplace's failure is attributable and reported inline without aborting the sweep for the rest.

**On a non-zero exit, in every mode including single/default.** Not fatal, and never silently
absorbed: the marketplace and the CLI's own error text reach that marketplace's `errors[]` and the
report's "Action needed", the block's `install_enable_deferred` is set, and the run continues to
Step 2.

Which later steps a stale catalog compromises, and how each one degrades:

- **Step 2 is unaffected.** It operates purely on installed state, which a failed refresh leaves
  untouched, and it is deliberately not catalog-pre-filtered (see Step 2).
- **Step 3 still runs, and keeps the guarded selector.** Its sweep is installed-state-driven, so
  the updates themselves are safe, but the `catalog_versions` pre-filter reads the marketplace
  *checkout*, and a checkout that failed to refresh may be behind the real catalog. An id whose
  installed version matches the **stale** catalog version is then withheld from the sweep as
  "already current" when a newer version may exist upstream. That is a real cost, and it is the
  smaller one: a failed refresh means the checkout is untrusted, and sweeping every user-scope id
  unconditionally against an untrusted catalog is the rollback path, since a catalog that reads
  lower is exactly what an unrefreshed or misdirected source produces. So Step 3 keeps
  `update-candidates-user`, and reports the ids it withheld as already-current as a lower bound:
  they may still be behind upstream, and the run says so and tells the operator to rerun after the
  refresh succeeds. That is the same shape `audit` already uses for its own unrefreshed prediction.
- **Steps 4–5 are skipped entirely.** Step 4 derives installations from the catalog
  (`missing_from_user_install`) and Step 5 consults catalog metadata (`defaultEnabled`), so running
  them against a stale catalog can install a since-removed plugin or enable one the publisher has
  since made opt-in-only. For a marketplace whose refresh failed, **skip Steps 4–5** and list what
  they would have done under "Action needed" as deferred until a sync run where the refresh
  succeeds.

**A refresh that succeeds is not a trust signal about direction.** It establishes that the checkout
is current with its source, nothing else: a current catalog can still read lower than what is
installed, because the source itself can have moved backward. The downgrade guard applies on every
run, refreshed or not.

The report says so rather than claiming the marketplace is current: its `status:` row reads `needs
update`, a `refresh: failed (exit <N>): <reason>` row sits under it, and `Action needed` carries
the error, which says the catalog may be stale and install/enable maintenance is deferred. The
update sweep ran guarded, so its already-current ids are a lower bound. Do not
delete, rename, or re-clone the marketplace directory to work around it. That is cache surgery
this skill does not do. To learn how stale the catalog actually is, compare
`git -C <installLocation> rev-parse HEAD` against `git ls-remote origin HEAD` run in that
directory. `ls-remote` queries the remote
without writing `FETCH_HEAD`, remote-tracking refs, or objects, all three of which a plain
`git fetch` writes (mutations of the marketplace's internal clone, outside this skill's boundary).

### Directory-source fast-forward

`claude plugin marketplace update` reads a `directory` source as it is on disk, so a checkout
behind its upstream keeps the whole run on an old catalog. The script never pulls that checkout on
its own. It pulls only a marketplace the model names with `--pull-source`, which the model passes
only after the user said yes to the offer.

- **The offer.** The digest's `source_pull` is `offered` when the checkout is clean (no modified
  tracked files), on a branch with an upstream, not ahead and behind, the policy is `ask`, and the
  action is `sync`. Every other behind checkout is `skipped` with the reason, and the report keeps
  its pull-and-rerun bullet.
- **The guard.** On `--pull-source` the script reads the checkout again just before Step 1's
  refresh and refuses, with the reason and with no change to the checkout, when it is dirty,
  detached, has no upstream, is ahead or diverged, or is not behind, or when the policy is `never`.
  Only then does it run `git -C <path> pull --ff-only`, journaled like a CLI call, with stdin
  closed and git's terminal and credential-manager prompts off, so a pull that needs a credential
  fails rather than waits. A refused or failed pull is reported under `Action needed` and does not
  stop the run: the refresh and every later step still run, against HEAD and the work tree as they
  were.
- **After a pull.** The refresh runs against the fast-forwarded checkout, so Steps 2 through 5b see
  the newer catalog, and the `source:` row names the commits it moved from and to. Its time is in
  the block's `marketplace_update` timing.
- **Never on a session that fails the autonomy test** (SKILL.md, "The autonomy test"): the model
  passes `--source-pull never`, so nothing is asked or pulled.
- **`audit`** offers nothing and refuses `--pull-source` as a usage error: it changes nothing.

## Step 2: In-repo update (the primary value path)

Always call `fleet-state.sh` first. Never gate this step on `CLAUDE_PROJECT_DIR` being set before
calling it. `fleet-state.sh` resolves the project root itself (`CLAUDE_PROJECT_DIR` when set, else
the cwd's git toplevel, else a non-git cwd corroborated by its own `.claude` directory, with
`$HOME` excluded; see [gotchas.md](gotchas.md)), so a headless session where the env var is unset can still
correctly compute `currentProject`; gating on the raw env var directly would skip this step in
exactly the case that fallback exists for.

**Before looping, branch on the report's top-level `project_root`: this step must never skip
silently.** It is the primary value path; a run where it did nothing has to say so, and until it
does, "no project context at all" and "a project with no in-repo installs" produce an identical
report. They are categorically different answers and the user cannot tell them apart:

- **`project_root` is `null`**: no project root resolved (a run from `$HOME`, or from a non-git
  directory with no `.claude` of its own). Nothing in-repo can be updated because there is no
  "here". The render's skipped `in-repo:` row names the cwd, and the run goes to Step 3. Do **not** report this as "0 updated".
- **`project_root` is a path and no record carries `currentProject: true`**: a project resolved and
  it simply has no project/local-scope installs. Emit the `in-repo:` row as `0` **for that root**,
  which is an honest zero rather than an absent step.
- **`project_root` is a path and records carry `currentProject: true`**: the success path below.

`sync-run.sh` carries this branch into its digest as `project_root` plus `in_repo_records`, the
count of records with `currentProject: true`. A report written over the digest branches on those
two fields; the record-level read below is the same question asked of the `fleet-state.sh` report
directly.

Reading `project_root` costs nothing extra: this step already calls `fleet-state.sh` above, and the
field is in the JSON it returned. Do not try to recover the distinction from
`--ids update-candidates-project` alone: that selector emits nothing in both of the first two cases,
so a step keyed on it no-ops invisibly. And do not infer it from `currentProject` per record either: that flag is a
tri-state whose `null` covers user-scope records, records with no `projectPath`, *and* the
no-project-context case all at once.

Then look at `installed[]` entries with `currentProject: true` and run
`claude plugin update <id> -s <that record's scope>` for **every one of them the downgrade guard
does not withhold**.

`fleet-state.sh --ids update-candidates-project` emits exactly those records. Use it rather than a
hand-written `jq` over `installed[]` (see Step 3 for why the hand-written form breaks on Windows).
`current-project` names the same set unguarded and is not what this step loops.
Project it with `--from` off the report this step just saved rather than running a second live
process: that process would re-parse `installed_plugins.json`, re-walk the catalog manifests, and
re-run `realpath` to recompute a block already on disk. Same script, same projection, so the
`\r` protection is identical.

Per [sync.md](sync.md#projecting-a-steps-id-list-the-shape-every-mutating-step-uses), this step's own re-read is redirected to `pre.<mp>.json`, which
is what the branch on `project_root` above reads and what `--from update-candidates-project`
projects, and the projection's exit status is checked before the loop. Each projected line is
`<id>\t<scope>\t<version>`, so the `-s` flag comes off the same line as the id it belongs to.

The status check matters more here than anywhere else: this is the primary value path, and an
unchecked failed projection is indistinguishable from the honest "a project resolved and it has no
in-repo installs" zero the step is required to report.

The scope rides on the record for a reason: one plugin can hold **both** a `project`- and a
`local`-scope record for the same repo (the multi-scope case `divergences[]` tracks), and both are
`currentProject: true`. An id-only list would show that id twice with nothing to distinguish the
lines. `sort -u`, or pairing against a separately-extracted scope list, would silently drop one of
the two updates. Do not re-derive scope from the id afterwards.

Do **not** pre-filter on `divergences[]`. `divergences[]` only contains ids with *more than one*
scope record: a project/local install with no other scope pinning the same id (the common single-
pin case) never appears there at all, and neither does a multi-scope install where every scope
happens to already share the same stale version (`versionsMatch: true`, still behind the catalog,
just not internally disagreeing). Both are real staleness `divergences[]` cannot express, so the only
correct signal here is "is this entry present": just call `update`, letting the CLI report
"already at the latest version" as a no-op when nothing changes.

Filtered for proven downgrades and delisted ids and for **nothing else**: `update-candidates-project`
withholds an id the catalog would move backward and an id the catalog no longer names
(`delisted_project`, the in-repo half of the delisted rule in Step 3), and declines the catalog equality filter Step 3's selector
applies. The two filters are not the same kind of thing. Equality is an optimization, and it buys
nothing here: the in-repo population is small (a handful of records, against Step 3's dozens), so
the saving is negligible, while a project/local pin is far more likely than a user-scope install to
sit at a version the catalog does not carry, a deliberate pin or a local build, and paying one
redundant no-op call per in-repo record buys the primary value path a signal that does not depend on
the catalog resolving at all. The downgrade guard is not an optimization: it withholds a call whose
effect would be wrong, not one whose effect would be nothing, and skipping it here would let a
catalog that moved backward roll back exactly the deliberate pins this step is most likely to be
holding. Verified safe: `plugin update
-s project` does not write the committed `.claude/settings.json` (see
[scope-semantics.md](scope-semantics.md)), so no settings-diff review is needed for this step,
unlike `converge`. The step still checks it, with the same `.claude/` check as Step 3a run in the
project root: a change after a call stops the step, that call is a failure, and each record after it
is reported as not tried.

**The call can update a sibling worktree's record instead of the run's own**
([scope-semantics.md](scope-semantics.md)). `sync-run.sh` reads a project/local version only from
the record flagged `currentProject`, and after the post read it compares the run's own record with
the CLI's `updated from X to Y` line: when that line names the version `Y` and the record is still at
`X`, the id is reported as a failed row naming the record that moved, never as an Updated row. A line
that names no version leaves the row Updated with direction `unknown`. The same re-read catches the
opposite report: when the CLI says "already at the latest version" and the run's own project/local
record is still below the catalog version, the id is a failed row too, never a quiet no-op. For a record
in a linked git worktree ([scope-semantics.md](scope-semantics.md)), the row's reason carries the label
`update ineffective, uninstall clears it` that `fleet-state.sh` puts on the record. This check covers
this step only; an `--allow-downgrade` project/local rollback is not compared.

## Step 3a: Forward update in every other present path

Off by default, because it makes one serial CLI call per lagging record, which on a machine with
many checkouts runs to tens of minutes. The calls stay serial, on the sandbox probe recorded in
[#12525](https://github.com/melodic-software/claude-code-plugins/issues/12525).
Off, the step makes no call and renders `behind in other paths:` with the count and the remedy; those
records are not counted for `converge`, and a user-home one leaves the `user-home project records:` row.

Step 2 covers the repo the run stands in. With `--update-other-paths`, right after the mid read and
before the user-scope sweep, `sync-run.sh` takes the project/local records of every other path that is
present, a user home and a linked worktree included, and runs `claude plugin update <id> -s <scope>
--json` from that path (`-s project` and `-s local` have no path flag). It is forward-only, unlike Step 2: a record is
called only when its version and the catalog's both parse and the record is below. A record with no
readable catalog version, one at or above the catalog, and one in an absent path take no call;
absent paths stay in the stale project records section. The records come from
`--ids update-candidates-other-paths` projected off `mid.<mp>.json`.

The step does not rest on `update` leaving the settings files alone (the record for that is in
[scope-semantics.md](scope-semantics.md#a-projectpath-that-is-a-user-home-directory)); it checks: before the first call in a path and after each call it takes `git status --porcelain --
.claude/` where the path is in a git work tree, and a checksum of `.claude/settings.json` and
`.claude/settings.local.json` in every path, since git status cannot see a change to an ignored
`settings.local.json`. A change stops that path: the call is a failure, and each record after it in
that path is reported as not tried.

After the post read, each called record is read back by id, scope and path. A record that moved
forward renders under `updated in other paths:`. One left behind in a linked worktree or a user home
renders under `not moved in other paths:` with its label; the worktree keeps its divergence class and
the home stays in the `user-home project records:` row. Any other record left behind, a failed call,
and a stopped path go under `Action needed`. With the flag, audit runs no call and lists `Would update
in other paths:`. The digest field is `other_paths`:
`{updated, failed, not_moved, would_update, skipped, catalog_moved}`. `updated[]` is
`{id, scope, path, old, new}`, `would_update[]` (audit) is `{id, scope, path, old, catalog}`,
`not_moved[]` is `{id, scope, path, version, catalog, label}`, and `failed[]` is
`{id, scope, path, reason, stopped}`, `stopped` true for the call after which the path's
`.claude/` settings changed. Without the flag, `skipped` is `{records, paths}` and no call is
made. `catalog_moved` counts the plugins whose catalog version changed between the pre and post
reads.
`catalog moved during this run:` names a catalog that changed between the pre and post reads, since a
long run can leave records on different versions. Each CLI call's duration is in the journal.

## Step 3: User-scope update sweep

Partially catalog-dependent: the sweep itself is installed-state-driven and always runs, but its
pre-filter reads the marketplace checkout. Two cases where that checkout cannot be trusted to prove
an id current, and what each does:

- **Step 1's refresh failed for this marketplace.** Keep `--ids update-candidates-user`, and
  report the ids it withheld as already-current as a lower bound: they may still be behind
  upstream, so rerun after the refresh succeeds. Acting unconditionally on an untrusted catalog is
  the rollback path, which is the larger risk of the two. See Step 1.
- **`audit` mode**: `audit` issues zero mutating calls, so Step 1's refresh never runs (its
  snapshot is a read and is still taken) and the catalog is
  simply however stale it already was, by an unbounded amount. The pre-filter still runs (predicting
  the real algorithm is the point of a dry run), but its output is a **lower bound**: a real `sync`
  refreshes first and may find more to update. Say so, and quantify the uncertainty with the
  catalog's own age rather than leaving it implicit. `fleet-state.sh` reports
  `marketplace.lastUpdated`:

  ```text
  would update:    <N> plugin(s)
  would withhold:  <N> downgrade(s)
  ```

  The marketplace block's `refresh:` row names the `lastUpdated` the prediction ran against and
  calls it a lower bound; `sync` reports a withheld downgrade under Action needed unless it is run
  with --allow-downgrade. The withheld count comes from `--ids downgrade-candidates`, projected off
  the same saved report as the `would update` count. Print it whenever it is non-zero: a prediction that names only what
  would move forward hides the direction problem the guard exists to surface.

  Never present an `audit` prediction of zero as "the fleet is current": it means "nothing is
  behind the catalog as it stands on disk", which is a different claim.

Update the catalog plugins installed at `user` scope with `claude plugin update <id> -s user`.

One call per plugin: we treat `claude plugin update` as taking a single `<plugin>` argument with no
bulk flag ([plugins CLI reference: plugin update](https://code.claude.com/docs/en/plugins/cli-reference#plugin-update)).
Loop it; a single plugin's update failure is reported inline (under
"Action needed") and does not abort the sweep for the rest.

When the CLI meets the script's version gate (`PARALLEL_CLI_MIN`) and more than one id is behind, the
calls run `SWEEP_JOBS` at a time, the journal listing the calls in id order. The script then re-reads
the registry (`sweep.<mp>.json`) and reruns alone, as a second journal entry, each update the CLI
reported `updated` whose registry version has not changed. When that re-read fails, the report says
lost updates were not checked. After the post read, a user-scope update or rollback call recorded as
`updated` whose record is still at its old version is a failed row, never an Updated or downgraded row;
the row carries only `id`, `rc`, `output` and `reason`. The journal names the choice on a `# user sweep:` line
([gotchas.md](gotchas.md), "Concurrent plugin CLI writes: only the user sweep, and it repairs lost writes").

Take the ids from `fleet-state.sh --ids`, never from a hand-written `jq` over its JSON, and use the
**`update-candidates-user`** selector rather than `installed-user`. This step makes its own live
re-read, the one the concurrency rule requires before a mutating step, redirects it to
`mid.<mp>.json`, and projects two selectors from that file, for the reason Step 2 gives:
`update-candidates-user` into `ids.mid.<mp>.txt` and `downgrade-candidates` into
`downgrades.<mp>.txt`.

Reading an unchecked empty projection as "already current" is the silently-skipped-update failure
this step exists to prevent, so the sweep projection's status is checked per [sync.md](sync.md#projecting-a-steps-id-list-the-shape-every-mutating-step-uses)
before concluding the sweep had nothing to do. The same check governs the downgrade projection: an
unchecked failure there reads as "no downgrades", which is the guard reporting an all-clear it never
established.

### The withheld set

`downgrades.<mp>.txt` carries one `<id>\t<scope>\t<installed>\t<catalog>` line per proven downgrade,
across user scope and this repo's in-repo records both, so it covers what Step 2's selector withheld
as well as Step 3's. What happens to it is the operator's call, not this step's:

- **`--allow-downgrade` was not given.** Do not touch them. Report each under `Action needed` with
  both versions and the likely cause, as the render's `would withhold:` row prints it.
- **`--allow-downgrade` was given.** Loop them too, taking `-s <scope>` from field 2 the way Step 2
  takes it off its own line, journaled through the same `tee` plus `PIPESTATUS[0]` shape as every
  other mutating call. Their outcomes render under `downgraded:`, never under `updated:`, whatever
  the CLI's own line calls them. The digest carries them in `downgraded`, which is a separate array
  from `user_sweep.updated` for exactly that reason.

### Why the pre-filter, and why it can only ever be a candidate list

Each plugin's version lives in its own manifest inside the marketplace checkout
(`<installLocation>/<entry.source>/.claude-plugin/plugin.json`), even though the `marketplace.json`
entry itself carries no version. `fleet-state.sh` reads those manifests into `catalog_versions` with
no network call and no `claude plugin` invocation, and `update-candidates-user` withholds the ids it
positively proved already sit at the catalog version, plus the ids it positively proved the catalog
would move backward. On an already-current fleet that turns the whole sweep into zero
`claude plugin update` calls instead of one per user-scope install.

It is not free, just far cheaper than what it replaces: the read costs one `jq` over every manifest
the shell located plus one batched `realpath` over every manifest that exists, per marketplace,
against `claude plugin update` process launches it removes. Local file reads, no network, no CLI,
and a process count that does not grow with the catalog.

**Correctness dominates the saving, so the selector fails open by construction.** An id whose
catalog version cannot be read is emitted as a candidate, exactly as if no pre-filter existed. That
covers an entry whose `source` is a remote spec rather than a repo-relative path, a checkout that
never materialized that directory, a manifest carrying no `version`, and JSON that does not parse.
That is not a rare branch: some marketplaces carry a readable version for every entry and others
for only a small minority, so a marketplace where the pre-filter withholds nothing at all is an
ordinary outcome, not a malfunction. Read a shrunken sweep as a bonus, never as evidence that the
ids it skipped were checked.

**An id the catalog no longer names is delisted, not a candidate.** `catalog_versions` is built
only from entries whose version could be read, so an installed id the catalog dropped looks the
same as one whose version did not parse: null, which fails open into the sweep. That fail-open
stays for a version that did not parse. It does not stay for an id absent from the catalog's
names. `delisted` is the user-scope installed ids minus those names. The names are the catalog's
own plugin names, never the `catalog_versions` keys: an entry whose `source` is an object is absent
from that map on purpose and is still in the catalog. `update-candidates-user` subtracts
`delisted`, and in `sync` the render lists the ids under `Action needed` with `claude plugin
uninstall <id> -s user`. An install in the repo the run stands in gets the same rule as
`delisted_project`: `update-candidates-project` subtracts it, and the render gives one runnable
`(cd "<project_root>" && claude plugin uninstall <id> -s <scope>)` row per record. No delisted
install, at any scope, is in `missing_from_enabled`, so Step 5 never enables one. An effective `enabledPlugins` key at this marketplace that has no install
record in any scope cannot take that remedy, because there is nothing to uninstall (the probe in
[gotchas.md](gotchas.md#a-disabled-by-default-install-writes-false-and-only-an-install-record-can-be-uninstalled)). When its value
is `true` and the names do not carry it, it goes to `delisted_settings_only`, and the render tells
the user to remove the key from the settings file that sets it. A `false` key with no install
loads nothing and is not reported. In `audit` both rows are labeled predictions against the
unrefreshed catalog and carry no remedy command, because audit refreshes nothing and `sync` never
runs the remedy itself. A valid catalog whose `plugins` array is empty produces neither set, so a
blank catalog cannot mark the whole fleet.

`installed-user` is available for a caller that deliberately wants every user-scope id, and **the
sync algorithm does not use it.** An unconditional user-scope sweep is what turns a catalog that
moved backward into a fleet rollback, and a marketplace whose Step 1 refresh failed is the likeliest
place for a catalog that reads backward, so it is the last place for an unguarded sweep.
The pre-filter's guarantee is "this id matches the version in the local checkout"; that is only a
statement about staleness when the checkout is current, which is why a failed refresh downgrades the
sweep's already-current set to a reported lower bound rather than widening the sweep.

`--ids` emits the fully-qualified `<name>@<marketplace>` form, one per line, CR-free: a bare name
is ambiguous across marketplaces and has failed with "Plugin not found" on earlier CLI versions,
and on Windows a hand-written
`jq -r ... | while read` silently appends a `\r` to every id but the last, which fails with the
*same* "Plugin not found" text and so misreads as the bare-name problem. Both are
[gotchas.md](gotchas.md); `--ids` is why neither can happen here.
