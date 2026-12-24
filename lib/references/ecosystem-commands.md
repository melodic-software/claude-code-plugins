# Ecosystem Commands Convention

A versioned, marketplace-wide contract for how a consuming repository declares its per-ecosystem
build/test/lint command surface, and how plugins resolve it. The consumer tracks one record per
ecosystem, under `conventions.ecosystems` in the root `automation.json` or as one YAML file under
`docs/conventions/ecosystems/`, over its organization's optional record; every plugin
that needs to know "what command builds / tests / lints `<ecosystem>` in this repo" reads those
records instead of baking its own table.

This README owns the contract prose; the schemas and worked fixtures live under
`schemas/ecosystem-commands/`: `ecosystem.schema.json` (a complete record),
`ecosystem-override.schema.json` (a file layered over another one), and `examples/` (worked fixtures).

## Why this contract exists

Before it, the same command truth was encoded independently in at least three places across this
marketplace, in the `toolchain` plugin's `/toolchain:check` reference table, its `/toolchain:lint` reference table
(already divergent from `/toolchain:check`'s), and a `review` agent's inline defaults (since retired), with no consumer-declared source any of them could defer to. The concern is cross-plugin
by demonstrated fact, so the contract lives here in marketplace conventions (the same reasoning as
`lib/references/hook-telemetry.md`), not inside any one plugin.

## The two layers: canonical verb vs context binding

The contract covers exactly one layer and deliberately excludes the other:

- **Canonical verb, one concern, owned here.** Which tool and flags constitute "lint Python in this
  repo" (`uv run ruff check . --no-fix`). When the verb changes, every surface that runs it must
  change together; divergence is always a bug. The verb belongs in exactly one place: the
  organization's record when every repository runs it the same way, else this
  repository's team record.
- **Context binding, several concerns, owned elsewhere.** Which file set, when, with what wrapper:
  git hooks bind verbs to staged files (`{staged_files}` templating), CI binds them to the full
  solution with gate-specific flags, an agent binds them to a targeted project or single test.
  Bindings legitimately differ per surface and stay in that surface's own config (lefthook lanes, CI
  workflows), which should cite the ecosystem file for the canonical verb rather than treat their
  binding as a second source of truth.

The split shows up in tooling design: lefthook's file templating and pre-commit's
staged-vs-`--all-files` modes exist precisely because the same literal command string is not correct
across contexts.

## File layout and resolution

**The root `automation.json` comes first.** An entry `conventions.ecosystems.<ecosystem>` holds the
same keys as a team file and is the whole team layer for that ecosystem: a team YAML file of the
same name is not read, at either location. The org record under it and the personal override
over it still apply. A repository that has no `automation.json`, or whose file does not name the
ecosystem, uses the YAML files.

One file per ecosystem, named by ecosystem identifier (lowercase kebab-case; the filename stem is the
identifier):

```text
docs/conventions/ecosystems/
  dotnet.yaml            # tracked, team truth
  dotnet.local.yaml      # gitignored, personal override
  python.yaml
  ...
~/.claude/ecosystems/
  dotnet.yaml            # optional user-global defaults (all repos on a machine)
<standards repository>/docs/conventions/ecosystems/
  dotnet.org.yaml        # optional organization record, read from there and never copied
```

Resolution per ecosystem, additive per key: **user-global → org record → team record → personal
override**. A later layer overrides earlier layers key-by-key and never replaces the base file
wholesale (the same resolution the extensibility contract specifies for tracked rich config, and the
same vendor-defaults-plus-drop-in-overrides shape the UAPI configuration-files specification
standardizes). A list (`globs`, `gates`) is one value and is replaced whole; `requires` and
`tool-pin` are mappings and merge entry by entry. Recommended consumer `.gitignore` line: the
recursive `docs/conventions/**/*.local.*`.

The drop-in folder form is deliberate because each ecosystem is an independent slice with its own lifecycle,
so adding one is a new file, retiring one is a deletion, and a toolchain change is a single-file diff.

## Org layer

An organization keeps one `docs/conventions/ecosystems/<ecosystem>.org.yaml` per ecosystem in its
standards repository. Every reader takes it from there, so there is one source and no copy. The file
is a complete record: `globs` and the commands every repository of the organization runs the same way.

**One helper finds it.** Every plugin that reads ecosystem records ships
[`reference/ecosystem-org-record.sh`](../../docs/contracts/ecosystem-resolution/ecosystem-org-record.sh), and its `--help` holds the
usage and the exit codes. No reader looks for the file another way.

- **The repository is named by `conventions.standardsRepository`** in the root `automation.json`, as
  `<owner>/<repo>`; `none` names none. Without that key, `standards_repository` in
  `docs/conventions/source-control.yaml` names it. The records hold commands that run, so the
  name is read from origin's default branch, or from the base commit a caller passes, and never from
  the work tree. A pull request cannot point a run at another repository's commands.
- **The clone is `STANDARDS_DIR`, else the one under the `ghq` root,** and the records are read from
  origin's default branch in it, whatever is checked out there. An unmerged branch or an uncommitted
  edit of a record supplies no command. The helper fetches nothing, so a merged change counts once
  that clone has fetched it. The path it prints is an export, not a file to edit: in the clone's git
  folder or, where that is read-only, in the user's temporary folder.
- **Without a name, a clone or a readable record there is no org layer,** and the other layers resolve
  as they would without one. The helper then prints one line, which gives the fix when the repository
  is named.
- **A record covers an ecosystem only while the repository has a file its `globs` match.** With no
  `<ecosystem>` argument, the helper lists the records that pass this test.

How the layers combine:

- **An org record alone configures the ecosystem.** Every reader treats it as a record of the
  repository's own, not as a missing one.
- **The team file over it holds only the keys that differ.** A key repeated with the org value is a
  copy that goes stale when the org record changes. A team file with no key left is deleted. A wrong
  org value is corrected in the standards repository.
- **`notes` add up.** A team file's `notes` do not replace the org record's: a reader takes both, and
  follows the later layer where they contradict. So a team file states only its own caveat.
- **A changed command states its own prerequisites.** `requires` merges per command key, so a team
  file that changes a command whose org record has a `requires` entry sets that entry too, to `null`
  when the new command needs none.

```yaml
# bash.org.yaml, in the standards repository
globs: ["*.sh", "*.bash"]
check-cmd: "shellcheck <files>"
fix-cmd: "shfmt -w <files>"
```

```yaml
# bash.yaml, this repository's difference
test-cmd: "bats tests"
```

An `<ecosystem>.org.yaml` in the repository itself is not read.

## Location (recorded deviations)

The records live in the repository's convention home, beside every other plugin setting
([ADR 0075](../../docs/adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)),
so any agent or tool reads them without reaching into one provider's folder. The folder is named by
**concern**, not by plugin: the concern is consumed by more than one plugin (`toolchain`,
`code-metrics`, `verification`, `source-control`), and plugin boundaries are the volatile axis.

Two deviations from the [config-cascade contract](config-cascade.md) are declared here:

- **Folder form.** The cascade gives a new surface one `<home>/<concern>.yaml` file and no folder
  form. This surface keeps one file per ecosystem and layer under `docs/conventions/ecosystems/`,
  for the drop-in reason above. The path is fixed at `docs/conventions/`, whatever home the repository
  binds.
- **User-global file.** The cascade has no user-global file layer and moves per-person values into
  `userConfig`. Readers still honor `~/.claude/ecosystems/<ecosystem>.yaml` until that layer
  migrates in its own change.

## Legacy location

Records used to live under `.claude/ecosystems/`. Until every repository holding records has moved
them, a reader that finds no team or personal file of a name under `docs/conventions/ecosystems/`
reads that file from `.claude/ecosystems/`, so a repository not yet moved keeps its commands. With a
file of the same name at both, the `docs/conventions/` file wins and the reader names both paths in
one warning. `/toolchain:setup apply` moves legacy files with `git mv`. The legacy read ends in the
next major version of this contract, released once that sweep is complete.

## Resolution ladder (plugin behavior)

Plugins resolve the command surface per [`ecosystem-resolution`](../../docs/contracts/ecosystem-resolution/README.md),
which owns when a skill reads, infers, asks and records. A present
`automation.json#conventions.ecosystems.<ecosystem>`, `docs/conventions/ecosystems/<ecosystem>.yaml` (or its legacy file, per "Legacy location") or
org record is authoritative. The owning plugin's re-runnable `setup` action is the only writer of the
team file. No plugin writes the org record or edits `automation.json`: for an ecosystem that file
names, `setup` shows the person the changed entry.

When nothing resolves, a plugin reports the key as unresolved and runs nothing; it ships no default
command.

## Schema

A complete record, meaning an org record or an `<ecosystem>.yaml` with no org record beneath it,
conforms to [`ecosystem.schema.json`](../../schemas/ecosystem-commands/ecosystem.schema.json), which requires `globs`. A
file layered over another one, meaning an `<ecosystem>.yaml` over an org record or an
`<ecosystem>.local.yaml`, conforms to
[`ecosystem-override.schema.json`](../../schemas/ecosystem-commands/ecosystem-override.schema.json): the same keys, none required.
Command values are **opaque shell strings**: the contract does not parse, template, or interpret
them beyond the documented placeholders:

| Placeholder | Meaning |
|---|---|
| `<files>` | The changed-files list scoped to this ecosystem |
| `<solution-or-project-file>` | Resolved per the ecosystem's `anchor` |
| `<project-dir>` | Each per-project root discovered via `project-discovery` |
| `$REPO_ROOT` | Absolute repo root (`git rev-parse --show-toplevel`) |

`fix-cmd` is **format-only** (whitespace / import layout / style). Semantic/code-changing
autofixes belong in optional `code-fix-cmd` and are invoked only by `/toolchain:lint --code-fix`
behind that skill's confirmation / `--yes` gate, never by bare `--fix`.

`lint-cmd` is the **report-only lint** command, kept apart from formatting: it changes no file and
checks no formatting. `check-cmd` keeps its meaning (a lint and format check) for existing records;
where `lint-cmd` is set, `/toolchain:lint` and `/toolchain:check` run it in place of `check-cmd`.
No hook runs a record's command: the format and lint plugins' per-edit hooks and git-hook entries run
only the adapter each plugin ships, and `fix-cmd` and `lint-cmd` run when a person asks
`/toolchain:lint` or `/toolchain:check` (the
[check-placement convention](check-placement.md), "Hooks run the shipped adapter").

`test-changed-cmd` is the **change-scoped test** command over `<files>`: it runs the tests the
changed files select, by the selection the repository's own test runner provides.
`/toolchain:check` runs it for a change and runs the full `test-cmd` under `all`, and when
`<files>` is empty. The repository's CI calls the same recorded command for a change-scoped run,
so an agent and CI select the same tests; the binding (which file set, which trigger) stays in
CI's own config.

Consumers are tolerant readers: unknown keys are inert, missing optional keys fall back to defaults.
Consuming repos should validate their files against the schema in their own gates (a
`check-jsonschema` hook or CI lane); plugins should fail soft: a malformed file is read as
absent with a warning, so the plugin goes on to infer the command, never a hard stop. Tolerant reading has a known edge: a misspelled
key (`check_cmd` for `check-cmd`) passes the default schema check as an inert unknown key, so repos
that want typo protection validate in their gate against a schema of their own that holds only
`"$schema": "https://json-schema.org/draft/2020-12/schema"`, a `$ref` to the schema the file must
meet, and `"unevaluatedProperties": false`.

### What a record leaves out

Each fact below has another owner, and a record that repeats it goes stale without anyone noticing:

- **`notes` describe how to run the commands** (a trap flag, an ordering constraint). They never
  describe a CI step or lane, cite a line number, or state a tool version.
- **`tool-pin` is only for a version that no manifest, lockfile, workflow or action holds**, so that
  the record is the version's one owner. Otherwise leave the key out and let the owner hold it.

### Gate execution scope

A `gates[]` item's `cmd` runs, by default (`run-from: ecosystem`, the implicit default when the key
is omitted), from the same location the ecosystem's own `build-cmd`/`test-cmd`/`check-cmd` use: once
per `project-discovery` root, the `anchor`'s directory, or `$REPO_ROOT` when the ecosystem defines
neither, unchanged from pre-`run-from` behavior. Set `run-from: repo-root` to force a single run
from `$REPO_ROOT` regardless of the ecosystem's `project-discovery` or `anchor`, for a repo-wide
check (protobuf generation, schema freshness) declared under a `project-discovery` ecosystem that
would otherwise run once per discovered project root, redundantly at best and failing in roots that
lack its config at worst. Under `run-from: repo-root`, a `cmd` using the `<files>` placeholder gets
the full ecosystem-scoped changed-files set (the same base definition the placeholder table above
gives), not one project's subset, because there is no single project root left to scope it to.

For the same reason, `<project-dir>` is **undefined** under `run-from: repo-root`: a single run has
no one project root to bind it to, and both plausible fallbacks, picking a root arbitrarily or
iterating them, contradict the single-run guarantee the key exists to give. A gate `cmd` that uses
`<project-dir>` while declaring `run-from: repo-root` is a configuration error; a resolver reports it
as a failure naming the gate and the unresolvable placeholder rather than guessing an expansion. Such
a gate is per-project by construction and belongs on the `ecosystem` default.

`run-from` is canonical-verb metadata, not a context binding: like `anchor`
and `project-discovery` (which already fix a gate's default execution location per repo), it is a
repo-invariant fact about *this* gate's `cmd` that every execution surface must agree on, not a
per-surface wrapper choice, so it belongs in the ecosystem file alongside them, not in a consuming
surface's own config.

### Records whose gates never run

A gate in a `yaml` or `cross-cutting` record, at any layer, never runs: `/toolchain:check` skips
these two records and `/toolchain:lint` runs no gates. Give such a check a record of its own, with
the command as `check-cmd`, which both skills run:

```yaml
# runner-policy.yaml
globs: [".github/workflows/*.yml"]
build-cmd: null
test-cmd: null
check-cmd: "node tools/runner-policy.mjs"
```

The schema cannot refuse the gate, because it does not see the file name. `/toolchain:setup check`
refuses it in the records of the repository it runs in, with
[`check-record-gates.mjs`](../../plugins/toolchain/scripts/check-record-gates.mjs). It does not read
the user-global records, and an org record is checked in the organization's standards repository. A
repository can also run the script in its own gate: `node check-record-gates.mjs <repo-root>` prints
one line for each such gate and exits 1.

### Command prerequisites

A resolver checks only that the tool a command is invoked through is on `PATH`. A command can need
more: a runtime package its script imports, or a tool at the build the repo pins for CI when the
host has another build under the same name. The optional `requires` key declares that, keyed by
command key, and a `gates[]` item carries its own `requires` list:

```yaml
check-cmd: "node tools/runner-policy.mjs && actionlint"
requires:
  check-cmd:
    - name: ajv
      probe: "test -f $REPO_ROOT/tools/node_modules/ajv/package.json"
      hint: "run npm ci in tools/"
    - name: actionlint (the build CI pins)
      probe: 'actionlint -version | head -n 1 | grep -qxF -f "$REPO_ROOT/.github/actionlint-version"'
      hint: "install the actionlint build named in .github/actionlint-version"
```

The `actionlint` probe matches the whole first line of `-version` output against the pin file, so
a missing or empty pin file reads absent rather than matching any build.

Each entry has a `name`, a `probe`, an optional `hint`, and an optional `run-from`: `repo-root`
(the default) or `ecosystem`, which probes from each location the command runs from and skips the
command only where the probe fails. A resolver applies them in this order:

1. The tool-presence check runs first; a missing tool reads `skip (tool missing: <tool>)` as before.
   An unmet single-condition `opt-in` then skips the command as before
   (`skip (opt-in unmet: <condition>)`), and its probes do not run.
2. Before the command runs, each of its entries' probes runs: one read-only command, from
   `$REPO_ROOT` unless the entry sets `run-from: ecosystem`. Exit 0 means present. Any other exit, a
   probe that cannot start, and one still running after 30 seconds all mean absent, never a failure.
3. With any entry absent, the command does not run. Its cell reads
   `skip (prerequisite missing: <name>)` with the entry's `hint`, an environment skip: the run's
   overall line reads `INCOMPLETE`, never `PASS`, and never `FAIL` for it. One absent entry skips
   the whole command, every tool bundled in its string included, since an opaque string cannot be
   partly run.
4. The run goes on to the next command and the next ecosystem.

A resolver compares no version or checksum: a record that needs one build of a tool writes a probe
that tells that build apart, against the pin the repo already keeps for CI. `tool-pin` stays a drift
warning, set only as "What a record leaves out" allows. A resolver never installs a declared
prerequisite, in any run; the `hint` is display text it shows and never runs. Declaring a runtime
package here, rather than installing it inside a command string (an `npm ci` in `test-cmd`), keeps
an unattended run from installing anything.

#### Provisioning

An entry may carry an `install` object, `{manager: npm, lockfile: <repo-relative path>}`, and
nothing else: no free-form command. The provisioning step, the source-control plugin's
`scripts/provision-prerequisites.sh`, runs `npm ci --ignore-scripts --no-audit --no-fund` in the
directory of each `install` entry's lockfile, so no package's install script runs, and runs nothing
for an entry without `install`, which stays report-only. The worktree helper runs the step when it
creates a worktree. A resolver never runs it: the check still only probes, and an entry the step
could not install still reads `skip (prerequisite missing: <name>)`.

When no record in the repository declares any `install` entry, the step still installs a root
`npm-shrinkwrap.json` or `package-lock.json` the same way and prints a notice to declare it; this
fallback ends in the next major version of this contract, with the legacy-location read, once every
repository holding records declares its lockfiles.

```yaml
requires:
  check-cmd:
    - name: ajv
      probe: "test -f $REPO_ROOT/tools/node_modules/ajv/package.json"
      install:
        manager: npm
        lockfile: tools/package-lock.json
```

## Consumers

Execution consumers of the verb keys (`build-cmd`, `test-cmd`, `test-changed-cmd`, `check-cmd`, `lint-cmd`, `fix-cmd`,
`code-fix-cmd`) are `/toolchain:check` and `/toolchain:lint`.
`verification:confirm` is an execution consumer only when the
`toolchain` plugin is not enabled: it then runs the project's build, test and lint commands itself,
taken from the project's `CLAUDE.md` and rules rather than the verb keys, and before each command
reads that command's `requires` (and a gate's own `requires`) from the layered record, applying
the `opt-in`, `probe`, `run-from`, `name` and `hint` rules of "Command prerequisites"
(`/verification:confirm`, Stage 1). This table records plugins that read
ecosystem records without running a verb:

| Plugin | Keys | Use |
|---|---|---|
| `code-metrics` | `globs`, `enabled` only | `globs` replace the bundled extension map for that language; a resolved `enabled: false` opts the language out. No verb is run. An ecosystem file outside the supported YAML subset is ignored with a warning, and `/code-metrics:setup check` shows FAIL for it. |
| `source-control` | `requires.*[].install`, `gates[].requires[].install`, and each such entry's `name` | The provisioning step (`scripts/provision-prerequisites.mjs`, run by `scripts/provision-prerequisites.sh` at worktree creation) installs each declared lockfile with scripts off, and, while no record declares one, the root lockfile with a notice. An org record's entry counts only while no team or personal file sets the key that holds it (`requires.<command>` or `gates`). No verb is run. A record with no `install` key is not parsed; one with an `install` key outside the YAML subset is named on stderr and skipped. |

**Claim:** `code-metrics` consumes `globs` and `enabled` from the layered
ecosystem record of a language and no other ecosystem-commands key. It fails soft, as the tolerant-reader paragraph above asks: an
ecosystem file outside the supported YAML subset is warned about and read as absent
([`plugins/code-metrics/scripts/resolve-config.py` L118-L126](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/plugins/code-metrics/scripts/resolve-config.py#L118-L126), [L400-L402](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/plugins/code-metrics/scripts/resolve-config.py#L400-L402)), and
`/code-metrics:setup check` reports it as FAIL
([`plugins/code-metrics/skills/setup/scripts/setup-check.sh` L199-L200](https://github.com/melodic-software/claude-code-plugins/blob/a8974fef5986e05c7c43ac645179431434052ce6/plugins/code-metrics/skills/setup/scripts/setup-check.sh#L199-L200)). Parseable but
schema-invalid content is not validated. **Basis:** `plugins/code-metrics/reference/config.md` "Layers and
merge form", the paragraph on consumer ecosystems files. **Recheck:** when that paragraph names another key, or an audit skill starts running a verb from the ecosystem file.

## Task-runner deferral (recorded decision)

A task-runner verb SSOT (go-task / just / `lefthook run` wrappers) was evaluated and **deferred**:
today only one execution surface (the agent-side dispatcher) consumes the canonical verbs, hooks and
CI intentionally own divergent context bindings, and a runner adds a toolchain prerequisite without
removing the need for the declarative metadata (globs, anchors, install-hints) plugins reason over.

Because command values are opaque strings, later adoption is a mechanical value swap
(`check-cmd: 'task lint:python'` or `check-cmd: 'lefthook run lint-python'`) with zero schema
change. The demotion path is designed in.

**Recheck triggers** (either fires → re-evaluate):

- The same logical verb's command string is maintained across 3+ execution surfaces such that one
  command bump requires 3+ coordinated edits; or
- lefthook's `ai:` agent-settings key reaches stable and the org's standards repo extends its managed
  lefthook components to cover agent invocation, in which case the runner is lefthook itself, not a
  new tool.

## Versioning

This contract is versioned in git history. Additive schema changes are minor; breaking changes are
major, carry a migration note in their pull request, and re-trigger the
consuming plugins' version bumps (the plugin `version` is the only update-delivery vehicle, per
`docs/migration-playbook.md` "Version pinning and update delivery").

## Named readers

- `schemas/ecosystem-commands/{ecosystem,ecosystem-override}.schema.json`
- `docs/contracts/{check-placement,config-cascade,ecosystem-resolution,enforcement-ladder}/README.md`, `docs/migration-playbook.md`
- `plugins/toolchain/{README.md,reference/resolution-ladder.md}`, `plugins/code-metrics/reference/config.md`, `plugins/verification/skills/confirm/context/stage1-mechanical.md`
