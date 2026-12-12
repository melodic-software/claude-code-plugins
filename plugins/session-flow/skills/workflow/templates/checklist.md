# Workflow Checklist

Copy this checklist into the topic's memory-tier slice as `<memory_dir>/<slug>/workflow-checklist.md`
(default `.work/`; resolved per the workflow skill's "Consumer conventions"). Tick each box as the corresponding
stage produces its output. The ticked artifact is the durable proof-of-stage for `/clear` resume
and `/session-flow:retro` analysis.

## Stages

- [ ] 1. Interview: goal, constraints, acceptance criteria locked in the Brief (SKIP only when
  the task's row in `/session-flow:workflow`'s Task kinds table skips it)
- [ ] 2. Explore (conditional): the code each open question turns on read → findings noted
- [ ] 3. Research (conditional): the claims the work depends on verified against current
  authoritative sources
- [ ] 4. PRD (conditional): problem, users, success metrics written (SKIP unless the change is
  user-facing, business-driven, and needs alignment)
- [ ] 5. Design: design gate passed and the plan's design section written, or a one-line early
  exit recorded with its reason
- [ ] 6. Plan: plan written with phases + verification criteria, user-approved (stress-tested
  when blast radius is wide)
- [ ] 7. Decompose (conditional): tickets published with dependency edges and design excerpts
  (SKIP when the plan is one ticket)
- [ ] 8. Implement: plan executed, incremental validation, commits per green phase
- [ ] 9. Test: affected suite green; new behavior covered
- [ ] 10. Review: diff reviewed against repo conventions; blocking findings resolved
- [ ] 11. Verify: outcome matches intent, with evidence (measurements where improvement is claimed)
- [ ] 12. Retrospective (optional): `/session-flow:retro` run; learnings codified

## Ship: PR lifecycle (after stage 11)

- [ ] PR prep: pre-PR sequence complete (`context/pre-pr.md`)
- [ ] PR created
- [ ] CI green; review comments addressed
- [ ] Merged

## Skip criteria

A stage may be SKIPPED with explicit justification recorded next to its box. Typical skips: stage 1
as above; stages 2, 3, 4 and 7 when their triggers do not hold; stage 9 for
doc-only changes with no behavior delta. On the full path, never skip stages 5, 6, 10, or 11 for code changes; stage
5 on work with no design question is its recorded early exit, not a skip.

## How to use

1. At task start, copy this template into the work-artifact location.
2. As each stage produces its output, tick the box. The tick is the commitment that the stage ran
   AND produced its artifact.
3. At `/clear` or session end, the ticked state is durable, so the next session reads the file to
   resume.
4. `/session-flow:retro` analyzes ticks + skips for codification opportunities.
