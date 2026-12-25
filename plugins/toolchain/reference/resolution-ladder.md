# Ecosystem command resolution ladder

How `/toolchain:check` and `/toolchain:lint` resolve the per-ecosystem build/test/lint
command surface. Both skills read this one document; neither bakes its own table.

Implements the ecosystem-commands contract "Resolution ladder (plugin behavior)":
<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/ecosystem-commands.md>.

## The command surface

Each ecosystem is one record, named by the ecosystem identifier (lowercase kebab-case): an entry
`conventions.ecosystems.<ecosystem>` in the root `automation.json`, or one YAML file whose stem is
the identifier. Both hold the same keys, conforming to the contract's `ecosystem.schema.json`. Command keys are **opaque shell strings**:

- `build-cmd`: build/compile verification; `null` when the ecosystem has no build step
- `test-cmd`: test command; `null` when no test framework is wired
- `test-changed-cmd`: optional change-scoped test command over `<files>`. `/toolchain:check` runs
  it in place of `test-cmd` for a change, and `test-cmd` under `all` or when `<files>` is empty.
  The repository's CI calls the same recorded command.
- `check-cmd`: lint/format check, no file modification; `null` when lint does not apply
- `lint-cmd`: optional report-only lint command (no file modification, no format check);
  `/toolchain:check` and `/toolchain:lint` run it in place of `check-cmd` when it is set, and no
  hook runs it; `null` or absent when the repository has no separate lint command
- `fix-cmd`: **format-only** auto-fix (whitespace / import layout / style); `null` when absent.
  Must not apply semantic/code-changing lint autofixes. `/toolchain:lint --fix` runs this key.
- `code-fix-cmd`: **code-changing** auto-fix (lint autofixes that rewrite logic, delete unused
  imports, apply safe/unsafe code edits); `null` when absent. `/toolchain:lint --code-fix` runs
  this key behind that skill's confirmation / `--yes` gate, never bare `--fix`.

Plus `globs` (required, classifies changed files), and optional `enabled` (default `true`; a consumer
sets `false` to disable an ecosystem without deleting its record), `anchor`, `project-discovery`,
`opt-in`, `install-hint`, `tool-pin` (pinned tool versions keyed by tool name, with the running skill
warning on installed-vs-pinned drift; inert when absent), `requires` (per command key, what the command
needs beyond its tool on `PATH`, each entry a `name`, a read-only `probe`, an optional `hint` and an optional `run-from`;
`/toolchain:check`'s "Declared prerequisites" says how both skills apply it), `gates`, `notes`. Placeholders substituted by the running skill:
`<files>` (changed-files list scoped to this ecosystem), `<solution-or-project-file>` (resolved per
`anchor`), `<project-dir>` (each root from `project-discovery`), `$REPO_ROOT`
(`git rev-parse --show-toplevel`).

## Org layer

The organization's record is a rung-1 layer between user-global and team. This plugin's
`reference/ecosystem-org-record.sh` finds it. Run it with `bash`, before the first resolution, as
`reference/ecosystem-org-record.sh --root "$REPO_ROOT"`: it prints one row for each record that applies to
the repository, `<ecosystem>`, the file to read, and the name to cite, separated by tabs. A key the
team record or the personal override sets wins over the org record, a list is replaced whole, and every
key they leave out comes from the org record. `notes` is the exception, because it is prose that a
later layer would hide: read the `notes` of every layer, and where two contradict, follow the later one.

- **Look for the record no other way.** The script decides which repository may supply commands. An
  `<ecosystem>.org.yaml` in the consuming repository is not read.
- **Exit 3 is no org layer:** say nothing. Exit 4 means that the repository names a standards
  repository that cannot be read: put the printed line below the table and go on without the layer.
- **An `assumed:` line cites the row's third column** and the line number in that file.

- A layer that does not parse is reported and read as absent; the layers that parse still resolve.
- Nothing here writes the org record. A difference goes in the team record, which then holds only
  the keys that differ.
- For `/toolchain:check --propose-records`, an org record alone does not stop a draft. The draft holds
  only the keys the org record leaves out, and the script refuses any other: pass `write` no
  `--glob` when the org record sets `globs`.
  An ecosystem whose `assumed:` lines all cite the org record needs no draft.

## Covered ecosystems

No closed list decides which ecosystem ids a run accepts. An id is **covered** when any of these
holds:

- **Recorded.** `conventions.ecosystems` in the root `automation.json` has the key `<id>`, a
  `<id>.yaml` or `<id>.local.yaml` exists at a rung-1 layer (user-global, team or
  personal override), or the "Org layer" script printed a row for the id, whatever the id.
- **Stated.** The repository's own instructions (the files "Unattended runs" lists under
  Stated) name a command for the id. Its globs are the file types that command checks.
- **Inferred this run.** Rung 2 inferred a command surface for the id from the repo's build files
  in this run. In a repository with no ecosystem record of its own (none at the org, team or
  personal layer; a user-global record does not count), a changed file's own language or format, read from
  its extension, also infers its id, with that type's extensions as its globs. The report names each inferred id with the globs inferred for it, on one line per
  id: `Inferred <id>: globs <glob>, <glob>`.

Name a stated or inferred id by the id the skills' aliases resolve to where one fits (`dotnet`, <!-- portability-ok: R6 kept-adapter ecosystem id alias and lockfile inference rule -->
`python`, `typescript` for a JavaScript or TypeScript package, `bash` for shell, `powershell`,
`markdown`, `go`), else by the language or format's lowercase kebab-case name. The plugin ships no
ecosystem file, so no id is covered unless it is recorded, stated or inferred. Once a repository
records any ecosystem of its own (at the org, team or personal layer), a file type no layer records,
nothing states and no build file implies is outside every ecosystem.

Before detection, `all` or an ecosystem filter, look for build files of ecosystems that are not
recorded (a `Cargo.toml`, a `pyproject.toml`, a `package.json`) and run rung 2 for each id they
point to. Add each stated id, and in a repository with no ecosystem record of its own (none at
the org, team or personal layer), each id a changed file's type infers. So a stated or inferred id
joins the set before any glob is matched or any filter is checked.
Detection, `all`, an ecosystem filter and the files-outside-every-ecosystem rule all read this set.
An unattended run takes only the id and its globs from this pass, offers nothing, and resolves the
id's commands by "Unattended runs" below.

A filter naming an id that is still not covered after that pass goes to rung 3: ask for its command and offer
`/toolchain:setup` to record it. With nobody to ask, run nothing for it and report
`<id>: no record and nothing to infer it from`.

## Resolution per ecosystem (three rungs)

Resolve each ecosystem independently, and within it each command key the run will execute, in
order; stop at the first rung that yields it:

1. **Consumer record present → authoritative.** Read `automation.json#conventions.ecosystems.<ecosystem>`
   at the consuming repo's root, else `docs/conventions/ecosystems/<ecosystem>.yaml`. Layer additively, **per key**, in this order. A later layer overrides
   earlier layers key-by-key and never replaces the base wholesale:
   `~/.claude/ecosystems/<ecosystem>.yaml` (user-global) →
   the org record (when "Org layer" finds one) →
   `automation.json#conventions.ecosystems.<ecosystem>`, else
   `docs/conventions/ecosystems/<ecosystem>.yaml` (team) →
   `docs/conventions/ecosystems/<ecosystem>.local.yaml` (personal override). Use the resolved
   values, an explicit `null` included. The `automation.json` entry is the whole team layer for its
   ecosystem: a team YAML file of the same name, at either location, is not read, and the report
   names it as shadowed. A personal override still applies over the entry.
   A team or personal file absent at `docs/conventions/ecosystems/` is read from the legacy `.claude/ecosystems/`;
   with both present the `docs/conventions/` file wins and the report names both paths
   (the contract's "Legacy location").
2. **Absent → infer, then offer to persist.** Infer the command surface from the repo's build files
   (solution files, `pyproject.toml`, `package.json`, …) and **offer to write** the inferred
   `docs/conventions/ecosystems/<ecosystem>.yaml` via `/toolchain:setup` so the next run reads rung 1.
   An inferred command that runs a tool through a package runner (`npx`, `pnpm dlx`, `yarn dlx`,
   `bunx`, `uvx`) names the package the project's manifest declares, never a shorter name the
   runner could resolve to someone else's package (`@biomejs/biome`, not `biome`), and passes the
   runner's no-download option where it has one (`npx --no`), so the runner never fetches and runs
   a package the project did not declare.
3. **Cannot infer → ask.** Ask the user for the command; offer to persist it via `/toolchain:setup`.

**Nothing resolved → report it unresolved.** When no rung yields a command for a key, run nothing
in its place. Its cell reads `skip (unresolved: <ecosystem>.<key>)`, an environment skip that
leaves the run `INCOMPLETE`, with one line below the table naming the files read. The plugin
ships no default command to fall back to.

**`enabled: false` → skip the ecosystem.** After resolution, an ecosystem whose resolved `enabled` is
`false` is not run. Detection skips it and it is excluded even from `all`. This is the consumer's
opt-out. (A later layer can also flip `enabled` back to `true` per-key.)

**Malformed consumer record → warn and degrade to rung 2**, never a hard stop: surface the parse/schema
error, then infer as if the record were absent. An `automation.json` that does not parse holds no
record, so the team YAML files are read. (Consuming repos should validate their own files against
the schema in a gate; plugins fail soft.) Unknown keys are inert. A command key the run will
execute that the record leaves out goes on to rungs 2 and 3 for that key in an attended run, and to
the stated and inferred sources in an unattended run (see "Unattended runs" below). A key the run
does not execute (`fix-cmd` and `code-fix-cmd` in a check run) is never inferred or asked for. In
an attended run, `test-changed-cmd` and `lint-cmd` are not inferred or asked for either: each runs
only when recorded, and its absence leaves `test-cmd` or `check-cmd` to run. `gates` come only from
a record or the project's documented conventions, never from inference or a question.

## Run kind

Decide it once, before the first read, and stop at the first check that holds (the
ecosystem-resolution contract's detector:
<https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/lib/references/ecosystem-resolution-overview.md>):

1. The invocation says it is unattended: an `--unattended` argument, `CLAUDE_CODE_REMOTE` set,
   `claude -p`, a scheduled, loop or CI lane, or a subagent an unattended run dispatched. The run
   is unattended.
2. The session holds a message a person wrote other than the one that started this run, such as an
   earlier turn or a reply to an earlier question. The run is attended. The starting message
   alone, a `/toolchain:check` or `/toolchain:lint` with its arguments or a request to run one, is
   no such message.
3. Otherwise the run is unattended. A run that cannot tell counts as unattended.

An attended run uses the three rungs above. An unattended run uses the next section in their place.

## Unattended runs

An unattended run resolves each command it would run (`build-cmd`, `test-cmd`, `check-cmd`,
`lint-cmd`, `fix-cmd`, `code-fix-cmd`, and each `gates[]` item's `cmd`) from these sources only,
in this order, stopping at the first that yields it:

1. **Recorded.** Rung 1's layered record. A recorded `null` is resolved: the cell reads as not
   applicable. A key the record leaves out is not recorded, even when the record exists for that
   ecosystem: it goes to the next sources like a key with no record at all, and no source here
   reads it as not applicable. To resolve it unattended, the record spells it out (`null` where
   nothing applies).
2. **Stated.** The repository's own instructions (`CLAUDE.md`, an `AGENTS.md`, a `.claude/rules/`
   file, `CONTRIBUTING.md`) name the command for that ecosystem and key.
3. **Inferred.** The repository's files imply exactly one command, and only of these shapes, run
   as found with no flag added: a manifest script (`package.json` `scripts.test`, run through the
   package manager its lockfile names, `npm` with no lockfile), a task-runner target (a `Makefile`
   target, a `justfile` recipe), or the build tool's own verb on a named entry point
   (`dotnet build Cart.sln`, `cargo build` beside the one `Cargo.toml`, `cargo clippy` for its `check-cmd`). A lockfile counts only <!-- portability-ok: R6 kept-adapter ecosystem id alias and lockfile inference rule -->
   when it is present and `git ls-files` lists it, so an untracked lockfile names no package
   manager. Outside a git repository, or when git cannot list the files, every lockfile present
   counts.

Nothing else supplies a command. An unattended run never asks (rung 3) and copies no command text
out of a CI workflow file. The commands under `conventions.ecosystems` in `automation.json` are
records, not CI text; no other key of that file supplies one. A malformed record degrades to the stated and inferred sources.

- **Log each command as assumed.** Before a resolved command runs, print one line for it:
  `assumed: <ecosystem>.<key>=<command> (<file>:<line>)`, naming the record line, the stating line
  or the implying line. Repeat every `assumed:` line below the report's table.
- **Report what stays unresolved.** A key no source resolved does not run, and nothing runs in its
  place. Its cell reads `skip (unresolved: <ecosystem>.<key>)`, an environment skip that leaves the
  run `INCOMPLETE`, with one line below the table naming the files read.
- **A tie is unresolved.** Two or more candidates for one key with nothing in the repository to
  choose between them: run none, report the key's cell as unresolved, and name every candidate with
  its file below the table.
- **Install nothing, write nothing.** Install no dependency or tool, change no `automation.json`, write no
  `docs/conventions/ecosystems/` or legacy `.claude/ecosystems/` file, and offer no `/toolchain:setup` persist. To make the next
  unattended run resolve a key, a person records it with `/toolchain:setup apply <ecosystem>`, or merges a
  lane's record pull request (`/toolchain:check --propose-records` drafts one).

## Setup writer

`/toolchain:setup` is the re-runnable writer for rungs 2 and 3. It interviews, infers, and writes
`docs/conventions/ecosystems/*.yaml` into the consuming repo. For an ecosystem that
`automation.json` records, it writes no team file, which no reader would use, and gives the person the
changed entry to put in `automation.json`. Recommend the consumer add
the recursive `docs/conventions/**/*.local.*` line to `.gitignore`.
