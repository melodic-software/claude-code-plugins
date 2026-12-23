---
description: "Raw sensory material (Pat Pattison): sense-bound object writing (timed dives, pivot chain, seven-channel sense inventory, Rusty's-collar/Kami-kazi), agent write, cliche taxonomy/redemption (line sounds cliched), point of view (camera, pronouns). Use when: 'object writing', 'show don't tell', 'who is speaking in this lyric'."
argument-hint: "[object-writing|generate|cliche|pov|worksheet] [args]"
user-invocable: true
disable-model-invocation: false
---

# Object writing

**Arguments.** `[object-writing|generate|cliche|pov|worksheet] [args]`. e.g.,
/songwriting:object-writing, /songwriting:object-writing generate rain. Full actions in body.

## Mandatory pre-flight. Response Filter

Before emitting any image, metaphor, sensory prompt, or rewrite, run **§7 Image filter (object
writing + metaphor)** of [response-filter](../../context/pat-pattison/research/response-filter.md)
(add **§2 Line-writing** when producing lines). Name each box's pass / fail / skip-with-reason
(aloud or in reasoning); correct before emission. Skips are valid; silent skips are not. Abstract
telling and cliche imagery are the defaults this filter catches.

This skill is the source of concrete detail the other skills shape. Metaphor is its own skill
(`/songwriting:metaphor`); this skill feeds it.

Method content is Pat Pattison's, under the plugin-root `../../context/pat-pattison/`; a future
author's method plugs in at `context/<author>/` without changing this skill, the author seam per
the plugin-root `../../README.md` "Method content and the author seam".

## Action Router

`/songwriting:object-writing <action> [args]`. Parse `$ARGUMENTS`: first token = action when it
matches a listed action, remainder = args; otherwise treat all of `$ARGUMENTS` as payload for the
default. No action → issue one usable timed object-writing prompt immediately (do not assign a
curriculum).

| Action | Use when the user asks for | Load |
| --- | --- | --- |
| `object-writing` (default) | sensory writing, showing instead of telling, raw material | [object-writing](../../context/pat-pattison/research/object-writing.md), [templates/object-writing-prompt](../../context/pat-pattison/templates/object-writing-prompt.md) |
| `generate` | **You** do the object writing. "you write it", "do the object writing", "I don't want to write it", or any request for raw sensory material the writer is not going to produce | dispatch the `object-writer` agent. See below |
| `cliche` | cliche phrase, cliche image, stale metaphor, cliche rhyme | [cliche](../../context/pat-pattison/research/cliche.md), [worksheets](../../context/pat-pattison/research/worksheets.md), [metaphor](../../context/pat-pattison/research/metaphor.md) |
| `pov` | first/second/third person, direct address, dialogue, pronoun consistency, camera distance | [point-of-view](../../context/pat-pattison/research/point-of-view.md) |
| `worksheet` | broader sense-bound worksheets (not rhyme worksheets) | [worksheets](../../context/pat-pattison/research/worksheets.md) |

## Handlers

- If the user asks for a prompt, generate one usable timed exercise immediately (default
  90 seconds). Do not assign the full curriculum unless asked; that is `/songwriting:practice`.
- Keep object writing sense-bound and personal; its job is to reveal specific, sensory detail, not
  to produce finished lines.
- A metaphor request routes to `/songwriting:metaphor`, invoked via the Skill tool. Hand over the
  material mined here as its input; do not generate the metaphor here.

## `generate`. Dispatch, never write it inline

**Who writes matters more than what is loaded.** Reading this skill's files and then writing a dive
in the main thread reliably produces a static scene description, because the discipline was read
rather than carried. Dispatch the `object-writer` agent, whose system prompt is the discipline.

Dispatch rules:

1. **One agent per seed**, all in a single message so they run concurrently. Two agents on the same
   seed is a valid and useful play: same board, different dives.
2. **Give each agent nothing but the seed, the timer, the category, and its own output path.** Not
   the song, not the title, not the draft, not the diagnosis, not the other agents' seeds. The
   isolation is the mechanism; briefing an agent on the song destroys the divergence it exists to
   produce. This is a hard boundary, not a default.
3. **Each agent writes to its own file** under the song's `ideation/` (per
   [artifact-persistence](../../context/pat-pattison/research/artifact-persistence.md)). It returns
   only three things: the path, the seven channels each graded `strong` / `thin` / `absent`, and
   one sentence on where the pivot chain landed. The write itself and the phrase-quoting sense
   inventory live in the file; never ask an agent to return either in a message.
4. **Grade coverage on return**, then mine. Read each file, honor thin-channel reports rather than
   overruling them, and pull individual images forward. Mining stays here because you hold the song
   context the writers deliberately lack.
5. **For rounds:** name what made the strongest write of a round work, then carry that as the
   standard into the next round's dispatch. The bar escalates; rounds are not independent repeats.
6. **The agent file pins the model and effort; never change them without asking.** If a
   subagent-model setting overrides the pin, say so, and if it puts the writers on a costlier model,
   stop and ask before you dispatch them.

**Never transcribe a write into lines.** The whole page is ore; Pat's discipline is to pull one
image out of it. Moving a dive wholesale into a section is the failure this action exists to
prevent. What replaces transcription is `/songwriting:co-write`'s three-step gate, Mine → adapt →
say it aloud: the mined image is rewritten in plain sung English before it enters a slot, then said
out loud. Rule 4's "then mine" ends at the mining; the adapting and the saying belong to the
emitting skill.

Nothing else in this skill dispatches agents. Metaphor generation is `/songwriting:metaphor`;
line-writing is not this skill's job at all (see the boundary below).

## Persistence and template overrides

Write generated files to the paths in
[artifact-persistence](../../context/pat-pattison/research/artifact-persistence.md) "Where
generated work persists", and honor a consuming project's own songwriting layout when it defines
one. Before loading any bundled `templates/<name>.md`, check
`${CLAUDE_PROJECT_DIR}/songwriting/templates/pat-pattison/<name>.md` first: a project-level
override wins over the bundled default, first match, per that file's "Template override".

## Boundary. What this skill must not emit

This skill produces raw sensory material and figurative language. It does **not** produce finished
lyric lines, and being mid-conversation about a song does not authorize it to.

| If you are about to emit | STOP and route to |
| --- | --- |
| A finished verse, chorus, or bridge line | `/songwriting:co-write` line-brainstorm |
| A rhyme partner or rhyme list | `/songwriting:rhyme` |
| A section rewrite, or a judgment about where a section's material belongs | `/songwriting:song-form` |
| A scansion or stress-map claim | `/songwriting:meter-prosody` |

Routing means invoking that skill, not summarizing what you believe it would say. Emitting a lyric
line from here is the specific failure the boundary exists to catch: the generative discipline
lives in the skill that owns it, and material that skips that skill arrives as an LLM default
wearing the vocabulary.

## Next

- Turn mined imagery into metaphor: /songwriting:metaphor.
- Turn mined imagery into lyric lines: /songwriting:co-write.

## Related

- Rhyme choice and rhyme cliche: /songwriting:rhyme.
- Daily practice curriculum and numbered exercises: /songwriting:practice.
- Whole-draft diagnosis: /songwriting:revise diagnose.
- Section placement judgment: /songwriting:song-form.
- Scansion or stress-map claim: /songwriting:meter-prosody.
