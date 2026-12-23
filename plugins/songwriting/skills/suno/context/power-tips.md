# Power-user techniques

## Contents

- [Tag order](#tag-order)
- [Genre fusion: anchor and accent](#genre-fusion-anchor-and-accent)
- [Rework one layer through stems](#rework-one-layer-through-stems)
- [Instrumental first, vocals second](#instrumental-first-vocals-second)
- [Draft fast, finish on the flagship](#draft-fast-finish-on-the-flagship)
- [Structural gaps in an existing song](#structural-gaps-in-an-existing-song)
- [The "describe this song" technique](#the-describe-this-song-technique)
- [Custom Models and Voices](#custom-models-and-voices)
- [Explore, then refine](#explore-then-refine)

Opt-in techniques. Tag order and genre fusion rest on community guides; the rest are our method built on Suno's own features. Each section says which.

**Confidence is per section, not per file.** Read the label on the section you use. [Confidence flags](../SKILL.md#confidence-flags) defines each rung.

When Suno's tools are present and the request asks to make or change a song, the agent runs these techniques itself. [Acting in Suno](../SKILL.md#acting-in-suno) says when it acts and what it reports.

Pair with `tips.md` (lyric-side performance tricks) and `lyrics.md` "Per-section style overrides" (the lyrics field as a second style channel).

## Tag order

**Front-loading: MEDIUM**, community guides, scoped to terse comma-separated prompts; not re-verified on v6. Put the element that matters most first: two guides and an r/SunoAI post agree that earlier descriptors carry more weight ([brahmstorm](https://brahmstorm.com/blog/suno-genre-blending-prompts-that-actually-work/), [sunopromptpro](https://www.sunopromptpro.com/en/guides/suno-genre-combinations/), [r/SunoAI "Expanded Insight and Guidance on Suno Style Prompt Writing"](https://www.reddit.com/r/SunoAI/comments/1h4zc7e/expanded_insight_and_guidance_on_suno_style/)).

Practical: if mood matters more than genre for a specific song, lead with mood. If a single instrument is the song's signature, name it before the genre. Cheap to try.

This advice assumes the style prompt is used as written: Variety at its keep-as-written end, no Magic Wand expansion, and the flagship model rather than the exploratory variant. Set those per [Generation settings](../SKILL.md#generation-settings); the wand and My Taste are in [style.md](style.md#magic-wand-and-my-taste).

- **Pointer**: when phrasing direction for current models as natural language rather than a tag list, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) question "What's different about creating with v6 models?" live; no help-center article covers style-prompt ordering.

## Genre fusion: anchor and accent

**MEDIUM**, three community guides agree; not re-verified on v6.

Give one genre the lead and let the second supply texture; never bill two genres equally. State the anchor genre first. Guides report that earlier position adds weight, but no controlled test separates position from grammatical role, so make the anchor both the first genre and the noun.

```text
synth-pop with dream-pop textures
```

vs

```text
dream-pop with synth-pop production
```

The lead genre is the noun the track is; the accent is a quality it has.

Keep to one anchor and at most one accent; the genre-stack rule lives in [style.md](style.md).

When the hierarchy must hold, generate on the flagship model; when you want the blend reinterpreted, use the exploratory variant. Model roles: [Generation settings](../SKILL.md#generation-settings).

- **Pointer**: when wording a blend, fetch the [Music Glossary](https://help.suno.com/en/articles/9010177) section "Tips for Using Musical Terms in Prompts" live; no help-center article states a rule for genre order or blending.

Sources:

- [brahmstorm, genre-blending prompts that actually work](https://brahmstorm.com/blog/suno-genre-blending-prompts-that-actually-work/)
- [jackrighteous, Suno prompt too complicated](https://jackrighteous.com/en-us/blogs/guides-using-suno-ai-music-creation/suno-prompt-too-complicated-clean-workflow)
- [sunopromptpro, Suno genre combinations](https://www.sunopromptpro.com/en/guides/suno-genre-combinations/)
- r/SunoAI [*"Expanded Insight and Guidance on Suno Style Prompt Writing"*](https://www.reddit.com/r/SunoAI/comments/1h4zc7e/expanded_insight_and_guidance_on_suno_style/)
- r/SunoAI [*"Style order"*](https://www.reddit.com/r/SunoAI/comments/1g5qzes/style_order/)

## Rework one layer through stems

Our method, on first-party features. When one instrument layer needs rework and the rest of the take is a keeper, split stems instead of regenerating the song. [workflow-recipes.md](workflow-recipes.md) Recipe 4 has the steps.

- **Pointer**: when choosing a split type or checking its cost and plan, fetch [How do I get stems?](https://help.suno.com/en/articles/13925185) section "What is Advanced Stem Separation?" live.

## Instrumental first, vocals second

Our method, on first-party features. Build the bed first, then sing over it:

1. Generate the instrumental with the Create form's Instrumental toggle.
2. Run Add Vocals on that instrumental. In its style box, describe the finished song (the instrumental plus the vocal), not the vocal alone.
3. The result is one mixed song. To work on the vocal and the bed apart, split stems ([Rework one layer through stems](#rework-one-layer-through-stems)).

- **Pointer**: when checking which tracks Add Vocals accepts and who can use it, fetch [Add Vocals](https://help.suno.com/en/articles/6882817) section "Where to Find It" live; for its strength control and style-box wording, the same page's "Tips & Tricks".

## Draft fast, finish on the flagship

Our method. Lock the arrangement before spending on the final take:

1. Draft arrangement ideas (verse and chorus pacing, bridge placement) on the fast model with a minimal prompt.
2. Lock the arrangement you like.
3. Make the final take on the flagship model with the full prompt (instrumentation, mood, production layers), adding Max Mode when the song is long or the vocal must stay steady.

Model roles, Max Mode and credits: [Generation settings](../SKILL.md#generation-settings).

## Structural gaps in an existing song

Our method, on a first-party feature. To add a gap or a section of a set length to a song that already exists, use the Song Editor rather than a bracket count in the lyrics. Gap labels such as `[Break]` and `[Silence]` live in [lyrics.md](lyrics.md).

- **Pointer**: when adding a section of a set beat count, fetch [How to Use: Song Editor](https://help.suno.com/en/articles/6141505) live.

## The "describe this song" technique

Our craft. For a specific reference song, describe what you hear rather than naming the artist or song. Name no artist, song or brand in the prompt.

- **Pointer**: when deciding whether a name might stop a generation, fetch [Does Suno moderate songs?](https://help.suno.com/en/articles/3198209) live.

**Method:**

1. Listen to the reference (or pull facts from research)
2. Break it down per section
3. Describe instrumentation + vocal + production per section
4. Use per-section overrides in the lyrics field ([lyrics.md](lyrics.md))

**Example reference: "Mr. Brightside" by The Killers (don't name it).** The tempo and key below are example data; for a real reference, the `research` action sources them.

Style prompt:

```text
2000s indie rock, anthemic and driving, jangly clean single-coil guitar,
bouncing 16th-note hi-hats, melodic male tenor, 148 BPM,
key of D-flat major, polished radio production with vintage warmth
```

Lyrics field with section overrides:

```text
[Intro: bass + hi-hats, building]
[Verse 1: clean guitar arpeggios, restrained drums, conversational vocal]
[Chorus: full band kicks in, layered guitars, anthemic backing vocals]
[Bridge: stripped to vocal + reverb-soaked guitar, vulnerable]
[Chorus: explosive, gang vocals, double-tracked]
```

When the reference is the user's own song or an upload they hold rights to, skip the description: give it to the model as a reference input in Simple mode, or read its tempo, key and instruments through Suno's song analysis before writing the description.

- **Pointer**: when giving a reference as an input, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) question "Can I give v6 multiple directions at once?" live; for song analysis, fetch [What is Suno MCP?](https://help.suno.com/en/articles/14551361) live.

## Custom Models and Voices

Train a Custom Model only on a sonically coherent catalog you own; [voices.md](voices.md#custom-models) holds that decision and its pointers. Whether a Voice and a Custom Model combine in one generation is unverified: check the model picker, or the create tool's schema when Suno's tools are present.

## Explore, then refine

Our method. Explore on the exploratory variant, bring the take you like back to the flagship model to refine it, and turn on Max Mode when a cover must stay close to the original. Model roles and Max Mode: [Generation settings](../SKILL.md#generation-settings).
