# Exclusions reference

Three exclusion lists gate every tidy run, in order of how they apply:

1. **GLOBAL HARD EXCLUSIONS**: not touched, regardless of focus area. Applies to every run, and the path entries are lifted only through the section 4 channels.
2. **GLOBAL SOFT EXCLUSIONS**: technically allowed but an autonomous run is not equipped to verify changes safely. Touch only with explicit user override.
3. **SELF-UPDATE EXTRA HARD**: additional restrictions that only apply when the `self-update` focus area is the active focus area. Applied on top of the global lists.

Section 4 then defines the three channels that **lift** the section 1 path entries for a run, an operator, or a repository, and names what no channel lifts.

These lists are the canonical universal baseline; the consuming project's own instructions extend them.

---

## 1. GLOBAL HARD EXCLUSIONS

The GLOBAL HARD list gates every focus area. A tidying that would touch any entry is automatically out of scope. Report drift there as a deferred item (filed only when the user asks), and clean-exit the run if the only candidates fall in this list.

### Agent & enforcement configuration (universal)

Claude Code surface: `.claude/**` in full. The whole directory is agent surface: settings, agents, hooks, rules, routines, tidy-areas (the consumer's own focus area definitions, since the focus area contract cannot tidy itself), and any settings-wired hook or bootstrap script that lives there. Any script wired as a hook command **anywhere** is excluded wherever it lives, because a hook command may point outside `.claude/`. Every place a hook can be wired counts, not only the project settings files: see [Hook locations](https://code.claude.com/docs/en/hooks#hook-locations). `.mcp.json`. Other agents' config bundles (e.g. `.codex/**`, `.cursor/**`), since a tidy must not mutate another agent's behavior. GitHub surface: `.github/workflows/**`, `.github/actions/**`, `.github/CODEOWNERS`, `.github/dependabot.yml`. Local git-hook chain: the hook manager's config and script directories (e.g. `lefthook.yml`, `.lefthook/**`, `.husky/**`, `.pre-commit-config.yaml`). Cross-ecosystem lint / style config: `.editorconfig`, `.shellcheckrc`, and their per-tool equivalents.

### Consumer-declared protections

The consuming project's own `CLAUDE.md` / `.claude/rules` may declare additional protected paths. Read them during Phase A and treat every declared protection as HARD. Typical examples: central build/analyzer infrastructure (banned-API lists, custom analyzer source trees), solution/workspace files and SDK pins, architecture-test suites whose rules are behavioral, and bootstrap/install scripts.

### Security & branch protection

Branch-protection rule changes are out of scope for any focus area. Security workflows + secret-scanning / static-analysis config: `.github/workflows/**` is HARD by path globally; called out separately for emphasis. Secret-pattern detection rules and their fixtures.

### Behavioral changes (regardless of file location)

These are not path-list entries (they're not glob-matchable). They apply as agent-judgment guards regardless of which path the edit targets:

- DB migrations against real instances (autonomous runs have no ephemeral test DB)
- Breaking API changes: any change to public symbols that downstream consumers depend on
- HTTP route signature changes: endpoint URL, method, request/response DTO shapes
- MCP tool schema changes: tool name, input schema, output schema, behavior

### Work-tracking exclusions

- Work items another agent has already claimed
- Work items with an open PR linked
- Work items labeled blocked or deferred

---

## 2. GLOBAL SOFT EXCLUSIONS

The GLOBAL SOFT list identifies areas where edits are technically allowed, but an autonomous run cannot verify changes in them safely. Manual override (a focus area run with explicit user supervision) is the only acceptable mode for SOFT-excluded areas. Entries are concept tokens. Classify candidates against them during Phase D.

### Stack-agnostic concepts

- `browser-tests`: any UI rendering / interaction that CLI-only verification cannot validate
- `interactive-auth-flows`: OAuth redirects, OIDC handshakes, session-cookie issuance. Needs a real browser session and a running identity provider
- `db-migrations-against-real-instances`: the boundary between a structural ORM migration and a behavioral schema change is judgment-dependent (also listed under HARD; emphasized here)
- `ide-only-flows`: designer-generated code, resource-file wiring with IDE extensions, anything that only runs inside a specific IDE

### Consumer-declared SOFT areas

The consuming project's instructions may declare additional areas its verification cannot cover: orchestration hosts whose startup ordering isn't CLI-verifiable, browser-rendered UI frameworks, identity/auth wiring, tests that need a local database instance, telemetry-pipeline ordering. Read them during Phase A and route candidates in those areas to the deferred-items list unless an interactive user explicitly overrides.

---

## 3. SELF-UPDATE EXTRA HARD

This list applies only when the active focus area is `self-update`. The self-update focus area operates on this plugin's own files in a maintainer working-tree checkout, and these EXTRA HARD entries protect the skill's contract surface from being modified by an autonomous run of itself.

If during a self-update run you find drift in any of the following, **clean exit, no PR, report what was found to the user.** Do not file an issue (the "file deferrals" pattern is for in-scope work). The user reviews and decides.

### Frontmatter (entire YAML block of every skill file)

- Every key in the block, whichever fields it carries, including fields Claude Code adds later. Pointer for the fields Claude Code defines: [Frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference).
- Applies to every `skills/*/SKILL.md` in this plugin, including skills added later

### Safety-mechanism content

- The HARD / SOFT exclusion lists (this file): section headings, bullet items, section ordering. The safety net cannot tidy itself
- The Action Router section of `SKILL.md`: the argument grammar table is a contract with users
- The Workflow phase list in `SKILL.md`: phase names and order are a contract; renumbering or renaming changes behavior
- The Focus area catalog + area-resolution-order sections in `SKILL.md`: the consumer focus area contract (`.claude/tidy-areas/`) is a published interface
- Focus area file `## Scope` blocks: every focus area file's scope globs. Changing scope changes what the focus area operates on
- Focus area file `## Watch-for patterns`: adding or removing watch-for items changes the focus area's behavior
- Focus area file `## Area-specific extra exclusions`: same logic as the global lists; safety contract
- `<plugin-root>/reference/pr-scope-budget.md`: a generated copy of the shared PR scope budget convention; its numbers change in the convention, never in a tidy

### Out-of-scope work

- Adding new bundled focus areas or templates is a feature addition (`feat:`), not a tidy
- Removing existing focus areas or templates is a behavioral change with downstream impact
- Changing Conventional Commits type defaults affects PR titles, which affect the default branch's history

---

## 4. Overriding the HARD path list

Everything **path-based** in section 1 is overridable. A path exclusion is a default, not a law: it exists because an autonomous hunt has no reason to be in that file, which is a different claim from "the user may not ask for it". `/code-tidying:remove-comments override ruff.toml` is a legitimate request, and a list that cannot express it forces the user to edit by hand what the skill exists to do.

Three channels lift it, each owning one row of the config-ownership table in `docs/plugin-philosophy.md` "Configuration ownership and scope".

| Channel | Table row | Form | Reach |
|---|---|---|---|
| `override` argument | Invocation-specific choice | A bare flag token in the skill's argument grammar | The named target of that one run |
| `hard_exclusions` userConfig | Personal or administrator scalar | `enforce` (default) or `advisory` | Every run this operator makes, until changed |
| `.claude/code-tidying/exclusion-overrides.md` | Tracked repository convention | A tracked file of root-relative globs | Every run in that repository, for every operator |

### The `override` argument

Bare token `override`, spelled the way `safe`, `docs`, and `dry-run` are. It lifts the HARD **path** list for the run's resolved target and nothing wider. Always honored when the session is interactive, because an interactive user is present to see what the run reports.

Interactivity gates only `tidy`. On `remove-comments` and `batch-simplify` the token is honored in a non-interactive run as well, because the target is a named path or a resolved diff the user chose with the token, `remove-comments`' whole-repository rung runs in safe mode (or edits nothing under `report`), `batch-simplify`'s repo mode has its own inventory confirmation, and the run's report names every lifted path. The `tidy` gate below exists because a focus area of globs is not a named file.

Its reach is the run's target, and the three skills' targets are not the same size. On `remove-comments` and `batch-simplify`, outside those two whole-repository cases, the target is a named path or a resolved diff, and the user typing the token has the file in view. On `tidy` the target is a whole focus area of globs, so the same token lifts the list across every file the focus area matches, and the run's output is an autonomous PR rather than a working-tree diff the user reads first.

That difference gets a gate rather than a caveat. On `tidy`, `override` **enumerates before it edits**: after Phase D's hunt, the run lists the specific HARD paths it now intends to touch and takes a go-ahead on that list, exactly as `batch-simplify`'s repo mode confirms its inventory. An interactive user answers. A non-interactive run has nobody to answer, so it does not proceed on a blanket token: it reports the enumerated list and continues with those candidates dropped, leaving the rest of the focus area's tidyings to ship normally. The operator then re-runs interactively or puts the durable entries in the repository overrides file, which is the channel built for a standing decision. Combining `override` with `dry-run` produces that enumeration and nothing else, which is the cheap way to see the list first.

The gate reaches only the paths this argument lifted. A path lifted by the repository overrides file or by `hard_exclusions=advisory` is already a standing decision the operator recorded outside the run, so it proceeds without a go-ahead in an interactive and a non-interactive run alike, and is named in the Phase H lifted table like every other lifted path. A non-interactive `tidy` therefore drops argument-lifted candidates and nothing else.

The other two skills need no such gate, for the reason above.

To operate on a directory genuinely named `override`, spell it `./override`.

### The `hard_exclusions` userConfig option

`enforce` (default) keeps the section 1 path list blocking. `advisory` reports each HARD path match and never blocks, so the operator's standing posture is "tell me, then proceed". It is a scalar, not a list: a per-path list belongs in the repository file below. Option types: [User configuration](https://code.claude.com/docs/en/plugins/manifest-reference#user-configuration). Any value outside the two is read as `enforce`.

### The consumer-declared overrides file

`${CLAUDE_PROJECT_DIR}/.claude/code-tidying/exclusion-overrides.md`, tracked, optional, and absent by default. It is the exact mirror of **Consumer-declared protections** above: protections *add* paths to HARD, overrides *subtract* them.

Shape: a `## Overrides` heading followed by one fenced block, one root-relative glob per line, `#` starting a comment line. Anything outside that block is prose for the humans reading it and is not parsed.

````markdown
## Overrides

```text
# The team hand-reviews every lint-config diff, so tidying may reach them.
.editorconfig
```
````

Rules the file obeys:

- **Root-relative only.** Reject an absolute path and any entry containing `..`; report the rejected line rather than resolving it.
- **It only subtracts.** A glob here can lift a section 1 path entry. It cannot add one, and it cannot lift anything on the non-overridable list below.
- **It cannot lift itself.** The file sits inside `.claude/**`, which section 1 protects, and a glob matching the overrides file or the tidy-areas beside it is rejected with that reason. Editing the switch is the operator's job, never a run's: a mechanism that can widen its own reach is not a mechanism. Lifting the rest of `.claude/**` is allowed, and the run reports the lifted set path by path.
- **A same-repo collision resolves toward the protection.** When a glob here matches a path the same repository's `CLAUDE.md` or `.claude/rules` declares protected, the protection wins and the run reports the conflict by naming both declarations. Two tracked team statements disagree, and a plugin does not get to pick a winner silently.

### Precedence

The three channels only ever loosen, so precedence resolves per path rather than per run. For each candidate path, in order:

1. The `override` argument named this run's target → **lifted**.
2. A glob in the repository overrides file matches → **lifted**, unless a consumer-declared protection also matches.
3. `hard_exclusions` is `advisory` → **lifted, and reported as advisory**.
4. Otherwise → **enforced**, dropped before triage.

Argument beats repository file beats userConfig. Nothing here reaches a path that was never on the section 1 path list; every channel is subtraction from one fixed set.

### Reviewability is the price

A run that lifted anything reports, for every lifted path, the channel that lifted it. A lifted path that edits without saying so is the failure this whole section is trying not to create, so the report line is not optional and a run that cannot produce it enforces instead.

### What stays HARD under every channel

Not overridable, in any channel, at any value:

- **The behavioral guards** in section 1 (`Behavioral changes`). DB migrations against real instances, breaking API changes, HTTP route signature changes, MCP tool schema changes. These are not paths, so there is nothing for a path override to lift: they are the skills' structure-only contract, and a run that changes behavior is out of contract wherever the file sits.
- **The work-tracking exclusions** in section 1. Claimed items, items with an open PR, blocked or deferred items. These are tracker state, not paths, and lifting them means colliding with another agent's work.
- **Section 3, SELF-UPDATE EXTRA HARD.** The self-update focus area's guard against an autonomous run rewriting this plugin's own contract surface, including this section. A mechanism that can switch itself off is not a mechanism.
- **The override machinery itself**, wherever it lives: this file, the consumer's `.claude/code-tidying/exclusion-overrides.md`, and the `.claude/tidy-areas/` definitions beside it. Same reason. A run may be granted the rest of `.claude/**`; it is never granted the switch that grants it.
- **The GLOBAL SOFT list** in section 2, which is not a path list and already has its own explicit-user-override rule.

---

## How to apply these lists during a run

1. **Phase A (Triage)**: re-read this file and the consuming project's declared protections. Resolve the three override channels in section 4 and write down the lifted set before hunting. Note the active focus area's area-specific extra exclusions on top of these globals.
2. **Phase D (Hunt)**: when classifying candidates, drop anything that touches a GLOBAL HARD path that section 4 did not lift. Move SOFT candidates to the deferred-items list unless the user has explicitly authorized them in interactive mode.
3. **Phase E (Implement)**: every Edit / Write call has the file path validated against the HARD list above, minus the lifted set. If a tidying would require touching an unlifted HARD file, abort the tidying and continue with the next candidate. Stage with `git add <path>` only, never `-A` or `.`.
4. **Report**: every lifted path is named in the run's report with the channel that lifted it (section 4, "Reviewability is the price").
5. **Self-update specifically**: `areas/self-update.md` summarizes the EXTRA HARD list; this file is the canonical version, so the two are reconciled here when they differ. Section 4 does not reach it.

If a HARD-list entry is wrong for a whole repository (the file moved, the concern is stale), the durable fix is the overrides file in section 4 or a deliberate user-driven edit here, not an autonomous tidying that "discovers" the entry should change.
