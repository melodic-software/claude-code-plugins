# Sync algorithm

## Contents

- [Execution: one script runs Steps 1 through 5b](#execution-one-script-runs-steps-1-through-5b)
- [Concurrency](#concurrency)
- [Downgrade guard](#downgrade-guard)
- [Version capture for the report](#version-capture-for-the-report)
- [Run journal](#run-journal)
- [Marketplace scoping: Steps 2–5 are the per-marketplace loop body](#marketplace-scoping-steps-25-are-the-per-marketplace-loop-body)
- [Projecting a step's id list: the shape every mutating step uses](#projecting-a-steps-id-list-the-shape-every-mutating-step-uses)
- [Step 1: Marketplace refresh](#step-1-marketplace-refresh)
- [Step 2: In-repo update (the primary value path)](#step-2-in-repo-update-the-primary-value-path)
- [Step 3a: Forward update in every other present path](#step-3a-forward-update-in-every-other-present-path)
- [Step 3: User-scope update sweep](#step-3-user-scope-update-sweep)
- [Steps 4 and 5: install and enable](#steps-4-and-5-install-and-enable)
- [Step 5b: Cache content check](#step-5b-cache-content-check)
- [Step 6: Report](#step-6-report)

`sync` is the default action: bring the effective fleet current where you stand. Every step below
is CLI-mediated: never edit `installed_plugins.json`, `known_marketplaces.json`, or any
`.claude/settings*.json` directly. `audit` runs this same sequence with every mutating call replaced
by a prediction (see `/harness-ops:plugins-audit`).

## Execution: one script runs Steps 1 through 5b

`scripts/sync-run.sh` is this algorithm's executable form. One invocation runs Steps 1 through 5b
for every target marketplace and prints one JSON digest; the model reads that digest and writes
Step 6's report from it. This file stays the normative statement of what each step does and why.
The script is bound to it, so a rule changed here is a rule changed in the script and its tests.

```bash
sync-run.sh [--marketplace <name> | --all] --journal-root <dir> \
            [--install-new all|none|ask] [--allow-downgrade] \
            [--source-pull ask|never] [--pull-source <names>] [--quiet-auto-update <names>] \
            [--update-other-paths]
sync-run.sh [--marketplace <name> | --all] --audit [--install-new all|none|ask] \
            [--source-pull ask|never] [--quiet-auto-update <names>] [--update-other-paths]
sync-run.sh --only-install <ids> --run-dir <dir> [--marketplace <name> | --all]
```

Why a script rather than a step-per-turn transcript: every guarantee below is a property of the
order and the status checks between calls, not of a human-readable narration between them. Running
them in one process keeps the re-read boundary, the `rc` checks, and the journal exactly where this
file puts them, and it removes the retyping error that a per-step transcript invites.

What the model still owns, because the script cannot:

- **The `install_new` policy.** The `user_config.install_new` placeholder substitutes only when Claude Code
  renders SKILL.md; a `context/*.md` spoke is read raw. SKILL.md's command carries the token,
  single-quoted, as `--install-new`, so it arrives rendered; the script reads the option's own
  unrendered token as the default `ask`. On `ask` with a non-empty install gap
  the script reports the gap and its `install_offer` question groups and stops before Step 4,
  because only the model can ask them; it then re-enters with `--only-install <ids> --run-dir <the digest's run_dir>`, which
  performs Step 4, Step 5, and, when this pass skipped it, Step 5b against the same run journal
  and re-emits the digest.
- **The pull offer.** The `directory_source_pull` and `quiet_auto_update_marketplaces` values
  render in SKILL.md the same way, and the model passes them, token or word, as `--source-pull`
  and `--quiet-auto-update`. Only the model can ask the user, so a checkout the digest marks
  `offered` is asked about there, and a yes reruns with `--pull-source`; see Step 1's
  "Directory-source fast-forward".
- **The journal root.** `${CLAUDE_PLUGIN_DATA}` substitutes in SKILL.md and not here, so SKILL.md
  passes the substituted path as `--journal-root`.

Step 6's report is rendered by the script too (`render-report.jq` over the digest, printed under
`--render` and written to `<run_dir>/report.txt`), reload guidance included; the model pastes it
and answers questions.

`scripts/digest-contract.json` declares every run-level and per-marketplace digest field with its
default, and the script builds each block and the run object on it, so a field a run did not
compute carries its default and is never absent. What the fields mean, where it is not plain from
the name:

- `digest_version` names the digest shape. `render-report.jq` formats only the contract's
  version; a digest of any other version, or one without the field, renders one line pointing at
  the `report.txt` its own run wrote. A change to the shape the renderer reads bumps it.
- `source_checkout` describes a `directory` source as of the checkout's last fetch and is `null`
  for any other source kind. The script fetches or pulls that checkout only on a `--pull-source`
  request, because the user owns it; `source_pull` says what the run did or would do with a behind
  checkout (see Step 1's "Directory-source fast-forward").
- `delisted[]`, `delisted_project[]` and `delisted_settings_only[]` name installs and effective
  `true` `enabledPlugins` keys the catalog no longer carries; a catalog with an empty `plugins`
  array produces none of them.
- A row that reports one CLI call (`refresh`, `installed[]`, `enabled[]`, every `would_update[]`,
  and an `in_repo` or `user_sweep` `failed[]` row whose call ran and failed) carries that call's outcome: `label` (the command as the journal records it),
  `rc`, `output` and `predicted` (the contract's `shapes.call`). In `audit` every call is a predicted row, `rc` `null`, and the
  report prints its `label` after `would run:`.
- Each block's and the run's `verdict` holds the report's classified facts, from
  `scripts/verdict.jq`, the classify step `render-report.jq` formats. A block's: `status`
  (`needs_update`, `source_behind` or `current`), `pending` and one `pending_kinds[]` entry per
  pending action, `changed`, `reload` (see Step 6), `actions[]` (each `Action needed` item as `{kind, lines}`), the
  `installed` and `enabled` outcomes, and `installed_disabled[]`, the ids whose install output said
  the plugin is disabled by default and that this run did not then enable. The run's: `result` (the
  `Result:` line's kind), `action_count`, `reload` and its own `actions[]`.
- `moved_during_run[]` holds ids that moved under an update call that reported them current, and
  `noop_unverified` counts the already-current answers the snapshots could not confirm.
- `updated_with_monitors[]` is read from each moved record's own cache directory in the post-sweep
  snapshot.
- `catalog_last_updated` is the marketplace's `lastUpdated` as Step 2's `pre.<mp>.json` read it,
  after Step 1's refresh, on the first pass and on an `--only-install` re-entry alike. A skipped
  refresh leaves the last refresh's stamp, and a background refresh can move it again later in the
  run, so it dates the catalog as of Step 2, not every read.

`scripts/steps.json` is the ordered step table the script runs each marketplace through: each row's
`name` is its `timings` key, `modes` the passes it runs in (`sync`, `audit`, `reentry` for an
`--only-install` re-entry), `stop_on_failed_read` whether a failed fleet-state read in it ends the
block there, `window` whether its clock closes with the step or when the block is assembled, and
`covers` what its time includes. `timings` holds seconds to three decimals for each row, in table
order, then `unattributed` (the rest of the block's time, between and around those steps) and the
marketplace's `total`, which those keys sum to, with `resolution` naming the clock that produced
them (`microseconds` from bash's `EPOCHREALTIME`, `nanoseconds` from a validated `date +%s.%N`,
else `seconds`). On the default-marketplace path the block's window opens at the resolving read,
which is that marketplace's `pre_refresh_read`. A step this invocation did not run, because its
mode leaves it out, `audit` predicted it, the policy stopped before Step 4, or an `--only-install`
re-entry reuses the first pass's result, reads `null`, never 0; a step whose read failed and ended
the block is timed. The digest's top-level
`timings.total` times the run from its start until the digest is about to be assembled (so it
excludes the digest's own assembly, the render and the print), and `timings.outside_marketplaces`
is the part of it no block's window covers (run setup and each block's assembly into the digest).
Each block's `cli` is `{calls, seconds}`: how many journaled `claude` calls this invocation made for
the marketplace and the wall time they took, a parallel user sweep counting once for its whole run,
so `timings.total` minus `cli.seconds` is the script's own time. `journal.log` records each call's
own time on the line after its output, as `# elapsed <seconds>s, exit <rc>`, so those can sum to more
than `cli.seconds`.
A sync first pass writes its run record, `run.json`, to the run directory; `scripts/run-record.json`
declares its fields. The run-level fields are the flags the pass ran with (`--allow-downgrade`,
`--install-new`, `--source-pull`, `--quiet-auto-update`, `--update-other-paths`, the invalid values
named and why the pull policy is off) and its run timings. Each marketplace's entry holds its
errors, failed in-repo and user-sweep rows, withheld downgrades, refresh outcome, source pull,
`catalog_last_updated`, `project_root`, `install_held` and `other_paths`. An `--only-install`
re-entry restores every declared field whole, so its digest and report carry the first pass's flags
and rows, an invalid policy value included; with `CLAUDE_CODE_REMOTE` set it then forces the pull
policy off again. A missing or unreadable `run.json`, or one lacking a declared field, is a run
error in the digest and report, and that re-entry runs on its own flags and the defaults; a
marketplace the record has no entry for gets a block error. Only the first pass writes the record,
so a second re-entry restores the first pass again.

A re-entry times both passes: its `timings.total` and `timings.outside_marketplaces` sum the first
pass's recorded timings and its own, `timings.resolution` is the coarser of their clocks, and
`timings.passes[]` holds each pass's own `{pass, total, outside_marketplaces, resolution}`
(`first`, then `only_install`). The wait between the passes is in neither, and the report's `Run`
footer times both passes and says the wait is not counted. The blocks still time only the
re-entry, so on a re-entry the block totals plus `outside_marketplaces` fall short of
`timings.total` by the first pass's block time, and a second re-entry reports the first pass and
itself, the earlier re-entry's time in neither. The digest's `cwd` is what the `in-repo:` row names when no
project root resolved, and `home` is the `$HOME` the run saw (`null` when unset): the render prints a
path under exactly that prefix from `~`, and never shortens a path inside a command. Ids and counts only: the per-file cache detail and every snapshot stay in
the run directory, which the digest names.

## Concurrency

This skill keeps its own mutating `claude plugin` calls serial except the Step 3 user sweep, on the
concurrency probe recorded in [gotchas.md](gotchas.md), "Concurrent plugin CLI writes: only the user sweep, and it repairs lost writes".
There is no separate lock this skill manages.

**The re-read boundary is the step, not the individual mutation.** Re-run `fleet-state.sh`
immediately before each mutating step rather than mutating off a snapshot taken several steps ago; a
background `autoUpdate` sweep or a concurrent session can change installed/enabled state between
steps. Inside a step, the loop body is deliberately snapshot-driven: Step 3 reads its id list once
and then issues one `claude plugin update` per id, in parallel where Step 3 allows it. That is the
intended design, not a violation of the rule above. Re-reading state before each of sixty-odd calls
would not close the race: an external writer can still land between the read and the call, and the
lost write is silent. A parallel sweep re-reads the registry once, after its last call, and reruns
alone each update reported `updated` whose registry version has not changed. The step-boundary snapshots (`mid` and `post`,
and the `moved during this run:` row the gotchas Concurrency section points to) are what detect a
change by another writer.

A re-read whose inputs did not change reuses the last report instead of running `fleet-state.sh`
again. `fleet-state.sh` lists every path it read, absent ones included, and `sync-run.sh` reuses
that read's report while each path keeps its mtime, ctime and size. A changed, created or removed
path makes the read run again. A report is stored only from a read with an earlier read's list to
compare against, whose list and fingerprint match before and after it, and whose present inputs
all have an mtime and ctime more than 2 s before it started (`SYNC_FLEET_STATE_STORE_MARGIN_S` overrides the 2 s with a whole
number of seconds, up to 6 digits), so the first read in a run directory is never stored. The reuse holds within one invocation and into an `--only-install` re-entry run
from the same directory and environment: `fleet-state.sh --fingerprint` names the environment
inputs, including the project root `git rev-parse` resolves when `CLAUDE_PROJECT_DIR` is unset,
and a changed one runs the read again. `journal.log` records each read as
`# fleet-state read <step>: elapsed <seconds>s, exit <rc>, ...` and each reuse as
`# fleet-state reuse <step>: inputs unchanged since the <step> read`. The fingerprint does not
cover the `realpath` check that a catalog manifest sits inside its checkout.

**The CLI's text cannot tell that race from a true no-op, but the run's snapshots can.** An id the
CLI reports "already at the latest version (X)" is consistent with both a plugin that was current and
one that something else moved after the pre-mutation read, so the script never decides from that
line alone. For each such id, `finalize_moves` reads the id's version in `post.<mp>.json` and takes
`X` from the CLI's line as the cross-check, and compares the post version with `<old>`, the
pre-mutation snapshot's version (`pre.<mp>.json` for Step 2, `mid.<mp>.json` for Step 3):

| Post version | Printed `X` | Result |
|---|---|---|
| equal to `<old>` | absent or equal to `<old>` | a true no-op: no row |
| differs from `<old>` | any | **moved during this run**: a row |
| equal to `<old>` | differs from `<old>` | stays a no-op, counted as unverified (the sources disagree) |
| unreadable, or `<old>` unreadable | any | stays a no-op, counted as unverified |

A moved row is `{id, scope, kind, old, new, direction}` in the digest's `moved_during_run[]`, with
`new` the post version and `direction` from the same triple compare Updated rows use. The report says
the id moved during this run "by something other than this run's update calls": the snapshots show
that it moved, not who moved it, so no row names a process. The row is not an `updated:` row, because
this run's call changed nothing. A backward move is also in `downgraded[]`, flagged `concurrent: true`,
and the report qualifies it `(moved during this run)`. The row feeds the self-update check and the
monitor count like an updated row, and the divergence split credits it separately. `noop_unverified`
counts the no-ops the snapshots could not confirm, and the report says so when it is above zero. The
run did not lose or reverse any update by seeing this; the row exists so the report does not call a
plugin that changed "unchanged".

The one other outcome worth a report row under "Action needed" is an id present in the pre-mutation
snapshot that the CLI then reports as **not installed**. That is a genuine concurrent uninstall.

## Downgrade guard

**A sweep never moves an install backward by default.** `fleet-state.sh` compares direction, not
just difference: when both the installed and the catalog version parse as a numeric
major.minor.patch triple and the catalog's is lower, that id is a proven downgrade, and it is
withheld from `update-candidates-user` and `update-candidates-project`, the two selectors the
sweeps loop. Each numeric segment is read in base 10, so a leading zero does not change its rank
and `08` and `09` compare as eight and nine. `downgrade-candidates` is the selector that names them, one line of
`<id>\t<scope>\t<installed>\t<catalog>` each. The guard is proof-based and fails open the same way
the equality pre-filter does: a version either side cannot parse, and a catalog version that is
unknown, is not a proven downgrade and stays a sweep candidate.

The reason is the failure it prevents. A sweep keyed on "the catalog differs from what is
installed" has no direction in it, so a catalog that moved backward turns the whole sweep into a
fleet rollback, and `claude plugin update` prints each rollback as `updated from X to Y`, which
reads as success.

**The opt-in is explicit: the `--allow-downgrade` argument to `sync`.** Without it, Step 3 leaves
every downgrade candidate untouched and reports it under `Action needed`. With it, Step 3 acts on
them and their outcomes render under `downgraded:`, never under `updated:`.

**Name the likely cause in the report: a marketplace source that moved backward.** A `directory`
source whose checkout is parked on an old branch, or a git source that was force-pushed or
re-pointed, both make the catalog read lower than what is installed. The remediation is to fix the
source and rerun `sync`, not to accept the downgrade, so `--allow-downgrade` belongs to the case
where the rollback is what the operator actually wants.

## Version capture for the report

The report names every updated plugin with its old and new version, so both
values have to be collected while the sweep runs. Neither can be reconstructed afterward.

**Retain the pre-sweep `fleet-state.sh` output for the whole run.** It is the sole source of every
`<old>`, and once Step 2/3 have run there is nothing left on the machine that still holds those
values. The pre-update versions are gone. Do not hold it in context and hope: a sweep of several
dozen mutations whose report depends on the `<old> → <new>` pairs is one context compaction away
from being unable to emit its own report. Write it to the run journal below, and read it back in
Step 6.

Three sources, in precedence order, and **never** a synthesized value:

1. **`<old>`**: that id's `installed[].version` from the pre-mutation `fleet-state.sh` re-read the
   section above already requires. It is the pre-update value by construction.
2. **`<new>`**: the `claude plugin update` call's own output for that id when it names a version.
   Capture it as it runs; it is the only source that reflects the update immediately. The run
   asks for the CLI's JSON result and falls back to its result sentence on a CLI that prints no
   result line (`sync-run.sh`'s `cli_reported_version`).
3. **`<new>` fallback**: that id's `installed[].version` from one `fleet-state.sh` re-read after
   the Step 2 + Step 3 sweep completes, diffed against the pre-sweep snapshot.

Source 3 is a fallback rather than the primary because `claude plugin update --help` (read it live)
says the update applies after a restart, and this skill has not established when the CLI writes
`installed_plugins.json` relative to that restart. If the write is deferred, the post-sweep re-read
shows the pre-update version for a plugin that did update. So: when the CLI reported an update for
an id and the post-sweep version is unchanged, report the CLI's reported value, or `<unknown>` if it
named none. Never report `<old> → <old>`, and never count that id as not-updated. A report line
that says nothing changed for a plugin that did change is worse than one that admits it cannot tell.

**Two install facts come mostly from the result's message text.** The probe found a result field
for the number of unset userConfig options, `unsetOptionCount`, which `unset_user_config_of` reads
first. It found none for how many of them are required or for a disabled-by-default install, so
`sync-run.sh` reads those from the message (`unset_user_config_of`, `install_disabled_notice`). The
shapes it matches live only in the script and its probe evidence, never here.

- **Claim**: `claude plugin update --json` prints `updateOutcome` (`updated`, `up_to_date`),
  `oldVersion` and `newVersion`; install and update print `outcome` (`ok`, `failed`), `message`
  and, on failure, `failureCode`. Install adds `unsetOptionCount` (only when an option is unset) and
  `configApplied` (only with `--config`). No field gives the required count or a disabled-by-default
  install.
- **Basis**: attended probes on Claude Code 2.1.310 and 2.1.330, recorded in
  `scripts/fixtures/cli-json-results.jsonl`;
  [JSON result format](https://code.claude.com/docs/en/plugins/cli-reference#plugin-json-result).
- **As of**: 2026-11-22
- **Recheck trigger**: a Claude Code release adds a field for the required count or the
  disabled-by-default sentence, renames `unsetOptionCount`, or changes `updateOutcome`'s values.
- **Pointer**: when either classifier misses, compare a fresh `claude plugin install --json`
  result with the probe rows in `scripts/fixtures/cli-json-results.jsonl` and the claim above.

An up-to-date result is not a source for `<new>`: this run's call
changed nothing. It is the cross-check the "Concurrency" section's table uses against source 3, so
an already-current id whose post version differs from `<old>` is reported as moved during the run,
never dropped and never filed under `updated:`.

One data point, not a license to drop the fallback: on Claude Code 2.1.228 a 63-plugin user-scope
sweep had all 21 CLI-reported updates already reflected in a post-sweep `fleet-state.sh` re-read, so
source 3 agreed with source 2 on every id. That establishes the write landed before the re-read on
that run, not that it is synchronous per call, and not that it holds on another version. Keep
source 2 primary and keep the divergence handling above.

## Run journal

Every `sync` run keeps its own directory on disk, so Step 6 reads what happened rather than
reconstructing it from conversation. Nothing in the report then depends on the transcript surviving
a compaction, and `converge` or a later audit gets a real before-state.

`fleet-state.sh` does not write it. It stays a read-only inspector.
The journal is agent-executed shell around the calls the algorithm already makes.

**The journal is durable across `sync` runs and session restarts, but not across the removal of its
own marketplace.** It lives under `${CLAUDE_PLUGIN_DATA}`, and running
`claude plugin marketplace remove` on the marketplace this plugin came from deletes that directory
along with every install record for the marketplace, so a remediation that needs the journal copies
`plugins-sync/runs/` out first, or uninstalls the plugins individually with `--keep-data` instead of
removing the marketplace. It stays in the data directory anyway, because that is the documented
per-plugin persistent location. See
[gotchas.md](gotchas.md), "`marketplace remove` is a bulk uninstall, not a declaration removal, and it deletes this skill's own run journal".

At run start the script creates one directory for this run under the `--journal-root` SKILL.md
passes (the `${CLAUDE_PLUGIN_DATA}` value substitutes there and **not** here: a `context/*.md`
spoke is read raw, so a token written here would resolve to nothing).

It is `mktemp -d` on a UTC timestamp, not a bare `mkdir -p` on the timestamp alone: the stamp has
one-second resolution, so two `sync` sessions started within the same second compute the *same* path
and `mkdir -p` succeeds for both: snapshots overwrite each other and the two runs' `journal.log`
lines interleave, which is exactly the reconstruction failure this journal exists to prevent.
`mktemp -d` creates the directory atomically or fails, so each run gets its own. The suffix means a
run directory is `<UTC timestamp>.XXXXXX`, not the bare timestamp; sort by name to order runs.

Then, for the rest of the run:

- **Save every `fleet-state.sh` report** the algorithm re-reads, rather than only reading it. These
  are the same calls the re-read-before-each-mutating-step rule already requires, so the journal
  costs a redirect, not an extra read, and `--from` never replaces one of them. It replaces only the
  second process a step would otherwise launch to project its ids. Name them per marketplace:

  | File | The re-read it saves |
  |---|---|
  | `pre-refresh.<mp>.json` | Step 1's, taken by both actions before the point that marketplace's refresh occupies, so in `sync` the refresh's own effect on `catalog_versions` is visible and in `audit` the chain still starts where `sync`'s does |
  | `pre.<mp>.json` | Step 2's, before the in-repo update |
  | `mid.<mp>.json` | Step 3's, before the user-scope sweep |
  | `sweep.<mp>.json` | Step 3's, after a parallel user-scope sweep; the catalog regression check does not read it |
  | `pre-install.<mp>.json` | Step 4's, before any install |
  | `pre-enable.<mp>.json` | Step 5's, before any enable |
  | `post.<mp>.json` | the post-sweep re-read Step 6 reads |

  The three the divergence attribution needs are `pre`, `mid`, and `post`; two more exist because
  Steps 4 and 5 mutate too, and `pre-refresh` exists for the catalog regression check below. Step 1
  saves it inside its own per-marketplace loop, at the point that marketplace's refresh call
  occupies in `sync`; the code is in `sync-run.sh` rather than restated here. It is a read, so `audit`
  saves it too, into that run's scratch directory.

- **Catalog regression check.** Step 6 diffs `catalog_versions` across every two consecutive
  snapshots the run saved for the marketplace, in the read order `steps.json`'s `snapshot` fields
  declare (`scripts/snapshot-ledger.sh` resolves them, and every other reader of these files goes
  through it), and reports the first interval in which any id's catalog version moved backward. A
  read the run did not take is bridged, so the chain covers every read taken. That interval is the
  signal that names the cause: in
  `sync` a regression across the `pre-refresh` to `pre` boundary is the Step 1 refresh pulling a
  source that moved backward, while one appearing later is the checkout changing under the run. In
  `audit` no refresh runs, and in `sync` a skipped refresh (`refresh.skipped` set) pulls nothing,
  so a regression in that same first interval is the checkout changing under the run as well,
  never this run's doing. The interval names when; the action names what it
  means. This diff is report-only and its output never becomes an id list handed to the CLI, so
  the hand-written-`jq` prohibition that governs `--ids` does not apply to it.

  The script runs the triple compare per consecutive pair, stops at the first pair that finds a
  backward move, and reports that interval and its rows in the digest's `catalog_regression`.
  The render's `catalog regression:` row reads it and is absent when the field is null.
- **Append every mutating CLI call and its output** to `$run_dir/journal.log` as it runs, so the
  `<new>` values that only the CLI reports survive the step that produced them. A parallel user sweep
  writes each call's output to `$run_dir/.sweep.<n>.out` as it runs, names the id behind each `<n>` in
  the journal at launch, and journals the calls once all have finished:

  ```bash
  { echo "\$ claude plugin update $id -s user"; claude plugin update "$id" -s user 2>&1; } \
    | tee -a "$run_dir/journal.log"
  rc=${PIPESTATUS[0]}
  ```

  **`rc=${PIPESTATUS[0]}` is not optional, and it has to be the very next statement.** A pipeline's
  own `$?` is `tee`'s status, and `tee` succeeds whenever it can write the log, so without this
  capture a `claude plugin update` that *failed* journals its own error text and is then read as a
  success, and the "Action needed" row the failure earns is never emitted. `PIPESTATUS[0]` is the
  first pipeline element, which here is the brace group, whose status is its last command's: the
  `claude plugin update` call. Any command between the pipeline and the capture, including an
  `echo`, overwrites `PIPESTATUS`, so read it first and branch on `rc` afterwards. (`set -o
  pipefail` before the pipeline is an equivalent fix, but it makes the *pipeline* fail rather than
  handing you the CLI's status, and every mutating step here needs the status itself.)

  **This is the canonical journaled-mutation shape.** The other mutating calls the algorithm makes,
  `claude plugin install`, `claude plugin enable`, and `claude plugin marketplace update`, are
  journaled the same way and capture `rc` the same way, including the ones in
  [sync-install-enable.md](sync-install-enable.md); that file points here rather than restating it.
- **Step 6 reads those files.** Every `<old> → <new>` pair comes from `pre.<mp>.json` plus
  `journal.log`, with `post.<mp>.json` as source 3's fallback, and the three `divergences[]`
  snapshots the attribution split needs come from the three saved reports. Do not re-derive any of
  it from memory of the run.

**`audit` writes no durable journal: it uses a throwaway scratch directory instead.**
`/harness-ops:plugins-audit` says `audit` mutates nothing, and a run that leaves directories behind under the plugin
data dir does not match that line even though the data dir is not fleet state. But `audit` runs this
same algorithm, and it writes reports: Step 1 saves its pre-refresh snapshot, and Steps 2–5 project
their id lists with `--from` against a saved report. So it does need somewhere to put them, and that
somewhere has to exist before Step 1. `--audit` makes one under `${TMPDIR:-${TEMP:-$TMP}}` and removes
it on exit, including on the error paths. An audit that leaks one scratch directory per invocation
is its own drift. With all three unset, `mktemp -d -t` picks the system temp directory. Either way
the path is converted with `cygpath -m` where that exists, so Windows consumers get a native path.
Never a hardcoded POSIX temp literal: on Windows the literal is
an MSYS mount alias a native consumer resolves against the current drive root. Never `.` either: a
run from a checkout would leave its scratch directory there.

So `audit` and `sync` execute one algorithm, differing only in where the reports land and in
issuing no mutating call. `audit` has no `<old> → <new>` pairs to lose and nothing durable the
journal would protect, which is why its copy is disposable rather than kept.

A run directory that cannot be created is a run that cannot journal, so the script exits 2 and names
the root rather than sweeping unjournaled: without it the `--from` projections have no saved report,
the `<old> → <new>` pairs have nowhere to survive to Step 6, and the report the run owes would be a
reconstruction from memory of the run.

## Marketplace scoping: Steps 2–5 are the per-marketplace loop body

**Every `fleet-state.sh` call in Steps 2–5 carries `--marketplace "$mp"`, and in `all` mode the whole
of Steps 2–5 is the loop body, run once per marketplace.** Without this, `all` mode refreshes every
marketplace in Step 1 and then performs install, update, enable, and divergence maintenance against
exactly **one** of them, the resolved default, while emitting a report that names no coverage
boundary. That is a silent partial sweep: the plugins of every other marketplace are neither updated
nor reported as skipped.

`--all` takes the names from `fleet-state.sh --marketplaces`, never from a hand-written `jq` over
`known_marketplaces.json`: enumerating names has exactly the trailing-`\r` hazard that enumerating
ids does, and for the same reason.

The bare (no `--marketplace`) form is not a fleet-wide form; it resolves the default marketplace and
scopes to it. Nor can the sweep be widened by combining flags. The script refuses that composition
outright and names the fix in its own error text:

```text
$ fleet-state.sh --all --ids installed-user
ERROR: --ids cannot be combined with --all
  Run --ids once per marketplace with --marketplace <name>.
```

(This is `fleet-state.sh`'s own argument guard, not Claude Code CLI behavior: the script exits 2
with exactly this text.) `--all` exists for the JSON report, which nests one block per
marketplace; `--ids` projects a single block, so it takes one marketplace at a time. Loop it.

The per-marketplace failure rule from Step 1 carries through: a marketplace whose iteration fails is
reported inline and never aborts the loop for the rest.

## Projecting a step's id list: the shape every mutating step uses

Steps 2–5 all do the same three things: take the live re-read the concurrency rule already requires
and **redirect it to the run journal**, project the step's selector out of that file with `--from`,
and loop the result. `--from` replaces only the second process a step would otherwise launch to project its
ids; it never replaces the re-read.

**The projection's exit status is checked before the loop: an empty projection is ambiguous and the
status is the only thing that disambiguates it.** Every `--from` rejection (a missing or malformed
report, an `--all` envelope, a report lacking the field the selector reads, a `--marketplace`
disagreeing with the report's own name) exits 2 with **empty stdout**, deliberately, so a failure can
never be handed to `claude plugin update` as an id. That makes the two outcomes identical to a
`while read … done < <(fleet-state.sh …)` consumer, which never sees the exit status at all: zero
lines read, step reports nothing to do. So:

- **exit 0, empty output**: genuinely nothing to do for this selector. Proceed.
- **exit 2, empty output**: the projection failed. It reaches the digest's per-marketplace
  `errors[]` and the report's "Action needed" with the script's own error text, and the step counts
  as not run; never as "nothing to do".

Each projection lands in a file inside the run directory alongside the reports, rather than in a
process substitution whose status a loop discards, so the status is available where the branch is.

Steps 2 through 5 each name their own report file and selector below; the redirect, the status
check, and the loop-from-a-file shape are this section's and are not restated at each step.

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
which is what gives the Run journal's catalog regression check its first interval. It belongs to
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

Per the projection section above, this step's own re-read is redirected to `pre.<mp>.json`, which
is what the branch on `project_root` above reads and what `--from update-candidates-project`
projects, and the projection's exit status is checked before the loop. Each projected line is
`<id>\t<scope>`, so the `-s` flag comes off the same line as the id it belongs to.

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
this step exists to prevent, so the sweep projection's status is checked per the projection section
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
That is not a rare branch: across the marketplaces registered on the authoring machine
(Claude Code 2.1.240) the
version resolved for every entry of some and for a small minority of others', so a marketplace where
the pre-filter withholds nothing at all is an ordinary outcome, not a malfunction. Read a shrunken
sweep as a bonus, never as evidence that the ids it skipped were checked.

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
spoke carries what to say about that; see Step 1 above for why.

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
this skill keeps: `sync` mutates only through documented `claude plugin` CLI calls, and no CLI verb
rewrites a cache directory whose version number has not moved. So both actions report the ids and
the remediation and stop. The render's `cache content:` row carries them, and is absent when the
check found nothing.

The check compares only installs recorded at the marketplace clone's HEAD. It never fetches a
commit, since that would be a network mutation and would repair the very condition being reported,
so an install recorded at any other commit is reported as `not-at-head` and counted in
`not_checked`, never as a pass and never as unverifiable. The rendered row says `N not checked
(recorded at an older commit)`. A report in which most installs are not checked has established
very little; say so rather than leading with the match count.

## Step 6: Report

The script renders the report from the digest (`render-report.jq`), filling each updated plugin's
`<old> -> <new>` from the sources the "Version capture for the report" section above fixes. The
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
`catalog_regression` field that `sync-run.sh` computes (see the "Run journal" section). It is the signal that names the cause behind every withheld downgrade, so it belongs in the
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
when the run updated, downgraded, installed or enabled a plugin (in audit, would), and the run's is
true when any block's is; the render then closes with a bare `/reload-plugins` and the `--force`
rerun for when it warns, the two-step
[scope-semantics.md](scope-semantics.md#reload-plugins-bare-by-default---force-for-the-mcp-cache-invalidation-case)
explains. A normalize, a source pull or an other-path update alone changes nothing this session
loads, so it prints none.
