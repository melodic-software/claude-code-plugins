# Community-validated tips & workflow

Techniques here are **MEDIUM confidence**: multi-source consensus across community guides, YouTube tutorials, Reddit threads, but **not officially documented by Suno**. Effects are real (everyone agrees they work); exact magnitudes are folk wisdom.

**Source standing.** Every source cited here predates v6: these are community findings from the retired models, unverified on v6.

Surface as **opt-in suggestions**, not commands. Default to HIGH-confidence techniques in `style.md` and `lyrics.md`.

**An individual entry may flag itself lower than this header, and that flag wins.** The timing-cue entry below is LOW-MEDIUM; the rung is defined in the confidence ladder in `SKILL.md`.

## Performance shaping (in lyrics)

### Capitalization for vocal pressure

**Effect:** ALL-CAPS turning-point words trigger vocal grit, pressure, intensity spike.

**Use:** strategically on 1-2 words per section, never throughout.

```text
The walls are closing in
PRESSURE IS RISING
And I can't breathe anymore
```

**Don't:** ALL-CAPS the entire chorus. The effect dilutes to no effect.

### Vowel stretching for melisma

**Effect:** Multiple repeated vowels force sustained / melismatic delivery.

**Use:** 3-5 extra vowels = natural sustain. 20+ glitches into digital artifacts.

```text
I love yoooou (4 extra o's)     ← natural melisma
I love yooooooooooooooooooooou (20+) ← glitchy
```

Best on **emotional peak words** in a chorus.

### Ellipsis for breath / pause

**Effect:** `...` produces a natural 0.5-2 second pause.

```text
And then... I realized
The world was... different now
```

Reliable, low-risk. MEDIUM confidence among community sources.

### Hyphenation for staccato

**Effect:** Hyphens between letters force letter-by-letter staccato delivery.

**Use:** rap emphasis, EDM build-ups, single-word punches.

```text
L-i-v-e the moment
W-a-t-c-h me now
```

Don't overuse it. It works as an accent and fails as a default.

### Parenthetical cues for inline directives

**Effect:** Short cues in `()` are interpreted as performance directives, not sung lyrics. Long cues (4+ words) get sung.

**Use:** 1-3 word performance hints inline.

```text
In the shadows (whispered)
The crowd is cheering (echoes)
She's looking at me (softly)
Building, building (building)
```

Reliable. MEDIUM confidence, close to documented behavior.

### Line breaks for melodic separation

**Effect:** Each line ending forces a melodic boundary. Phrases on one line run together.

**Use:** one idea per line, especially in verses.

```text
Bad:  I walked the streets last night and saw a stranger looking at me

Good: I walked the streets last night
      And saw a stranger
      Looking at me
```

**Limit:** the separation a break buys can be too much of a good thing: stacks of very short lines can return with a pause after each one. The fix is a prompt-layer join, applied in the Suno lyrics field only. Bound and evidence: `lyrics.md` "Line breaks cut both ways".

### Manual repetition (vs `(x2)` notation)

**Effect:** `(x2)` after a line is largely ignored. Writing the line twice produces actual repetition.

```text
Bad:   Take me higher (x2)

Good:  Take me higher
       Take me higher, oh

Best:  Take me higher
       (Take me higher)
       Higher than I've ever been
```

Small variation in the second line (parenthetical, ad-lib, descriptor) sounds more natural than literal duplication.

### Inline backing vocals / FX

Where effect tags and inline backing cues go: [lyrics.md](lyrics.md#brackets-vs-parentheses).

### Timing cues

**Effect:** `[at 0:15 vocals enter]`-style cues are reported to nudge timing. **No magnitude is stated here.** See the corpus below for why.

**Use:** for atmospheric intros / outros, not for anything the track depends on.

LOW-MEDIUM confidence. Use structural tags (`[Intro]`, `[Outro]`) as primary control; timing cues as secondary nudge.

**No adherence figure is stated, and none may be added without a citation.** A 2026-08-12 search for a basis for any figure found nothing:

- **In-repo:** `.work/` and `plugins/songwriting/` for `timing cue`, `at 0:15`, `adherence`: nothing sources an adherence figure.
- **Official:** `help.suno.com` articles [5782977](https://web.archive.org/web/20250513204947/https://help.suno.com/en/articles/5782977) (805 chars) and [5782849](https://web.archive.org/web/20260902202656/https://help.suno.com/en/articles/5782849) (1,177 chars), read verbatim on 2026-08-12 (the live URLs now return 404; the links are archived captures); both bodies arrived whole, and neither mentions timestamp cues in the Lyrics box or any adherence rate. That absence is scoped to those two pages, not to Suno's documentation as a whole.
- **Community:** two of the largest public meta-tag references, [Jack Righteous' Suno meta tags guide](https://jackrighteous.com/en-us/pages/suno-ai-meta-tags-guide) (22,687 chars) and [Blake Crosley's Suno guide, v5.5](https://blakecrosley.com/guides/suno) (93,464 chars), carry **zero** occurrences of a `0:1`-style timestamp cue and **zero** occurrences of `70%`. Jack Righteous routes timing problems away from the prompt entirely: *"When timing, balance, cleanup, comping or production precision is the actual problem"* → Studio or DAW.
- r/SunoAI could not be searched from this environment (the search tool refuses `reddit.com`), so the community corpus above is guides only.

**Recheck trigger:** a first-party Suno page documents timestamp cues in the Lyrics box, **or** a community source states a measured adherence rate for them together with its method. Not a date.

## Multilingual lyrics and diacritics

This guidance is **community-empirical, not officially documented by Suno**:

- Prefer one language per section when code-switching. Section-boundary changes are better attested than within-line switching.
- Within-line Spanglish can work, but reports describe it as inconsistent. Treat it as an experiment, not a reliable controller.
- Extend can drift into an unintended language. Re-state the intended language in the new lyrics and review the continuation before building on it.
- Keep standard diacritics in lyrics and titles rather than stripping them defensively. Community reports support accented characters in lyrics, and Suno title display is Unicode-clean; official field behavior is undocumented.
- An accented vowel can act as a stress cue for Spanish pronunciation. This is a community-attested technique, not a guarantee.

## Style-prompt micro-tricks

### Front-load the highest-priority tag

For a terse comma-separated prompt, try leading with genre, then mood; this is a suggestion, not a required order (descriptive v6 prompts cover the six layers in any order, see [style.md](style.md)). That the first tag carries the most weight is rated LOW-MEDIUM, for terse comma-separated prompts only ([power-tips.md](power-tips.md)).

### Use sound descriptors instead of artist names

Artist names are filtered or ignored. Use the sound:

| Want | Use instead |
|------|-------------|
| "like Drake" | `Toronto trap bounce, melancholic melodic flow` |
| "like Billie Eilish" | `whispered female vocals, dark bedroom-pop, sub-bass, sparse production` |
| "like Daft Punk" | `French house, vocoder vocals, filter-house chord stabs, side-chained pump` |
| "like Adele" | `belted female vocals, soulful piano ballad, rich room reverb` |
| "like Skrillex" | `aggressive dubstep, growly wobble bass, vocal chops, half-time drop` |

### Anchor BPM with groove

`128 BPM, four-on-the-floor` reinforces tempo more than `128 BPM` alone. Adherence climbs.

### "Polished radio-ready" vs "lo-fi bedroom"

Two macro-descriptors that cover the production layer for ~80% of pop / rock prompts:

- `polished radio-ready production`: clean, compressed, modern, balanced
- `lo-fi bedroom production`: warm, intimate, slightly muddy, low-budget feel

## Iterative workflow tips

### 1. Generate 4 versions per prompt

Variance is high. First generation is rarely best. A/B compare across 4 to find the keeper.

### 2. A/B test one variable at a time

Don't change three things at once. Change mood or instrumentation or BPM, regenerate, compare. Document what helped.

### 3. Stem-first workflow for production

Generate full track → Auto Split stem export (up to 12 stems; Pro / Premier) → polish in Logic / Ableton / Pro Tools. Suno is great at the rough mix; external DAW is great at the final 10%.

### 4. Persona library for cross-project consistency

Save favorite vibe templates as Personas. When you find a Voice + style combo that works, "Make Persona" and reuse across the next 5-10 songs to maintain coherent project sound.

### 5. My Taste training

Vote thumbs up / down on early generations. After 50-100 votes, default model behavior shifts toward your preferences. Free tier. Costs nothing.

### 6. Custom Model curation (Pro / Premier)

Train Custom Models only on tracks you own and that share a coherent sound. Mixing a synth-pop track and a metal track in the same training set gives you a confused average.

### 7. Replace Section over full regeneration

If verse 2 is the only weak section, use Replace Section (Pro / Premier). Keeps the rest. Cheaper than generating 8 full songs hoping one has both verse 1 and verse 2 right.

### 8. Extend strategically with structural tags

When extending: put `[Bridge]`, `[Outro]`, `[Chorus: ...]` in the new lyrics field. Suno reads the structural tag and shapes the extension to match.

### 9. Reuse exact metadata for sequels

For a sequel-sounding follow-up: reuse exact mood + key + BPM + production tags. Change only topic/lyrics.

### 10. Voice cloning prep

**MEDIUM confidence, community-derived; Suno does not publish a recommendation for clip count or target length.** One continuous 90-120s acapella clip covering the full dynamic range, same mic, room and distance throughout. Do not substitute three separate clips: community reports say Suno's auto-selection favors the most-frequent dynamic, so variety inside one clip beats several flat-dynamic ones. Full detail, with the mechanism, in [voices.md](voices.md#best-practice-recording-session).

## When to stop iterating

If after 5 regenerations and 3 variable changes the output still misses, the underlying genre/mood/instrumentation triangle may be inconsistent. Examples:

- "country trap with classical violin": pick one direction
- "aggressive lullaby": pick energetic or soft
- "ambient drum'n'bass": pick still or fast

Rebuild the prompt around the six layers. Sometimes the issue isn't the prompt's wording. The user is asking for something incoherent.
