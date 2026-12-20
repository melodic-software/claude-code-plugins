---
description: "Compress markdown (drop filler/hedging; keep directives, thresholds, examples), semantic-diff revert guard; audit/compare read-only. Use when 'compress this doc', 'tighten markdown', 'cut prose'. Load it before comparing a compressed doc to its original. Not for /compact, noise: /docs-hygiene:audit-noise, SSOT: /docs-hygiene:extract-ssot."
argument-hint: "[audit [target]|compare <ORIG_DIR> <NEW_DIR> [REASONS]|target] [--force] [--repo <repo> ...]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Tighten markdown by dropping flavor while preserving every directive
---

# Compress

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Current branch, `git branch --show-current`
- Uncommitted .md files (empty = none matched or the probe returned nothing), `git status --porcelain | grep -E '\.md"?$' | head -10`

## Purpose

Drops flavor (filler, hedging, pleasantries, and articles only under `compress_articles: cut`) from markdown while preserving every directive, threshold, and example per `context/flavor-vs-content-matrix.md`. Flow: resolve & run lint baseline -> snapshot original -> mechanical compression (`caveman` or Edit fallback) -> fresh-context semantic-diff (`SEMANTIC LOSS`/`AMBIGUITY`/`FALSE POSITIVE`) -> revert every `SEMANTIC LOSS` + `AMBIGUITY` -> post-edit lint -> ship or revert. Always-loaded instruction files (`.claude/rules/**`, `AGENTS.md`, `CLAUDE.md`, `**/SKILL.md`) empirically yield 2–3% (3/3 baseline attempts reverted).

## Articles

Resolve both before Step A and before `audit` (higher layer wins; [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md)):

- **`compress_articles`**: default `keep` < `userConfig` `${user_config.compress_articles}` (literal placeholder = unset; `keep` reports as default) < repo `docs/conventions/docs-hygiene.yaml` read via `bash "${CLAUDE_SKILL_DIR}/scripts/articles-setting.sh"` (`keep`/`cut`/`unset`/`invalid`; skips if outside git or root is `$HOME`/ancestor).
  - `keep`: in-session Edit only (even when `caveman` is enabled; [why `keep` skips caveman](${CLAUDE_PLUGIN_ROOT}/reference/config.md#caveman-removes-articles)), word-level cuts only (filler, hedging, pleasantries, verbose verbs, passive->active, nominalization), keeping every `a`/`an`/`the`, no sentence or restatement deletion; dropped articles are restored as `SEMANTIC LOSS`.
  - `cut`: `caveman` when available else in-session Edit; full matrix including articles and single-file restatement deletion.
- **`compress_revert_below_pct`** (`N`, integer `0–100`, default `3`; `0` disables auto-revert): same layers via `${user_config.compress_revert_below_pct}` (literal placeholder = unset) and `bash "${CLAUDE_PLUGIN_ROOT}/lib/parse-concern-value.sh" --strict <root>/docs/conventions/docs-hygiene.yaml compress_revert_below_pct` (empty = unset; exit 3/other = invalid).
- **`exclude_paths`** (repo `docs-hygiene.yaml` list of repo-relative globs, default `[]`): `scripts/audit-scan.sh` drops matched paths before scanning, and default compression skips them ([`reference/config.md`](../../reference/config.md)).
- **Invalid values:** A layer holding an invalid value is named in output (file or `userConfig`, key, value) and dropped. A valid higher layer still wins; if none exists, the run continues on the default (`keep` / `3`). Never stop on an invalid value and never fall through to a lower layer's value.
- **Report** at end of summary (once per repo on `--repo` runs, resolving per tree): `compress_articles: keep (default)` (or `cut (docs/conventions/docs-hygiene.yaml)` / `cut (userConfig)`) beside `compress_revert_below_pct: 3 (default)`.

## Backend selection

Under `keep`, skip Steps A–B's `caveman` path and use in-session Edit. Under `cut`:

1. **Step A (detect):** `bash "${CLAUDE_SKILL_DIR}/scripts/detect-caveman.sh"` (`available` -> `caveman`; `absent`/`unknown` -> Edit fallback).
2. **Step B (`caveman`):** Bash state does not persist across calls (no `trap ... EXIT`).
   - Bash call 1: `tempdir=$(mktemp -d); cp "$target" "$tempdir/$(basename "$target")"; printf '%s\n' "$tempdir/$(basename "$target")"`
   - Skill call: `Skill(caveman:caveman-compress, args="<temp-file>")` (backup path pointer: [caveman-compress, Purpose](https://github.com/JuliusBrussee/caveman/blob/main/skills/caveman-compress/SKILL.md#purpose); consumers may `.gitignore` `**/*.original.md`).
   - Bash call 2: on success `cp "<temp-file>" "$target"`; always `rm -rf "$(dirname "<temp-file>")"` (on failure skip `cp`).
3. **Step B fallback (Edit):** apply `Edit` per `context/flavor-vs-content-matrix.md` (`keep` = word-level no-article subset; `cut` = full matrix).
4. **Step C+:** mandatory semantic-diff dispatch (unless `verification` is `light`/`off`, passing resolved `compress_articles` as `{ARTICLES}`), revert pass for `SEMANTIC LOSS`/`AMBIGUITY`/`UNCERTAIN`, post-edit lint, summary.

## Action router

| Action | Args | Behavior |
|---|---|---|
| `<target>` (default) | empty -> uncommitted `.md`; file -> single-file; dir -> lexically sorted batch | baseline lint -> snapshot -> compress -> semantic-diff -> revert -> lint -> summary |
| `audit [target]` | same target rules | read-only dry-run via `scripts/audit-scan.sh --articles <resolved>` (`context/target-types.md`): `SKIP`/`COMPRESS`/`UNCERTAIN` |
| `compare ORIG_DIR NEW_DIR [REASONS]` | two skill dirs + optional deletion-reasons file | read-only; see `## Compare` |

Flags (default & `audit`): `--force` (bypasses `<N% AND 0 semantic-loss -> REVERT`); `--keep-snapshot` (saves to `${CLAUDE_PLUGIN_DATA}/snapshots/<ISO-basic>Z-<basename>.orig.md`); `--repo <repo>` / target forms ([`../../reference/target-scope.md`](../../reference/target-scope.md), [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md): run one repo at a time in main session, write per-repo audit to `${CLAUDE_PLUGIN_DATA}/audit/<owner>/<name>/<branch-or-scope>-audit.md`, rank COMPRESS across repos for top-10 total, one merged confirmation, per-repo worktree/PR; non-interactive allows `audit` only).

## Compare

Judges whole-skill rewrites (`SKILL.md` + references). Verify both directories exist (write nothing). Dispatch read-only `docs-hygiene:compare-labeler` (never `general-purpose`; calling session never self-labels) reading `${CLAUDE_SKILL_DIR}/context/compare-prompt.md` by exact path (never Glob/Grep plugin install dir). Print the returned rows and literal `VERDICT: PASS` or `VERDICT: BLOCK` verbatim (no restyling/reordering/paraphrasing; own summary goes after).

## Auto-detect default

Shared shape: [`../../context/clean-tree-fallback.md`](../../context/clean-tree-fallback.md). Empty arg + uncommitted `.md` -> batch default action. Empty arg + clean tree: non-interactive -> no-op exit 0 (`"No uncommitted .md files. Pass file/dir target."`); interactive -> confirmation-gated repo-wide fallback below.

### Repo-wide interview fallback

1. **Offer** (`AskUserQuestion`): run on tracked eligible `.md` files? (Decline -> no-op.)
2. **Audit first** (mechanical, no subagents): show aggregate counts, dispatch-cost estimate (2 subagents/file), and deterministic top-20 `COMPRESS` excerpt (yield desc, words desc, path asc); write full lexically sorted table to `${CLAUDE_PLUGIN_DATA}/audit/<branch-or-scope>-audit.md` (or temp path). **`audit` stops here.**
3. **Prescribed defaults** (take without asking and report all 3 in one line with overrides): **scope** top-10 `COMPRESS` (first ten `COMPRESS` rows in step 2 order passing target-validation gate 5; overrides: `top-N`, `all COMPRESS`, `include UNCERTAIN`, `report only`), **concurrency** 2 workers (overrides: `1`, `3–5`), **always-loaded** excluded (override: explicit opt-in like `--force`).
4. **Confirm & run** waves per `context/fan-out-orchestration.md` with all per-file hard rules unchanged.

## Hard rules

- **Verification level:** Run `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin docs-hygiene --skill compress --file docs/conventions/docs-hygiene.yaml` once before first default-action target and report its line ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)). `standard`/`strict`: mandatory semantic-diff dispatch (summary emits `semantic_loss`, `ambiguity`, `false_positive`). `light`/`off`: skip semantic-diff and revert pass (never self-audit inline), write `verification: skipped (<level>)` in place of those three counts on the target's summary line, and apply `<N%` auto-revert on compression alone; markdown lint still runs. `compare` always dispatches its labeler.
- **Post-edit markdown lint must pass:** Resolve repo lint command via [ecosystem resolution](../../reference/ecosystem-resolution.md) (no shipped linter; never probe `markdownlint` or unlisted linters). Refuse any command that can write (`--fix`, `--write`, config fix/write option, or `fix-cmd` -> `lint=unresolved`). **An unreadable compiled/obfuscated helper (including file-open calls inside it) is NOT a write signal:** with no stated write signal, run the resolved command anyway because the `mktemp` copy plus `git status`/`git hash-object` guard catches any unforeseen write dynamically; never skip the run for want of static proof that a binary only reads. Scope to edited file when command lints only its args (read script), else run whole. Run baseline before first edit; count failures per `(file, rule)`, never line number (new count > baseline blocks ship -> revert & `lint=FAIL`). For single-file runs, every failure counts against that file, and exit 0 -> non-zero is a new failure. For whole-repo runs: exit 0 passes all targets; (a) a failure naming no file reverts the target only if the last whole run before this edit exited 0 and no other target was edited since (else `lint=unresolved`, even with an unchanged failure count or a failing file you can infer; never revert on unrelated baseline failures); (b) a rising `(file, rule)` count in another file reverts the target whenever no other target was edited since the last whole run before this edit (regardless of that run's exit status; keep that earlier run as last run; if another target was edited since, report `lint=unresolved` naming the file; files whose counts did not rise never affect the target). Around EVERY lint run (baseline included): copy every target to a `mktemp` file before the run (keep until post-run check/restore finishes), record `git status --porcelain -uall` and `git hash-object` of every dirty/untracked file and every target (missing/non-regular = absent, never hash) before and after. If status or any hash changed, restore changed targets from `mktemp`, never run lint again in this run, report `lint=unresolved` naming changed files, and continue compressing. If no command resolves, report `lint=unresolved` naming what was read.
- **Lint-gate commands run one at a time:** Make each copy, status, hash, lint, restore, and delete its own plain Bash call: no `cd` (a `cd` may not carry to the next call; use `env -C <repo-root> <command>` to start in another repository), no `&&`/`||`/`;`, no shell functions or multi-line scripts, repo-relative or absolute paths. A permission system can refuse a compound call, leaving the gate unrun.
- **`<N% AND 0 semantic-loss -> REVERT`** (`--force` bypasses); always-loaded files are SOFT-BLOCKED (default reverts <N%/0SL; `audit` recommends `SKIP`).
- **Deterministic output** (no timestamps, lexically sorted); **ephemeral snapshot** (`mktemp -d`) unless `--keep-snapshot`; semantic-diff uses `context/semantic-diff-prompt.md` and forbids recall tokens (`[known]`/`[from memory]`/`[context]`/`[obvious]`/`[standard]`/`[usual]`).

## Output schema (default action)

```text
<basename>: <action_taken> (compression_pct=N.N%, semantic_loss=K, ambiguity=M, false_positive=P, lint=PASS|FAIL|unresolved)
```

`action_taken` in `{compressed, reverted, skipped}`. A target that target validation skips prints `<path>: skipped (reason=<reason>)` with its gate's reason, so each eval-case file gate 5 skips reads `reason=fixture`. After `lint=PASS`, note the pre-existing failures the lint output names. `audit` outputs table: `target`, `expected_yield_pct`, `classify` (`SKIP`/`COMPRESS`/`UNCERTAIN`), `reason`.

## Related

- In-page noise shapes rather than flavor: /docs-hygiene:audit-noise.
- Replace recaps of another doc with citations: /docs-hygiene:extract-ssot.
- Reshape prose for scanning human readers: /writing:be-concise.

## When NOT to use

- Code files (markdown-specific methodology; code-comment compression is out of scope).
- Binary files.

## What this skill is NOT

- Not a linter front-end or code-review gate; not noise-shape classification (`/docs-hygiene:audit-noise`) or cross-file SSOT relocation (`/docs-hygiene:extract-ssot`).

## Gotchas & boundaries

- **Never self-audit** (drifts toward expansion; 4/4 baseline failures): use a cross-vendor advisor when set up, else fresh-context same-vendor subagent; batch fan-out stays in main session (`context/fan-out-orchestration.md`; subagent nesting pointer: [let subagents spawn subagents](https://code.claude.com/docs/en/sub-agents#let-subagents-spawn-their-own-subagents)).
- **Always run `caveman` on a temp copy**, never the real file; **not** for code/binary files, `/compact`, `/docs-hygiene:audit-noise`, or SSOT relocation (`/docs-hygiene:extract-ssot`).

## Reference index (load on demand)

| File | Load when |
|---|---|
| `context/semantic-diff-prompt.md` | Dispatching semantic-diff subagent |
| `context/compare-prompt.md` | Dispatching `compare` labeler |
| `context/flavor-vs-content-matrix.md` | Judging flavor vs content & revert pass |
| `context/target-types.md` | Target resolution & `audit` classification |
| `context/fan-out-orchestration.md` | Parallel batch fan-out & circuit breaker |
| `context/integration.md` | External caller invocation contract |
