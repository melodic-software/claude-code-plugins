# Style lane: full reference

The style prompt tells Suno **what kind of song to make**. **Ours:** in the Styles field, describe the song in natural language built from specific musicians' descriptors: short phrases and clauses work, and a comma-separated head followed by description is still acceptable. No source has tested whether full sentences beat a tag list, so claim neither. For a Simple-mode description or a free-text create request, write one or two plain sentences built from the same layers, and name any reference input the user has (a library song, an upload, an image). Which route fits a request: [Generation settings](../SKILL.md#generation-settings).

- **Pointer**: when checking how v6 reads style prompts, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) live; correlate with the Custom Mode section of Suno's [llms.txt](https://suno.com/llms.txt), last updated before v6.

A `style` request returns the finished style text. What happens next when Suno tools are connected: [Acting in Suno](../SKILL.md#acting-in-suno).

## Settings that keep the style as written

Every order and count rule in this file assumes the prompt is used as written: Variety at its keep-as-written end, the model and Max Mode chosen per [Generation settings](../SKILL.md#generation-settings), and no magic wand ([Magic wand and My Taste](#magic-wand-and-my-taste)). To explore around a prompt, raise Variety before rewording by hand.

## Character budgets

**Ours:** spend the style budget on the six layers and a few negatives, critical words first, so nothing that matters sits near the field's cap. The lyrics budget, about 3,000 characters, lives in [lyrics.md](lyrics.md#best-practices).

With Suno tools connected, the create tool's schema or its validation error gives the live limit. On a paste-only path, read the guide below; it reports that a paste past a field's cap loses its tail without warning, which is one more reason to front-load.

- **Pointer**: when budgeting style, Exclude or lyrics length on a paste-only path, fetch [hookgenius character limits](https://hookgenius.app/learn/suno-character-limits/) live; no Suno docs page covers field limits.

## The six layers

Our framework: cover genre, mood, instrumentation, vocals, BPM and production. They are a checklist of what to include, not a required format or order: each layer can be a phrase, a clause, or a term in a comma-separated head. Front-loading carries its own label in [power-tips.md](power-tips.md#tag-order).

- **Pointer**: when the user needs more vocabulary than the lists below, fetch the matching section of the [Music Glossary](https://help.suno.com/en/articles/9010177) live: [Genres & Styles](https://help.suno.com/en/articles/9010177#genres_styles), [Instrumentation & Texture](https://help.suno.com/en/articles/9010177#instrumentation_texture), [Vocal Techniques](https://help.suno.com/en/articles/9010177#vocal_techniques), [Tempo & Rhythm](https://help.suno.com/en/articles/9010177#tempo_rhythm), [Melody & Harmony](https://help.suno.com/en/articles/9010177#melody_harmony), [Production & Effects](https://help.suno.com/en/articles/9010177#production_effects), [Advanced Concepts](https://help.suno.com/en/articles/9010177#advanced_concepts) or [Tips for Using Musical Terms in Prompts](https://help.suno.com/en/articles/9010177#tips_for_using_musical_terms_in_prompts).

### Layer 1: Genre / subgenre

**Specific, not generic.** `pop` alone names no era or palette; `synth-pop, 80s-inspired` names both.

Good: `nu-disco`, `dream-pop`, `Nashville country`, `boom bap hip-hop`, `vapor-soul`, `Berlin minimal techno`, `bossa nova jazz`, `neo-soul`, `post-punk revival`, `K-pop ballad`

**Lead with one anchor genre; add at most one accent.** Three or more stacked genres is the pitfall. MEDIUM: two community guides, observed pre-v6; sources in [power-tips.md](power-tips.md#genre-fusion-anchor-and-accent). For a precisely written fusion, use the flagship model; for open-ended blending or surprise, use the exploratory model ([Generation settings](../SKILL.md#generation-settings)).

- **Pointer**: when the user wants a deliberate blend, fetch [What's new in v6?](https://help.suno.com/en/articles/13924801) live for the exploratory model's role, the [v6 FAQ](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?" (its item on creating from a mix of inspirations), and the glossary's [Tips for Using Musical Terms in Prompts](https://help.suno.com/en/articles/9010177#tips_for_using_musical_terms_in_prompts) for a blend example.

### Layer 2: Mood

**2-3 related words.** A long list of clashing moods gives no single direction.

Good: `nostalgic and hopeful`, `dark and brooding`, `euphoric, triumphant`, `melancholic, intimate`

Avoid: `happy sad angry triumphant melancholic dreamy aggressive contemplative joyful`

### Layer 3: Instrumentation

**Specific instruments, not categories.** `guitar` leaves the texture open; `fingerpicked nylon-string acoustic guitar` names it.

| Generic (avoid) | Specific (use) |
|-----------------|----------------|
| guitar | fingerpicked acoustic guitar / palm-muted distorted electric / clean single-coil electric |
| drums | brushed jazz drums / 808 trap drums / four-on-the-floor kick / breakbeat |
| bass | upright walking bass / analog sub-bass / slap bass / fretless / fuzz bass |
| synth | warm analog pad / shimmering supersaws / glassy FM bell / wobble bass |
| piano | tine electric piano / grand piano with felt damper / honky-tonk upright |

### Layer 4: Vocal direction

**Acoustic descriptors, not value words.** `amazing`, `epic`, `beautiful`, `incredible`, `perfect` and `stunning` carry no musical information; use timbre words such as `breathy female vocals with slight rasp`.

Good: `breathy`, `raspy`, `intimate`, `belted`, `airy`, `warm`, `nasal`, `chesty`, `head-voice`, `falsetto`, `whispered`, `growled`, `polished`, `lo-fi`, `pitched-up`, `pitch-corrected`, `dry`, `reverb-soaked`

**Ours:** set the singer's gender with the form's vocal gender control, or the create tool's gender parameter when the tool lists one, and keep timbre words in Styles ([advanced.md](advanced.md#advanced-options)). With a Voice active, vocal descriptors follow [voices.md](voices.md#critical-rule-drop-conflicting-descriptors).

- **Pointer**: when deciding where gender and voice-style words go, fetch [Can I choose the gender of the singer in my song?](https://help.suno.com/en/articles/10153473) live.

### Layer 5: BPM (numeric)

**Ours:** write the tempo as a number (`128 BPM`, `95 BPM`, `174 BPM`), as a term or inside a clause (`a steady 95 BPM groove`). Pairing it with a groove word: [tips.md](tips.md#anchor-bpm-with-groove). Default tempos per genre: [genre-taxonomy.md](genre-taxonomy.md) and the genre templates ([pop](../templates/pop.md), [lofi](../templates/lofi.md), [trap](../templates/trap.md) and their siblings).

### Layer 6: Production / mix

The final layer paints the **acoustic environment**, what makes a track sound "polished" vs "lo-fi" vs "vintage".

| Style | Descriptors |
|-------|-------------|
| Lo-fi | `vinyl crackle, tape hiss, warm saturation, muffled drums` |
| Hi-fi | `crystal clear, polished mix, dynamic range, tight compression` |
| Vintage | `80s cassette warmth, analog tube saturation, reel-to-reel echo` |
| Modern | `ultra clean, spatial audio, hyper-compressed, sidechain pump` |

**Combinable:** `modern hi-fi with subtle vinyl crackle`.

**Effect descriptors:**

- **Reverb / space**: `cathedral reverb`, `slapback delay`, `infinite tail`, `intimate room mic`, `plate reverb`, `spring reverb`
- **Compression / dynamics**: `heavy sidechain compression`, `subtle distortion on guitars`, `pumping bass`, `gated reverb`
- **Layering**: `layered whispers`, `filtered percussion swell`, `ambient pads underneath`
- **Tonal character**: `dusty`, `sub-bass`, `glassy`, `warm`, `analog warmth`, `gritty`, `polished`

## Tag count

**Ours:** start from 5-8 specific descriptors across the layers. Set Variety to its keep-as-written end whenever the count or order must hold.

- **Pointer**: when deciding whether submitted tags will stand as written, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) "What does the Variety slider do?" live.

## Negative prompts

**Ours:** keep negatives few, make each name one specific element (`no electric guitar`, not `no guitar`), and pair each with the positive you want instead (`piano only, no guitar`). Where each kind goes:

- **Style prompt, inline `no X`:** song-wide negatives; our primary placement. When Suno tools are connected and the create tool lists no exclude parameter, this is the only route.
- **Exclude field:** the song-wide fallback when an inline negative is ignored. Enter bare nouns (`drums`, `synthesizers, pitch correction`, `electric guitar`), not `no drums` or `exclude electric guitar`, because the field already names what to leave out. With Suno tools connected, pass it only when the create tool lists an exclude parameter.
- **Per-section override in the lyrics:** section-scoped exclusions (`[Verse: piano only, no drums]`); see [lyrics.md](lyrics.md).

```text
no vocals, no pitch correction, no reverb wash, dry mix
```

Inline negatives in the style prompt: LOW-MEDIUM, one community guide (the hookgenius page above, v6-era), which also rates them below positive direction. That is why the pairing comes first.

- **Pointer**: when locating the Exclude field or checking what it takes, fetch [How do I exclude elements of a song?](https://help.suno.com/en/articles/3161921) live.

## Key, time signature, groove

<!-- ordinal note-value notation in table trips the spell-checker --><!-- spellchecker:off -->
| Parameter | Syntax | Vocabulary |
|-----------|--------|------------|
| Key | `key of D minor`, `A minor`, `Bb major` | [Melody & Harmony](https://help.suno.com/en/articles/9010177#melody_harmony) |
| Time signature | `4/4`, `3/4`, `7/8` | [Advanced Concepts](https://help.suno.com/en/articles/9010177#advanced_concepts) |
| Groove / feel | `swing`, `shuffle`, `half-time`, `triplet feel`, `straight 8ths` | [Tempo & Rhythm](https://help.suno.com/en/articles/9010177#tempo_rhythm) |
<!-- spellchecker:on -->

**Key with mood.** Name the key beside the mood in the Style field (`melancholic indie folk, A minor key`). MEDIUM, observed pre-v6: two community guides (sunoaiwiki.com, "How to Specify Chord Progressions in Suno AI"; solfej.io, "Suno AI Chord Progressions: How to Specify Chords in Suno") report that this keeps a take nearer the intended key, and that sad or melancholic moods lean minor while bright ones lean major. No source rates time-signature or groove adherence, so this skill states none. After a take, check its key and tempo against the prompt ([Acting in Suno](../SKILL.md#acting-in-suno)).

## Magic wand and My Taste

**Ours:** write the full style ourselves whenever the user wants a prompt that reproduces. When the style text must stay as written, skip the magic wand on the Styles box (or turn My Taste off), keep Variety at its keep-as-written end, and if the form shows a Personalize toggle, leave it off. If the user runs the wand, review its expansion before generating and strip anything that fights the brief, including vocal descriptors while a Voice is active. This skill relies on no vote count and no default-model shift from My Taste.

- **Pointer**: when deciding whether to use the wand, or how to turn My Taste off, fetch [My Taste](https://help.suno.com/en/articles/11362561) live.
- [My Taste](https://help.suno.com/en/articles/11362561) and [suno.com/pricing](https://suno.com/pricing) "Compare Suno plans" (the "Magic Song Descriptions" row) disagree on whether the Styles magic wand is on the Free plan.

## Names and moderation

**Ours:** default style prompts use generic sound words. A brand or gear name appears only as an optional knob value the user asked for, and it is the first thing to strip when a generation is blocked. Never put an artist's or any person's name in the style; translate it into sound descriptors ([tips.md](tips.md#use-sound-descriptors-instead-of-artist-names)).

- **Pointer**: when a style prompt is blocked, or names an artist, brand or trademark, fetch [Does Suno moderate songs?](https://help.suno.com/en/articles/3198209) live.

## Worked examples

Full style prompts per genre live in the templates: [pop](../templates/pop.md), [folk](../templates/folk.md), [trap](../templates/trap.md) and the other genre files beside them.

## Iteration tips

- **One Create, then judge.** Judge the takes from one Create before running another, and change one variable at a time when you do. The loop and when to stop: [troubleshoot.md](troubleshoot.md#regeneration-strategy).
- **Reuse the tags that worked.** Keep the same mood, key, BPM and production tags across regenerations; no ID token is needed.
  - **Pointer**: when remaking a library song with changes, fetch [Can I change the voice or lyrics in my song?](https://help.suno.com/en/articles/2417409) live.
- **Sliders.** Tune adherence with the Create form's sliders; our starting points are in [advanced.md](advanced.md#creative-sliders).
