---
description: "If bundled claude-api resolves in this session, prefer it for app prompts; this audits Claude Code instructions (CLAUDE.md, AGENTS.md, rules, skills, agents, hooks) report-only for stale/conflicting text. Use: 'audit instructions', 'too prescriptive', 'which instruction wins'. Not for missing text: /harness-config:audit-prompting-postures."
argument-hint: "[scope] [--promote-deterministic] [--repo <r>] [--target-model <v>] [--opinion] [--unattended]"
disallowed-tools: Edit, NotebookEdit
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Find instructions current models no longer need across CLAUDE.md, AGENTS.md, rules, and skill bodies
---

# Audit instructions

## Purpose

Report-only audit of locally-owned Claude Code instruction surfaces against **current** model capability (scar tissue, over-prescription, bare prohibitions, reasoning-echo directives, cross-surface conflicts). Catalog `I1–I43` (tiers, authority, applicability, `OPINION` policy): [reference/criteria.md](reference/criteria.md); pairwise conflict catalog (Phase B2): [reference/conflict-criteria.md](reference/conflict-criteria.md); deterministic pre-scan: `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/instruction-scan.sh`.

Relative `context/`, `reference/`, and `scripts/` paths live under `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/`. Open plugin files by exact `${CLAUDE_PLUGIN_ROOT}` path with one Read each (never `cat`/`sed`/`head`, never Glob/Grep on the plugin dir: sandboxes deny plugin-dir Globs and recursive greps pin Windows CPUs).

## Read-only contract

Report-only, no `--fix`; every diff is human-gated and a clean audit is valid. `disallowed-tools: Edit, NotebookEdit` narrows the accident surface but is **instruction-held, not mechanical**: `Write` stays for lane/Phase D reports under `runs/<state-key>/<run-id>/`, and `Bash` stays for pre-scans, `lane-runs.sh`, `run-state.sh`, and `persist-report.sh`; either can mutate read files, so never describe this as a guarantee. Treat the restriction as clearing on the operator's next message ([skills frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference)). `audit-prompting-postures` states the same contract.

## Scope boundary (route out)

- Missing posture guidance -> `harness-config:audit-prompting-postures` (additive lane; neither finds the other's defects).
- Structural skill lint -> `skill-quality:check`; token brevity -> `docs-hygiene:compress`; config mechanics -> `harness-config:audit`; grant portability -> `harness-config:audit-permission-grants`; empirical bare-baseline experiment -> `harness-config:unhobble`.
- **Memory-layer surfaces** (`CLAUDE.md`, natively read `AGENTS.md`, `CLAUDE.local.md`, `.claude/rules/`, user `rules/`): run only model-era checks `I6–I39` and `I43`. Never run or report `I1–I5` hygiene checks here; route to `harness-memory:audit` (if enabled), else emit a one-line pointer to official CLAUDE.md include/exclude guidance (in [reference/criteria.md](reference/criteria.md)). On **non-memory surfaces** (skills, agents, hooks, output styles), the catalog applies bounded by each row's own surface declaration (`I13`, `I14`, `I29`, `I31–I34`, `I40–I43` never widen; `I15` runs pairwise in Phase B2).
- **`I15` conflict routing:** pairs where both halves sit in `harness-memory:audit` C6's `discover-instruction-surfaces` population (root project or user `CLAUDE.md`, `CLAUDE.local.md`, natively read `AGENTS.md`/`.claude/AGENTS.md`, rules, including user-vs-project pairs) route to `harness-memory:audit` C6; nested `CLAUDE.md`/`CLAUDE.local.md`, auto-memory, or any other instruction file stays here ([reference/conflict-criteria.md](reference/conflict-criteria.md)).
- **Upstream-owned surfaces** (installed plugin cache, managed materializations declared in a repo sync manifest): excluded from editable set; emit routing recommendations to the owning repo's tracker, never in-place diffs.

## Bundled `claude-api` and `doctor` boundaries

- **`claude-api` (`prompt-audit`):** vendor audit including application-code prompts ([reference/bundled-claude-api.md](reference/bundled-claude-api.md)). When it resolves, prefer `/claude-api prompt-audit` for app prompts/model migrations and `/doctor prompt-audit` for Claude Code config; use this skill for standing catalog audits, conflicts, and stale harness claims. Never ask `prompt-audit` to apply diffs; never assume availability.

## Boundary, the bundled `doctor` skill

- **`doctor` (`prompt-audit`):** operator-run vendor audit ([reference/native-doctor.md](reference/native-doctor.md)); never chain into `/doctor` or ask it to apply proposals.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The `native_suggestions` key of `<home>/harness-config.local.yaml`.
2. The same key of `<home>/harness-config.yaml`.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

`<home>` comes from `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"`; exit 1 or 4 -> `docs/conventions`; any other exit e.g. 5 -> read neither file. If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. **When the result is `off`, skip the offer below and write nothing in its place, not even a note that it was skipped or why.**

**Routing.** At the end of the run, offer it to the person:
If /doctor is available in your session (gate basis: the settings that can hide it, and our rule to offer it only when the bundled `claude-api` skill also resolves; records in [reference/native-doctor.md](reference/native-doctor.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), you can run `/doctor prompt-audit` alongside this skill. An unattended run omits the offer, writes `Withheld suggestion (unattended): /doctor` in the output, and does not ask.

**Availability is never assumed.** Offer it only when `doctor` and the bundled `claude-api` skill both resolve in this session, else report the offer as skipped; never state that either is present.

## Arguments

`[scope] [--promote-deterministic] [--json] [--repo <repo> ...] [--target-model <version>] [--opinion] [--no-stopping-condition] [--persist-findings] [--unattended] [--resume]`

- **`--promote-deterministic`:** read-only deterministic-promotion mode ([reference/deterministic-promotion.md](reference/deterministic-promotion.md)). Runs Stage 1 inventory (`python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/instruction-inventory.py" --repo "<target-root>" --promote --json --unattended`, resolving existing checks via `${CLAUDE_PLUGIN_ROOT}/reference/ecosystem-resolution.md`), applies the strict zero-judgment gate (keeping judgment-bearing rules in prose), ranks target mechanisms per the enforcement-ladder and check-placement contracts (linter/formatter/static analysis -> git hook + CI -> CI only -> harness hook last resort), names exact `prose_lines_to_delete`, and with `--json --unattended` emits a `candidate-handoff/v1` envelope (`dimension: "deterministic-promotion"`, `human_gated: true`). Never edits instruction files, linter configs, or hooks.

- **`scope`** (`claude-md|rules|skills|agents|hooks|output-styles|conflicts|all`, default `all`): narrows which surfaces **produce** findings, never which are read (Phase A always inventories all for pairwise `I15`; findings still name both sides). `conflicts` runs Phase A + Phase B2 only.
- **`--target-model <version>`:** model-scoped rows fire only on exact equality with the normalized token (`opus-5-5`, `sonnet-5`, `fable-5-2`); non-matching rows report `skipped-for-target`.
  - **Resolution ladder:** (1) explicit `--target-model` wins; (2) session effective model (including `--model` override) normalized against live model-config docs; (3) fail loud on ambiguity.
  - **Fail loud on ambiguity:** unversioned family aliases (`opus`, `opus[1m]`), absent out-of-session setting, or unknown gateway IDs abort non-interactively (never prompt mid-run or silently guess newest version) naming `--target-model <version>`. For documented family aliases, suggest the version it currently resolves to per live docs for user confirmation without proceeding (`"opus currently resolves to <version>; re-run with --target-model <version> to confirm"`). Report resolved target and method on the tier-transparency line.
- **`--opinion`:** enables `OPINION`-tier finding rows (read dynamically from catalog, never restated here; off by default; capped at `info`, never applied).
- **`--no-stopping-condition`:** disables the default-on `OPINION`-tier stopping condition that withholds I6/I8 proposals (makes trimming more aggressive).
- **`--persist-findings`:** writes body-scoped `I28`, `I29`, `I30–I33` proposals as `type: review-findings` for `review:fanout` `fix` ([context/persist-findings.md](context/persist-findings.md)); off by default; report path + emitted/declined counts and state nothing was applied.
- **`--unattended`:** caller-declared only (never inferred); turns Phase B's ~20-dispatch confirmation into a Phase D cost-line disclosure.
- **`--resume`:** continues latest run under project state key, re-running only incomplete or input-changed lanes.
- **`--repo <repo>`** (`--repos-from`, `--owner`, `--fleet`, `--skip`): one pass per repo; read `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/context/multi-repository.md` first.

## Phase A: Inventory

Read `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/context/phase-a-inventory.md` before starting: it owns surface discovery order, per-surface record fields, and exclusions.

## Phase B: Per-surface lanes

Dispatch one **fresh read-only subagent per lane** with a **sliced catalog** built from [reference/criteria.md](reference/criteria.md) via:

```shell
python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/slice-catalog.py" \
  --catalog "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/reference/criteria.md" \
  --surface <lane-file>... [--target-model <version>] [--opinion]
```

Slicing ensures each lane's brief contains zero catalog rows its surface classes or resolved target model cannot fire (excluding `I1–I5`, `I13`, `I14`, `I29`, `I31–I34`, `I40–I42` from memory-only lanes, `I43` from non-memory lanes, `I15` from per-surface lanes, and `OPINION` rows unless `--opinion` is set). Records with unresolved residency still run and emit `RESIDENCY-UNRESOLVED` with the named condition rather than actionable proposals.

Seed lanes once via a **central pre-scan** (extended Bash timeout/background on large trees; lanes never re-scan; pass each lane only its own `file:` rows):

```shell
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/instruction-scan.sh" <file>...
```

Emits `file:line:check-id` candidates for `I6`, `I8` (`I8-a`, `I8-b`, `I8-c` minus tag-naming, `I8-f`, `I8-g`; base `I8`, `I8-d`, `I8-e`, `I8-h` are lane-only), `I10`, `I23`, `I25`, `I27`, `I28` (`I28-a` case-sensitive, `I28-b`; `I28-c` lane-only), `I38`, `I40` (`agents/*.md` only). Concatenate `python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/restatement-scan.py" <file>...` output with `instruction-scan.sh` (`--count` for row count) for `I29-a`/`I29-b`. All pre-scan rows are advisory; lanes refine against catalog fences and target model. `I33`, `I39`, `I41`, `I42`, `I43` are lane-only.

### Lane sizing, run files, and resume

- **Token budget (no lane cap or line constant):** `0.25` of the **lane model's** own context window ([subagents: what loads at startup](https://code.claude.com/docs/en/sub-agents#what-loads-at-startup)), at **2.7 bytes/token** ([glossary: tokens](https://platform.claude.com/docs/en/about-claude/glossary#tokens); As of: 2026-11-03). If the lane model has no documented window, pass `--window-tokens 200000` ([extended context](https://code.claude.com/docs/en/model-config#extended-context); As of: 2026-09-29). Derive line counts per run from measured bytes/line. Recheck when the glossary's bytes-per-token figure or the documented default context window changes.
- **Deterministic partition:** feed `<group>\t<unit>\t<path>` (plugin/memory layer, skill/file, path) to:

```shell
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/lane-runs.sh" partition \
  --window-tokens <lane model window> --fraction 0.25 --bytes-per-token 2.7 <rows
```

Plugins stay atomic unless over budget (split by skill; print `split=<plugin>:<n>` and `over_budget=` on Phase D cost line). Cap concurrency at 3–5 lanes. Confirm before >~20 total dispatches (lanes + Phase C verifiers; `--unattended` proceeds and discloses counts).

- **Run directory & lease:** `${CLAUDE_PLUGIN_DATA}/audit-instructions/runs/<state-key>/<run-id>/` (UTC `YYYYMMDDTHHMMSSZ`), lane reports in `lanes/<lane-id>.md` written via Write tool (never shell redirect/inline Python, which skips Write content guards). Lease via `${CLAUDE_PLUGIN_ROOT}/skills/audit-pass/scripts/run-state.sh --plugin-data ${CLAUDE_PLUGIN_DATA}/audit-instructions` (`paths`, `lease acquire`, `lease heartbeat` per lane, `lease release`; read-only so lease only, no lock).
- **Lane inputs:** after `lease acquire`, pipe partition to `lane-runs.sh inputs --run-dir <run-dir> --bytes-per-token 2.7` with `--catalog` per Purpose catalog; writes only `lane-inputs.tsv`.
- **Input digest & completion marker:** `lane-runs.sh digest` hashes ordered files, partition digest, and required `--param` keys: `catalog_version`, `conflict_criteria_version`, `prompt_digest`, `harness_version` (`claude --version`), `target_model`, `scope`, `opinion`, `no_stopping_condition`. Each lane must end its report with the exact line from `lane-runs.sh marker --lane <id> --digest <digest>` (else incomplete).
- **Resume (`--resume`):** `lane-runs.sh latest --runs-dir <plugin-data>/audit-instructions/runs/<state-key>` -> `lane-runs.sh attach --run-dir <run-dir>`. Exit 4 = live lease: stop, report `heartbeat_at` and `stale_after_s`, never attach. Else adopt via `lease acquire --epoch <next_epoch>`, recompute digests, feed `<lane-id>\t<digest>` to `lane-runs.sh plan --run-dir <run-dir>`, dispatch only `rerun` lanes, and read `reuse` lanes from disk.

## Phase B2: Cross-surface conflict pass

Judges **pairs** of surfaces claiming authority over one behavior per [reference/conflict-criteria.md](reference/conflict-criteria.md). Reads full `all` inventory regardless of scope; reports pairs with >=1 in-scope anchor. Seed with:

```shell
bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/conflict-scan.sh" <file>...
```

Emits `fileA:lineA|fileB:lineB|entity|flags` (`--count` for row count; always exit 0; refine against must-not-flag set). **Priority ordering, not the work list:** the scanner only matches tool-shaped entities and misses plain directives ("Always run tests" vs "Never run tests"), so read surfaces after scanning; a pass reporting only scanner rows has not run B2. Detect disagreement without adjudicating unless the criteria precedence table cites an official order (else `unresolved`).

## Phase C: Verify pass

Resolve verification level via `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin harness-config --skill audit-instructions` and copy its line into the report header ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)). Under `light`/`off`, dispatch no verifier and never re-judge inline: follow [context/no-dispatch.md](context/no-dispatch.md) with mode `skipped` and reason `verification: skipped (<level>)`.

Under `standard`/`strict`, dispatch **fresh-context, non-fork** subagents ([How forks differ](https://code.claude.com/docs/en/sub-agents#how-forks-differ-from-other-subagents); prefer a configured cross-vendor advisor on high-stakes removals, else fresh same-vendor verifier per `docs/plugin-philosophy.md` "Fresh-eyes checkpoints") prompted to refute: *"would removing this instruction cause Claude to make mistakes? Argue that it is still load-bearing."* Give each verifier only the catalog rows its lane's findings cite (`slice-catalog.py --catalog ... --checks <I6,I10,...>`). Stamp every `lanes/<id>.verify.md` with the exact final line from `lane-runs.sh verify-marker --lane <id> --report <run-dir>/lanes/<id>.md` so Phase D detects any verify file older than or mismatched against its lane report. Batch 1 verifier per lane with proposals (under the ~20-dispatch gate), 1 separate B2 conflict verifier, and **1 class-batched verifier for all `I33` findings** across lanes (excluding `I33` from per-lane batches; a lane with only `I33` gets no per-lane verifier). Defended proposals demote to `info` or drop.

- **Out-of-catalog defects:** reproduce cited evidence and check whether the claim is false today; drop if unreproducible.
- **Conflict pairs:** removal refutation defends both sides untested; refute instead on 3 gates: *same observable or merely shared keyword? does resident text already arbitrate? does a prompt fire both?* Drop if any gate fails, naming the reason.
- **When dispatch is unavailable** (Agent blocked, depth limit, or `light`/`off`): read [context/no-dispatch.md](context/no-dispatch.md) before Phase B.

## Phase D: Report

Read prior `${CLAUDE_PLUGIN_DATA}/audit-instructions/<state-key>/last-audit.md` via Read tool (`<state-key>` from `bash "${CLAUDE_PLUGIN_ROOT}/lib/state-key.sh"`; missing = no-prior; reasons in `${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/context/report-keying.md`).

1. **Verify-staleness gate:** under `standard`/`strict`, run `bash "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/lane-runs.sh" verify-check --run-dir <run-dir>` before assembling. Any lane reported `reverify` (`missing`, `incomplete`, `digest-mismatch`, or `stale-mtime`) must be re-verified (or refused) before Phase D continues.
2. **Per-lane extractor, scripted counts, and critic:** instead of feeding all lane reports into one synthesizer (which silently drops rows on large sweeps), run one extractor per lane returning JSONL rows with Phase C verdicts applied (`keep`, `demote`, `drop`), compute authoritative counts and check for dropped rows via:

   ```bash
   python3 "${CLAUDE_PLUGIN_ROOT}/skills/audit-instructions/scripts/reconcile-report.py" \
     --extracted <run-dir>/lanes/*.extracted.jsonl --report <run-dir>/report.md --json
   ```

   Exit 1 names any dropped or extra `Finding ID`; resolve every mismatch and have a critic verify the assembled table against the scripted counts.
3. **Subagent-safe report persistence:** when assembly runs in a subagent, the subagent **never** calls `Write` on `report.md` (subagents return findings as text instead of writing report files). The assembler returns the report body as text in its final response, and the main session persists it atomically via stdin:

   ```bash
   bash "${CLAUDE_PLUGIN_ROOT}/lib/persist-report.sh" --plugin-data "${CLAUDE_PLUGIN_DATA}" --component audit-instructions --report -
   ```

   (Or, when running directly in the main session, write `<run-dir>/report.md` and pass `--report <run-dir>/report.md`.)

**Never run `ls`, `touch`, `mkdir`, or Glob against `${CLAUDE_PLUGIN_DATA}`:** `lease acquire` and `persist-report.sh` own those paths.

Then summarize in chat. **When native suggestions are off, neither the report nor the chat reply mentions `/doctor`: no offer, withheld line, status line, or reason for leaving it out.**

- **Cost line (header):** checks run per surface (+ catalog bump additions), `skipped-for-target` rows, estimated per-surface token delta vs prior version, `I6 raw=<n> surviving=<n>` from `instruction-scan.sh --i6-counts`, planned/actual dispatches (lanes, Phase C, B2, B2 verifier) + ~20-dispatch confirmation vs `--unattended` disclosure, lane budget (tokens + derived lines), `split=` / `over_budget=` plugins, `--resume` reuse/rerun counts, and zero-new-interactive-gates confirmation (target-model fail-loud is an invocation-time validation abort, not an interactive gate).
- **Findings table:** `(check, claim, sites)` identity and `finding_id/v1` from `scripts/finding-ids.sh` ([reference/finding-identity.md](reference/finding-identity.md); refused = `unidentified: <reason>`):

| # | Finding ID | Check | Surface:Line | Severity | Tier | Authority | Finding | Proposed change |
|---|------------|-------|--------------|----------|------|-----------|---------|-----------------|

Tier is `mechanical` or `behavioral`. Each actionable finding includes a fenced diff (`I15`/`I39` name both sites as one finding). Subsections: **Cross-surface conflicts** (B2), **Out-of-catalog** (`out-of-catalog` with evidence/route, never sent to `emit-findings.sh`), and **I33 by plugin** (collapsed `<details><summary><plugin>: <n> spokes</summary>` per plugin preserving columns/diffs).

- **Closed `Proposed change` set:** (1) proposed removal/rewrite with fenced diff; (2) `no change proposed` (exempt from diff contract, e.g. `I15` managed policy or upstream-routed findings; add 1-line owner statement); (3) `RESIDENCY-UNRESOLVED: <Phase A condition>` (no diff, not a proposal, **skips Phase C** and `(unverified)` marker).
- **Three required `OPINION` sections:** shadowed-definition `info` section (skills/subagents, excluding MCP servers), **Withheld** subsection (I6/I8 proposals suppressed by stopping condition + ground), and 1-line `OPINION` discovery note (available, not run, enabling flag `--opinion`).
- **Closing subsections:** **Routing** (excluded upstream/memory surfaces + [AGENTS.md content-home advisory](reference/criteria.md#agentsmd-content-home-advisory)), **Recommended follow-through** (editorial/enforced cuts apply from report; other consequential cuts require a closed `/harness-config:unhobble watch` with qualifying sessions met and zero attributed rows), and **Sources** (code.claude.com memory + `.claude` docs + official prompting pages).

## Next

- An editorial or enforced cut is applied from the report; another consequential cut cites a closed watch: `/harness-config:unhobble watch`.
- A finding lands on the memory layer: `/harness-memory:audit`.
- Project instructions still live in `CLAUDE.md`: `/instruction-placement:migrate plan`.
- Posture guidance is absent rather than wrong: `/harness-config:audit-prompting-postures`.
- A rule a check could enforce moves to a mechanism: `/corrections:codify rules <file>`.

## Gotchas

- **Examples are not scaffolding:** never flag output-format examples or problem-method-answer worked examples; flag only an example that pins one approach where several are valid ([use examples effectively](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices#use-examples-effectively)).
- **Bare prohibitions get their reason:** add why; for output-format prohibitions, also say what to do instead.
- **Behavioral findings are proposals, not confident cuts** (see Deletion tiers in [criteria.md](reference/criteria.md)).
- **Windows:** run bash pre-scans through Git Bash. **Conflict pairs need two files:** single-surface `conflict-scan.sh` always reports clean.

## What this skill does not do

- Never edits files or files issues; never owns brevity, structural lint, memory-layer `I1–I5`, or `harness-memory:audit` C6 `I15` pairs.
