# Sync Steps 4 and 5: install and enable

Read this file only when a digest block has a non-empty `install_gap` **or** a non-empty
`enable_gap`, or `install_enable_deferred: true` because Step 1's refresh failed for that
marketplace and the report names what these two steps deferred. `sync-run.sh` fills both gaps from
the fresh pre-Step-4 re-read it saves as `pre-install.<mp>.json`, never from Step 1's older report.
On an already-current fleet both gaps are empty, both steps are no-ops, and none of this is
reachable.

`sync-run.sh` runs these steps. The command blocks below describe what it runs, so a reader can
check a digest row against the call behind it; they are not steps for the model to run. The one
part the model runs is the `ask` prompt under Step 4.

The steps below are the loop body of [sync.md](sync.md) Steps 2–5, run once per marketplace, and
every rule that file states applies here unchanged: CLI-mediated mutation only, the per-marketplace
failure rule, the re-read boundary at the step, the projection shape and its exit-status check, and
the `rc=${PIPESTATUS[0]}` capture after every `tee`-journaled mutating call.
Each mutating call below is journaled and status-captured in exactly the shape sync.md's "Run
journal" section fixes; that shape is not restated here.

## Contents

- [Step 4: Install new catalog plugins (per `install_new` policy)](#step-4-install-new-catalog-plugins-per-install_new-policy)
- [Step 5: `enabledPlugins` completeness](#step-5-enabledplugins-completeness)

## Step 4: Install new catalog plugins (per `install_new` policy)

Catalog-dependent: skipped (deferred) for a marketplace whose Step 1 refresh failed. See
[sync-update-sweep.md](sync-update-sweep.md#step-1-marketplace-refresh).

This step's live `fleet-state.sh --marketplace "$mp"` re-read, the one the
re-read-before-each-mutating-step rule requires, has already happened: it is the read that gated
loading this file, saved to the run journal as `pre-install.$mp.json`. Project the ids from that
file rather than reading a third time. `--from` replaces the second process this step would
otherwise launch to project the ids, never the re-read itself:

```bash
"<skill-dir>/scripts/fleet-state.sh" \
  --ids missing-user-install --from "$run_dir/pre-install.$mp.json" \
  >"$run_dir/ids.pre-install.$mp.txt"
rc=$?   # exit 2 with empty output is a FAILED projection, not "nothing to install"
```

Check `rc` before looping the file, per sync.md's projection section: a `--from` rejection exits 2
with empty stdout, which a loop alone cannot tell apart from an empty install list.

Take `fleet-state.sh`'s `missing_from_user_install` from that projection (see
[sync-update-sweep.md](sync-update-sweep.md#step-3-user-scope-update-sweep) for why the ids never come from a hand-written `jq`), catalog ids not
installed at `user` scope
(already excludes anything explicitly opted out with `enabledPlugins: false` in any scope, so a
deliberate decline is never re-offered). This is deliberately user-scope, not the all-scope `missing_from_install`:
a plugin installed only at `project`/`local` scope is absent from `missing_from_install` yet still not
usable from other directories, so installing at `user` scope below (the "usable from any directory"
guarantee) must key off user-scope completeness. Apply the configured
policy. The `${user_config.install_new}` token in SKILL.md's command renders the actual value;
that render, not this step's prose, is what to branch on:

- **`ask`** (default): ask the questions the digest block's `install_offer` lists: each entry is
  one `AskUserQuestion` call, each inner list one question, each id one option. Word each question
  as "install and enable" and give each its own question text, because answers are keyed by
  question text. A question of several ids is a multi-select; a question of one id is a
  single-select Install/Skip question, with no hand-added Other option. Then `claude plugin install <id> -s user` for each the user picks. A
  pick is the user's choice, so a pick the CLI reports as disabled by default is then enabled with
  `claude plugin enable <id> -s user`; a pick installed enabled gets no `enable`, which exits 1
  for a plugin that is already enabled. Do not show catalog defaults in the prompt: the CLI's
  notice, not the catalog's `defaultEnabled`, decides which picks it enables. A dismissed or unanswered call
  (or question) means no picks for its ids; the other questions' picks still go in the id list, and
  when nothing was answered re-enter with `--only-install ""` (SKILL.md Step 4), which installs
  nothing and still completes Step 5, and the report lists the declined gap under "Action needed". Under `ask`
  the only persistent opt-out is `enabledPlugins: false`; a decline is re-offered on the next run
- **`all`**: `claude plugin install <id> -s user` for every entry, no prompt. Under the `all`
  marketplace target the script holds the gap instead (`install_held: "all-target"`): run the `ask`
  offer above
- **`none`**: install nothing; list the entries under "Action needed" in the report only

`scripts/question-groups.jq` does the grouping for `install_offer` and for `converge-plan.sh`'s
`question_calls`. Its two constants hold the tool's per-call limits, read from
[Handle approvals and user input: limitations](https://code.claude.com/docs/en/agent-sdk/user-input#limitations);
a change to those limits changes those constants and nothing else.

**A headless run launched with `--setting-sources` that omits `user` silently reverts this policy to
`ask`** (the flag: [CLI reference: CLI flags](https://code.claude.com/docs/en/cli-reference#cli-flags)).
`pluginConfigs` is read from user settings, `--settings`, and managed settings only (see
[scope-semantics.md](scope-semantics.md)), so dropping `user` from the source list drops the
configured `install_new` with it, and the render falls back to the manifest `ask` default (or the
unset placeholder on older releases), which `sync-run.sh` correctly reads as `ask`. That is the
right fallback and the wrong silence: say so in the
report rather than letting a policy the user set appear to have been honored.

**Caveat (document, don't silently absorb):** with `install_new: all`, a plugin this step installed
is not reinstalled on later syncs: its user-scope install record keeps it out of
`missing_from_user_install`, and a disabled one (`enabledPlugins: false`, record still present) stays
out the same way. A plugin that's *uninstalled* is different: `claude plugin uninstall` removes the
install record and the `enabledPlugins` key together (see
[gotchas.md](gotchas.md#a-disabled-by-default-install-writes-false-and-only-an-install-record-can-be-uninstalled)),
so the id reappears in `missing_from_user_install` and the next sync reinstalls it.
`install_new: all` has no memory of "I removed this on purpose." To keep one out, disable it
(`claude plugin disable <id> -s user`) instead of uninstalling it, or switch the policy to
`ask`/`none`.

**Say that in the report, at the moment it fires.** When the policy is `all` and this step installed
anything, the render's `installed:` row carries the recurrence clause. A
caveat documented only here is invisible to the person reading the report, who is exactly the person
about to be surprised by it on the next run. Do not leave it to inference.

**Capture each install's own CLI output, don't discard it.** An install can report that the plugin
declares `userConfig` options left unset, along with its own suggested remedy. That line is
per-install information this step is the only one positioned to see, so `sync-run.sh` parses it at
capture time into the digest's `installed_with_unset_user_config[]` (`{id, options_unset,
required}`), and the render lists each entry under "Action needed" with the `/plugin configure`
remedy rather than leaving it in the scrollback. The whole output also lands in the run journal,
per [sync.md](sync.md)'s "Run journal" section: this is a mutating call, and its output is the only
record of what it said.

**An install the CLI reports as disabled by default is installed and not loading.** `sync-run.sh`
classifies that notice from the untruncated CLI output. Under `ask` it enables the pick at user
scope, and the report lists it under `enabled:`. Under `all` nobody chose it, so it stays off by
the publisher's choice: the digest's `verdict.installed_disabled[]` names it, and the render says the
plugin is installed but not enabled and gives `claude plugin enable <id> -s user`. An `ask` pick
whose enable failed is named there too, beside the failure. The classification keys off the CLI's line, never the catalog's `defaultEnabled`: we
observed the two disagree for one plugin.

- **Pointer**: when the notice's wording or the `enabledPlugins` entry such an install leaves is in
  question, read the probe in [gotchas.md](gotchas.md#a-disabled-by-default-install-writes-false-and-only-an-install-record-can-be-uninstalled)
  and rerun it; no docs page states that entry.

**An `ask` pick is journaled before it is installed.** `sync-run.sh` appends the id to
`pending-enable.txt`, one level above the run journals, before `claude plugin install`, and removes
it once the enable lands (or the install failed, or needed no enable). A run cut off in between
leaves the record. The next sync, before its own install gap, enables each recorded id that is
installed at user scope and effectively `false`, lists it in the digest's `pending_enable[]`
(`{id, outcome}`, `enabled` or `enable_failed`; a failed enable keeps the record), and drops a
record whose id is not installed or already enabled. Only ids sync itself journaled are touched, so
a `false` the user set on a plugin with no record is never re-enabled. A record survives a failed
enable or a cut-off run until the next sync, and a plugin the user disables in that window is
re-enabled by it.

### After any install: normalize user-scope `enabledPlugins` key order

Claude Code's settings writer appends each new `enabledPlugins` key at the end of the map rather
than inserting it alphabetically. The rest of the map is sorted, so every sync that installs
something leaves an unsorted tail that never self-heals and churns diffs for anyone whose
`~/.claude/settings.json` is managed.

There is no `claude plugin` verb that reorders the map. After this step installs **anything**,
run the bundled normalizer against the user-scope file only:

```bash
"<skill-dir>/scripts/normalize-enabled-plugins.sh"
```

Override the path with `--file` or `FLEET_STATE_USER_SETTINGS` when the run is not using the
machine default (same override `fleet-state.sh` honors).

- **User scope only.** The write is a strict key reorder: keys and values byte-identical, order
  alone changed. It is consistent with what this step already does: Step 5 already writes
  `~/.claude/settings.json` via `claude plugin enable -s user`.
- **Never normalize project scope.** That is the committed, team-shared file the Scope invariant
  protects. If a project-scope map is unsorted, report it under Action needed and stop:

  ```bash
  "<skill-dir>/scripts/normalize-enabled-plugins.sh" \
    --report-project "${project_root}/.claude/settings.json"
  ```

  `project-unsorted` is a report row, not a write. `converge` remains the only action that may
  touch that file.
- **Never silent.** A `normalized moved=K keys=N` result becomes the report's `normalized:` row,
  `K of N keys moved`. A `refused:` result (permission denial, unreadable JSON, a semantic diff)
  becomes an Action needed bullet: fail loudly, never skip. `--check` is the audit-mode stand-in
  (predict `would-normalize moved=K keys=N`, write nothing).
- **A missing user settings file is not an error.** `missing-file keys=0` exits `0` and renders as
  `normalize: skipped, no user settings file` in the marketplace block, in both modes, never as already
  sorted.
- **Skip the write when this step installed nothing.** An already-sorted map is a no-op either
  way (`already-sorted`); the reorder exists to heal the tail this step just created.

## Step 5: `enabledPlugins` completeness

Catalog-dependent (`defaultEnabled` comes from catalog metadata): skipped (deferred) for a
marketplace whose Step 1 refresh failed. See [sync-update-sweep.md](sync-update-sweep.md#step-1-marketplace-refresh).

**This step takes its own live re-read: it cannot reuse Step 4's.** Step 4 mutated in between: it
installed plugins and normalized the user-scope `enabledPlugins` map, so `pre-install.$mp.json` no
longer describes the state this step is about to act on. Save the new read as `pre-enable.$mp.json`
and project from it:

```bash
"<skill-dir>/scripts/fleet-state.sh" --marketplace "$mp" \
  >"$run_dir/pre-enable.$mp.json"

"<skill-dir>/scripts/fleet-state.sh" \
  --ids enable-targets --from "$run_dir/pre-enable.$mp.json" \
  >"$run_dir/ids.pre-enable.$mp.txt"
rc=$?   # exit 2 with empty output is a FAILED projection, not "nothing to enable"
```

Check `rc` before looping the file, for the reason Step 4 gives. Each `enable-targets` record is
one `missing_from_enabled` id with whether it has a user, a current-project local and a
current-project project record, and that project record's path: the scopes the enables below pick
from.

Take `fleet-state.sh`'s `missing_from_enabled` from that projection: ids
installed somewhere but never mentioned (true
or false) in any scope's `enabledPlugins`, already excluding ids the marketplace ships with
`defaultEnabled: false`. Every id left on that list is not loading today: Claude Code loads an
installed plugin only when an `enabledPlugins` scope sets it `true`, whatever its `defaultEnabled`.
So each enable below closes a real load gap. Verification record. Claim: an installed marketplace
plugin no `enabledPlugins` scope names does not load, even with `defaultEnabled: true`. Basis: a
`claude plugin list --json` fixture probe on Claude Code 2.1.280 reported every such plugin disabled
(full record in [audit-skill-visibility](../../audit-skill-visibility/SKILL.md)). Both docs pages
disagree with that probe: the settings reference says a plugin with no entry at any scope falls
back to its `defaultEnabled` value
(<https://code.claude.com/docs/en/settings-reference#enabledplugins>), and the manifest reference
says `defaultEnabled` decides it and defaults to `true`
(<https://code.claude.com/docs/en/plugins/manifest-reference#defaultenabled>). The excluded field is a publisher's deliberate opt-in-required default (the marketplace
entry's value overrides the plugin's own `plugin.json` field, per
[metadata precedence](https://code.claude.com/docs/en/plugins/manifest-reference#metadata-precedence)).
Whatever entry the install leaves for that id, none or an explicit `false` (the probe Step 4's
disabled-install record points at), the id is off by the publisher's choice, not a
completeness gap, and `missing_from_enabled` excludes it either way. This step never runs `enable`
for it; only Step 4 does, for an `ask` pick the CLI installed disabled. This only catches the
default recorded in the marketplace entry; a plugin whose `defaultEnabled: false` lives only in its
own `plugin.json`, with no mirrored marketplace-entry override, is a known residual gap (`fleet-state.sh`
reads the marketplace's catalog file, never each installed plugin's own manifest).
`missing_from_enabled` also excludes every installed id the catalog's names no longer carry (the
delisted installs in [sync-update-sweep.md](sync-update-sweep.md#why-the-pre-filter-and-why-it-can-only-ever-be-a-candidate-list)): the report tells the user to uninstall those, so enabling
one would contradict it.

Consider each remaining id in each *verifiable* scope where it has an install record (from
`installed[]`) but no raw entry in that scope's own `enabledPlugins` map: **`user` scope, or
`project`/`local` scope with `currentProject: true`, never a `project`/`local` record for a different
repo** (same restriction as `missing_from_enabled` itself, for the same reason: this invocation never
reads another repo's settings files, so it cannot know whether that record is genuinely unmentioned
there or already has its own entry, and acting on it would risk mutating the current repo or an
unread repo instead).

**`sync` never writes a committed settings file: the scope decides whether this step acts or
reports.** SKILL.md's scope section makes `converge` the one action that may touch a committed
`.claude/settings.json`, and only behind its confirm gate. `enable <id> -s project` writes exactly
that file (verified on Claude Code 2.1.228, re-verified unchanged on 2.1.261, see [scope-semantics.md](scope-semantics.md)), so this
step must not issue it. Confirming instead of skipping is not an option: `converge` can afford a
confirm because it *aborts* on a session that fails the autonomy test (SKILL.md), while `sync` is the on-demand and headless
maintenance action with no such abort, so there may be no human to answer.

- **`user` and `local`: enable automatically.** Neither is team-shared state: `user` writes
  machine-scope `~/.claude/settings.json`, and `local` writes the gitignored
  `.claude/settings.local.json`.

  ```bash
  claude plugin enable <id> -s user     # or -s local
  ```

- **`project`: never enable; report it, but only when the report would be runnable.** The render's
  `Action needed` item carries the exact command, so the user can run
  it deliberately and review the resulting diff:

  ```bash
  (cd "<that record's projectPath>" && claude plugin enable <id>@<marketplace> -s project)
  ```

  The `cd`-into-its-own-`projectPath` form is required for the reason
  [converge.md](converge.md) Step 2 gives, that `-s project` has no path flag and always acts on the
  current directory, and the id stays fully qualified per [gotchas.md](gotchas.md).

  **Order matters: suppress this row for any id the `user`/`local` branch just enabled.** An id
  with no `enabledPlugins` entry anywhere but install records at *both* `user` and `project` scope
  produces two rows in one run. The `user` row enables first, and `enable -s project` gates on the
  **merged effective** value, not that scope's raw map (see
  [scope-semantics.md](scope-semantics.md)), so the reported command would then fail with
  `Plugin "<id>" is already enabled at project scope`, a report that hands the user a command
  guaranteed to error. Emit the `project` row only for an id this step did **not** enable at `user`
  or `local` scope; in practice that means an id whose only verifiable record is the project one.
  Skipping is correct rather than merely convenient: after the `user` enable the plugin already
  loads in that project by scope precedence, so nothing is broken: only the team-shared *declaration*
  is absent, and that is a deliberate choice for the user to make, not drift for `sync` to report as
  actionable.

Never touches an id that has an explicit entry anywhere (true means already enabled, nothing to do;
false means a deliberate opt-out, never flipped). This step only fills a genuine gap: installed but never
recorded either way.
