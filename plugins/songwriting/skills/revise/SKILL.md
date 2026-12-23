---
description: "Review and revise a lyric draft with Pat Pattison's methods: report-only actions (full-draft diagnosis, demo review, pre-lock audit checklist) and mutating actions (six-axis variations, critique rewrite). Use when: 'review my draft', 'audit this line before I lock it', 'give me 5 versions of line 3'. Not for blank starts: /songwriting:workflow."
argument-hint: "[diagnose|demo|audit|variations|rewrite] [args]"
user-invocable: true
disable-model-invocation: false
---

# Revise

**Arguments.** `[diagnose|demo|audit|variations|rewrite] [args]`. e.g., /songwriting:revise,
/songwriting:revise audit "...", /songwriting:revise variations "...". Full actions in body.

## Mandatory pre-flight. Response Filter

Before emitting a critique, diagnosis, audit verdict, variation set, or rewrite, run **§3 Critique
filter** and **§8 Pre-lock filter** of
[response-filter](../../context/pat-pattison/research/response-filter.md) (add **§2
Line-writing** when producing rewritten lines). Name each box's pass / fail / skip-with-reason
(aloud or in reasoning); correct before emission. Skips are valid; silent skips are not.
List-and-leave critique is the default this filter catches.

`variations` and `rewrite` emit lines. §2's **Reference:** line is a load list, not a
bibliography: §2 has not run until the files it names were read this session, at minimum
[meter](../../context/pat-pattison/research/meter.md) and
[phrasing](../../context/pat-pattison/research/phrasing.md) before the first candidate, plus
[metaphor](../../context/pat-pattison/research/metaphor.md) when the fix calls for an image or a
figure, per [response-filter](../../context/pat-pattison/research/response-filter.md) "§2
Line-writing filter". The Action Router's `Load` column is a routing hint; this is a precondition
of emission. A candidate table written before those files were opened ran on model priors, the
failure §2 exists to catch, and naming the §2 boxes does not undo it. Then cycle §2's boxes inside
[line-edit-rubric](../../context/pat-pattison/research/line-edit-rubric.md), the full cycle per
candidate before it is shown. Auditing a line the writer already has is the other direction: that
stays [audit-checklist](../../context/pat-pattison/research/audit-checklist.md) (pre-lock). Line
emission is `/songwriting:co-write`'s, and its input gate travels with the lines: same gate,
checked here. *(Plugin-authored, not Pat Pattison's.)*

The `diagnose`, `demo` and `audit` actions report and change nothing: they name problems and
stop. Only `variations` and `rewrite` produce changed lines. Reporting only never skips the
countable passes: `audit` still runs them as commands on the lines it audits (syllables via
`datamuse.sh syllables <word>`, or a labeled hand count when it exits 3 or 4; repeats from a
word-frequency count), per Handlers.

Method content is Pat Pattison's, under the plugin-root `../../context/pat-pattison/`; a future
author's method plugs in at `context/<author>/` without changing this skill, the author seam per
the plugin-root `../../README.md` "Method content and the author seam".

## Action Router

`/songwriting:revise <action> [args]`. Parse `$ARGUMENTS`: first token = action when it matches
a listed action, remainder = args; otherwise treat all of `$ARGUMENTS` as payload for the default.
No action → route on completion stage (partway draft → `demo`; near-complete → `diagnose`).

| Action | Use when the user asks for | Load |
| --- | --- | --- |
| `diagnose` (default) | "what's wrong with my song", "review my draft" (near-complete) | [five-compositional-elements](../../context/pat-pattison/research/five-compositional-elements.md), [stable-unstable-meta](../../context/pat-pattison/research/stable-unstable-meta.md), [prosody](../../context/pat-pattison/research/prosody.md) |
| `demo` | "review this demo", "where do I take this", "lyric is partway done" | [demo-review](../../context/pat-pattison/research/demo-review.md), [templates/demo-review-prompt](../../context/pat-pattison/templates/demo-review-prompt.md) |
| `audit` | "line-by-line review", "pre-lock checklist", "should this lock" | [audit-checklist](../../context/pat-pattison/research/audit-checklist.md), [templates/audit-checklist-prompt](../../context/pat-pattison/templates/audit-checklist-prompt.md), [templates/diagnose-section-prompt](../../context/pat-pattison/templates/diagnose-section-prompt.md) |
| `variations` | "give me 5 versions of this line", "different POV / image / vowel", "alternate this" | [variations](../../context/pat-pattison/research/variations.md), [templates/variations-prompt](../../context/pat-pattison/templates/variations-prompt.md), [line-edit-rubric](../../context/pat-pattison/research/line-edit-rubric.md), [meter](../../context/pat-pattison/research/meter.md), [phrasing](../../context/pat-pattison/research/phrasing.md) |
| `rewrite` | a lyric critique or rewrite using Pat's checklist | [stable-unstable-meta](../../context/pat-pattison/research/stable-unstable-meta.md), [five-compositional-elements](../../context/pat-pattison/research/five-compositional-elements.md), [prosody](../../context/pat-pattison/research/prosody.md), [meter](../../context/pat-pattison/research/meter.md), [phrasing](../../context/pat-pattison/research/phrasing.md), [line-edit-rubric](../../context/pat-pattison/research/line-edit-rubric.md), [object-writing](../../context/pat-pattison/research/object-writing.md), [rhyme-strategy](../../context/pat-pattison/research/rhyme-strategy.md), [cliche](../../context/pat-pattison/research/cliche.md) |

## Handlers

- Name the dominant problem; offer one focused revision, which `rewrite` makes. Do not list every issue.
  In `diagnose` and `demo`, also call the section with that problem stable or unstable, and say
  whether that serves the emotion of that section.
- Audit boxes are tools, not gates: present each as a deliberate choice point, pass/fail/skip. A
  writer may skip any box, but a skip names a reason; silent skips are not OK.
- The rubric's passes are **not** skippable: they are the writer's standing rule for every
  candidate, not choice points offered to him. Run the countable passes as commands, per the rubric
  row of [line-emission-gate](../../context/line-emission-gate.md) (syllables from `${CLAUDE_PLUGIN_ROOT}/context/pat-pattison/scripts/datamuse.sh syllables <word>`, falling back to the gate's labeled hand count on exit 3 or 4; repeats from a
  word-frequency count), and let that gate's skeptic row test the judgment passes from a fresh
  context, at the level
  `bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin songwriting --skill revise`
  prints, under that row's rules for each level. Rewrites and variation sets are line emission: cycle
  [line-edit-rubric](../../context/pat-pattison/research/line-edit-rubric.md) in full on every
  candidate, pass 1 clean, and drop any candidate a pass flagged rather than presenting it flagged.
  Two rejected executions in one slot ends generation for that slot: hand the concept back per
  `/songwriting:co-write` Handlers.
- `variations` output reaches the writer as full section blocks in context: changed lines marked
  `►`, one labeled block per variation, 3-4 per chat menu; scansion maps and per-candidate craft
  notes go to the `variations/` file. Never a bare one-line candidate in a table. See
  [variations](../../context/pat-pattison/research/variations.md) "Presenting the candidates: chat
  vs file".
- `variations` and `audit` judge candidates against the writer's register, not genre and not
  taste. Load [voiceprint](../../context/pat-pattison/research/voiceprint.md); if none exists,
  follow its "When it is built, and when it is rebuilt" row instead of ruling on register anyway.
- An incomplete fragment, idea or half-song is the wrong skill: invoke `/songwriting:workflow`
  (`fragment` / `idea`) via the Skill tool.

## Persistence and template overrides

Write generated files to the paths in
[artifact-persistence](../../context/pat-pattison/research/artifact-persistence.md) "Where
generated work persists", and honor a consuming project's own songwriting layout when it defines
one. Before loading any bundled `templates/<name>.md`, check
`${CLAUDE_PROJECT_DIR}/songwriting/templates/pat-pattison/<name>.md` first: a project-level
override wins over the bundled default, first match, per that file's "Template override".

## Next

/songwriting:suno

For a locked or changed lyric to hear in Suno. At run end, offer it; never run it unasked.

## Related

- Blank page, seed, or stuck fragment: /songwriting:workflow.
- Rhyme craft dimension: /songwriting:rhyme.
- Scansion and stability craft dimension: /songwriting:meter-prosody.
- Song structure and form craft dimension: /songwriting:song-form.
- Sensory imagery and cliche repair: /songwriting:object-writing.
- Metaphor repair: /songwriting:metaphor.
