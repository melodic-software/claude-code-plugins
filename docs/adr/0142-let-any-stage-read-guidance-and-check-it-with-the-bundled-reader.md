# Let any stage read guidance, and check it with the bundled reader

- Status: accepted
- Date: 2026-11-28
- Related: standards contract
  [Resolution ladder](../contracts/standards/README.md#resolution-ladder) ("Guidance layer (every
  rung)") and [Guidance layer](../contracts/standards/README.md#guidance-layer);
  [planning interview loop](../../plugins/planning/skills/interview/context/loop.md);
  [code-review](../../plugins/review/skills/code-review/SKILL.md);
  [check skill](../../plugins/engineering-guidance/skills/check/SKILL.md);
  [interview skill](../../plugins/planning/skills/interview/SKILL.md) (its survey step);
  ADRs 0139 to 0141

## Context

Guidance pays off only if the stages that make design choices read it without being asked. Each
consuming skill already resolves standards through the contract's resolution ladder. A headless
interview run showed that a read tied to a narrow trigger (before a bundled default shapes a
recommendation) can be skipped: the session recommended on retry design without opening the
matching guidance topic. Separately, `check` needs the same rules for which index rows load as the
reader that consumers use.

## Decision

1. **Any stage may read guidance,** through the contract's "Guidance layer (every rung)"
   paragraph, which each consuming skill points at instead of restating. Today that covers the
   planning interview, design and plan; review's code-review and quality-gate self review;
   improvement find; and discovery research.
2. **The interview reads it up front.** In its Step 1 survey, an engineering interview runs the
   reader's `index` and `guidance` commands, reads the matching rows and names each file read.
   The interview skill's always-loaded survey step names the reads, and the eval case
   `interview-survey-reads-guidance` checks that the `guidance` command runs.
3. **Plan and review keep it advisory.** A plan never turns a guidance position into a
   requirement. Review cites a position only as an advisory finding, never a blocker, and below any
   standard it conflicts with.
4. **`check` runs the bundled reader,** over a temporary copy of the guidance folder, and reports
   each line or row the reader drops as a `reader` finding in the reader's words. Its own rules run
   only over the rows the reader keeps. A `File` that names a directory is a `missing-file`
   finding, since `load` cannot open a folder.
5. **No counterweight links.** An earlier decision had loading a concept also load its
   counterweights by concept id. Topic files carry no ids or links, so `load` picks topics by
   meaning only, and a counterweight loads only when its own topic also matches.

## Alternatives considered

- **(a) Guidance only on an explicit `/engineering-guidance:load`.** Leaves the stages that most
  need it to remember to ask. Not chosen.
- **(b) Guidance in the review criteria as blocking rules.** Erases the line ADR 0140 draws
  between advice and standards. Not chosen.
- **(c) `check` carries its own copy of the reader's row rules.** Repeated verification rounds
  each found a new mismatch between the copy and the reader. Not chosen.

## Consequences

- `check` and the reader cannot disagree on which rows load, at the cost of one temporary copy per
  run; a `File` written relative to the repository root, rather than the guidance folder, reads as
  missing.
- A new consuming skill adds one pointer to the contract paragraph, not its own copy of the rules.
- Recheck when a stage is found skipping the read, as the interview did.
