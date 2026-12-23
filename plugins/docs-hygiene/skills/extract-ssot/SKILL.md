---
description: "Deduplicate repeated markdown (rule files, skill bodies, ADRs, docs) into one source of truth, migrating call sites to cite it by exact heading; below Rule of Three, offers non-abstracting remedies and refuses a new SSOT artifact. Use when prose, literals, or concepts recur: 'DRY this prose', 'extract a shared rule', 'single source of truth for X'. Load it before planning one place for text copied into files. Load it too when a rule pasted into several files should change in one place, or a user proposes a new shared file for it."
argument-hint: "[identify|verify|plan|execute|batch|unwind] [<cluster>] [--fix] [--dry-run] [--repo <repo> ...]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Deduplicate repeated prose into one named source of truth
---

# Extract SSOT

**Arguments.** `[identify|verify|plan|execute|batch|unwind] [<cluster>] [--fix] [--dry-run] [--repo <repo> ...]`. Full form: `[identify|verify|plan|execute|batch|unwind] [<cluster-name>] [--min-instances=<N>] [--buckets=<list>] [--fix] [--dry-run] [--yes] [--inline] [--parallel-waves] [--commit-mode=<per-wave|single|none>] [--repo <repo> ...|--repos-from <file|->|--owner <owner>|--fleet] [--skip <entry> ...]`.

## Scope & evidence discipline

Consolidates repeated tracked markdown (`CLAUDE.md`, `AGENTS.md`, `README.md`, `.claude/rules/`, skills, agents, prompts, ADRs, docs) into one named SSOT (extending an existing owner when one exists, or creating a new artifact at N>=3 behind the 6-test gate) and migrates call sites to cite by exact heading. Below 3 instances, refuses creating a new SSOT artifact (premature abstraction) while still rostering and fixing in place (`N=1` inline recaps, `N=2` unowned duplicates). Extraction risk & SkillsBench record: `context/decision-framework.md`; body/depth bounds: `/playbooks:skill-authoring` (if enabled).

### Evidence discipline

- **Tier 0 evidence required:** Every extraction decision must rest on direct grep/file reads captured in this session. Memory or a subagent survey summary is a lead list, never proof; verify with your own grep before planning or editing.
- **Citation targets:** Rule-file H3 heading -> `` per `<file>.md` "<exact heading>" ``; new skill -> `/<skill-name>` (never cite skill internals externally; see `/docs-hygiene:audit-encapsulation`).
- **Out-of-scope (flag during `identify` only):** code clusters (language-native imports/constants), config clusters (YAML anchors, JSON `$ref`, includes), mixed clusters (pick canonical code/schema owner; this skill handles only the markdown half). Drop paths matching `exclude_paths` in the repository's `docs-hygiene.yaml` ([plugin config](${CLAUDE_PLUGIN_ROOT}/reference/config.md)) before surveying or migrating. Not for single-file refactoring, issue filing, greenfield skill authoring, or cross-language codegen.
- **Across repositories (`--repo` etc.):** Per [`../../reference/target-scope.md`](../../reference/target-scope.md) and [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md), survey each repo in its own subagent and pool counts. The owning repo keeps the fact (never guess owner); others replace copies with default-branch URL + heading anchor in separate PRs after the owner lands. Whole copied files route to `/coupling:reduce` (if enabled); else report unmeasured.

## Role classification (before flagging duplicates)

- **DESCRIBE:** Owns the value/concept (SSOT); keep body.
- **USE:** Consumes the concept (rules, prompts, skills); must cite SSOT by exact heading/path+key rather than recap body.
- **EXPOSE:** Surfaces the concept for human onboarding (README, errors); may restate when clarity outweighs cost, cross-referencing SSOT.

Contract identifiers defined by the SSOT (tier names, label slugs, verbs, commands) stay inline; definitions, criteria, tables, thresholds, and exceptions must cite, never recap.

## Action router & flags

One action per response; actions do not chain implicitly.

| Argument | Action | Behavior |
|---|---|---|
| *(empty)* | Smart default | Active candidate roster in working notes -> resume phase; named scope -> `identify`; else confirm scope first |
| `identify [<cluster>]` | Find candidates | Exhaustive subagent survey (`actions/identify.md`) or inline Tier 0 grep (small corpus / `--inline` / single cluster); rosters `N=1`/`N=2`/`N>=3` buckets |
| `verify <cluster>` | Refuse-fast gate | 6-gate check (`actions/verify.md`): `PROCEED \| REFUSE-{reason} \| WARN` + `bucket:`; optional |
| `plan <cluster>` | Architect | Tier 0 grep for existing owner first (extend + de-recap, no new file); else pick output type & migration plan |
| `execute <cluster>` | Migrate | Write/extend SSOT, rewrite call sites, invoke `/docs-hygiene:audit-encapsulation detect` and (if heading changed) `/docs-hygiene:rename-references` via Skill tool, verify |
| `batch <clusters>` | Orchestrate | Auto-`verify`, overlap matrix, sequential waves (`actions/batch.md`) |
| `unwind <ssot>` | Reverse | Sandi Metz wrong-abstraction recovery (re-introduce -> keep used subset -> delete unneeded -> re-isolate) |

Flags (`identify` & `batch`; bare invocation stays read-only): `--min-instances=<N>` (default `1`), `--buckets=<list>` (all, e.g. `1,2`), `--fix` (non-abstracting remedies `trim-to-citation`/`normalize-wording` only; never creates artifacts; honors review gate unless `--yes`), `--dry-run`, `--yes` (with `--fix`), `--inline` (`identify`), `--parallel-waves` (`batch`, disjoint waves only), `--commit-mode=<per-wave|single|none>` (`batch`, default `per-wave`; `context/orchestrated-mode.md`).

## Bare invocation: confirm scope first

Shared shape: [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md). Never auto-dispatch a whole-repo survey without an active candidate roster (see `## Phases per invocation`), argument, or conversation scope. Ask once with prescribed defaults: (1) **Whole-repo exhaustive survey** (recommended; confirm depth: roster / verified / full pipeline), (2) **Path/glob-scoped survey**, (3) **Targeted cluster**, (4) **Not now**. Non-interactive sessions without explicit scope report options and stop.

## Decision framework

Rule of Three gates **artifact creation**, never reporting (`context/decision-framework.md` 6-test + 5-test inline gates):

| Bucket | Permitted remedies | Creates new artifact? |
|---|---|---|
| `N=1` (inline recap of existing SSOT) | `trim-to-citation`, `normalize-wording` | never |
| `N=2` (two recaps or unowned pair / bifurcation) | `trim-to-citation`, `edit-existing-rule`, `name-an-owner`, `normalize-wording` | never |
| `N>=3` (Rule of Three met) | all above + `rule-file` / `new-skill` / `new-action` | only behind 6-test gate |

### Output type

When a user proposes a new shared file at `N=1`/`N=2`, refuse it, draft edits only for existing files, and name the 3rd copy as the trigger that reopens a new file. Their suggestion does not lift this: recommend and write out the plan where one existing file owns the text and the other points at it. Output shapes: existing home -> consolidate + de-recap; divergent phrasings -> `normalize-wording`; unowned pair -> `name-an-owner`; nouns/vocabulary/IF-THEN rules -> rule file (`.claude/rules/<topic>.md`, within `/playbooks:skill-authoring` (if enabled) `## Body` cap); verbs/multi-action workflow -> new skill or action row on existing skill.

## Citation form & encapsulation

```text
<scope phrase> per `<rule-file>.md` "<exact heading text>".
<scope phrase> per `<rule-file>.md` "<exact heading text>": <optional one-line summary>.
```

One level deep (never chain `A.md -> B.md -> C.md`; line-wrap rules in `context/citation-form.md`). `execute` invokes `/docs-hygiene:audit-encapsulation detect` during refactor and `/docs-hygiene:rename-references` if a heading changes. The guarded anti-patterns live in `context/anti-patterns.md`.

## Phases per invocation

`identify-cluster -> architect-plan -> execute-migration -> sweep-references -> verify` (`context/execution-checklist.md`). Persist roster, plan, and status in working notes (keep out of tracked tree if commits are forbidden).

An **active candidate roster** has >=1 open candidate (not executed, refused, or deferred); when all are closed, notes start with `status: closed` and bare invocation treats them as absent.

**Verification level (`WARN-borderline` clusters):** Governs the adversarial-review round that a `WARN-borderline` cluster receives (`actions/verify.md`; non-borderline clusters do not trigger this round). Resolve it in the session executing a `WARN-borderline` cluster before commit via `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin docs-hygiene --skill extract-ssot --file docs/conventions/docs-hygiene.yaml` and report its line ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)). `standard`/`strict`: fresh-context adversarial diff review before commit. `light`/`off`: skip review (never self-review inline) and record `verification: skipped (<level>)` in working notes.

## What this skill does NOT do

Advisory (user picks clusters); never edits outside the running repo (multi-repo edits stay per-repo worktree/PR); never skips per-phase user diff review on `plan`/`execute`; not single-file refactoring, issue filing, greenfield skill authoring, codegen, or a build/test/lint replacement (run `/toolchain:check` (if enabled) after `execute`).

## Reference index (load on demand)

| Reference | Load when |
|---|---|
| `context/decision-framework.md` | 6+5 gates, SkillsBench record, output type |
| `context/citation-form.md` | Call-site citation & line-wrap edge case |
| `context/anti-patterns.md` | Diagnosing drift, or deleting recaps of an existing SSOT (#13) |
| `context/execution-checklist.md` | Per-phase `execute` checklist |
| `context/orchestrated-mode.md` | Confirmed whole-repo batch cadence & commits |
| `actions/identify.md`, `actions/verify.md`, `actions/batch.md` | Running that action (private surface) |

## Spoke paths

`actions/` and `context/` write `<skill-dir>` for `${CLAUDE_SKILL_DIR}`; substitute before running commands or writing briefs.

## Related

- Sweep references after renaming a heading: /docs-hygiene:rename-references.
- Check skill-boundary violations: /docs-hygiene:audit-encapsulation.
- Whole files copied across repositories: /coupling:reduce.
- Run repository verification after execute: /toolchain:check.

## Recheck triggers

Re-verify Tier 0 flags on external CLI major bumps; update `context/execution-checklist.md` if `/docs-hygiene:rename-references` adds syntactic forms; demote sweep if Anthropic ships native heading-rename auto-linking; revisit Rule of Three strictness if SkillsBench negative-delta evidence shifts.
