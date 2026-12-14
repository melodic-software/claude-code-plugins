# Style lane: full reference

The style/genre prompt tells Suno **what kind of song to make**. On v6, write it as **descriptive natural language**: short phrases and clauses work, and a comma-separated head followed by description is still acceptable. Suno's [v6 FAQ](https://help.suno.com/en/articles/13924481) says v6 "understands more of the language and building blocks musicians use, from vocals, instrumentation and structure to mood, references and the overall feel of a song", and its [llms.txt](https://suno.com/llms.txt) (last updated May 29, 2026, before v6) already said under Custom Mode that Suno's latest models "read rich, conversational prompts, so you can describe mood, instrumentation, structure, and texture in plain language". No source has tested whether full sentences beat a tag list, so this file claims neither.

**Variety slider.** In the v6 FAQ's words: *"The Variety slider is designed to introduce variety in your outputs by adjusting and updating your style prompts. If you'd like to retain full control of your style tags, reduce the Variety slider to 0."*

**Recheck trigger:** the v6 FAQ changes its style-prompt or Variety slider wording, **or** `suno.com/llms.txt` changes its Custom Mode wording or its last-updated date. Not a date.

## Character budgets (reported limits)

| Field | Limit | Notes |
|-------|-------|-------|
| Style prompt | **~1,000 chars** | Reported before v6; unverified on v6. Late-prompt attention may decay; silent truncation is unverified. Front-load critical content. |
| Lyrics | **5,000-char hard cap** (reported before v6; unverified on v6) | Quality sweet spot stays **~3,000** (line counts: [lyrics.md](lyrics.md#best-practices)). Past that Suno rushes, skips sections, or cuts output short. |
| Title | **~100 chars** | Minimal or no known effect on musical output; community reports differ |
| Exclude (Custom mode Advanced Options) | Free-text box | Same vocabulary as inline negatives |

Third-party testers agreed on a **5,000-char** lyrics hard cap for the models before v6; no v6 test of the limits was found. ~3,000 remains the practical quality budget, not a hard cap. No official Suno page states field limits. Sources: [hookgenius character limits](https://hookgenius.app/learn/suno-character-limits/), [aimusicapi cheat sheet, 2026-07-03](https://aimusicapi.ai/en/blog/suno-ai-prompt-character-limits).

**Recheck trigger:** hookgenius or the aimusicapi cheat sheet revises the lyrics hard cap or quality-threshold figures above or tests them on v6, **or** an official Suno page states style-prompt / lyrics / title character limits directly. Not a date.

## The six layers

Cover all six layers below. They are a **checklist of what to include, not a required format or
order**: each layer can be a phrase, a clause, or a term in a comma-separated head. That earlier
terms weigh more is rated LOW-MEDIUM, for terse comma-separated prompts only
([power-tips.md](power-tips.md)).

### Layer 1: Genre / subgenre

**Specific, not generic.** "pop" → generic AI sound. `synth-pop, 80s-inspired` → recognizable era and palette.

Good: `nu-disco`, `dream-pop`, `Nashville country`, `boom bap hip-hop`, `vapor-soul`, `Berlin minimal techno`, `bossa nova jazz`, `neo-soul`, `post-punk revival`, `K-pop ballad`

Hybrids work if intentional: `nu-metal dubstep`, `synthwave country`, `lo-fi neoclassical`. Avoid stacking 3+ genres. It produces muddy output.

### Layer 2: Mood

**2-3 related words.** "9-word mood lists" produce conflicting emotional signals.

Good: `nostalgic and hopeful`, `dark and brooding`, `euphoric, triumphant`, `melancholic, intimate`

Avoid: `happy sad angry triumphant melancholic dreamy aggressive contemplative joyful` (model picks at random)

### Layer 3: Instrumentation

**Specific instruments, not categories.** "guitar" → unspecified. `fingerpicked nylon-string acoustic guitar` → exact texture.

| Generic (avoid) | Specific (use) |
|-----------------|----------------|
| guitar | fingerpicked acoustic guitar / palm-muted distorted electric / clean Telecaster / fuzz-tone fuzz bass |
| drums | brushed jazz drums / 808 trap drums / four-on-the-floor kick / breakbeat |
| bass | upright walking bass / Moog sub-bass / slap bass / fretless |
| synth | analog Moog pad / shimmering supersaws / glassy FM bell / wobble bass |
| piano | Rhodes electric piano / grand piano with felt damper / honky-tonk upright |

### Layer 4: Vocal direction

**Acoustic descriptors, not value judgments.** "amazing vocals" → no effect. `breathy female vocals with slight rasp` → specific timbre.

Good: `breathy`, `raspy`, `intimate`, `belted`, `airy`, `warm`, `nasal`, `chesty`, `head-voice`, `falsetto`, `whispered`, `growled`, `polished`, `lo-fi`, `pitched-up`, `auto-tuned`, `dry`, `reverb-soaked`

Bad (zero effect): `amazing`, `epic`, `beautiful`, `incredible`, `perfect`, `stunning`

**Voices / Custom Models caveat:** when using Voices or Custom Models, **drop gender/tone descriptors entirely**. They conflict with the personalization layer.

### Layer 5: BPM (numeric)

**Numbers beat descriptors.** Numeric BPM adherence was reported as high on the models before v6; no source publishes a rate, and none was found for v6, so state none. Descriptors like "fast" drift ±20 BPM.

**Recheck trigger:** a first-party Suno page or a community source states a measured BPM adherence rate together with its method. Not a date.

Syntax: `128 BPM`, `95 BPM`, `174 BPM`, as a term or inside a clause (`a steady 95 BPM groove`).

| Genre sweet spot | BPM |
|------------------|-----|
| Lo-fi / chill | 72 |
| R&B / soul | 78 |
| Hip-hop | 88 |
| Pop | 118 |
| Rock | 128 |
| Trap | 140 |
| Drum & bass | 174 |

### Layer 6: Production / mix

The final layer paints the **acoustic environment**, what makes a track sound "polished" vs "lo-fi" vs "vintage".

| Style | Descriptors |
|-------|-------------|
| Lo-fi | `vinyl crackle, tape hiss, warm saturation, muffled drums` |
| Hi-fi | `crystal clear, polished mix, dynamic range, tight compression` |
| Vintage | `80s cassette warmth, analog tube saturation, reel-to-reel echo` |
| Modern | `ultra clean, spatial audio, hyper-compressed, sidechain pump` |

**Combinable:** `modern hi-fi with subtle vinyl crackle` works.

**Effect descriptors:**

- **Reverb / space**: `cathedral reverb`, `slapback delay`, `infinite tail`, `intimate room mic`, `plate reverb`, `spring reverb`
- **Compression / dynamics**: `heavy sidechain compression`, `subtle distortion on guitars`, `pumping bass`, `gated reverb`
- **Layering**: `layered whispers`, `filtered percussion swell`, `ambient pads underneath`
- **Tonal character**: `dusty`, `sub-bass`, `glassy`, `warm`, `analog warmth`, `gritty`, `polished`

## Descriptor count sweet spot

**5-8 distinct descriptors** is the working range, whether written as terms or clauses:

- Fewer than 4 → output is generic
- 5-8 → coherent, recognizable style
- 10+ → conflicting signals, model picks and chooses, user loses control

## Negative prompts

Four equivalent syntaxes. **`no X` is most reliable and char-efficient.**

```text
no vocals, no autotune, no reverb wash, dry mix
without drums, without synths
exclude electric guitar, exclude pad synths
avoid 4-on-the-floor kick
```

The `no X` syntax is community-attested. No source establishes that negatives must go at the end; grouping them there is an organizational convention only.

**Exclude field (Custom mode Advanced Options):** a separate free-text box for unwanted elements. Use the same vocabulary. The Exclude field has stronger effect than inline negatives in some cases. Try both if one fails.

**Highest-signal negatives (reported before v6):**

- `no autotune`: pushes toward raw, organic vocals
- `no reverb wash`: pushes toward dry, present mix

**When negatives are ignored:**

- Pair with a positive (`piano only` is better than `no guitar`)
- Increase specificity (`no electric guitar` is better than `no guitar`)
- Cap at 2-3 negatives. Stacking 5+ creates conflicts
- Switch to the Exclude field

## Key, time signature, groove

<!-- ordinal note-value notation in table trips the spell-checker --><!-- spellchecker:off -->
| Parameter | Syntax | Reliability |
|-----------|--------|-------------|
| Key | `key of D minor`, `A minor`, `Bb major` | Generally respected |
| Time signature | `4/4`, `3/4`, `7/8` in style prompt | Inconsistent. Studio supports editing but the generative model isn't yet wired to it |
| Groove / feel | `swing`, `shuffle`, `half-time`, `triplet feel`, `straight 8ths` | Effective |
<!-- spellchecker:on -->

## Working examples

**Pop (descriptive):**

```text
Euphoric, nostalgic 80s-inspired synth-pop. Shimmering analog synths ride a warm Moog bass and a
punchy drum machine, with an ethereal female vocal trailing reverb. 118 BPM, polished radio-ready
production, no autotune.
```

Char count: ~230. Plenty of headroom.

**Pop (comma-separated head, then description):**

```text
synth-pop, 80s-inspired, 118 BPM. Euphoric and nostalgic, shimmering analog synths over warm Moog
bass and a punchy drum machine, ethereal female vocal with a reverb tail, polished radio-ready
production, no autotune
```

**Indie folk:**

```text
indie folk, fingerpicked acoustic guitar, warm upright bass,
sparse brushed drums, intimate female vocals with slight rasp,
94 BPM, key of D minor, vintage tube warmth,
no reverb wash, no synths, no drum machines
```

**Trap:**

```text
trap hip-hop, deep 808 sub-bass, hi-hat rolls and triplets,
mumbling melodic flow, 140 BPM, F# minor,
sidechain on pads, modern hyper-compressed mix,
no live guitars, no acoustic instruments
```

## Iteration tips

- **Generate 4 versions** per prompt; A/B compare; refine one variable at a time
- **Reuse exact metadata** across regenerations to maintain vibe (`Track ID: lonelyrobot_v1, A minor, 95 BPM`)
- **Rotate synonyms** if regenerating produces diminishing returns: `gritty → raw → visceral → unpolished`
- **Audio Influence slider** (with upload) and **Style Influence slider** are your fine-tuning knobs in Custom mode. See [advanced.md](advanced.md)
