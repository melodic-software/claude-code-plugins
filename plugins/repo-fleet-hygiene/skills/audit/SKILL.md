---
description: "Read-only Git/GitHub fleet hygiene audit: list each merged branch (local or on origin), dead worktree and moved/renamed GitHub repo in a plan. Run first when asked to clean these up across repos. Use when: 'audit the fleet', 'stale branches across repos', 'orphaned worktrees across repos'. Not for applying: /repo-fleet-hygiene:apply."
user-invocable: true
disable-model-invocation: false
argument-hint: "[[<dir>]... [--root <dir>]... [--repo <dir>]... [--config <file>] [--detail]|--apply-plan <path>]"
allowed-tools:
  - Bash(${CLAUDE_SKILL_DIR}/scripts/audit-fleet.sh:*)
metadata:
  workflow-stage: operator
  summary: Discover a repository fleet and coordinate read-only evidence handoffs
  cadence: weekly
---

# Audit

**Arguments.** `[[<dir>]... [--root <dir>]... [--repo <dir>]... [--config <file>] [--detail]|--apply-plan <path>]`. Full form: `[[<dir>]... [--root <dir>]... [--repo <dir>]... [--named <dir>]... [--config <file>] [--canonical <github.com/owner/repo=path>]... [--skip <name>]... [--extend-skip <name>]... [--max-depth <1..12>] [--detail] [--plan-file <path>]|--apply-plan <path>]`

## Purpose

Coordinate cross-repository hygiene. This skill owns bounded fleet discovery, canonical
checkout resolution, fleet-scale evidence collection, rollup, and action-plan routing. It does
**not** own per-repository cleanup decisions or execution; those belong to `repo-hygiene` and
`source-control`.

The collector produces the detailed read-only report described below, including the compact
machine-readable rollup and action-plan artifact. Tell the user to run
`/repo-fleet-hygiene:apply --plan-file <path>` (dry-run by default; `--apply` plus confirmation or
`--yes` to mutate; `--remote-branches` additionally opts in to per-branch remote deletion, which
`--yes` never answers). Do not add an execute flag to this audit script.

## Non-negotiable boundary

Never run or suggest running inline from this skill: `git fetch`, `git worktree prune`,
`git worktree repair`, `git worktree remove`, `git branch -d/-D`, `git remote set-url`, or any
filesystem deletion. The bundled script has no mutation mode. `--apply-plan` is a read-only
dry-run approval artifact over a prior plan file. A report may name a command/tool as a future
handoff; the fleet action plan lists those invocations once per repository behind one confirmation
gate. Actual fleet mutation belongs to `/repo-fleet-hygiene:apply`, not this skill.

A request to clean up is not an exception. When the user asks to delete the branches or remove the
worktrees, run the audit, report, and end the turn by telling them to run
`/repo-fleet-hygiene:apply --plan-file <path>` for what the plan contains. Do not run the commands
above by hand after the report.

Without GitHub evidence for a repository, the plan leaves its local branches out, so apply will not
delete them. Say so: name the branches that look merged in local Git as not verified, and leave them
for the user to decide, even when `git branch -d` would accept them.
Take the names from the `local-ancestry-only` findings in the action-plan JSON
(`repositories[].targets`) or a `--detail` run; the default report only counts them. With none, say
that the audit found no branch that looks merged, and that it does not test a checked-out branch, or
any branch when the default branch is unknown. Do not probe Git for them.
A branch with a `local-ancestry-unavailable` finding could not be tested either: name it as untested.

## Input resolution

Parse `$ARGUMENTS` as opaque arguments for the bundled script. Supported flags:

- `<dir>`: a bare positional path, treated as `--root`. A drive root (`D:`, `D:/`) is a legitimate
  discovery root and normalizes to `D:/`. This is the form `/repo-fleet-hygiene:audit D:` uses.
- `--root <dir>`: bounded recursive repository discovery (repeatable).
- `--repo <dir>`: exact repository/worktree target (repeatable).
- `--named <dir>`: a path named in the conversation; first rung of the no-scope ladder below
  (repeatable).
- `--config <file>`: explicit Git-format config (at most one).
- `--canonical <github.com/owner/repo=path>`: invocation-specific canonical checkout override
  (repeatable; explicit wins over config).
- `--skip <name>`: discovery directory-name skip (repeatable). Explicit `--skip` / `fleet.skip`
  entries **replace** the default skip list rather than appending. Otherwise shrinking is
  impossible. Default (neither CLI nor config): `vendor` plus the package-manager cache trees
  `node_modules`, `.venv`, `.pnpm-store`, `.yarn`, `.npm`, `.cargo`, `.rustup`, `.gradle`, `.m2`,
  `.nuget`, `__pycache__`, and `.tox`. To shrink (e.g. reach a repo under `vendor/`), list only the
  names you still want skipped. CLI and config compose additively with each other like other scope
  inputs. Values must be bare directory names (no empty value, no path separator). `.`, `..`, and
  `.git` stay skipped unconditionally even when an explicit list omits them.
- `--extend-skip <name>`: discovery directory-name skip that **adds** to whichever list is in
  effect (the defaults, or an explicit `--skip` / `fleet.skip` list) instead of replacing it
  (repeatable). Config equivalent: repeatable `fleet.skipAppend`. Same bare-name validation.
- `--max-depth <1..12>`: discovery bound; explicit wins over config/default `5`.
- `--project-dir <dir>`: the session's project directory, used for the project-scoped config rung.
  It is **not** a scope fallback; see the no-scope ladder below.
- `--detail`: emit collapsed per-target evidence after the rollup (default is rollup + action plan
  only).
- `--plan-file <path>`: write the machine-readable action-plan JSON to this path (otherwise a temp
  file is created and named in the report).
- `--apply-plan <path>`: standalone read-only mode. Render the ordered dry-run approval artifact
  for a previously written plan (cannot combine with discovery flags).

Always pass `--project-dir "${CLAUDE_PROJECT_DIR}"` on audit runs (not on `--apply-plan`). The
script does not read the project directory from its environment, so passing it in is what makes
the project rung below reachable at all.

- **Pointer**: where the token is substituted is in
  [Available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions),
  and which processes receive the variable is in
  [Where each variable resolves](https://code.claude.com/docs/en/plugins/manifest-reference#where-each-variable-resolves).

If no explicit scope and no config-supplied `fleet.root`/`fleet.repo` resolve, the run uses the
shared no-scope ladder: `--named` paths, then `ghq root --all` when `ghq` is installed, then the
nearest of the 4 parents above the working directory's checkout (above the working directory itself
outside a checkout) that directly holds 2 or more Git repositories, so a run inside one checkout
covers its sibling fleet, then the checkout holding the working directory, else exit 3 naming every
rung. A Git checkout in the working directory is a rung; the session project directory is not one
on its own. **Claim:** `ghq root --all` prints every configured root. **Basis:** the
[ghq README](https://github.com/x-motemen/ghq#commands) (`ghq root [--all]`; "Without '--all' option,
the primary one is shown") and `ghq help root` on ghq 1.10.1 ("--all  Show all roots"). **As of:**
2026-11-10. **Recheck:** the README's `root` entry drops or renames `--all`. Pass that guidance
through rather than re-deriving a root yourself. Config resolution is the script's own ladder. Do not
pre-resolve or pass a probed path yourself:
explicit `--config` wins, else the script probes
`<project-dir>/.claude/repo-fleet-hygiene.conf` (project-scoped), else
`~/.claude/repo-fleet-hygiene.conf` (user-global, a machine-scoped fleet config placed there is
recorded user intent, not a guessed root). The report header names the consumed config and its
source, or states that none was consumed. Never guess a broader machine root from the current
path beyond that ladder.

Config-supplied scope is **additive** to CLI-supplied scope: a `--repo X` run still walks every
configured root. The header's `Scope:` line names each contributing rung and its entry count, so
report that line rather than assuming the arguments were the whole scope.

Before execution, reject any arguments outside this grammar, noting that a bare positional path
**is** in the grammar, so `/repo-fleet-hygiene:audit D:` and
`/repo-fleet-hygiene:audit /path/to/tree` are valid invocations to pass through, not arguments to
refuse. What stays rejected is an unrecognized flag: anything beginning with `-` that is not listed
above. Pass every path/override as a quoted argument; never assemble a shell fragment from config,
repository, remote, or branch text.

Run exactly once:

```bash
${CLAUDE_SKILL_DIR}/scripts/audit-fleet.sh --project-dir "${CLAUDE_PROJECT_DIR}" <validated-and-quoted-arguments>
```

The script validates config with `git config --file`; it never sources or executes it.

## Reading the evidence

The bundled collector is authoritative for classifications. Relay its evidence; do not recompute it:

- Relay the header lines, including every `Resolved to main worktree:` line: the operator named one
  path and the report is about another.
- `UNKNOWN` means the evidence could not be read. Never report it as deleted, moved, clean, merged or
  unmerged. An `ACKNOWLEDGED` finding is as weak as the `UNKNOWN` it came from.
- Git ancestry without GitHub evidence is `LOW` and never called merged-by-PR.
- `gh` missing/unauthenticated or API/timeout failure: continue Git/worktree checks, report GitHub
  evidence as `UNKNOWN`, and make no merged/migration claim.
- Non-GitHub or ambiguous remote: continue local checks; GitHub identity/PR evidence is `UNKNOWN`.
- Missing/prunable registrations never trigger pruning.
- Current/default/worktree-attached branches are never emitted as standalone branch cleanup
  candidates. A merged worktree is routed to worktree dry-run first.
- Never combine evidence across repository identities, and never treat same-named branches in two
  repositories as related.
- `worktree-status-handoff` names worktrees whose disposability this audit does not judge. An empty
  `git status` does not make one reclaimable: hand off to `/source-control:worktree status` (if
  enabled), and when `source-control` is missing, name the listed worktrees and the missing
  collaborator instead of giving a verdict.
- `remote-branch-family` rows are report-only: no handoff, no deletion, no deletion preview.
- When the user asks what to do about a finding, rerun with `--detail`, or read its `disposition` and
  `handoff` in the action-plan JSON.

What each finding kind means and what its confidence rests on:
[reference/confidence-model.md](reference/confidence-model.md). The branch families, and the Git and
GitHub behaviors the collector relies on: [reference/official-sources.md](reference/official-sources.md).
The read-only enforcement model and its threat assumptions:
[reference/security-review.md](reference/security-review.md).

## Presentation

Default output is screen-scale:

1. Fleet header (config, scope, discovery counts).
2. **Repository rollup**. One row per repository with `CLEAN` / `N candidates` /
   `BLOCKED (evidence gap)`, plus counts by finding kind. Every UNKNOWN kind except the
   disclosure-only `discovery-skip` and `discovery-symlink-skip` makes a repository, and so the fleet,
   BLOCKED. Fleet-level findings (stale config,
   duplicate checkouts) get their own row. A fleet verdict summarizes blocked vs candidate vs clean.
3. **Fleet action plan**. Recommended skill invocations **once per repository** (not once per
   finding), ordered so branch cleanups precede worktree cleanups, behind **one** confirmation gate.
4. Path to the machine-readable action-plan JSON (and the `--apply-plan` dry-run invocation).

Pass `--detail` when the operator needs evidence: targets are collapsed (one entry per path/branch
carrying every applicable finding), never duplicated across confidence groups. Never collapse
same-named branches across repositories.

`ACKNOWLEDGED` is a prominence demotion, not a fifth confidence tier: the evidence stays exactly
as weak as the `UNKNOWN` it came from. A rollup `CLEAN` verdict means no actionable cleanup-plan
candidates (the kinds that produce skill invocations) and no UNKNOWN evidence gap for that
repository (`discovery-skip` and `discovery-symlink-skip` are disclosure-only and do not count), not
"GitHub was unreachable so nothing was wrong." Manual-review HIGH/MEDIUM findings
(for example `locked-worktree` or `merged-pr-tip-drift`) remain in kind counts but do not inflate
`N candidates` when the action plan correctly lists `Actions: none`.

When the user wants to act on a fleet report, tell them to run
`/repo-fleet-hygiene:apply --plan-file <path>` (dry-run, then `--apply`) rather than driving
per-repository skills by hand.

## Fleet cleanup plan

This section defines how audit relates to the execute verb; it does not add a mutation command to
the audit argument grammar.

The cleanup-plan consumer is `/repo-fleet-hygiene:apply`. It takes only the machine-readable
rollup artifact. Never parse this skill's human report into executable operations. The apply
verb:

1. rejects an incomplete, invalid, or non-audit artifact and preserves every repository-qualified
   target, confidence, evidence gap, and disposition;
2. owns batched merged-local-branch deletion (with fail-closed OID refresh) and worktree cleanup in
   plan order rather than widening this audit script;
3. presents one fleet action plan and obtains one explicit confirmation (or `--yes`) before any
   mutation; and
4. re-derives mutable facts, including relevant branch/worktree OIDs, at execution time. An old
   artifact is evidence, not authorization.

Do not invent `--cleanup-plan`, `--execute`, or report-and-execute behavior on `audit-fleet.sh`.
Return the report, rollup, and plan path; tell the user to run `/repo-fleet-hygiene:apply` for
execution. A `HIGH` evidence tier is never itself permission to delete a branch or worktree.

Related fleet contracts that remain separate:

- merged remote branches carry a distinct safety gate: this skill reports them, and their deletion
  is not part of `/repo-fleet-hygiene:apply`. Only never-PR and closed-unmerged remote branches can
  be deleted, and only through `/repo-fleet-hygiene:apply --remote-branches` (per-branch prompt,
  never bypassed by `--yes`, tip recorded first).

## When the script stops

- **Exit 3** (no scope given and none configured): stop, and relay the script's remedy block verbatim.
- **Any other refusal** (Git missing or too old, invalid config, an invalid `--repo` or `--root`): report
  the exact input the script names and stop; never fall back to another scope.
- A failure inside one repository does not stop the run. It arrives as an `UNKNOWN` finding.

## Per-repository handoffs

With `--detail`, the report prints one per finding; the action-plan JSON always carries them. The
default report lists each skill once per repository. `/repo-fleet-hygiene:apply` runs the whole plan
instead.

| Finding | Handoff (not executed here) |
|---|---|
| `merged-local-branch` | Run `/repo-hygiene:clean git` (if enabled) in the named canonical repository |
| `merged-worktree`, `prunable-worktree`, `missing-worktree` | Run `/source-control:worktree cleanup --dry-run` (if enabled) in the canonical repository |

This audit deletes nothing. Its handoffs name optional collaborators; when one is not enabled, name the
target and the evidence so another tool or a person can act.

## Next

/repo-fleet-hygiene:apply

## Related

- Per-repository cleanup tiers: /repo-hygiene:clean.
- Worktree status or cleanup per repo: /source-control:worktree.
- Fast-forward canonical checkouts first: /repo-fleet-hygiene:sync.

## Gotchas

- **Which config is consumed depends on where the audit runs.** Config resolution follows the ladder in
  the Input resolution section: explicit `--config`, else the project-scoped
  `.claude/repo-fleet-hygiene.conf`, else the user-global one. A project-scoped config is invisible when
  the audit runs from a different project, so confirm the consumed config named in the report header
  before trusting a run's scope.
- **Config paths resolve relative to the config file's directory.** A relative `root`/`repo`/canonical
  path is anchored at the config directory, not the audit's working directory. Absolute paths work but
  are what a consumer's write-time path guard flags, so author config via
  `/repo-fleet-hygiene:setup apply`, which prefers the portable relative form.
