---
description: "Suno AI music prompts (v6): style prompts, tagged lyrics, genre templates, troubleshooting, tips, features and genre research. Use when: 'suno prompt', 'write suno lyrics', 'style prompt for suno', 'BPM prompting', 'vocal tags', 'fix garbled lyrics', 'voice cloning suno', 'suno genre', 'suno studio', or any Suno prompt-craft request."
argument-hint: "[prompt|lyrics|style|clean|research|tags|genre|troubleshoot|tips|power-tips…] [args]"
user-invocable: true
disable-model-invocation: false
---

# Suno

## Purpose

Generate, refine, and debug both Suno fields, **style/genre** and **lyrics**, with v6-era
practice, the community tag taxonomy, and community-validated performance tricks. This skill
writes the text that goes into Suno; Suno makes the audio. Everything below targets Suno v6
(`v6`, `v6-wild`, `v6-mini`), released September 9, 2026; Suno's
[v6 FAQ](https://help.suno.com/en/articles/13924481) states that all models prior to v6 have been
retired. Model detail: [context/features.md](context/features.md).

The two fields take different formats:

- **Style field**: describe the song in natural language. Short phrases and clauses work, and a
  comma-separated head is still fine. Suno says v6 understands "the language and building blocks
  musicians use" (v6 FAQ); its [llms.txt](https://suno.com/llms.txt), last updated before v6,
  already said Custom mode reads "rich, conversational prompts". No source has tested whether sentences beat tags, so
  claim neither.
- **Lyrics field**: the words to be sung plus bracketed section labels (`[Verse]`, `[Chorus]`)
  with short cues inside the brackets. It is not a prose-prompt field: song description goes in
  the style field. None of the Suno help pages reviewed (cited in
  [context/lyrics.md](context/lyrics.md)) shows bracket syntax, so the bracket guidance in this
  skill is community-sourced.

## Action Router

Parse `$ARGUMENTS`: first token = action, remainder = args. If empty (e.g. model-invoked from a
natural-language request), infer the action from conversation context; show this menu only when no
actionable context exists.

| Action | Purpose | Detail |
|--------|---------|--------|
| `prompt <intent>` | Build a complete style prompt + lyrics from a song idea | inline + [context/style.md](context/style.md) + [context/lyrics.md](context/lyrics.md) |
| `lyrics <intent>` | Generate or refine lyrics with section tags, vocal tags, **per-section style overrides**, performance cues | [context/lyrics.md](context/lyrics.md) |
| `style <intent>` | Generate a style prompt covering the six layers | [context/style.md](context/style.md) |
| `clean <text>` | Review user's existing prompt, flag pitfalls, propose rewrite | [context/troubleshoot.md](context/troubleshoot.md) + [context/style.md](context/style.md) |
| `research <topic>` | **On-the-fly external research**. Artist sonic profiles, current trends, niche genres, specific reference songs (BPM/key/instrumentation). Translates findings into Suno descriptors. | [context/research-recipes.md](context/research-recipes.md) |
| `tags` | Show the full tag taxonomy (structural, vocal, instrument, mood, ending) | [context/lyrics.md](context/lyrics.md) |
| `genre <name>` | Genre handler. 4 modes: load template (12 built-ins), research a niche genre, suggest genres for a vibe, or show a genre family tree | [`templates/<name>.md`](templates/) + [context/genre-taxonomy.md](context/genre-taxonomy.md) |
| `troubleshoot <symptom>` | Diagnose a specific failure (hallucinated lyrics, BPM ignored, vocal artifacts, exclusions failing, a section absorbed / missing, choppy over-paused delivery) | [context/troubleshoot.md](context/troubleshoot.md) |
| `tips` | Community-validated lyric-side performance tricks (caps, vowel stretch, ellipses, parentheticals). MEDIUM confidence | [context/tips.md](context/tips.md) |
| `power-tips` | Power-user techniques (tag order, genre fusion anchor/accent, stem-loop refinement, two-pass vocal isolation, persona-as-draft, punctuation cadence, describe-this-song, Custom Model tricks). **Confidence is per section, not per file**: genre fusion anchor/accent sits between LOW-MEDIUM and MEDIUM (three guides, one corroborating Reddit post. Corroboration, not consensus); tag-order front-loading is LOW-MEDIUM on one Reddit post, **for terse comma-separated prompts only** and unverified for the descriptive v6 style prompts this skill targets; middle-tag softening and bare-position weighting stay unsourced | [context/power-tips.md](context/power-tips.md) |
| `features` | v6 models and feature index. Variety slider, Max Mode, Voices, Custom Models, Personas, Cover, Extend, Replace, Stems, Studio, Sliders, Duration | [context/features.md](context/features.md) + [context/advanced.md](context/advanced.md) |
| `voices` | Voice cloning deep dive. Recording, verification, conflict rules with style prompt | [context/voices.md](context/voices.md) |
| `studio` | Suno Studio (GAW). What's possible, clip ops, Take Lanes, Warp Markers, MIDI, stems | [context/studio.md](context/studio.md) |
| `workflow <recipe>` | Demo upload, edit/rearrange, add instruments, vocal comping, multi-genre cover chain. 8 recipes | [context/workflow-recipes.md](context/workflow-recipes.md) |

If the action is unknown, show this table and ask what the user wants.

## Load-bearing fundamentals (inline. Every action assumes these)

### The six layers (style prompt checklist)

A style prompt should cover these six layers. They are a checklist of what to include, not a
required format or order: write them as descriptive phrases or clauses, or as a comma-separated
head followed by description. That earlier terms carry more weight is rated LOW-MEDIUM, for terse
comma-separated prompts only (`power-tips` row above).

1. **Genre / subgenre**. Specific, not "pop" → `synth-pop, 80s-inspired`
2. **Mood**. 2-3 words → `nostalgic, hopeful` (not 9 conflicting moods)
3. **Instrumentation**. Specific → `fingerpicked acoustic guitar` (not just "guitar")
4. **Vocal direction**. Acoustic descriptors → `breathy, intimate, slight rasp` (not "amazing")
5. **BPM**. Numeric → `128 BPM` (not "fast")
6. **Production**. `polished mix`, `lo-fi tape hiss`, `compressed and aggressive`

Sweet spot: **5–8 distinct descriptors**. Fewer than 4 → generic. More than 10 → conflicting signals.

### Character budgets

| Field | Limit | Notes |
|-------|-------|-------|
| Style prompt | **~1,000 chars** | Reported before v6; unverified on v6. Late-prompt attention may decay; silent truncation is unverified. Front-load critical content. |
| Lyrics | **5,000-char hard cap** (reported before v6; unverified on v6) | Quality sweet spot stays **~3,000** (line counts: [context/lyrics.md](context/lyrics.md#best-practices)). Past that Suno rushes, skips sections, or cuts output short. |
| Title | **~100 chars** | Minimal or no known effect on musical output; community reports differ |
| Exclude field | Free-text in Advanced Options (Custom mode) | Same vocabulary as inline negatives |

No official Suno page states field limits, and no v6 test of them was found; figures are
third-party tester consensus from before v6 ([hookgenius character limits](https://hookgenius.app/learn/suno-character-limits/),
[aimusicapi cheat sheet, 2026-07-03](https://aimusicapi.ai/en/blog/suno-ai-prompt-character-limits)).

**Recheck trigger:** hookgenius or the aimusicapi cheat sheet revises the character-limit figures
above or tests them on v6, **or** an official Suno page states style-prompt / lyrics / title limits
directly. Not a date.

### The lyrics field is a second style channel

**Per-section style overrides** in the lyrics field control instrumentation, dynamics, and
production section by section, which the global style prompt cannot. Without them every section
sounds the same density; with them you build verse-chorus contrast, strip the bridge, blow up the
final chorus.

```text
[Verse: piano only, no drums, intimate]
First narrative beat...
The vocals carry the weight...

[Pre-Chorus: drums enter, building]
Tension rising...
Tension rising...

[Chorus: full band kicks in, distorted guitar lead, gang vocals]
THE HOOK
THE HOOK

[Bridge: stripped to vocals + acoustic, dry mix]
Most vulnerable moment...

[Chorus: bigger than before, double-tracked vocals, layered harmonies]
THE HOOK
```

Two separator syntaxes work, both on the same `[Tag]` line:

- `[Verse: descriptor, descriptor]`. Colon + comma list
- `[Bridge | dark | introspective | sparse]`. Pipe-separated

Keep modifiers short (2-4 words each). Match section to tone: "explosive drop" only makes sense on
`[Drop]`, not `[Intro]`.

### Worked example (synth-pop)

**Style prompt:**

```text
Synth-pop with an 80s feel, nostalgic and hopeful. Shimmering analog synths over warm Moog bass
and a punchy drum machine. Ethereal female vocal with a long reverb tail. 95 BPM, polished
radio-ready production, no autotune.
```

**Lyrics (skeleton):**

```text
[Intro]
[Verse 1]
First narrative beat, present tense, concrete imagery...

[Pre-Chorus]
Building tension, single-line repetition encouraged

[Chorus]
The HOOK — peak energy, full instrumentation
Repeat the title or core phrase

[Verse 2]
Second narrative beat, contrast or escalation

[Chorus]

[Bridge]
Contrast section — often a key change or stripped-back

[Chorus]
[Outro]
[End]
```

The `no X` syntax works for negative prompts: `no autotune, no reverb wash`. Grouping negatives at
the end is a readability convention, not a verified adherence rule. The `Exclude` field in Custom
mode's Advanced Options is the structural alternative.

### Anti-patterns (always flag these in `clean` action)

| Anti-pattern | Why it fails | Fix |
|--------------|--------------|-----|
| Vague genre (`pop`, `rock`) | Generic AI sound | Specify subgenre + era + tonal cue |
| 5+ stacked genres | Muddy mix, incoherent style | Pick 1-2 max, or use a clear hybrid (`nu-metal dubstep`) |
| 9+ mood words | Conflicting emotional signals | 2-3 related moods |
| `amazing`, `epic`, `beautiful` | Zero effect on output | Replace with acoustic descriptors (`raspy`, `breathy`, `intimate`) |
| BPM as descriptor (`fast`) | ±20 BPM drift | Use numeric (`128 BPM`). Adherence was reported as high before v6; no rate is published, and none was found for v6; see `context/style.md` |
| `(x2)` after a lyric line | Repeat is largely ignored | Write the line twice with minor variation |
| Naming artists directly (`like Drake`) | Blocked or ignored | Use sound descriptors (`Toronto trap bounce`, `silk-smooth R&B falsetto`) |
| `no drums` in a drum-heavy genre alone | Drums still appear | Pair with positive (`piano only, no drums`) |
| Style prompt near / over ~1,000 chars | Later content may receive less attention; silent truncation is unverified | Front-load critical content |
| Capitalize every word | Effect dilutes | Cap only turning-point words for emphasis |
| Vocal descriptor + active Voices/Custom Model | Conflict between clone and prompt | **Drop gender/tone descriptors when a Voice or Custom Model is selected** |

### Custom mode is required for tag syntax

Simple mode = unified description + auto-lyrics. **Custom mode** = separate fields (style, lyrics,
title) + Advanced Options + tag syntax + Creative Sliders. Whenever the user wants
`[Verse]`/`[Chorus]`/`[Female Vocal]`-style tags, they must be in Custom mode. See
[context/advanced.md](context/advanced.md).

## How to handle each action

**`prompt <intent>`**. Read [context/style.md](context/style.md) for layer detail and
[context/lyrics.md](context/lyrics.md) for tag taxonomy. Produce two labeled fenced blocks (style,
lyrics), each within budget. End with 2-3 tweak suggestions.

**`lyrics <intent>`**. Load [context/lyrics.md](context/lyrics.md). Output a tagged lyrics block
with section structure (`[Verse 1]`, `[Chorus]`, etc.). Include 1-2 performance cues
(parentheticals, ellipses) where they fit naturally. Stay ≤3,000 chars, the quality sweet spot
(the hard cap is 5,000), unless the user asked for max.

**`style <intent>`**. Load [context/style.md](context/style.md). Cover the six layers. Output
one fenced style-prompt block + character count. Suggest 2-3 alternatives (different mood,
different production).

**`clean <text>`**. Load [context/troubleshoot.md](context/troubleshoot.md) and
[context/style.md](context/style.md). Score the user's prompt against the anti-pattern table above,
surface flagged issues with specific quotes, and propose a rewrite. Do not silently rewrite: state
what changed and why.

**`tags`**. Load [context/lyrics.md](context/lyrics.md). Render the full taxonomy as tables
(structural, vocal, instrument, mood, ending). Include the parameterized `[Tag: descriptors]`
syntax example.

**`genre <name>`**. Detect the mode from the arguments:

1. **Template mode**. `<name>` matches one of the 12 built-in templates (pop, rock, hip-hop, trap,
   edm, jazz, classical, folk, metal, ambient, lofi, rnb): read [`templates/<name>.md`](templates/)
   and present it.
2. **Research mode**. `<name>` is a real genre with no template (e.g., `dungeon synth`,
   `witch house`, `gqom`, `phonk`, `slowcore`, `vaporwave`, `nu-disco`):
   - Check [context/genre-taxonomy.md](context/genre-taxonomy.md) first; if cataloged, build a Suno
     prompt from the catalog entry.
   - If not cataloged, invoke the `research` action's Phase 1 for BPM
     range, instrumentation, vocal style, production character.
   - Synthesize into the standard template format: style prompt block + lyrics shell + 3 tweak
     knobs + 2-3 common variants. Cite sources.
3. **Suggest mode**. `<name>` starts with `suggest` (e.g., `genre suggest dark moody chill`,
   `genre suggest dystopian aggressive`) or is a vibe phrase rather than a genre name:
   - Read the "Vibe → genre mapping" section of
     [context/genre-taxonomy.md](context/genre-taxonomy.md).
   - Return 3-7 fitting genres, each with a 1-line distinguishing characteristic, BPM/key/
     instrumentation hints, and which template to load or which research target to chase.
   - Ask which one to expand into a full prompt.
4. **Family mode**. `<name>` starts with `family` (e.g., `genre family hip-hop`,
   `genre family electronic`):
   - Read the family tree in [context/genre-taxonomy.md](context/genre-taxonomy.md).
   - Show the requested family's subgenres in tree form, a 1-line characteristic each.
   - Ask which leaf to expand.

If `<name>` is ambiguous (could be template or research or suggest), ask which mode they want.

**`troubleshoot <symptom>`**. Load [context/troubleshoot.md](context/troubleshoot.md). Match the
symptom to a known failure mode. Give diagnosis + 1-3 specific fixes + a regenerate-with-this
prompt rewrite if applicable.

**`tips`**. Load [context/tips.md](context/tips.md). Surface community-validated techniques (caps
for vocal pressure, vowel stretching for melisma, ellipses for breath, parentheticals for inline
directives, hyphenation for staccato, line breaks for melodic separation). Caveat: MEDIUM
confidence, consensus across multiple community sources but no official Suno doc, **except where
an entry flags itself lower: the timing-cue entry is LOW-MEDIUM.**

**`features`**. Load [context/features.md](context/features.md) (v6 models and features)
and/or [context/advanced.md](context/advanced.md) (modes, Personas, Cover, Extend, Replace Section,
Stems, Sliders, Studio). Answer only the section the user asked about.

## Confidence flags (be honest about source quality)

- **HIGH confidence**: confirmed by Suno's official help center (`help.suno.com`) or
  `suno.com/blog`. v6's retirement of earlier models, describing mood, instrumentation, vocals
  and structure in natural language, Custom mode's separate style and lyrics fields,
  Custom Models and My Taste mechanics, Voices mechanics as its help article (last edited before
  v6) states them, the Variety slider's FAQ wording, and Creative Slider
  names and qualitative endpoints are all HIGH. Bracketed section and vocal labels are not: no
  Suno help page reviewed shows them. Character budgets are not officially published: third-party tester consensus only
  (MEDIUM-HIGH).
- **MEDIUM confidence**: community-validated across multiple guides + Reddit consensus, but no
  official Suno doc. Bracketed section and vocal tag names, capitalization weighting magnitude, vowel-stretching letter counts,
  hyphenation staccato, the `(x2)` failure mode, and **every numeric Creative Slider setting or
  range in this skill except the Audio Influence entry value** are community-empirical. Treat exact
  magnitudes and slider numbers as starting points for A/B tests, not official values.
- **LOW-MEDIUM confidence**: no multi-source consensus; at most a single community post plus its
  own comment thread, and no official Suno doc. Current items: the Duration slider range, read from
  the UI and corroborated by one community post
  ([context/advanced.md](context/advanced.md#duration-slider-create-form)); the two-stage voice
  bootstrap for non-singers and the "make this voice public" toggle warning, both resting on a
  single r/SunoAI post ([context/voices.md](context/voices.md)); and the timing-cue nudge, whose
  basis is unsourced both in-repo and externally ([context/tips.md](context/tips.md)). Offer these
  as untested leads carrying their own caveat, never as procedure, and never in place of a
  better-supported route when one exists.
- **Off the ladder: first-hand writer observation.** Every rung above grades **second-hand**
  sourcing. A finding the writer produced by driving Suno directly is a different evidentiary axis,
  so label it in place with `writer-observed, single session (date), n=1, not externally
  corroborated` (dated per finding) and **invent no new rung for it**; name the gap instead.
  First-hand does **not** outrank MEDIUM: one unreproduced session is not consensus, and where the
  reading is flow-scoped or setup-scoped the label carries that scope. An observed **failure** is
  existence evidence a claimed success is not: it shows the failure *can* happen, enough to document
  a fix, never enough to assert it always happens or to state a mechanism. Current items: the Audio
  Influence entry value ([context/advanced.md](context/advanced.md)), and tag-only section
  absorption plus short-line over-separation (both
  [context/troubleshoot.md](context/troubleshoot.md)). The Duration slider's range is **not** one of
  them: an independent community post corroborates the writer's reading, so it sits on the ladder
  at LOW-MEDIUM. A first-hand observation that finds external support graduates onto the ladder; it
  does not keep the off-ladder label as a badge.

When generating prompts, default to HIGH-confidence techniques. Surface MEDIUM-confidence tricks as
opt-in suggestions, not commands. Surface LOW-MEDIUM items only with their caveat attached, and
only after naming the better-supported route. Surface off-ladder writer observations with their
label and scope attached, and when one records a failure, give the safe default as the fix rather
than a prohibition. Prefer the cheap safe default over the clever shape whenever one exists.

## Maintenance. Load on demand

Nothing below is needed to write a prompt. It is the maintainer surface for this skill's own claims.

| File | Load when |
|---|---|
| [reference/suno-drift-audit-ledger.md](reference/suno-drift-audit-ledger.md) | Re-rating a claim in a context spoke, answering whether a claim was ever audited, or shipping any change to a spoke. It is the committed record of which claims have been audited, which are unsourced, and which release last touched each, with the dated search records and per-claim audit history behind every confidence label. A row that moves is updated in the same PR as the claim |

## Related

- Craft or revise lyrics before Suno formatting: /songwriting:workflow.

## What this skill does not do

- **Generate audio**. Suno does that. This skill produces text prompts.
- **Cover retired models**. Prompting for models before v6 is out of scope. Targets v6.
- **Make commercial-use determinations**. Cover and Voices have commercial constraints noted in
  `context/advanced.md`; treat as informational, not legal advice.
- **Replace Suno's web UI workflow**. Workflow steps requiring clicks in Suno's UI (Replace
  Section, Persona creation, Voice verification) are described, not automated.
- **Fix already-generated audio**. Suno's prompt is a generation-time control. Most issues
  (hallucinated lyrics, vocal artifacts, BPM drift) are prevention-only. The troubleshoot action
  gives the prompt-side fix, then asks the user to regenerate.
