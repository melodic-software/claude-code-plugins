# Audit Workflow

Execute the codified checklist from [../reference/criteria.md](../reference/criteria.md) against all
instruction/memory files.

`<skill-dir>` in the commands below is the parent of this file's `context/` directory. SKILL.md
"Script paths" renders its absolute path; put it in place of the placeholder before running a
command.

## Step 1: Discovery

Find files in scope:

```bash
# CLAUDE.md, AGENTS.md and rules files, PROJECT and USER scope, each tagged with its scope.
# The bundled script resolves ${CLAUDE_CONFIG_DIR:-$HOME/.claude} the same way the
# memory-dir resolver does. A bare `find .` sees project scope only and misses
# ~/.claude/CLAUDE.md and ~/.claude/rules/*.md, which load in every session.
# C6 owns instruction-content conflicts across this population (including user
# and project pairs); I15 owns pairs with an anchor outside it.
bash "<skill-dir>/scripts/discover-instruction-surfaces.sh"
# Output: <scope>\t<kind>\t<path>  — scope is `project` or `user`, kind is
# claude-md | claude-local-md | agents-md | rule

# Auto-memory — CURRENT repo only. A bare `~/.claude/projects/*/memory/` glob
# matches every project on a multi-project machine and resolves alphabetical-first
# to the WRONG repo; the bundled resolver derives this repo's project-dir slug.
MEMORY_DIR=$(bash "<skill-dir>/scripts/resolve-memory-dir.sh")
ls "$MEMORY_DIR"/*.md 2>/dev/null
```

For each file found, record: **scope**, path, line count, visible line count (excluding HTML comments).
Carry the scope forward. Step 2 routes on it, and a check applied at the wrong scope is a false
positive rather than extra coverage.

## Step 2: Run checks

Read [../reference/criteria.md](../reference/criteria.md), then execute every applicable check against
each discovered file. Apply by entity type:

- **C1-C9**: CLAUDE.md and CLAUDE.local.md, at either scope
- **An `agents-md` row is the project instructions file**, emitted only where the session reads it
  rather than a CLAUDE.md, so it takes every C-check a project `claude-md` row takes, C9 included.
  Report it under its own path; never relabel it as a CLAUDE.md finding. A repo under a one-line
  `@AGENTS.md` shim emits no such row, because the CLAUDE.md row already covers that content
- **C9 is project-scoped: skip it for CLAUDE.local.md and for every `user`-scope file.** The criteria
  file says so directly: C9 applies to project CLAUDE.md only, and `~/.claude/CLAUDE.md` is "not
  repo-scoped". This is the reason Step 1 emits a scope tag. A user-scope `CLAUDE.md` carrying no build
  and test commands is correct, not a FAIL, and reporting one there would be a false positive
  manufactured by the wider discovery
- **R1-R4**: `.claude/rules/` files, at either scope. **Read the rule's `paths:` frontmatter before
  applying a check that assumes it is loaded.** An always-loaded user rule (no `paths:`) costs context
  in every session of every project, so the R-checks apply to it at least as strongly as to a project
  rule. A *path-scoped* user rule is absent until Claude works with a matching file (read or write; the trigger list is
  read live per reference/official-guidance.md, "Path scoping status"), so a repo-relative currency
  or redundancy finding against one is only valid where its `paths:` can match in **this** project.
  Check that first rather than assuming co-residency
- **R1 pairs within a scope.** A user rule's duplication check runs against the *user* `CLAUDE.md`, a
  project rule's against the *project* one. See R1's "Which CLAUDE.md" note. Cross-scope overlap is
  Step 3's, not R1's, or one overlap gets reported twice
- **Scope `both`**: one physical file that both layers reach. Two dotfiles layouts produce it: a repo
  rooted at `~` (where `.claude/rules` *is* `~/.claude/rules`) and a repo rooted at `~/.claude` itself
  (where the depth-1 `CLAUDE.md` *is* `~/.claude/CLAUDE.md`). Discovery emits such a file once with
  this tag. Report it once, and never compare it against itself in Step 3
- **C7/R3 (currency)**: version pins and counts are checked against the repo's own pin files
  and `.mcp.json`. File-path-existence
  currency is **agent judgment**: read each path reference in context, since instructional files cite
  non-existent paths on purpose (examples, counter-examples, future-deferred refs, regex patterns),
  so a blind existence check false-flags heavily. Judgment is the correct tool for that half
- **M1-M4**: Auto-memory files (doc-derived health checks)
- **M2 (deterministic backing)**: run
  `bash "<skill-dir>/scripts/memory-index-refs-check.sh"` for
  index↔topic-file integrity, forward (index links an absent file) and reverse (topic file present
  but not indexed, the orphan direction). Fold WARN lines into the report; do not hand-derive what the
  script computes
- **RD1**: Always-loaded rules layer (reverse-drift orphan check; deterministic-WARN). Run
  `bash "<skill-dir>/scripts/orphan-rule-check.sh"` and fold each WARN
  line into the report. Do not re-derive by hand. Each line already carries the file's
  provenance and the matching fix route
- **RF1/RF2**: Rule front matter Claude Code ignores (deterministic-FAIL): a scoping key other than
  `paths:` with no `paths:` (RF1), or front matter that does not parse (RF2). Run
  `bash "<skill-dir>/scripts/rule-frontmatter-check.sh"` and fold each FAIL line into the report.
  Do not re-derive by hand. Each line carries the file's provenance and fix route; the check
  rewrites nothing
- **N1**: Nested `AGENTS.md` reachability (deterministic-FAIL). Run
  `bash "<skill-dir>/scripts/nested-agents-check.sh"` and fold each FAIL
  line into the report. Do not re-derive by hand. Discovery stays depth-1 for the C-checks; this
  check asks only whether each nested file loads at all, and it fires only where a `CLAUDE.md` on
  that file's own path is read instead of it
- **C1 counts the expanded file**: the pre-computed header's root-file figure comes from
  `instruction-load-stats.sh --lines`, imports expanded. For any other CLAUDE.md in scope, run it
  with `--file <path>`; use `--breakdown` when imports contributed, and carry the per-file rows into
  the finding
- **Provenance**: for every FAIL or WARN that proposes an edit to a repository file, run
  `bash "<skill-dir>/scripts/file-provenance.sh" <path>`. A `synced` file
  keeps its finding, and the fix line names the sync's source (criteria.md, "Provenance routing")
- **One invocation for the whole spine**: `bash "<skill-dir>/scripts/audit-spine.sh"`
  (`--repo <dir>` audits a directory other than the working one) prints the header the skill pre-computes plus every spine finding (N1, RD1, M2, RF1, RF2) in one block. It
  is the same output as the per-check scripts above, so re-running it after a fix is the cheapest
  way to confirm the spine is clean. `--json --unattended` prints the same findings as a
  `candidate-handoff/v1` envelope for a ranking consumer
- **REPO checks**: any additional criteria or documented exemptions the consuming repo's own
  `CLAUDE.md` / `.claude/rules/` declare for its instruction layer (see SKILL.md
  "Consumer-convention extension seam")

For each check, record PASS or a FAIL/WARN/INFO finding with the evidence its criteria row asks
for: the line count, file path, or contradicting text.

**Be mechanical on the deterministic spine (C1/M1/RD1/RF1/RF2/N1, and M2's script-backed half).** The
criteria file defines what passes and fails there, so same criteria = same results. M2's other
half stays judgment (the script checks existence, not content; see its criteria row). The
judgment-tier checks (C2-C9, R1-R4, M3-M4)
require reading and interpreting content; apply their fixed criteria consistently rather than
skipping the judgment.

## Step 3: Cross-file consistency check (C6)

After per-file checks, cross-reference every pair of distinct surfaces in the
discover-instruction-surfaces population for **contradictions** (C6 owns all such pairs). Also
report **redundancy** where both sides load together in the same session. An `agents-md` row stands
where a project CLAUDE.md would in every pass below. Concrete passes:

1. Compare each CLAUDE.md (any scope) against every co-resident rule for contradictions
2. Compare CLAUDE.md against CLAUDE.local.md (same or cross-scope) for contradictions and redundancy
3. Compare rules against other co-resident rules for contradictions (same-scope and cross-scope)
4. Check if any CLAUDE.md instruction is already enforced by rule, hook, or analyzer; when a
   deterministic check enforces it, report it under C8 (flag the prose for deletion, name the
   check, hold a protected class)
5. Compare the **user**-scope surfaces against the project ones for any remaining pair not covered
   above. Both load together in every session here, so a user instruction that contradicts a project
   one is a live conflict rather than a layering choice, and a user instruction the project already
   states is redundant context on every run. Report the finding against the pair, and say which scope
   each side came from: the resolution differs, since only one of the two is yours to edit on behalf
   of the repo.
   **Two exclusions.** A `both`-scoped file is one file, not a pair: never compare it with itself. And
   a path-scoped user rule only co-resides where its `paths:` can match here, so establish that before
   calling it a contradiction or a redundancy

## Step 4: Generate report

Use the output format from criteria.md. Save to **the path SKILL.md resolves in "Derive the report location before writing or reading"**,
`audit/<state-key>/last-audit.md` under the plugin data directory, with `<state-key>` produced by the
resolver SKILL.md names. Derive it there rather than restating a path here, so the writer and the two
readers (`report` and `fix`) cannot drift apart. Create the directory if absent; audit output stays
contributor-local because it covers personal auto-memory.

**A `health/` directory or an unkeyed `audit/last-audit.md` is never migrated into a project's
key.** It carries no project segment, so nothing records which repository produced it, and adopting
it would invent that attribution. Where one is present, name its path to the user as a leftover
they may delete. See SKILL.md "Derive the report location before writing or reading".

Present the report to the user with:

1. Summary counts (FAIL/WARN/INFO/PASS)
2. All FAIL findings first (must fix)
3. WARN findings grouped by check type
4. INFO findings (informational only)
5. Estimated context cost: the `instruction-load-stats.sh --tokens` figure (bytes / 4 over the
   always-loaded set, labeled as an estimate) with the `--breakdown` rows when the reader would act
   on them. The model cannot run `/context`; when the `context-budget` plugin is enabled, name
   `/context-budget:audit` as the measured alternative

## Step 5: Suggest next action

Based on findings:

- If FAILs exist: suggest the `fix` action to address them
- If only WARNs: present as optional improvements, ask if user wants to fix
- If all PASS: report clean health, suggest scheduling periodic re-audit
