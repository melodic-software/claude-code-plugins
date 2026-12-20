<!-- GENERATED from lib/git-hooks/git-hook-decisions.md by scripts/sync-shared-copies.sh. Do not edit this copy:
edit the canonical source, then rerun the script. -->

# Git-hook install and decisions

The shared procedure behind a setup skill's `check inspect` and `apply install-git-hooks` actions,
and the `decisions[]` kinds the installer returns. The setup skill supplies `<plugin>` (its plugin
name), `<install>` (the absolute path of its `lib/git-hooks/install.mjs`), `<verify-step>` (its
`check` step that reports `verify` lines) and its entry names.

## check inspect

Lists what runs at each git hook stage in this repository, under whichever hook manager it uses,
and times this plugin's own entries. Run `node "<install>" inspect` from the repository (add
`--runs <n>` to time each entry more often) and render its JSON as one table per stage: each item's
kind, name and source, then its `measured` median and range with the input it ran on and its exit
codes, or `not measured` with the `notMeasured` reason. A stage whose `installed` is false has no
hook file git runs: say the manager's install step has not run in this clone. The script runs only
this plugin's installed entries that change no files and still match what the plugin ships; it
never runs a repository's own hook, another plugin's entry, a lefthook job or a Husky.Net task. To
place a new check, compare the numbers with the duration budgets in the check-placement contract
(`docs/contracts/check-placement/README.md#duration-budgets` in the marketplace repository).
Modify nothing. Outside a git repository, report INFO and stop.

## apply install-git-hooks

Registers the plugin's git-hook entries (`git-hooks/entries.json`) with the repository's hook
manager. The installer only detects, renders and writes files the plugin owns; every step that
needs judgment comes back to you as a `decisions[]` item, which you reason about and apply with
your own edit tools.

1. **Scope.** Use the argument when given. Otherwise, when the user is present, ask: `local` (this
   clone only, nothing committed), `shared` (committed for the team, so every teammate and agent
   gets it), or `machine` (installed once in `~/.config/git/plugin-hooks` via global
   `core.hooksPath` chaining each repository's own hooks first, without adding files to any
   repository). When nobody can answer, use `local`.
2. **Plan.** For `local`, run `node "<install>" plan --scope local`. For `machine`, run
   `node "<install>" plan --scope machine` (read-only; global `core.hooksPath` is written only by
   an explicit `copy --scope machine`, and `uninstall --scope machine` restores the prior global
   `core.hooksPath`). For `shared`, run
   `plan --scope remote` first: with lefthook, or no hook manager yet, the committed `lefthook.yml`
   gets one `remotes:` entry naming the marketplace's root `lefthook-remote.yml`, which fetches
   every plugin's hooks from its main branch, so nothing is copied and no refresh is ever
   committed. When it returns `remote-needs-lefthook` (husky or plain hooks) or
   `remote-source-dir`, run `plan --scope shared` instead, which commits copies under
   `.githooks/<plugin>/`. Read the JSON: `manager`, `actions[]`, `decisions[]`.
3. **Manager conflict.** A `manager-conflict` decision lists the evidence (two managers, or one
   this installer does not drive, such as the pre-commit framework). Show it and ask which manager
   should carry the entry; rerun `plan` with `--manager lefthook|husky|plain`. Without an answer,
   stop here and report.
4. **Actions.** A remote plan has none. When `actions[]` holds `copy` items, run
   `node "<install>" copy --scope <scope>` (plus the same `--manager` when you passed one). It
   prints `installed`, `refreshed`, `unchanged`, `refused`, `blocked`, `unsafe-path` or
   `stage-failed` per entry; `refused` means a locally edited copy or dispatcher, which the
   `modified` decision covers, `blocked` that another tool owns the local hooks directory, which
   the `hooks-path-owned` decision covers, `unsafe-path` the decision of that name, and
   `stage-failed` that `git add` failed on a shared install: report it, since the team would not
   receive the files. It adds one row per retired entry it found installed: `retired` (its marker
   and copy removed), `stubbed` (its copy replaced with a stub that exits 0 while a hook-manager
   job, line or config hook still runs it), `refused` (a copy edited after install, kept until
   `--force`) or `unsafe-path` (a symlink on the way, so nothing was removed); the retired
   `superseded` decision covers what remains.
5. **Decisions.** Apply each kind as [Decisions](#decisions) says, then rerun `plan` until only
   the decisions you chose to leave remain.
6. **Verify.** Run `verify` and report its lines as `<verify-step>` does.

A remote entry stays in the committed `lefthook.yml`, so stop it in one clone by skipping its job,
`<plugin>-remote-<entry>`, in the clone's gitignored lefthook local config, written as lefthook's
docs say at the time (pointer: [lefthook-local](https://lefthook.dev/examples/lefthook-local/) and
[skip](https://lefthook.dev/configuration/skip/)); a failing remote job prints that skip, and the
[adoption path](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/check-placement/adopting-git-hooks.md#when-a-remote-job-breaks)
says when to use it and how to drop it.

When the user does not want an entry in this clone, run `node "<install>" decline --entry <entry>`;
the session-start drift line then stays silent until `verify` runs by hand, and `--undo` reverses
it. Add `--global` (with or without `--undo`) to decline the entry in every clone;
`git config --global checks.git-hooks.declined true` declines every entry of every plugin, and an
entry's own key set to `false` in a clone opts that entry back in. The [adoption
path](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/check-placement/adopting-git-hooks.md)
explains each install scope to the user, and for a formatter why its cleanup PR comes first.

## Decisions

The `decisions[]` kinds that `install.mjs plan` returns, and what the setup agent does with each.
The installer never applies these itself: each needs judgment about a file or a choice the user
owns.

| Kind | What you do |
|---|---|
| `lefthook-config`, `husky-config` | Merge `snippet` into `file` (a remote plan's snippet is one `remotes:` entry naming the marketplace's root `lefthook-remote.yml`, which covers every plugin's entries, at the `git_url` of the marketplace the plugin was installed from (its GitHub or git source), else the one `entries.json` ships: add it to an existing `remotes:` list, or, where an entry for the same `git_url` already lists per-plugin configs, replace them with that one file; with `foundRef`, the entry exists on that other ref, so set its `ref` to the snippet's; with `entries`, the snippet is one `piped` group job that runs those entries in that order, so merge it as one job and never split it), keeping the user's own jobs, comments and order; create the file when absent. For a TOML or JSON lefthook config, write the same job in that format. When `detect` reports `variant: "husky.net"` and you create `.husky/<event>`, start it with `#!/bin/sh`, make it executable and stage it at mode 100755: Husky.Net points `core.hooksPath` at `.husky`, so git runs the file directly and skips one that is not executable. |
| `lefthook-install` | Run `lefthook install` so the manager's hooks exist in this clone; for a remote plan it also fetches the remote, so rerun it when it reported that it could not sync. |
| `remote-source-dir` | The lefthook config sets `source_dir` (`sourceDir`) to a directory other than `.lefthook/`, the only place the remote holds its scripts, so the remote's jobs would not find them. Pointer: lefthook's [`remotes`](https://lefthook.dev/configuration/remotes/#remotes) on a remote's script `source_dir`. Tell the user and run `plan --scope shared` instead, unless they move their scripts to the default `.lefthook/`. |
| `remote-needs-lefthook` | The repository uses husky or plain hooks, which have no remotes: run `plan --scope shared` instead. |
| `husky-install` | Tell the user to run the project's install so husky's hooks exist in this clone. |
| `husky-shared-only` | Say husky has no per-clone hooks and offer `scope=shared`. |
| `shared-entries` | Comes before `hooks-path`: `files` are repository paths under `.githooks/` that `hooks-path` may also run, though this plugin did not install them (other markers, this plugin's own marker with the script it names when that script is not the copy `copy` writes, `*.pre-checks` hooks, other hook files, tracked `.githooks/local/` files). Show the user the list and what each marker or hook runs, and run `hooks-path` only on their yes. |
| `hooks-path` | Plain shared hooks: run `command` in this clone, and tell the user every clone runs it once. |
| `foreign-hook` | Read the existing hook. If it should keep running, move it to `chainAs` (the dispatcher runs it first) and rerun `copy`; otherwise ask. |
| `exclude` | Append `line` to `file` (the clone's `info/exclude`). |
| `gitattributes` | Add `line` to `.gitattributes`, so the shared copies keep LF endings. |
| `modified` | `file` is a locally edited copy, or a hook at the dispatcher's path that carries its sentinel line but is not the dispatcher. Show how it differs from the plugin's version; overwrite with `copy --force` only on the user's yes. |
| `unsafe-path` | `file` is a symlink on the way to a file `copy` writes, so a write could land outside the repository; `copy` reports `unsafe-path` and writes nothing for that entry. Show the user where the link points and ask them to remove it; never write through it. |
| `migrate` | After the shared entry verifies `ok`, remove the listed local copies, their `<event>.d/` markers and any `lefthook-local` job, on the user's yes. With `from: shared` (a remote plan), remove `dir` (`.githooks/<plugin>/`), the listed `jobs` from the lefthook config, and any exclusion that names `dir`; these are committed changes, made on the user's yes. |
| `superseded` | `entry` was installed under `from`, a former name of this plugin that its `entries.json` declares in `earlierNames`. Show the user the list and, on their yes, retire it: delete `dirs` (`git rm -r` for tracked `.githooks/` content, so teammates get the removal), `markers`, and any hook-manager line that runs one of `scripts`; remove each of `jobs` (`name` from `file`); unset each `config` key in the config `file` that sets it (`git config --file <file> --unset-all <key>`, or with a `value`, `git config --file <file> --fixed-value --unset <key> <value>`). When the decision has `carry`, first run `install.mjs decline --entry <entry>`, adding `--opt-in` when `carry` is `opt-in`: it writes the value this clone resolves from the earlier-name keys to this plugin's own key in this clone's local config. Then unset each of `declines` not marked `keep` (`git config --file <file> --unset-all <key>`); those are lines in this clone's own local or worktree config. Never edit a line marked `keep`. One marked `shared` sits in a system or global file, or a file one includes, and may be what keeps the decline or opt-in in other clones: show the user the exact `git config --file <file> --unset-all <key>` command and tell them to run it only after `/<plugin>:setup apply install-git-hooks` has run in every clone that relies on that line. One marked `included` sits in a file a local include pulls in, which other files may share: report it the same way. Any other `keep` line belongs to earlier plugin names whose keys resolve to different values, or to no boolean, so nothing is carried: report it for the user to resolve. A `file` of null (a key set on the command line) is reported only. Pass each listed path, key and value to a command as a single quoted argument and never interpolate it into a shell string: they come from the repository and its config. Rerun `plan` until the `superseded` decision holds only `keep` lines. |
| `superseded` with `retired: true` | `entry` is one this plugin removed (`retiredEntries` in its `entries.json`), still installed here. Its fields: `jobs` (the job `name` under the lefthook `hook` key in `file`; remove only that hook's job of that name), `lines` (the line in husky `file` that `runs` a copy), `config` (`key` set in `file`), `files` (stamped copies), `stubs` (copies `copy` already replaced with a stub that exits 0), `modified` (copies edited after install), `configHook` (copies under the global config-hook directory), `configHookModified` (such copies edited after install) and `markers` (`<event>.d/` markers). Show the user the list and, on their yes: remove each of `jobs` from its `file`; delete the line that runs `runs` from each of `lines`; unset each `config` key (`git config --file <file> --unset-all <key>`). `copy` handles the rest: it deletes `markers`, deletes `files` and `stubs` once nothing in `jobs`, `lines` or `config` runs them, and until then replaces each of `files` with a stub that exits 0, so leftover wiring passes harmlessly. It replaces a `modified` copy only with `--force`, after you showed the user the edit (it reports `refused` otherwise). For each of `configHook`, run `install.mjs config-hook` again: it rewrites the global include and deletes the retired copy, or, while a `config` key still runs it, replaces it with the stub and reports `stubbed`; it keeps each of `configHookModified` (reporting `refused`) until `--force`, after you showed the user the edit. `copy` reports `stubbed` for an entry whose copy it replaced with a stub. When the decision has `carriedBy` (the current entry that now runs the retired check) and `carrierState` (that entry's `verify` state) is `ok`, `modified` or `stale`, tell the user the check runs only through that entry, naming an edited or out-of-date copy of it: those states mean its hook manager still runs it; when `carrierState` is `missing` (not installed, or installed but not wired into the hook manager, whatever the copy's state), tell them the check does not run at commit until that entry is installed and wired; when `carrierDeclined` is true, tell them the check no longer runs at commit because that entry is declined. Never edit the entry's decline key: the plugin's own scripts may still read it. Pass each path and key as a single quoted argument. Rerun `copy` and `plan` until no retired `superseded` decision remains. |
| `declined` | This clone declined the entry. In an attended run ask whether to install it (an install clears the decline); unattended, leave it. |
| `missing-tool` | Report `install` as the way to get the tool; never install it yourself. |
| `no-ci-rerun` | Tell the user no CI workflow in this repository runs `tool`, so a skipped or human-passed commit is not re-checked anywhere. |
| `hooks-path-owned` | `core.hooksPath` points the local hooks dir at another tool's directory (`dir`), so nothing was written. Offer `scope=shared` through that manager, or ask before changing `core.hooksPath`. |
| `machine-hooks-path` | Machine-wide install will store any prior global `core.hooksPath` and point global `core.hooksPath` at the shared chaining wrapper directory (`~/.config/git/plugin-hooks`). Only applied on explicit `copy --scope machine`; `uninstall --scope machine` restores the prior value. |
| `manager-conflict` | Show `evidence` and ask which manager carries the entry; rerun `plan` with `--manager`. |
