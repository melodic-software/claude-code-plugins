# Sync algorithm

## Contents

- [Execution: one script runs Steps 1 through 5b](#execution-one-script-runs-steps-1-through-5b)
- [Concurrency](#concurrency)
- [Downgrade guard](#downgrade-guard)
- [Version capture for the report](#version-capture-for-the-report)
- [Run journal](#run-journal)
- [Marketplace scoping: Steps 2–5 are the per-marketplace loop body](#marketplace-scoping-steps-25-are-the-per-marketplace-loop-body)
- [Projecting a step's id list: the shape every mutating step uses](#projecting-a-steps-id-list-the-shape-every-mutating-step-uses)

Companion spokes for the per-step rules: [sync-update-sweep.md](sync-update-sweep.md) (Steps 1–3:
marketplace refresh, in-repo update, other-paths update, user-scope sweep),
[sync-install-and-report.md](sync-install-and-report.md) (Steps 4–6: install/enable gate, cache
content check, report), and
[stale-records-cache-content.md](stale-records-cache-content.md) (why absent-path records are
kept separate and why non-HEAD installs are skipped as `not_checked` on the shallow clone).

`sync` is the default action: bring the effective fleet current where you stand. Every step below
mutates only within [SKILL.md § Scope](../SKILL.md#scope): never edit `installed_plugins.json`,
`known_marketplaces.json`, or any `.claude/settings*.json` by hand. `audit` runs this same
sequence with every mutating call replaced by a prediction (see `/harness-ops:plugins-audit`).

## Execution: one script runs Steps 1 through 5b

`scripts/sync-run.sh` is this algorithm's executable form. One invocation runs Steps 1 through 5b
for every target marketplace and prints one JSON digest; under `--render` it also prints the Step 6
report it renders from that digest. The model pastes that report and answers questions from the
digest. This file stays the normative statement of what each step does and why.
The script is bound to it, so a rule changed here is a rule changed in the script and its tests.
Its invocation forms are in `sync-run.sh --help`.

Why a script rather than a step-per-turn transcript: every guarantee below is a property of the
order and the status checks between calls, not of a human-readable narration between them. Running
them in one process keeps the re-read boundary, the `rc` checks, and the journal exactly where this
file puts them, and it removes the retyping error that a per-step transcript invites.

What the model still owns, because the script cannot:

- **The `install_new` policy.** The `user_config.install_new` placeholder substitutes only when Claude Code
  renders SKILL.md; a `context/*.md` spoke is read raw. SKILL.md's command carries the token,
  single-quoted, as `--install-new`, so it arrives rendered (as the saved value or the manifest
  `ask` default); the script also reads the option's own unrendered token as `ask` for older
  Claude Code releases. On `ask` with a non-empty install gap
  the script reports the gap and its `install_offer` question groups and stops before Step 4,
  because only the model can ask them; it then re-enters with `--only-install <ids> --run-dir <the digest's run_dir>`, which
  performs Step 4, Step 5, and, when this pass skipped it, Step 5b against the same run journal
  and re-emits the digest.
- **The pull offer.** The `directory_source_pull` and `quiet_auto_update_marketplaces` values
  render in SKILL.md the same way, and the model passes them, token or word, as `--source-pull`
  and `--quiet-auto-update`. Only the model can ask the user, so a checkout the digest marks
  `offered` is asked about there, and a yes reruns with `--pull-source`; see [sync-update-sweep.md](sync-update-sweep.md#directory-source-fast-forward).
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
- `cli_version` holds the first line of `claude --version` when the run needed a version-gated
  decision (parallel user sweep or install-only reload gating), else `null`.
- `source_checkout` describes a `directory` source as of the checkout's last fetch and is `null`
  for any other source kind. The script fetches or pulls that checkout only on a `--pull-source`
  request, because the user owns it; `source_pull` says what the run did or would do with a behind
  checkout (see [sync-update-sweep.md](sync-update-sweep.md#directory-source-fast-forward)).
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
  pending action, `changed`, `reload` (see [sync-install-and-report.md](sync-install-and-report.md#step-6-report)), `actions[]` (each `Action needed` item as `{kind, lines}`), the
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

Keep source 2 primary and keep the divergence handling above even when a run's post-sweep re-read
agrees with every CLI-reported update: that agreement shows only that the write landed before that
re-read, not that the write is synchronous per call or holds on another CLI version.

## Run journal

Every `sync` run keeps its own directory on disk, so Step 6 reads what happened rather than
reconstructing it from conversation. Nothing in the report then depends on the transcript surviving
a compaction, and `converge` or a later audit gets a real before-state.

`fleet-state.sh` does not write it. It stays a read-only inspector.
`sync-run.sh` writes the journal around the calls the algorithm already makes.

**The journal is durable across `sync` runs and session restarts, but not across the removal of its
own marketplace.** `sync-run.sh` keeps the newest 20 run directories and logs each removal. It lives under `${CLAUDE_PLUGIN_DATA}`, and running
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

  `rc=${PIPESTATUS[0]}` must be the very next statement after the pipeline: the pipeline's own
  `$?` is `tee`'s, so without it a failed `claude plugin update` reads as a success and its
  "Action needed" row is never emitted.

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

Steps 2 through 5 each name their own report file and selector in [sync-update-sweep.md](sync-update-sweep.md) and [sync-install-and-report.md](sync-install-and-report.md); the redirect, the status
check, and the loop-from-a-file shape are this section's and are not restated at each step.
