# Changelog for the Retired Conventions Convention

Notable changes to the retired-conventions contract. Versioned by `contract_version` (SemVer),
governing the manifest schema, the helper CLI contract, the two fixed setup lines, the append-only
and demotion rules, the eval-per-record requirement, and the fleet sweep's finding contract. Which
surfaces retire is each plugin's own migration PR and is never versioned here. Adding a required
field, removing a field, changing a kind's detection semantics, an exit code's meaning, or the
severity map is a major bump; adding an optional field, a `status` value, or a new `kind` with its
own detection rule is a minor bump.

## [2.2] - 2026-12-18

Optional `scope` field (`repo` default, `plugin-data`, or `machine-ledger`, frozen once published)
and explicit `--apply` gate for machine-scope leftovers. `plugin-data` accepts only declared
relative subpaths under `${CLAUDE_PLUGIN_DATA}`; `machine-ledger` accepts only the three declared
exact legacy ledger directories (`~/.work/running-retros`, `~/claude-fleet/.work/running-retros`,
`D:\.work`). Machine-scope records always run report-first, require `--apply` for removal, and
enforce physical-path containment (rejecting traversal, symlinks, home roots, and drive roots).
Minor per the versioning rule: adding an optional field; no existing field, kind, exit code, or
severity changed.

## Field wording and Implementers table, contract unchanged at 2.1 - 2026-12-08

The `heading` field states that with `heading` unset, `match` is evaluated against every line. The
Implementers table counts nine `harness-ops` records, adds `bugs`, and drops the expression-form
pilot note. No field, kind, exit code or severity changes.

## [2.1] - 2026-11-08

New `kind: block`: one YAML key and its value. It requires `match`; the line that matches starts a
block that also holds every following blank line, line indented deeper than it, or `-` sequence
item at its own indent, up to the next other non-blank line indented no deeper. Detection is the `line` rule. The only action is `migrate`, and
its `--clean` rewrites the file without each block, the way `remove-line` keeps the other bytes,
then removes the file if nothing but whitespace is left. A `kind: file` record with
`content_match` deletes the whole file, which is wrong for a config file whose other keys are still
read; a `block` record that supersedes it removes only the retired key. Minor per the versioning
rule: a new `kind` with its own detection rule. No existing kind, exit code or severity changed.

## [2.0] - 2026-11-05

`kind: file` detection now needs a repository root. When the resolved root is `$HOME`, or has no
`.git` and is not inside a git work tree, the helper skips every `kind: file` record, reporting
`<id>: skipped: root is not a repository` on stderr with no row, and `--clean` of such a record is
exit 2. There a `.claude/<name>.json` path is the live user-global layer, which a `migrate` or
`delete` clean must not touch. Major per the versioning rule: a kind's detection semantics and an
exit code's meaning changed. No manifest field changed, so no record needs editing.

## Suite-case eval coverage, contract unchanged at 1.1 - 2026-11-04

One eval per record may now sit in a plugin suite case (`evals/<case>/`) as well as the legacy
setup `evals.json`: its `prompt.md` body, a `graders/*.md` body, or a block-style probe value at
its schema place in `case.yaml` (`execution.prompt`, top-level `expected_outcome`, a grader's
`pattern`, `input_match`, `criteria`, `match` or `path`). A plugin with no `evals.json` fails only
on an id neither source names. No field, kind, exit code or severity changed.

## Scope wording, contract unchanged at 1.1 - 2026-10-03

The Scope section no longer names the twin drift between context-usage's and rate-limits's
status-line tees: both tees retired when the guards became mods. It names the shared references
the guards use to detect and unwire a tee still running. Machine-scope surfaces stay outside the
schema; no field, kind, exit code or severity changed.

## [1.1] - 2026-09-02

Optional `heading` field on `kind: line`. When set, detection and `--clean` consider only matching
lines in the body of every markdown section whose ATX heading line equals the field (trailing
whitespace ignored). Unset `heading` keeps the 1.0 whole-file line rule. The field is frozen once
published, alongside `match` and `content_match`. Helper, validator, and owner-doc field table
updated together.

## [1.0] - 2026-09-01

Initial published contract, landing with the mechanism PR that ADR 0018 named (helper, validator,
sync registration, owner doc, audit-pass sweep lane, pointer-line resolver). No plugin ships a
manifest yet; the Implementers table is empty by design.

- Manifest: `plugins/<plugin>/retirements.yaml`, a flat YAML subset (`---`-separated records of
  flat `key: value` scalars). Fields `id`, `retired`, `plugin_version`, `kind`, `path`, `match`,
  `content_match`, `action`, `successor`, `note`, `status`. Unknown keys fail validation.
- Append-only with three enumerated legal edits: status flip, defect fix to `note`/`successor`,
  and demotion to `report-only` instead of pruning when a path is deliberately re-adopted (recorded
  in the plugin CHANGELOG). Deletion never.
- Helper: `lib/check-retirements.sh`, canonical in `claude-config`, synced byte-identical. TSV
  `id\tkind\tpath\taction\tstatus\tnote`; detection exit 0/1/2 (clean / active leftovers / error,
  with an invalid record failing the whole run); `--clean <id> [--i-migrated]` exit 0/1/2. Paths
  emitted repo-relative; consumer content only ever grep-matched.
- The two fixed setup lines (`check` and `apply`), conditional on the plugin shipping a manifest,
  with the severity map `migrate` FAIL / `delete`,`remove-line` WARN / `report-only` INFO, exit 2
  as a visible FAIL, and bash-unavailable as UNKNOWN. Wiring is CI-checked in both directions.
- One eval case per record id in the plugin's setup evals; validator failure when missing.
- Runtime fleet sweep as a `claude-config` audit-pass lane over installed plugins' manifests, using
  claude-config's own helper copy; read-only, no generator, no committed aggregate.
- Dual-read deprecation window bounds: a `migrate` record opens it; cleanup closes it per consumer;
  demotion to `report-only` closes it fleet-wide.
- Scope: repository-scope only; machine-scope surfaces excluded (ADR 0018).
- Deferred: the CI-aggregated fleet registry, revived only when orphan leftovers from an
  uninstalled plugin are observed in practice.
