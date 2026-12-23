---
description: "Sweep stale references after rename (slash-token, path, chain prose, table row, frontmatter glob grep misses); audit rename, preview, blocklist. Use when 'rename X to Y', 'find stale refs', 'after git mv', I renamed skill/X, sweep references, broken refs, pre-PR rename check. Not for casing rules: /docs-naming:audit-file-names (if enabled)."
argument-hint: "[audit|preview|blocklist] [<old> [to <new>]] [--container|--identifier…] [--repo <repo> ...]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Sweep stale references after renames, including forms grep misses
---

# Rename references

**Arguments.** `[audit|preview|blocklist] [<old> [to <new>]] [--container|--identifier…] [--repo <repo> ...]`. Full form: `[audit [blast|half-rename|orphans]|preview|blocklist] [<old> [to <new>]] [--include-historical|--include-memory|--include-plan-docs|--include-bare-token|--container|--identifier] [--repo <repo> ...|--repos-from <file|->|--owner <owner>|--fleet] [--skip <entry> ...]`.

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Working tree status (empty = clean), `git status --porcelain | head -20`
- Rename pairs (git), unstaged, `git diff --name-status -M HEAD | grep '^R' | head -15`
- Rename pairs (git), staged, `git diff --cached --name-status -M | grep '^R' | head -15`
- Current branch, `git branch --show-current`

## Purpose

Token-only grep (`/old`) misses references hiding in chain prose (`-> old ->`), comma-lists, numbered table rows, frontmatter descriptions/globs (`{a,b,old,c}`), cross-skill modes, and content paths (`context/<old>.md`). This skill runs the full pattern library in one pass, triages into 3 buckets, and gates ambiguous English-verb collisions for user confirmation. Requires only git + Grep; read consumer conventions from CLAUDE.md/rules.

## Action router & pattern library

### Natural-language parser

Parse `$ARGUMENTS` for action keyword (leading or trailing, e.g. `audit foo to bar` or `foo to bar preview`) and `<old>` separated by `to` / `→` / `->` / `into` from `<new>` (quotes optional, multi-word allowed, leading `/` preserved verbatim), or a single token for reverse mode.

### Smart default

Empty args detect the rename pair in order: explicit args -> last 20 conversation turns -> `git diff -M` `R<score>` -> paired `D`/`??` similar basename; multi-candidate -> `AskUserQuestion`; none -> prompt user for explicit pair.

| Shape | Action | Read |
|---|---|---|
| *(empty)* | **Smart default** (see above) | inline |
| `audit` / `audit blast [<pair>]` | Read-only pre-rename impact (counts + per-file + buckets) | [context/audit.md](context/audit.md), [context/audit-modes.md](context/audit-modes.md) |
| `audit <old>` / `audit <pair>` | Read-only sweep with explicit pair | [context/audit.md](context/audit.md) |
| `audit half-rename <pair>` | Files mentioning both old and new | [context/audit-modes.md](context/audit-modes.md) |
| `audit orphans <pair>` | Refs at old name/vanished path (pair required) | [context/audit-modes.md](context/audit-modes.md) |
| `<old> to <new>` | **Apply** full rename | [context/apply.md](context/apply.md) |
| `preview <old> to <new>` | Dry-run (Phases 1–4, no Edit) | [context/apply.md](context/apply.md) |
| `<old>` (single token) | **Reverse** sweep & ask replacement | [context/audit.md](context/audit.md) |
| `blocklist` | Print English-verb blocklist literal from [context/triage.md](context/triage.md) (read-only) | inline |

**Every sweep runs off [context/patterns.md](context/patterns.md)** (read before sweeping). Run every form's regex for the action via Grep (combining forms in an alternation is fine only if every form's regex is included; never substitute a single token grep or file-by-file Read, even on a small tree). Attribute each hit to its form and list all forms run in the report.

## Override flags & multi-repo

Six position-agnostic long flags (unknown flags error; [context/audit-modes.md](context/audit-modes.md)):

| Flag | Effect | Apply mode? |
|---|---|---|
| `--include-historical` | Include archived/completed work notes & released changelogs | OK |
| `--include-memory` | Include Claude Code auto-memory files & `MEMORY.md` (see `### Auto-memory location`) | OK |
| `--include-plan-docs` | Include active rename-documenting plan/work-notes docs | **audit-mode only** (apply rejects with error) |
| `--include-bare-token` | Surface bare-token residue suppressed by container-rename mode (`patterns.md` Phase 0b; always **Ambiguous**; n/a to `audit orphans`) | **audit-mode only** |
| `--container` | Force container-rename mode (skip Phase 0b ladder) | OK |
| `--identifier` | Force identifier-rename mode | OK |

### Auto-memory location

Resolve the active auto-memory directory per [memory: storage location](https://code.claude.com/docs/en/memory#storage-location) before sweeping (`--include-memory`) or auto-excluding (`*.md` and `MEMORY.md` indices; POSIX path on Git Bash, Windows path elsewhere).

**Several repositories (`--repo` etc.):** Accepted by every action except `blocklist` ([`../../reference/target-scope.md`](../../reference/target-scope.md), [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md)). One subagent per repo runs Phases 2–3; main session runs Phase 4 over merged report; apply edits session repo in place and other repos in per-repo worktrees/PRs; Phase 6 re-sweeps per repo.

## Workflow phases (apply mode)

1. **Detect** pair (args / conversation / git).
2. **Survey** all `context/patterns.md` forms in parallel via Grep. First enumerate coupled sibling renames (dot-form IDs, internal mode names, lockstep content-file basenames) and queue each as its own pair.
3. **Triage** per [context/triage.md](context/triage.md):
   - **Certain:** slash-token, path, frontmatter glob (auto-apply candidate).
   - **Chain-context:** beside known skill names, numbered table rows, multi-token chain prose.
   - **Ambiguous:** bare-token hits in English-verb blocklist (`confirm`/`test`/`review`/`clean`/`fix`/`build`/`lint`/`plan`/`run`/`view`/`start`/`stop`/`merge`/`split`/`sort`/`filter`/`group`/`head`/`body`/`link`/`list`/`work`/`log`/`watch`/`monitor`, etc.): mandatory user confirmation regardless of position.
4. **Confirm** via `AskUserQuestion`: gate proceed/abort; Certain auto-applies (showing count + 1–2 examples + opt-in one-by-one); Chain-context offers review-each / skip / apply-all; Ambiguous confirms per match with context.
5. **Apply** accepted edits (idempotent; abort & report on concurrent Edit failure; [Edit tool behavior](https://code.claude.com/docs/en/tools-reference#edit-tool-behavior)).
6. **Re-sweep** Phase 2 until **actionable count = 0** (post-Phase-0 span-precedence & Phase-0b container-rename mode, minus confirmed Phase 4 skips so residue/skips never loop infinitely; outcomes in [context/apply.md](context/apply.md) Phase 6).
7. **Hand off** to repo build/test/lint verification (`/toolchain:check` (if enabled)).

Audit runs Phases 1–3; Preview runs Phases 1–4.

## Auto-exclusions

- **Auto-excluded:** active rename-documenting plan/work-notes/changelogs; archived/frozen historical records (reported as `"Kept as history"` unless `--include-historical`); `.git/`, `node_modules/`, `bin/`, `obj/`, `.venv/`, `dist/`, `build/`; Claude Code auto-memory files describing past renames.
- **Word-boundary & slash-token specificity:** bare tokens use `\b`; slash tokens require `\B/<old>([^\w-]|$)` because trailing `\b` falsely matches kebab-case siblings like `/confirm-changes` and Form 1 auto-applies.
- **Multi-line frontmatter:** pass `multiline: true` to Grep. **Overlapping renames** (`test -> test e2e`): apply most-specific first and mark edited spans.

## Glossary-driven renames

When driven by a domain glossary change (e.g. from `/domain-driven-design:ubiquitous-language` (if enabled)), run the sweep as its own reviewed change (never folded into the glossary edit). When `domain-driven-design` is enabled, also match term inside identifiers (`addLearner` for `learner`; else note identifier-part pass did not run). Group hits by layer:

- **Code & identifiers:** sweep comments/config/string literals here; list symbol declarations/call sites for an AST/IDE refactor tool.
- **Docs & ADR text:** update prose, but **keep ADR file names, numbers, and links to them unchanged**.
- **User-facing copy & errors** (UI, emails, notifications, error text): **report-only** (`file:line` + term; never edit; `Shown to users as:` matches are intended).
- **Stored values & migrations** (DB enums/strings, migrations, fixtures, schemas, public API fields): **never edited**; report as decision/phased migration recorded via `/architecture:adr` (if enabled).

## What this skill does NOT do

No AST-level renames, `git branch -m`, framework migrations, conversation/memory history rewrites, whole-tree casing audits (route to `/docs-naming:audit-file-names` (if enabled)), builds/tests, or non-pair dead-link scans.

## Next

### Skill chaining

- Whole-tree casing audit: `/docs-naming:audit-file-names` (if enabled).
- Post-edit build/test/lint: `/toolchain:check` (if enabled).

## Related

- Domain glossary curation: `/domain-driven-design:ubiquitous-language` (if enabled).
- Architecture decisions: `/architecture:adr` (if enabled).
- Cross-repo/copy deduplication: `/coupling:reduce` (if enabled).

## Gotchas

- Single-pattern grep never proves a clean sweep; run all `patterns.md` forms.
- **Depth-changing `git mv` breaks internal relative paths** (`source ../../lib.sh`, relative links): grep `\.\./` inside moved files and re-run them from their new location.
- **Coupled sibling renames** (dot-form IDs, mode names, content basenames) carry no primary token; enumerate and sweep each as its own pair.
- If Phase 6 discovers an uncovered form, follow [context/apply.md](context/apply.md) Phase 6 Outcome C and add an eval case.
