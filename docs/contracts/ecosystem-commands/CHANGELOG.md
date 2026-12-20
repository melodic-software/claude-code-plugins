# Changelog for the ecosystem-commands convention

## [1.8.3] - 2026-12-14

Docs-only, no schema shape change: the sentence on what hooks run names the format plugins' per-edit
hooks in place of a per-batch row.

## [1.8.2] - 2026-12-08

Docs-only, no schema shape change: the resolution ladder points at the
[`ecosystem-resolution`](../ecosystem-resolution/README.md) contract, which owns when a skill
reads, infers, asks and records, instead of restating a four-rung ladder. Bundled portable
defaults are the transitional last rung that contract describes.

## [1.8.1] - 2026-11-22

Docs-only, no schema shape change: a record sets `tool-pin` only for a tool whose version the
repository owns itself (a manifest, lockfile, or version input or env its own workflow sets), and
omits it when the version comes from a shared default, since a copy drifts. This replaces "a pin
typically mirrors the repo's own CI pin" in the README "Command prerequisites" text and the schema
description (melodic-software/claude-code-plugins#17311).

## [1.8.0] - 2026-11-22

Additive schema change: a prerequisite entry may carry an optional `install` object,
`{manager: npm, lockfile: <repo-relative path>}` and no other key. The provisioning step runs
`npm ci --ignore-scripts --no-audit --no-fund` in that lockfile's directory, at worktree creation
and never inside a check; an entry without `install` stays report-only. Resolvers still never
install a declared prerequisite. Before this, a record could say a command's prerequisite was
missing but nothing could install it (melodic-software/claude-code-plugins#16683). While no record
in a repository declares an `install` entry, the step installs a root `npm-shrinkwrap.json` or
`package-lock.json` the same way, with a notice to declare it; that fallback ends in the next major
version, with the legacy-location read.

## [1.7.0] - 2026-11-22

Location change, additive for readers: records move from `.claude/ecosystems/` to the convention
home, `docs/conventions/ecosystems/<ecosystem>.yaml`, with the personal override beside them as
`<ecosystem>.local.yaml`; the user-global `~/.claude/ecosystems/` stays a declared deviation.
"Location (recorded deviations)" replaces the seam-classification note. Readers try the new home
first and read the legacy `.claude/ecosystems/` file of the same name when it is absent there, so a
repository not yet moved keeps its commands; with both present the new file wins and a warning names
both ("Legacy location"). Migration: `git mv .claude/ecosystems docs/conventions/ecosystems`, or
`/toolchain:setup apply`, and change the `.gitignore` line to `docs/conventions/**/*.local.*`. The
legacy read ends in the next major version. No schema change. The Consumers section drops the
fail-hard divergence 1.3.1 recorded for `code-metrics`: its resolver reads an ecosystem file outside
the YAML subset as absent, with a warning.

## [1.6.0] - 2026-11-17

Additive schema change: new optional `test-changed-cmd` key, a change-scoped test command over
`<files>`, also accepted as a `requires` key. `/toolchain:check` runs it for a change and runs
the full `test-cmd` under `all` or when `<files>` is empty; a repository's CI calls the same
recorded command for its change-scoped run. No bundled default sets it, so no existing record
changes. Tolerant readers ignore the key until they upgrade.

## [1.5.0] - 2026-11-17

Additive schema change: new optional `lint-cmd` key, the report-only lint command, separate from
formatting. `check-cmd` keeps its meaning, so no existing record changes. `/toolchain:lint` and
`/toolchain:check` run `lint-cmd` in place of `check-cmd` when it is set. No hook runs a record's
command: the format and lint plugins' hooks run only the adapter each plugin ships (the
check-placement convention's "Hooks run the shipped adapter"). Tolerant readers ignore the key
until they upgrade.

## [1.4.0] - 2026-11-17

Additive schema change: an optional top-level `requires` key, keyed by command key, and an
optional `gates[].requires` list. Each entry names what a command needs beyond its tool on `PATH`
(a runtime package, or a tool at the build the repo pins for CI) with a `name`, a read-only `probe`
whose exit 0 means present, an optional `hint`, and an optional `run-from`. With any entry absent,
the command does not run and reads `skip (prerequisite missing: <name>)`, an environment skip that
makes the overall line `INCOMPLETE`. Resolvers never install a declared prerequisite. Before this,
a record had no way to say a command cannot run on this host, so the command ran and read `FAIL`
for the wrong reason, or `PASS` from the wrong build of a tool (melodic-software/claude-code-plugins#16646).

## [1.3.1] - 2026-09-29

Docs-only, no schema shape change: the Consumers section records that `code-metrics` reads `globs`
and `enabled` only, runs no verb, and declares its fail-hard divergence from the tolerant-reader
rule. The section is a plain note that binds no plugin (#3847).

## [1.3.0] - 2026-08-15

Additive schema change: new optional `code-fix-cmd` key for semantic/code-changing autofixes
(ruff `check --fix`, golangci-lint `--fix`, biome `check --write`, …). Clarifies that `fix-cmd`
is **format-only** (whitespace / import layout / style). `/toolchain:lint --fix` runs `fix-cmd`;
`--code-fix` runs `code-fix-cmd` behind that skill's confirmation / `--yes` gate. Null when
absent, so tolerant readers ignore the unknown key until they upgrade. Closes
melodic-software/claude-code-plugins#2649.

## [1.2.3] - 2026-07-26

Docs-only, no schema shape change: the task-runner deferral's "Revisit triggers" label becomes
"Recheck triggers" and cites the [upstream-drift convention](../upstream-drift/README.md) (#1638),
the new owner of the concept's single name and shape. The triggers themselves are unchanged.

## [1.2.2] - 2026-07-26

Docs-only, no schema shape change: `examples/go.yaml`'s illustrative `proto-gen-freshness` gate
states the precondition `buf generate --clean` carries and the example can state but not enforce.
`--clean` deletes whole output targets, which buf documents as "the directories, jar files, or zip
files that the plugins will write to", not files matching the checks' pathspecs, so what a consuming
repo's `buf.gen.yaml` must guarantee depends on the target's shape. A **directory** `out` must hold
nothing but generated output: a hand-maintained file inside one, a README, a BUILD file, or a
scratch note, is deleted with
the rest, and neither bracketing `git status --porcelain` check reports it, because they are scoped
to the plugins' output suffixes while the `out` directories themselves live in the consumer's
`buf.gen.yaml` where no example can name them. An **archive** `out` (a `.jar` or `.zip`) is replaced
wholesale and is generated by definition, so it needs no dedication. But it must be named in four
places, not two: both `git status` pathspecs, so `--clean`'s rewrite is detected, and the top-level
`globs` plus the gate's `trigger-globs`, or auto-targeting never selects the ecosystem when the
archive is the only changed file and a stale one is skipped in silence. A repo that cannot dedicate
a directory `out` has to turn cleaning off in both places, dropping the `--clean` flag and clearing
`clean` in its own `buf.gen.yaml`, since that field cleans on its own ("when set to true, `buf
generate` deletes all directories, zip files, and/or jar files specified by the `out` field for each
plugin before running code generation"). It loses orphan detection either way. Documented rather
than enforced: melodic-software/claude-code-plugins#1523
closed the enforcement remedies as not-planned, because both are redesigns that would bury the
`run-from: repo-root` shape the example exists to demonstrate, and an example cannot know a
consuming repo's real output directories.

## [1.2.1] - 2026-07-25

Docs-only, no schema shape change: `examples/go.yaml` gains a clearly-commented illustrative gate
(`proto-gen-freshness`) demonstrating the `run-from: repo-root` shape added in 1.2.0. No bundled
default or example repo needs it yet, so it is documentation, not a functioning gate. Every input
that can change what `buf generate` produces is also added to the file's own `globs`, per the 1.1.1
reachability rule, so the worked example is actually reachable under auto-targeting rather than
silently unfired: `*.proto` (the sources), `buf.gen.yaml` (which plugins run and where they write),
`buf.yaml` and v1's `buf.work.yaml` (the workspace `modules`/`includes`/`excludes` that decide which
Protobuf files generation discovers at all), and `buf.lock` (the resolved dependency pins, since
`buf dep update` can change imported descriptors and options with no local `.proto` edit at all). That is
buf's own configuration surface, which is what an example can know; the comment states the rule the
list applies and tells a consuming repo to extend it with the generation inputs no example can
enumerate, most commonly a `local:` plugin built from sources in the same repo, whose `*.go` files
change the output while matching none of the globs.
Its `trigger-globs` (those five, plus `*.pb.go` and `*.pb.gw.go`) additionally list the plugins'
own generated-output patterns, so a hand-edit that drifts a generated file from what `buf generate`
would produce still fires the gate. Those two need no separate `globs` entry since they already end
in `.go`. Its freshness `cmd` brackets `buf generate --clean` with one `git status --porcelain`
scoped to every buf.gen.yaml-configured plugin's output (`*.pb.go` and grpc-gateway's `*.pb.gw.go`
in this example, extended per additional plugin), so the example demonstrates a gate that actually
catches stale generated code without destroying any. The post-generation check reports modified,
newly generated, and orphaned output in one command, staged or not. A bare `git diff` compares only
against the index (a staged regeneration reports clean) and never reports untracked paths at all,
and without `--clean`, whose `buf.gen.yaml` counterpart
[defaults to `false`](https://buf.build/docs/configuration/v2/buf-gen-yaml/), an output orphaned by
a deleted `.proto` is left in place and passes every git check. The pre-generation check (`-uno`,
tracked paths only) is the guard: `--clean` deletes the plugins' output directories, so generation
would otherwise overwrite an uncommitted hand-edit, and once regeneration has reverted one the
worktree matches HEAD while the staged entry survives, because [`git diff <commit>` compares the
working tree, never the index](https://git-scm.com/docs/git-diff). That is a false pass no
post-generation diff form can reach. Untracked output stays outside the guard, since regeneration
reproduces it identically, so the ordinary "forgot to regenerate" flow still fails at the post-generation check
rather than the guard. The example's `install-hint` gains the Buf CLI alongside
golangci-lint and the Go toolchain: `install-hint` is per-ecosystem, so a tool-presence skip on the
new gate would otherwise reuse a hint that cannot install the executable it is missing.
Deferred from melodic-software/claude-code-plugins#1361 via #1462 (a
documentation-depth finding from #1460's review): a worked `run-from: repo-root` example was still
missing.

## [1.2.0] - 2026-07-25

Additive: optional `gates[].run-from` key (`"ecosystem"` default | `"repo-root"`). It lets a gate
declared under a `project-discovery` ecosystem force a single run from `$REPO_ROOT` instead of
inheriting the ecosystem's per-project execution location. Closes the gap tracked in
melodic-software/claude-code-plugins#1361, deferred from #1020: a repo-wide gate (protobuf
generation, schema freshness) under `go`/`python`/`typescript` had no way to opt out of running once
per discovered project root. Omitting the key preserves current behavior exactly. Placeholder
semantics under `repo-root` are pinned in the same bump: `<files>` expands to the full
ecosystem-scoped changed-files set (not one project's subset), and `<project-dir>` is undefined, so a
`cmd` using it under `repo-root` is a configuration error a resolver reports as a failure rather than
guessing an expansion.

## [1.1.1] - 2026-07-25

Clarification, no schema shape change: the gate `trigger-globs` description now states explicitly
that it never selects an ecosystem under auto-targeting, only narrowing a run *within* an already-
affected ecosystem (matched against the full changed-file set), and names the supported pattern for
a cross-ecosystem trigger (add the pattern to the ecosystem's own `globs`). Settled by decision on
melodic-software/claude-code-plugins#1339; ratifies the subordinate model `/toolchain:check` already
implements, no runtime behavior change.

## [1.1.0] - 2026-07-15

Additive: optional `tool-pin` key, pinned tool versions keyed by tool name. When present, resolvers
warn if the installed version drifts from the pin (a pin typically mirrors the repo's own CI pin);
inert when absent. Bundled portable defaults never set it, because pins are consumer-specific.

## [1.0.0] - 2026-07-12

Initial contract (design gate melodic-software/medley#1390):

- Consumer surface: `.claude/ecosystems/<ecosystem>.yaml`, one file per ecosystem, filename stem =
  ecosystem identifier; `<ecosystem>.local.yaml` gitignored overlays; optional `~/.claude/ecosystems/`
  user-global; resolution user-global → team → local overlay, additive per key.
- Schema `ecosystem.schema.json`: required `globs`; optional `enabled`, `anchor`,
  `project-discovery`, `build-cmd`, `test-cmd`, `check-cmd`, `fix-cmd`, `opt-in`, `install-hint`,
  `gates[]`, `notes`. Command values are opaque shell strings; null = phase absent.
- Canonical-verb vs context-binding boundary: this contract owns the verb; hooks/CI own their
  bindings and cite the ecosystem file.
- Concern-named folder recorded as a seam-2 PRECEDENT-EXTENSION for multi-plugin-consumed config.
- Task-runner verb SSOT deferred with recorded revisit triggers; runner-pointer demotion path is a
  value swap by design.
