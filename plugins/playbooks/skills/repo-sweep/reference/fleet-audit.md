# audit (single-pass multi-repository audit)

Run the catalog's read-only audit steps across all selected repositories in one orchestrated pass,
keeping every repository read-only during the audit pass and leaving writes to one worktree and one
pull request per repository (`plan` and `next --from-audit <run-dir>`). `S` is `<skill-dir>/scripts`,
`C` is `<skill-dir>/catalogs/<playbook>.md`.

This procedure coordinates with the multi-repository target-scope contract
(`docs/contracts/target-scope/README.md`, also shipped in `docs-hygiene` as
`reference/target-scope.md`): same target flags, `origin/HEAD` reads, count-first reporting,
cross-repository signals, and per-repository writes.

## Separation of read-only audits and writes

- **Read-only audit pass (`audit`)**: fans out across all selected repositories in one pass. Writes
  nothing inside any target repository (no branches, no worktrees, no tracked edits, no PRs).
- **No `/clear` between audit steps**: per-step outputs and progress live as files under the run
  directory, not in conversation memory, so a fleet audit runs straight through without resetting
  the session between skills or repositories.
- **Write pass (`plan` + `next --from-audit <run-dir>`)**: stays strictly one worktree and one PR
  per repository. `next` reads `<run-dir>/ranked-<repo-slug>.md` and `<run-dir>/duplicates.md`
  instead of re-auditing, reviews findings with the user, runs `/planning:interview scope`, applies
  approved fixes, and commits once per step.

## Run directory and safe output filenames

Create one run directory outside any target repository's tracked tree, defaulting to
`.work/repo-sweep/fleet-<yyyymmdd>-<hhmmss>/` (or the caller's `--out <dir>`).

Dispatched agent briefs **never** ask an agent to write a filename a subagent Write guardrail
refuses as a generic report (`report.md`, `findings.md`, `summary.md`). Use these exact filenames
under `<run-dir>`:

| File | Owner | Contents |
|---|---|---|
| `<run-dir>/manifest.json` | Orchestrator | Selected repositories (`owner/name`, local path, `origin/HEAD` SHA), step ids, and per-repo applicability matrix |
| `<run-dir>/repos/<repo-slug>/audit-<step-id>.md` | Per-repo audit agent | Raw findings, coverage statement, and proposed fixes for one step in one repository |
| `<run-dir>/ranked-<repo-slug>.md` | Per-repo audit agent, or the merge agent when the repository was split by step | Deduplicated, ranked findings file for one repository across all audit steps that ran on it |
| `<run-dir>/duplicates.md` | Cross-repo duplicates agent | Cross-repository exact copies, diverged copies, and `extract-ssot` duplicate clusters across the selected repositories (excluding sync-managed and generated copies declared by each repository) |

`<repo-slug>` is `<owner>--<repo>` (or `<repo>` when unambiguous), lowercase with only
`[a-z0-9._-]`.

## 1. Select repositories and audit steps

1. **Resolve repositories** using the target-scope flags:
   - `--repo <path or owner/name>` (repeatable)
   - `--repos-from <file or ->`
   - `--owner <owner>`
   - `--fleet` (every local clone from `ghq list -p` plus the dotfiles source from `chezmoi source-path`)
   - `--skip <entry>` (repeatable)
   - When invoked in words ("across all our repos", "fleet docs-hygiene audit"), state which flag
     form it resolved to before dispatching.
2. **Fetch and anchor**: run `git -C <root> fetch origin` once per repository (each as its own Bash
   call). Audit each repository at `origin/HEAD` (never another session's dirty main checkout).
   Report any missing clone as `not cloned` and leave it out; never clone during an audit.
3. **Select read-only audit steps**: run `S/catalog.sh --fleet-audit C` for the default read-only
   audit set (the five docs-hygiene audit steps: `derivability`, `audit-noise`, `extract-ssot`,
   `progressive-disclosure`, `encapsulation`). Optional `--steps <id>,<id>,...` narrows
   or widens the set to any read-only catalog steps; refuse write-only or mutating steps in `audit`
   mode and keep them for per-repo `next`.
4. **Evaluate applicability and state counts**: check each entry's `applies-when` against each
   repository at `origin/HEAD`, write `<run-dir>/manifest.json`, and print the repository list,
   applicable `(repo, step)` count, any repository you will split by step and why, and expected agent count before spawning any agent.

## 2. Choose orchestration shape (`/multi-agent:assess`)

Run `/multi-agent:assess` (when enabled) to confirm the orchestration shape:

- **`workflow` (default when `Workflow` is available)**: run the three stages below inside one
  dynamic workflow script (`sections` shape), so the loop and concurrency cap live in code rather
  than in session context.
- **`subagent` (fallback when `Workflow` is unavailable)**: dispatch the same three stages in
  bounded waves of subagents, storing every intermediate output in the same `<run-dir>` files so no
  `/clear` is needed between steps.

## 3. Run the three-stage audit pass

1. **Stage 1. One read-only audit agent per repository.** It runs every applicable step there, in
   catalog order. Split a repository by step, one agent each, only when it is too large for one
   context to cover all the steps; an agent that runs out of room says which steps it did not reach,
   and those go to new agents. Each brief anchors the agent to `<root>` at `origin/HEAD`, forbids any
   write inside `<root>`, states each step's `args` and `Notes`, and has the agent write each step's
   output exclusively to `<run-dir>/repos/<repo-slug>/audit-<step-id>.md` (never `report.md` or
   `findings.md`). Record skipped or failed pairs so gaps are visible.
2. **Stage 2. Per-repository ranking.** The repository's agent, or one merge agent when it was split
   by step, reads `<run-dir>/repos/<repo-slug>/audit-*.md`, deduplicates overlapping findings, lists
   synced-file findings separately, ranks all findings on one scale, and writes
   `<run-dir>/ranked-<repo-slug>.md`.
3. **Stage 3 — Cross-repository duplicates pass.** Dispatch one agent over all
   `<run-dir>/ranked-*.md` and `<run-dir>/repos/*/audit-extract-ssot.md` outputs (plus cross-repo
   comparison where needed, excluding managed/generated copies per target-scope) to write
   `<run-dir>/duplicates.md`. Each cluster names the owning source repository and every consuming
   repository so fixes land upstream first.

## 4. Hand off to per-repository fixes

Print a concise summary naming `<run-dir>`, per-repository ranked finding counts, cross-repository
duplicate cluster count, and any skipped/failed repositories. Then direct the operator to fix one
repository at a time in its own worktree and PR:

1. In each target repository, run `/playbooks:repo-sweep plan` to create its dedicated sweep branch,
   worktree, and draft PR (one worktree and one PR per repository).
2. In that worktree, run `/playbooks:repo-sweep next --from-audit <run-dir>` so each audited step
   reads `<run-dir>/ranked-<repo-slug>.md` and `<run-dir>/duplicates.md` instead of re-auditing.
3. Fix cross-repository duplicates in the owning source repository first; update consuming
   repositories to point at the source in their own PRs.

## Expected agent count and measured run figures

For `R` selected repositories, a full audit pass dispatches `R` audit agents + `1` cross-repository
duplicates agent. A repository split over its `S` applicable steps takes `S + 1` agents, its merge
agent included, in place of one.

- **Measured reference run (2026-12-01), one agent per repository and step:** local dynamic workflow over **16 repositories** and the
  **6 docs-hygiene audit steps** of that day (`derivability`, `audit-noise`, `extract-ssot`,
  `progressive-disclosure`, `encapsulation`, and `compress`, since retired) completed in **31 minutes** using
  **114 agents** (up to 96 audit + 16 merge + 1 cross-repo duplicates + 1 orchestrator/retry).
- **Next run:** record agents, tokens, time and confirmed findings here beside that run, whose
  tokens were not captured, so the two shapes can be compared.
