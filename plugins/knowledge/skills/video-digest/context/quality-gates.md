# Video digest watch: quality gates

Binary criteria for `/knowledge:video-digest watch`. A phase is not done when it *feels* done. It is done when artifact-grounded checks pass. Same discipline as an external-research outcome gate and a workflow checklist tick.

**SSOT for numeric floors:** `outcomeFloors()` in `<skill-dir>/extraction/evals/check-watch-outcomes.js` (do not duplicate numbers elsewhere without syncing).

## Tick discipline

1. Initialize `watch-checklist.md` at skill session start (`init-watch-checklist.js`).
2. Tick `[ ]` → `[x]` only after **verification evidence**: cite command exit code, artifact path, or verify row on an indented line under the ticked row or in Resume notes (both survive `--force`), or in an adjacent log line. The ticks `init-watch-checklist.js` writes itself (rows 1.1 and 1.3-1.6 when `watch.json` and `selection.json` prove them, Phase 0b as n/a without `source/companion-sources.md`) are allowed: each carries a generated evidence line.
3. **Blocking verify scripts** must exit 0 before ticking the matching phase-complete box. `watch.json` `status: complete` is written only by `watch-state.js close` (see "Complete slice").
4. A blocking criterion that is nearly met is not met: re-run the named phase. The two synthesis-count floors (`synthesis-count-floor`, `synthesis-per-hour`) are warn-only, so never promote a weak frame to reach them.
5. **Synthesis contract:** `context/synthesis-contract.md`: transcript-gap bar, vision-gated names, staged deck-first; overrides count-chasing.

## Content class → outcome floors

Detected from `key-frames/vision-plan.md` (backtick class tag). Floors apply to synthesis promotions in `key-frames/frames/` only.

| Class | Duration signal | Min synthesis frames | Min / hour | Min / session | Min sheet triage | Densification (frame or gap) | Densification (frame only) |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `conference-multi-session` | any, or ≥4h | `max(sessions × 4, ceil(hours × 5))` | 5.0 | 3 | 75% | 35% | 25% |
| (default long) | ≥4h without class | same as conference | 5.0 | 3 | 75% | 35% | 25% |
| (default medium) | ≥1h, &lt;4h | `max(8, ceil(hours × 3))` | 3.0 | 2 | 50% | 20% | 15% |
| (default short) | &lt;1h | 2 | 1.0 | 1 | 25% | 10% | 5% |

**Densification coverage:** each window in `key-frames/selection.json` `densificationWindows` must have ≥1 promoted frame timestamp inside the window **or** a gap row in `key-frames/visual-gaps.md` for that region.

**Session coverage:** each session in `research/claim-inventory.md` must have ≥1 promoted synthesis frame whose timestamp falls inside the session boundary (or gap logged, but prefer a frame).

**Ranged slice** (`watch.json` `timeRange`, set by `--from`/`--to`): the floors grade the range. `hours` is the ranged media's probed length (the range plus any keyframe lead-in before `--from`), and `sessions` counts only the sessions whose boundary overlaps the range; `Min / session` and session coverage check only those. A session that only touches a range bound is outside it. When no session overlaps the range, both session gates fail.

## Phase gates (ordered)

This table lists the **blocking artifacts per phase** (which must exist before the phase is done). The artifact's **lane, staged verdict, KIND, and producer** are owned by the "Output contract" table in `output-contract.md`, the single authoritative enumeration; do not restate staging here.

| Phase | Blocking artifacts | Verify script |
| --- | --- | --- |
| 0 Prerequisites | deps installed | Pre-computed context in SKILL.md, no MISSING |
| 0b Companion (when `source/companion-sources.md` exists) | `source/companion-digest/README.md`, `source/companion-digest/<section-slug>.md` per brief | Every section row digested; `mark-phase companion` once Phase 1 has written `watch.json`; SSOT: `companion-primary-sources.md` |
| 1 CLI bootstrap | `source/transcript.txt`, `run-state/watch.json`, `key-frames/selection.json`, tempSession paths exist | `run-watch.js` exit 0; spot-read transcript; `highVolume` equals `isHighVolume` (`extraction/watching/frame-budget.js`) |
| 2 Vision plan | `key-frames/vision-plan.md` | Content class + segments + triage scope; inspection sample of 3–5 sheets recorded |
| 3 Claim landscape | `research/claim-inventory.md`, draft `research/research-agenda.md` | Per session, every distinct claim that could change a decision for the synthesis target, or a plain statement that it has none |
| 3b Deck harvest A | `source/deck-inventory.md`, `source/decks/` | Metadata deck URLs fetched before full vision fan-out when candidates exist |
| 4 Vision pass 1 | `key-frames/frame-triage-log.md` | One `## sheet_NNN` per contact sheet with per-cell verdicts |
| 5 Vision pass 2 | `key-frames/visual-frames.md` | Every `keep-detail` frame read at native res; text-dense escalated to 1920×1080 |
| 6 Vision pass 3 + promote | `key-frames/frames/*.png`, manifest | Vision-gated semantic filename + gap note before copy; deck pass B after on-screen URLs |
| 7 Research | `RESEARCH.md`, `research/findings/` | `check-research-complete.js` exit 0 |
| 8 Synthesis | `recommendations/*` hub + menu + takeaways + questions + interview, README | Templates per skill `templates/recommendations/` |
| 9 Outcome | `verification/<ISO-basic>Z-watch-outcomes.md` | `check-watch-outcomes.js --write-report` exit 0 |

`mark-phase` (`watch-state.js mark-phase <slice-dir> <phase>`) in `watch.json` is allowed **only** after the row's artifacts and verify scripts for that wave succeed.

## Outcome verification (host verify script)

`node "<skill-dir>/extraction/run.mjs" --data-dir "<plugin-data>" evals/check-watch-outcomes.js "<slice-dir>" --write-report`

| ID | Binary criterion | FAIL → |
| --- | --- | --- |
| `vision-plan` | `key-frames/vision-plan.md` exists (&gt;100 chars) | Phase 2: write plan before fan-out |
| `claim-inventory` | `research/claim-inventory.md` exists | Phase 3: landscape before research |
| `synthesis-count-floor` | synthesis PNG count ≥ class floor | **warn**: do not promote junk; see `synthesis-contract.md` |
| `synthesis-per-hour` | count / hours ≥ floor | **warn** |
| `sheet-triage-coverage` | triage log sheets / contact sheets ≥ ratio | Phase 4: triage every sheet |
| `triage-json-present` | `key-frames/triage/manifest.json` validates | Phase 4: merge batch JSON; no markdown-only triage |
| `triage-cell-completeness` | cells per sheet match `sheet-frame-index.json` | Phase 4: re-triage the incomplete sheets |
| `triage-agentic-required` | every sheet has agentic `model` (not `selection-signals` / `heuristic` / `prng`) | Phase 4: vision verdict per sheet |
| `triage-batch-files-present` | `key-frames/triage/batches/sheet_NNN.json` exists for every manifest sheet | Phase 4: write batch JSON before merge |
| `heuristic-triage-forbidden` | markdown triage requires JSON manifest | Phase 4: do not PRNG/heuristic-fill triage log |
| `densification-alignment` | windows with frame or gap ≥ ratio | Phase 6: pass 3 alignment |
| `session-visual-coverage` | every claim-inventory session has in-window promotion **or** a talking-head-only gap row (below); zero parsed sessions fails | Phase 6: per-session frame; Phase 2 session format in `watch-pipeline.md` |
| `promotion-decisions-present` | `key-frames/promotion-decisions.json` when synthesis PNG images exist | Phase 6: vision pass before copy |
| `synthesis-filename-policy` | no pipeline tokens (`dens-*`, `code-code-*`, `-mNNN`, etc.) | Phase 6: rename from on-screen content; content-class rejects stay agent vision |
| `research-complete` | research gate below passes; skipped when `watch.json` records `skipResearch` | Phase 7: resolve the agenda and write findings |
| `actionable-artifacts` | `recommendations/` hub + four docs | Phase 8: copy `templates/recommendations/` |
| `watch-checklist-complete` | blocking ticks once synthesis is marked or `status: complete` | Phase 9: tick 8.x + 9.1–9.4 with evidence |
| `promotion-traceability` | every synthesis PNG has promote decision + `promotion-map.json` | Phase 6: run `vision-gated-promote.js` |
| `manifest-audit-parity` | manifest rows match PNG count (and audit rows, when an older slice has an audit) | Phase 6: re-render the manifest |
| `quality-audit-failures` | no `pass: false` in an existing `key-frame-quality-audit.json` | Phase 6: delete failures |
| `quality-audit` | manifest exists; an existing audit is valid and rendered | Phase 6: render the manifest |
| `vision-metrics-honesty` (warn) | `watch.json` vision metrics ≈ triage log | Fix metrics drift; never report a triaged count the log does not carry |

### Structural vs vision fidelity

Host verify scripts prove **traceability and shape** (JSON valid, batch files on disk, semantic filename policy, promotion-map parity). They do **not** prove subagents opened contact sheets or that filenames match on-screen content.

**Vision fidelity spot-check (required before reporting the slice as vision-complete):** The context that produced the slice does not check its own vision claims. First run the plugin's `lib/read-verification.sh --plugin knowledge --skill video-digest` (the full command is in SKILL.md, Phase 9) and copy its line into the checklist's Resume notes ([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)).

- At standard or strict, dispatch a fresh-context subagent with the slice path and nothing from
  this session's reasoning. It spot-checks ≥10 synthesis PNG images (name ↔ content) and ≥3
  contact sheets (verdicts ↔ JPG) and returns its notes. Record them in the watch checklist or
  the slice README.
- Under `light`, and `off`, which acts as `light` here, dispatch no subagent and never run the spot-check yourself in its place. Tick 9.4 with `verification: skipped (<level>)`, and report the slice as structural complete only, never vision-complete.

Verify script exit 0 without the spot-check = structural complete only.

## Talking-head-only and single-visual session gaps

A session that shows only a webcam has no frame worth promoting. Log it in `key-frames/visual-gaps.md` as a table row whose first cell is `talking-head-only` and whose second cell holds the session name exactly as `research/claim-inventory.md` heads it (case-insensitive): `| talking-head-only | Closing | webcam only |`. `expand-visual-gaps.js` rewrites the whole file and keeps no existing rows, so add the row only after the last run of that script (Phase 6 pass 3), and re-check it whenever the script reruns. That row satisfies `session-visual-coverage` and `session-synthesis-depth` for that session. A session with neither a promoted frame nor such a row still fails both. The row never licenses promoting a talking-head-only frame (`synthesis-contract.md`).

A session that genuinely displays only one unique visual (for example, a podcast chapter showing a single architecture diagram) can declare `| single-visual-session | <session name> | <note> |` in `key-frames/visual-gaps.md`. Once that session has at least one promoted synthesis frame, the row satisfies `session-synthesis-depth` without forcing duplicate promotions. A `single-visual-session` row with zero promoted frames still fails both `session-visual-coverage` and `session-synthesis-depth`, keeping talking-head rejection intact.

## Research gate (host verify script)

`node "<skill-dir>/extraction/run.mjs" --data-dir "<plugin-data>" evals/check-research-complete.js "<slice-dir>"`

| Criterion | FAIL → |
| --- | --- |
| `RESEARCH.md` exists, ≥200 chars | Run research fan-out |
| `claim-inventory.md` exists | Phase 3 |
| No `pending` rows in `research-agenda.md` | Complete or defer each cluster |
| `research/findings/*.md` count ≥ `done` agenda rows | Write per-cluster findings |
| At least one `done` or `deferred` row | Draft agenda from inventory |

Apply your external-research capability's outcome gate per cluster before marking agenda row `done`.

## Synthesis promotion bar

SSOT: `context/synthesis-contract.md`. JSON checklist: `watching/frame-triage-checklist.json` `synthesisPromotionBar`.

**Reject (delete or skip, never promote):**

- talking-head-only, empty-or-transition, title-slide-only-without-data
- unreadable-text, mislabeled-capture, duplicate-of-promoted-frame
- static slide covered by fetched deck (`deck-inventory.md`)
- transcript/research already carries the claim
- automated filenames (`at-*`, `scene_*`, collision suffixes)

**Prefer:**

- code-or-diagram, metrics-or-diagram-readable, demo-ui-with-claim, on-screen URL not in harvest

**Pre-promotion:** Vision pass assigns semantic filename + gap note; read the actual PNG, since the cell index can mislabel.

**After promotion:** no second read. **Delete** a frame you find wrong later rather than moving it elsewhere under `key-frames/frames/`.

## Vision triage verdicts

Per cell in contact sheet (`frame-triage-checklist.json` `verdicts`):

`keep-detail` | `promote-key-frame` | `duplicate` | `blur` | `talking-head-only` | `skip`

**JSON SSOT:** require the full JSON pipeline (`key-frames/triage/batches/sheet_NNN.json` → `key-frames/triage/manifest.json` → `key-frames/frame-triage-log.md` via `render-triage-log.js`) rather than treating markdown-only triage as complete.

**Promotion SSOT:** `key-frames/promotion-decisions.json` → `vision-gated-promote.js` → `promotion-map.json`. **Triage SSOT:** `key-frames/triage/batches/sheet_NNN.json` → `merge-triage-json.js` → `render-triage-log.js`. No signal-derived or bulk-promote shortcuts. Verify scripts enforce agentic triage and vision-gated promotion.

## High-volume coverage

When `watch.json` / `selection.json` sets `highVolume: true`:

- Pass 1: **a vision verdict for every contact sheet** (no band-sampling shortcut)
- Retain all extracted frames in the temp session until triage completes
- Sheet triage ratio floor is 75% for long conferences. Partial triage fails the verify script

## Synthesis artifacts (phase 8)

| Artifact | Required |
| --- | --- |
| `recommendations/README.md` | Yes, hub linking menu, takeaways, questions, interview |
| `recommendations/menu.md` | Yes, P0–P2 repo applicability menu |
| `recommendations/takeaways.md` | Yes |
| `recommendations/questions.md` | Yes |
| `recommendations/interview.md` | Yes |
| `README.md` updated | Yes, per `templates/readme-journey.md` |
| Auto-implement | **No**: `/planning:interview` → `/planning:plan` → `/implementation:implement` |

## Complete slice

`status: complete` in `watch.json` and in the slice `README.md` frontmatter is written **only**
by `watch-state.js close <slice-dir>` (`mark-phase <slice-dir> synthesis` delegates to it), and
run it only when:

1. All phase-complete boxes ticked in `watch-checklist.md` (or honest deferral noted)
2. `check-research-complete.js` exit 0, unless the watch ran with `--skip-research`
3. `check-watch-outcomes.js --write-report` exit 0
4. `verification/<ISO-basic>Z-watch-outcomes.md` shows PASS

`close` marks synthesis, re-runs `check-watch-outcomes.js --write-report` with the blocking
checklist and the `research-complete` check enforced, and writes `complete` only when it passes;
on a fail it exits 1 and leaves status unchanged.
