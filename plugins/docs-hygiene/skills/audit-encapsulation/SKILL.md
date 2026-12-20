---
description: "Audit skill encapsulation and boundary leak where external citation reaches private skill surface (.claude/skills/X/, plugins/*/skills/X/) beyond slash invocation; read-only, explicit fix FILE:LINE. Use when 'audit encapsulation', 'find skill leaks', 'check skill boundaries', reaching into SKILL, API drift, refactor skill. Load it to ask what depends on a skill's or plugin's internals before moving them. Load it too before publishing plugins as separate installs."
argument-hint: "[detect|sweep|fix <file>:<line>|file-issues] [--repo <repo> ...]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Find external citations reaching into a skill's private surfaces
---

# Audit encapsulation

## Scope & public surface matrix

External consumers must cite only a skill's public API so private-body edits never break them (`context/public-surface-contract.md`). Distinct from `/docs-hygiene:extract-ssot`: every encapsulation violation is a **single-violation contract break** (Rule of Three does not gate it).

- **Skill:** public = frontmatter, documented actions, args/flags, `/skill-name` slash invocation, skill-root `*.json` data files, and `scripts/` entry surface (for callers outside `plugins/` or inside the same plugin); private = all other subdirectories under `.claude/skills/<X>/` or `plugins/<plugin>/skills/<X>/`, all `*.schema.json` at any depth, and all heading anchors.
- **Rule file (`.claude/rules/*.md`):** all H2/H3 headings are public (shared vocabulary).
- **Scheduled-automation prompt (`.claude/routines/*.md`):** top-of-file orchestration prompt is public; internal exclusion lists/escape conditions are private.

**CI / git-hook sharing:** Never reach into skill internals; pick `scripts/<name>.sh` facade, intentional duplication, plugin packaging, or headless `claude -p '/skill <action>'` (`context/public-surface-contract.md`). `detect.sh` is a **candidate enumerator** (exit 1 = candidates remain, not adjudicated violations); never hard-gate CI/pre-commit on its exit code alone.

## Action router & no-scope confirmation

One action per response:

- *(empty)* / `detect`: run detection grep, classify via filter taxonomy, print violation table (behind confirmation below when no scope is inherited).
- `sweep`: explicit repo-wide `detect` (skips no-scope confirmation).
- `fix <file>:<line>`: interactive Path A (promote-out) vs Path B (route via `/<skill>`) for one hit.
- `file-issues`: file one tracking issue per illegal hit after reading `${CLAUDE_PLUGIN_ROOT}/reference/issue-house-style.md` (or checklist if no tracker).
- `--repo <repo>` / target forms ([`../../reference/target-scope.md`](../../reference/target-scope.md), [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md)): run `detect.sh` per repo in waves of 2–3 subagents; `fix` edits in per-repo worktree/PR; `file-issues` files in each repo's tracker.

**No inherited scope -> confirm before repo-wide run** (even on a dirty tree with unrelated edits; unattended/non-interactive rules in [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md)): present defaults: **Scope**: entire tracked repo; **Mode**: detect + classify only (remediation separate); **Worker fan-out**: off (in-session; if opted in, cap at **2–3 concurrent workers**, independent of harness cap [concurrent-subagent-limit](https://code.claude.com/docs/en/sub-agents#concurrent-subagent-limit), or follow readable `rate-limits` snapshot; verify every worker's cited evidence). An explicit/inherited scope or `sweep` skips the prompt.

## Detection

Run `bash "${CLAUDE_SKILL_DIR}/scripts/detect.sh"` (`--apply-filters` optional; stderr prints `raw`/`mech-filtered`/`candidates`; exit `1` = candidates remain, exit `0` = none, not a clean bill of health).

- **Matched shapes:** any subdir path `<X>/<subdir>/...` except `scripts/`; heading-anchor cites `<X>/SKILL.md#<anchor>` or `<X>/<subdir>/<file>.md#<anchor>`; any `*.schema.json` at any depth, across `.claude/skills/<X>/`, `plugins/<p>/skills/<X>/`, `skills/<X>/`, and `../` lexical resolutions.
- **Cross-plugin shapes** (in a `plugins/` monorepo, file under `plugins/<q>/` citing `<p>` where `p != q`): bare `plugins/<p>/skills/<X>`, `plugins/<p>/skills/<X>/SKILL.md`, `plugins/<p>/skills/<X>/scripts/...`, `../` forms, or `github.com/.../tree|blob/...` / `raw.githubusercontent.com/...` URLs (same-plugin cites stay legal).
- **Own marketplace id:** when `.claude-plugin/marketplace.json` names `<id>`, `<plugin>@<id>` is flagged on any non-install line (`plugin install|uninstall|update|enable|disable`); third-party ids never match.
- **Scan scope & allowlist:** scans every text file `git ls-files` lists (tracked plus untracked non-ignored; a plain directory walk outside git), skipping binaries, `node_modules/`, `.claude/worktrees/`, `.claude/skills/` unless `--include-skills`, and paths matching `exclude_paths` in the repository's `docs-hygiene.yaml` ([plugin config](${CLAUDE_PLUGIN_ROOT}/reference/config.md)). Allowlist: `docs/conventions/audit-encapsulation-allowlist.tsv` (`--allowlist <file>`, `path<TAB>reason`; missing reason exits 2; for test/eval fixtures only, never real cites).
- **`scripts/` entry-surface carve-out:** callers outside `plugins/` (CI/hooks/harness) or inside the same plugin may path-cite `<X>/scripts/<entry>`; files under `plugins/<q>/` citing another plugin's `scripts/` are flagged (use `/plugin:skill`).

## Filter taxonomy (legal hits)

`--apply-filters` drops only self-citation and worktree paths; adjudicate remaining candidates in-session across all 9 legal filters (survivors = illegal):

| Filter | Legal shape |
|---|---|
| **Self-citation** | Skill cites its own internals (`.claude/skills/<X>/...`, `plugins/<p>/skills/<X>/...`, `skills/<X>/...`, or `../` resolving into `<X>`) |
| **KIND-1 meta-prose** | Docs describing the encapsulation contract, worked examples/history, or `file:line` evidence in an ADR/`docs/upstream/` record (live markdown link pointers remain violations) |
| **KIND-2 forced-cite** | Tool semantics structurally require a verbatim path (path-scoped rule trigger, watch-glob, vendored drift-gate) |
| **KIND-3 self-test** | Detector/hook regression fixtures |
| **Mirror-automation** | `.claude/routines/<name>.md` citing `.claude/skills/<name>/<private>` (matching basename) |
| **Glob-config** | Skill-internal path used as exclusion glob/allowlist/`.gitignore` filter (not a `Read` cite) |
| **Plugin cache** | `~/.claude/plugins/cache/<plugin>/...` (upstream cache, outside skill root) |
| **Worktree path** | `<worktree-root>/<n>/.claude/skills/<X>/...` (shared tracked tree) |
| **Intra-plugin cite** | **Default OFF** unless repo declares plugin-monorepo convention (1 manifest/version per plugin): `plugins/<p>/` citing same-plugin `plugins/<p>/skills/<s>/<private>`. **Cross-plugin cites and heading anchors remain illegal**; broken paths stay defects |

## Remediation paths & refactor pass

- **Path A (promote content out; caller wants shared data):** (1) run `/docs-hygiene:extract-ssot verify` via Skill tool, (2) extract to shared rule/doc (e.g. `.claude/rules/<topic>.md`), (3) migrate violator + skill to cite by heading, (4) shrink/delete private file, (5) invoke `/docs-hygiene:rename-references` via Skill tool.
- **Path B (route via `/<skill-name>`; caller wants behavior):** (1) find matching public action, (2) rewrite caller to `/<skill-name> <action> <args>`, (3) if action does not exist: surface gap as side note, file tracking issue for the missing public action, leave violation with `# TODO(audit-encapsulation): missing /<skill> <action>`, and never silently inline a workaround.
- **Refactor pass discipline** (when invoked from `/docs-hygiene:extract-ssot execute`): detect -> classify -> pick Path A/B (never tolerate "works today"; stop & file if Path B action missing) -> sweep via `/docs-hygiene:rename-references`. Never silently ignore a surfaced violation.

## Output shape (`detect`)

Emit `# Encapsulation audit - N violations`, `## Violations` (`File | Line | Cite | Suggested path`), `## Filtered (legal - sample)` (`File | Line | Filter applied`), `## Summary` (raw, mechanically filtered, candidates, adjudicated illegal, Path A/B, Path B blocked), and `## Recommended next step` (`fix <file>:<line>` or `file-issues`).

## What this skill does not do

Not duplication detection (`/docs-hygiene:extract-ssot`), code-side public/private enforcement, refactoring clean skills, filing unclassified issues, or auto-fixing without user diff review. Guard against single-violation tolerance, silent workarounds, filter laziness, and wrong-direction Path A.

## Reference index & Related

- Load `context/public-surface-contract.md` when adjudicating hits or wiring CI/hooks.
- Related: `/docs-hygiene:extract-ssot`, `/docs-hygiene:rename-references`.
- **Recheck triggers:** sync on changes to `context/public-surface-contract.md` or `scripts/detect.sh` scan scope; promote `detect` to scheduled cadence if violations recur; sunset if Anthropic ships a native skill-boundary linter.
