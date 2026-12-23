# Workflow Philosophy & Depth Expectations

## Verification scales to what can break

**Scale verification to what the claim or change can break**, not to its line count and not to one
fixed level for every change. A one-line config change that can break a build or a deployment gets
the checks that would catch that break; a prose or comment edit that changes no behavior skips
separate verification, except under the `strict` verification level, which still runs it. The
exemption never covers skill, instruction or agent prose (`SKILL.md`, `context/`, `reference/`,
rules, `CLAUDE.md`, `AGENTS.md`): that prose is behavior, so an edit to it is verified like code.

- **Research stays mandatory for a claim the work depends on.** Look up a fact the work rests on
  and confirm it is current, whatever the size of the change
- **Analyzing existing research is not summarizing it.** Restating a document's conclusions skips
  the research stage. Analysis requires independent verification of the claims and a fit check
  against the current codebase

## Philosophy

More tokens and more time are acceptable, even encouraged, when they produce more accuracy and
prevent rework. Insufficient research is a leading source of rework. If context is healthy, invest
in depth; context pressure (approaching compaction) is the budget constraint, not the amount of
work.

## Task tracking

For non-trivial work (3+ stages), when this session has the task tools, create tasks at the start
and update status as you go (`SKILL.md` step 5 covers sessions without them). Tasks make
progress visible; for state that must survive `/clear`, use the durable checklist or a `/session-flow:handoff`
save-point. In-memory tasks do not persist.

## Current information

**Never operate on stale knowledge.** Exploration establishes what is; research establishes what
should be. Together they are the knowledge-gathering prerequisite for every non-trivial task.

- **Look up a fact the work depends on unless you can confirm it is current.** A quick doc fetch is
  near-free; acting on outdated information is expensive
- **Flag uncertainty explicitly.** If current information cannot be obtained, say so; never
  present training-data-era knowledge as current fact
- **File/directory placement is a technical claim.** When creating files for a specific tool,
  research that tool's official directory conventions before placing files
