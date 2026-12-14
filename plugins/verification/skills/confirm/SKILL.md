---
description: "Run build, test, and lint checks (stopping if broken), then confirm a feature, fix, or refactor matches its plan/intent and delivers the intended outcome. Use when 'verify changes', 'prove this works', 'is this done'. Not for mechanical-only checks: /toolchain:check; or measurable-improvement claims: /verification:measure."
user-invocable: true
argument-hint: "[outcome|fix|refactor] [--unattended] [ecosystem|all]"
disable-model-invocation: false
effort: high
metadata:
  workflow-stage: verify
  summary: Prove the change achieved its intended outcome with evidence
---

# Confirm

**Arguments.** `[outcome|fix|refactor] [--unattended] [ecosystem|all]`. e.g., `/verification:confirm`, `/verification:confirm outcome`, `/verification:confirm fix`, `/verification:confirm refactor`, `/verification:confirm dotnet` <!-- portability-ok: R2/R6 vetted lockfile install allowlist and toolchain ecosystem filter -->

## Repository context. Gather first

<!-- BEGIN GENERATED: gather-block. Edit docs/conventions/gather-block/block.md, then run scripts/sync-gather-block.py -->
Run each command below as its own Bash call, all sent together in one message ([worktree isolation](https://code.claude.com/docs/en/worktrees#how-claude-code-enforces-isolation)).
Keep any bound in the command's own pipe ([output limits](https://code.claude.com/docs/en/tools-reference#output-limits)).
Unless this section says otherwise, treat a failure (not a repository, git unavailable) as an unknown value and carry on. Keep these as body calls, never `## Pre-computed context` lines ([gather-block convention](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/conventions/gather-block/README.md#the-pre-compute-block-runs-as-one-shell-invocation)).
<!-- END GENERATED: gather-block -->

- Working tree status (empty = clean), `git status --porcelain`
- Changed files (vs HEAD), `git diff --name-only HEAD`
- Current branch, `git branch --show-current`
- Recent commits, `git log --oneline -5`

## Purpose

Prove a change achieved its intended outcome in two ordered stages: (1) **Mechanical prerequisite**: invoke `/toolchain:check` (if enabled) and `/toolchain:lint` (if enabled) cross-cutting via the Skill tool + architecture tests (**stop if broken**); (2) **Outcome verification** (intent match, evidence, runtime E2E/live-app drive). This proves via tests and observed behavior, not formal methods (note concurrency/protocol caveats in report when relevant). Mechanical-only checks belong to `/toolchain:check` (if enabled); measurable-improvement claims belong to `/verification:measure`.

## Mode dispatch

Consume `--unattended` anywhere in `$ARGUMENTS` first (governs `/verify` offer and passes `--unattended` to `affected`, `/testing:run-e2e` (if enabled), and touched-feature refresh), then parse mode, then ecosystem filter (passed to `/toolchain:check` (if enabled): any ecosystem id recorded in `docs/conventions/ecosystems/`, stated in the repository's instructions or implied by its build files, or `all`; omit to auto-detect). <!-- portability-ok: R2/R6 vetted lockfile install allowlist and toolchain ecosystem filter -->

| Signal / Mode | Action / Context file |
|---|---|
| `outcome` (or default: post-impl, plan exists, general) | Read [context/outcome.md](context/outcome.md): matches plan/intent + works + (UI) E2E/visual |
| `fix` (bug-fix context) | Read [context/fix.md](context/fix.md): original symptom resolved + no regression |
| `refactor` (behavior preservation) | Read [context/refactor.md](context/refactor.md): behavior preserved, same tests pass |
| `performance` / `metrics` ("faster", "simpler", "before/after") | Redirect to `/verification:measure` via Skill tool (never assert speedup/delta here) |

## Runtime-affecting paths

Use repo-documented globs when present, else match: `e2e-app-runtime` (API/endpoints/middleware/contracts), `e2e-ui-frontend` (browser components/static assets), `e2e-runtime-config` (app settings/orchestrator/env config), `arch-test-triggers` (build/project/dependency manifests -> include architecture tests in Stage 1).

## Settings (`proof_level`, `live_workers`, `verification`)

Resolve once before Stage 2 (never ask the user; skip unreadable layers with reason) per [`${CLAUDE_PLUGIN_ROOT}/reference/config.md`](${CLAUDE_PLUGIN_ROOT}/reference/config.md):

- **`proof_level`** (`path` < `live` < `strict`, default `path`, user `${user_config.proof_level}` where a literal, unexpanded placeholder means unset): stricter valid layer wins; repo copy read from origin's default branch via `setup-apply.mjs --check --ref origin/<default>` (if working-tree copy differs, name both and state default-branch copy applied). Invalid value names file/option, key, value and drops that layer (counts as absent; neither valid -> `path`). Report one line before Stage 2 (e.g., `proof_level: strict (docs/conventions/verification.yaml at origin/<default>, commit <sha>)` or `proof_level: path (default)`).
- **`live_workers`** (integer `>= 1`, default `1`, user `${user_config.live_workers}` where a literal, unexpanded placeholder means unset): later valid layer wins (repo default-branch copy from same `setup-apply.mjs --check --ref` > user > `1`); invalid drops layer (valid higher wins, else `1`, never lower). Report one line before Stage 2 (e.g., `live_workers: 2 (...)` or `live_workers: 1 (default)` verbatim with the closing parenthesis right after `default`, putting any layer notes afterward).
- **`verification` level:** run `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin verification --skill confirm --file docs/conventions/verification.yaml` and copy its line(s) beside `proof_level` ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)): `strict` drops mechanical carve-out; `light` and `off` skip the fresh-context verifier for any change that would get one (step 6), write `verification: skipped (<level>)`, and record `NOT VERIFIED` (never self-confirm; never drops Stage 1 or `proof_level` evidence).

## Stage 1. Mechanical prerequisite (delegate, don't reimplement)

Reuse Stage 1 if it already passed this conversation with no subsequent edits. Otherwise delegate to `/toolchain:check` (if enabled) (including architecture tests when `arch-test-triggers` match; run in a subagent only if output would crowd context, verifying actual command output rather than agent summary) and `/toolchain:lint cross-cutting` (if enabled). Without `toolchain`, run project build/test/lint commands directly (naming `claude plugin enable toolchain` / `install` in report) using these counting rules:

- Syntax-only or failed-to-start commands are never passes.
- Missing dependencies: unattended runs (`--unattended`, `CLAUDE_CODE_REMOTE`, `claude -p`, loop) install nothing and report `skip (dependencies missing: unattended run)`. Attended runs may install only from lockfile without scripts via `npm ci --ignore-scripts`, `uv sync --frozen --no-build --no-install-local` ([uv --no-build](https://docs.astral.sh/uv/reference/cli/#uv-sync--no-build), [--no-install-local](https://docs.astral.sh/uv/reference/cli/#uv-sync--no-install-local)), or `dotnet restore --locked-mode` (no `sudo`; never install tools or declared prerequisites; any other package manager installs nothing and is reported as `skip (dependencies missing)`; stop as `STOPPED` if `git status`/`git diff --binary` changes). <!-- portability-ok: R2/R6 vetted lockfile install allowlist and toolchain ecosystem filter -->
- Ecosystem `requires` probes (`docs/contracts/ecosystem-commands/README.md#command-prerequisites`): an unmet single-condition `opt-in` skips without probing; otherwise run each probe (30s timeout, `$REPO_ROOT` substituted) after PATH/opt-in checks (under `run-from: ecosystem`, run the command at locations where every probe passed); any failure/timeout -> skip command at that location with `skip (prerequisite missing: <names>)` + `hint`, never run hint, install the prerequisite, or run the gated command.
- Name every skip + reason. Missing/old tool (`skip (unsupported: ...)`), missing deps, or missing prerequisite = environment skip; opt-out/N/A is not. Edge cases: `/verification:confirm all` with no git changes still runs Stage 1 across every ecosystem; a changed file outside any known ecosystem is skipped in Stage 1 with a note while Stage 2 still assesses intent match.

**Gate order:** (1) any FAIL -> stop with key error lines; (2) `STOPPED` (install dirtied tree) -> stop with changed paths; (3) zero real checks ran because all hit environment skips -> record the `NOT VERIFIED` verdict (Stage 2 step 7, Record verdict) and stop with `NOT VERIFIED`; (4) proceed to Stage 2 (remaining environment skips/`INCOMPLETE` carry forward and hold verdict below `CONFIRMED`; syntax-only does not hold by itself but is named and never counted as a pass).

## Stage 2. Outcome verification (the core)

Read [context/evidence-loop.md](context/evidence-loop.md) before choosing `<evidence dir>`, and read the dispatched mode's context file (`outcome.md`, `fix.md`, or `refactor.md`).

1. **Proof level, touched features, and live drive:**
   - Apply `proof_level`: `path` = runtime-path rule below; `live` = drive any runnable change live (or check-to-change non-UI check noting app could not launch; note non-runnable diffs); `strict` = fill unit, live, and perf proof boxes ([context/outcome.md § Proof boxes](context/outcome.md#proof-boxes)) per phase with evidence or reasoned N/A before `CONFIRMED`.
   - **Touched features (`affected`):** never match `sources` globs yourself. If `/app-control:drive` (if enabled) resolves: get `<ref>` via `git symbolic-ref --short refs/remotes/origin/HEAD` (if empty, report `blocked: no base ref` and match no feature), invoke `/app-control:drive affected --base <ref> --out <evidence dir>/affected` (if enabled) (adding `--unattended` only if passed; note uncommitted files were not matched if tree is dirty), and read `affected.json` `features` (or carry `blocked:` line). When `/app-control:drive` (if enabled) does not resolve, include the exact verbatim phrase `touched features not matched (app-control not installed)` in the report (never split it across a bold label/colon), match no feature, and name enabling `app-control` (installing it first if missing) in `## Next`. Neither holds the verdict; `e2e-*` path categories still apply.
   - **E2E & checks:** if any changed file matches `e2e-*`, `affected.json` lists a feature, observability paths are E2E-verifiable, or user asked to test the app, invoke `/testing:run-e2e` (if enabled) via the Skill tool (passing `--unattended` if passed; also apply `/verify` **Routing** below when `native_suggestions` is `on`); without `testing`, drive live directly (bundled `/run` or manual launch; if `/run` cannot launch the app, fall back explicitly to a manual orchestrator launch, never silently swap live observation for a static check). Otherwise note "E2E not applicable". Always apply [context/outcome.md § Which check proves which change](context/outcome.md#which-check-proves-which-change) (storage, parser/migration, CLI, UI, perf). Whenever driving (or unable to drive) live, read [context/live-app.md](context/live-app.md). A feature-map entry point missing from the E2E report holds verdict below `CONFIRMED`.
   - **Feature-map refresh:** if `/testing:run-e2e` (if enabled) ran (single worker), carry its refresh/drift lines without re-running (for split workers, skip per-worker and run once over merged report). Otherwise call `/app-control:map refresh <feature id>` (if enabled) per touched feature (passing `--unattended` if passed, plus feature lessons), or name it in `## Next`. For new unmatched user-facing surfaces (`affected.json` has `features: []`, non-empty `unmatched_files`, mode `outcome`, E2E applies, `source: project`, `trusted_root: null`, non-default branch), call `/app-control:map refresh <control skill dir>` (if enabled) once (passing `--unattended` if passed), or name in `## Next`. Never edit a control skill directly; drift/absence never holds verdict.
   - **Capture status:** from `e2e-summary.json` `capture` (`ran` + artifact count, `blocked (<reason>)`, or `not-applicable`); with no summary, take it from `run-e2e`'s report; for a live drive without `/testing:run-e2e` (if enabled) (bundled `/run` or manual launch), `ran` with artifact count or `blocked (<reason>)`; with no live drive, `not-applicable` with reason. `Capture: blocked (<reason>)` never causes `NEEDS WORK`; any criterion only capture could prove yields `NOT VERIFIED`.
   - **Split across `live_workers` (>1):** split disjointly by feature-map entry points (never more workers than entry points; each worker invokes `/testing:run-e2e` (if enabled) for its share only; no feature map -> 1 worker, explain). Local multi-worker requires a Workspace environment entry in `docs/conventions/workspace-environment.md` on origin's default branch and trusted input (unless on a cloud host with passing stage-start probe); otherwise run 1 worker and report requested count + reason (no Workspace environment entry on origin's default branch, or untrusted stage). Use isolated linked worktrees (`/source-control:worktree` (if enabled)) and per-worker session names; check missing entry points on merged report; report measured Agent tokens and wall time per worker (never estimates or price/cost; [agent-sdk](https://code.claude.com/docs/en/agent-sdk/typescript#agent-2)).
   - **Cloud host:** whenever this run is on a cloud execution target (`CLAUDE_CODE_REMOTE=true` in the session or the stage's `execution_target` in `docs/conventions/execution-target.yaml` resolves to a cloud value), regardless of `live_workers`, add the line `live-UI step unverified on this host` to the report ([env-vars](https://code.claude.com/docs/en/env-vars#variables)).
   - **Live-drive rules:** (a) ready means usable from an empty data dir (migrations + seed data, not just open port); (b) never weaken a user journey on missing seed precondition (report failed + hold verdict); (c) stand-in caveat: list every setup step a stand-in (container/local stack) did that the real target won't, marked unverified.

2. **Intent retrieval:** follow [context/intent.md](context/intent.md) ladder (PLAN.md Brief -> PR body acceptance criteria -> linked issue -> conversation) and include the report line `Intent source: <source>` (e.g. `Intent source: PLAN.md Brief`). None -> ask; unattended -> `NOT VERIFIED: no intent source`.
3. **Inventory & Intent match:** map requirements <-> changed files/behaviors, flag gaps/additions, and include an **Out-of-diff couplings** table (unchanged code contracts the diff leans on).
4. **Evidence collection:** compile Stage 1, E2E/UI artifacts (`outcome.md`; "screenshot looks fine" is not an assertion), `/verification:measure` table if measurable goal, and ranked evidence labeling producer-authored tests (`outcome.md` "Evidence ranking"). Cited checks must be scripted (re-runnable command in manifest `## Reproduction`, output in `<evidence dir>`); one-time looks are findings only (rank 4, cannot prove `COMPLETE`).
5. **Failed check -> suspect observation first:** when a Stage 2 check fails/contradicts the diff, doubt the probe/driver/stale build/cache/port first and re-observe via a second route. Print `Observation check:` naming the observation as first suspect and how it was ruled in/out. Unreproducible observation with no second route -> `NOT VERIFIED`, not `NEEDS WORK`.
6. **Independence of the verdict:** beyond mechanical, behavior-preserving changes (and for all changes under `verification: strict`), render `CONFIRMED` / `NEEDS WORK` from an agent that did not produce the artifact: dispatch a fresh-context verifier with acceptance criteria, diff, and `<evidence dir>` (plus run-e2e dir; raw captures readable locally, never uploaded; or the caller-supplied facts when no checkout is present), withholding rationale. Never upgrade or answer a verifier's verdict yourself: fix named gaps or re-dispatch a fresh verifier with **facts only** (quoted scope rules + source, no recommendation or wanted verdict), listing every verdict returned on that head in order beside the final one. Verifier enforces test provenance (`/testing:test-value` (if enabled)): producer-written tests without an independent expected-value source cannot prove `COMPLETE`. Match verifier model upward if producing model is known and stronger (note when unknown; prefer enabled cross-vendor advisor on high-stakes outcomes with fresh-context fallback; [choose-a-model](https://code.claude.com/docs/en/sub-agents#choose-a-model)). Under `verification: light|off`, for a change that would get a verifier, skip it, write `verification: skipped (<level>)`, and record `NOT VERIFIED`.
7. **Report, verdict, record, and manifest:** emit the full report (`outcome.md` template: `proof_level`, `live_workers`, `verification`, `effort: ${CLAUDE_EFFORT}`, `Intent source: <source>`, proof boxes under `strict`, intent-match, out-of-diff couplings, mechanical results with skips, E2E/UI, `Capture:`, `Evidence loop:`, `Observation check:` if triggered, evidence table, measurements, Lessons table, and verdict `CONFIRMED` / `NEEDS WORK` / `NOT VERIFIED`; effort refs: [frontmatter](https://code.claude.com/docs/en/skills#frontmatter-reference), [substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions), [effort](https://code.claude.com/docs/en/model-config#choose-an-effort-level), [advisor](https://platform.claude.com/docs/en/agents-and-tools/tool-use/advisor-tool#model-compatibility); recheck trigger: a Claude model release after Fable 5.2, Opus 5.5, Sonnet 5.5 and Haiku 5.5). With `native_suggestions` `off`, no report line (gaps and not-run items included) names `/verify` or its offer; it is not a skipped check.
   - **Record verdict** (including a `NOT VERIFIED` from the Stage 1 gate; skip and state why if working tree was dirty; advisory, report non-zero exit):

     ```bash
     bash "${CLAUDE_PLUGIN_ROOT}/scripts/confirm-verdict.sh" record --head <sha> --verdict '<verdict>' --missing '<item>' --partial '<item>' --row '<criterion> | <files> | <test or check> | <result>'
     ```

     (`<sha>` from standalone `git rev-parse HEAD`; one `--missing`/`--partial` per incomplete item; one `--row` per criterion in plan order, escaping `|` as `\|`).
   - **Assertion-only manifest:** write to the topic's memory slice at `<memory_dir>/<slug>/verification/` (default `.work/`, `${CLAUDE_PLUGIN_ROOT}/reference/artifact-protocol.md`, never committed; paste into PR/issue). Include all verdicts on head, `Capture:`, `Evidence loop:`, `verified_at_sha`, and `## Reproduction` commands (no raw captures, machine-local paths, usernames, or credentials; raw captures stay in `<memory_dir>/<slug>/scratch/` (default `.work/`), never committed).
   - **PR-prep gate:** any FAIL, unresolved CRITICAL, or `NOT VERIFIED` blocks PR creation except a `NOT VERIFIED` whose sole cause is `verification: skipped (<level>)` resolved from the default-branch file, a set key, or the default level (carry the skipped line in the PR body).

## Evidence loop

Every run reads [context/evidence-loop.md](context/evidence-loop.md) before Stage 2 picks its evidence directory; it is the authoritative single source for evidence retention, atomic `<file>.tmp` + `mv` writes, counting, and skip rules (summary below; context file takes precedence). Only a `NEEDS WORK` verdict loops back, at most 3 times per branch: if `count` **before this verdict** is `< 3`, increment per `evidence-loop.md`, write `Evidence loop: <new count>/3` (not `cap reached`), and send gaps back to implementation; only when `count` is already `3` **before this verdict** write `Evidence loop: 3/3 cap reached, last NEEDS WORK` and route to PR.

## Delegation: live-app run + observe

Whenever this run drives the live app (a proof level that requires it, an `e2e-*` path match, or a request to test the app), or would and cannot, read [context/live-app.md](context/live-app.md).

## Boundary, the bundled `verify` skill

`/verify` (bundled, user-only; never model-invoked; may write a project verify skill on first use) drives the running app ([reference/native-verify.md](reference/native-verify.md)).

**Routing.** Resolve `native_suggestions` (`on` | `off`, default `on`, repo default-branch copy via `setup-apply.mjs --check --ref` > user `${user_config.native_suggestions}` > `on`; invalid value names file/option, key, and value and drops that layer -> valid higher layer wins, else `on`, never a lower layer). When `off`, emit nothing (no offer, no withheld/skipped note). When `on` and the diff has a runtime surface to drive (an `e2e-*` category, or product source that an app, CLI, or service in the repository runs; not tests, docs, or unrun library code): with `--unattended`, write `Withheld suggestion (unattended): /verify` and do not ask; otherwise offer it to the person at the end of the run, beside the report: If /verify is available in your session (gate basis: [reference/native-verify.md](reference/native-verify.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run it alongside this skill to drive the change end to end.

## Next

- `CONFIRMED`, or `NEEDS WORK` with `Evidence loop: 3/3 cap reached, last NEEDS WORK`: `/source-control:pull-request` (pass `--before <report.json>` to `/source-control:pull-request evidence` if handed in).
- Unmeasured improvement claim: `/verification:measure`.
- Gaps found (evidence loop count below 3 before this verdict): fix, then `/verification:confirm`.
- Unrefreshed feature or single-feature driving lesson: `/app-control:map refresh <feature> ["<lesson>"]`.
- All-feature driving lesson: `/app-control:map refresh <control skill path> "<lesson>"`.
- Non-driving lesson: `/corrections:codify "<lesson>"`.

## Related

- Mechanical build, test, and lint only: `/toolchain:check`.
