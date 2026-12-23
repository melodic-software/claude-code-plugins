# Quick Mode: Abbreviated Retrospective

Lightweight retrospective when the full 5-phase analysis isn't appropriate. Use when context is
limited (post-compaction, short session), or the user explicitly requests a quick pass.

## When to use

- Long or quality-degraded session, or compaction has occurred
- Short session (single task, <30 minutes)
- User says "quick retro" or "abbreviated retro"
- Post-merge when a full retro would exceed the remaining context budget

## Process

### 1. Skip metrics extraction

Do not run the parser. Use conversation context only.

### 2. Behavioral quick-check

Assess against the staged workflow as a checklist, not full dimensional analysis:

| Stage | Done? | Note |
|------|-------|------|
| 1. Interview | Yes/No/N/A | (one line) |
| 2. Explore | Yes/No/Partial/N/A | |
| 3. Research | Yes/No/Partial/N/A | |
| 4. PRD | Yes/No/N/A | |
| 5. Design | Yes/No/Early exit | |
| 6. Plan | Yes/No/Partial/N/A | |
| 7. Decompose | Yes/No/N/A | |
| 8. Implement | Yes/No/Partial | |
| 9. Test | Yes/No/Partial/N/A | |
| 10. Review | Yes/No/Partial | |
| 11. Verify | Yes/No/Partial | |
| 12. Retro | In progress | (this) |

### 3. Top findings (max 3)

A finding qualifies when it names one of: a wrong result produced (bad edit, wrong answer, broken
build), a regression against earlier session behavior, a verification step skipped or failed, or a
user correction the session then repeated. Omit style, phrasing, and one-off friction that
self-corrected. The concrete bar, not a judgment of importance, decides.

### 4. Recommendations (max 3)

Highest-priority only, same format as session mode Phase 3 but capped.

### 5. Quick score

> **Session score: X/10** (one sentence justification)

Append to the score history (SKILL.md "Paths", `<project-slug>.md`) using the session-
mode format.

### 6. Feedback regression spot-check

If auto-memory exists, read up to 10 recent `feedback_*.md` files (not all, for budget) and
flag any regression prominently.

## What this mode does not do

- No parser run (no Phase 1), no full 5-dimension analysis
- No skill/follow-up candidate generation (unless something jumps out)
- No separate interactive Phase 4 approval gate. Present recommendations in one message, ask which
  ones to apply, and execute approved items directly once the user answers. An unattended run lists
  them and applies nothing

It's fast: scan, flag, score, move on.
