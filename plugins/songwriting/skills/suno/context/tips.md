# Tips: opt-in micro-tricks

Surface these as **opt-in suggestions**, not commands. Lead with the documented route (glossary vocabulary in the style prompt, section labels and overrides in [lyrics.md](lyrics.md)) and offer a trick from this file on top of it.

Entries default to **MEDIUM**: two or more community sources agree and no first-party page covers the topic. **An entry that flags itself differently wins**: parenthetical directives, for example, are CONTESTED on v6. The rungs are defined in [Confidence flags](../SKILL.md#confidence-flags). Entries marked **Ours** are house craft, off the ladder, with no claim about how Suno behaves. When checking which models are current, read [13924481](https://help.suno.com/en/articles/13924481) "What happens to old Suno models?" live.

## Performance shaping (in lyrics)

**Ours: documented vocabulary first.** Name the technique in words before reaching for a typographic trick: a melismatic hold, a belt, falsetto, staccato, a crescendo into the chorus, written in the style prompt or the section's bracket override. Vocabulary: [9010177](https://help.suno.com/en/articles/9010177) "Vocal Techniques" and "Dynamics & Expression". The tricks below are a second layer.

### Capitalization for vocal pressure

**Effect:** capitals on a turning-point word push harder, more pressured delivery on that word. CONTESTED. One community test on v6 supports caps on stressed words; one v6 guide advises against them because they come out shouted. The size of the effect is unmeasured.

**Use (ours):** one or two words per section, never a whole chorus.

```text
The walls are closing in
And the PRESSURE keeps RISING
And I can't breathe anymore
```

### Vowel stretching for melisma

**Effect:** repeated vowels draw out a sustained or melismatic note. 3-5 extra vowels read as a natural hold; 20 or more tend to glitch into artifacts. MEDIUM, observed pre-v6, untested on v6.

**Use:** on emotional peak words in a chorus, when that word itself must hold. For a run across the line, name "Melisma" or "Vocal Run" first.

```text
I love yoooou                     ← natural hold
I love yooooooooooooooooooooou    ← glitch risk
```

### Ellipsis for breath / pause

**Effect:** `...` inside a line gives a breath or a short pause. MEDIUM, observed pre-v6, untested on v6.

```text
And then... I realized
The world was... different now
```

### Hyphenation for staccato

**Effect:** hyphens between letters give clipped, letter-by-letter delivery. MEDIUM, observed pre-v6, untested on v6.

**Use:** name "staccato" in the section override first. Hyphenate for rap emphasis, EDM build-ups and single-word punches. It works as an accent and fails as a default.

```text
L-i-v-e the moment
W-a-t-c-h me now
```

### Delivery cues: brackets first

**Parenthetical directives are CONTESTED on v6** (LOW-MEDIUM at most): v6-era community references report that an instruction in parentheses gets sung, often as a backing vocal.

**Use (ours):** put a short delivery cue in the section's bracket override, and keep parentheses for words that should be sung as backing vocals or echoes.

```text
[Verse 2: whispered, close and intimate]
In the shadows I wait
The crowd is calling (calling)
```

Where brackets and parentheses go in full: [lyrics.md](lyrics.md#brackets-vs-parentheses).

### Line breaks for melodic separation

**Effect:** each line ending marks a melodic boundary; phrases on one line run together. MEDIUM, observed pre-v6, not confirmed on v6.

**Use:** one idea per line, especially in verses.

```text
Bad:  I walked the streets last night and saw a stranger looking at me

Good: I walked the streets last night
      And saw a stranger
      Looking at me
```

**Limit:** the separation a break buys can be too much of a good thing: stacks of very short lines can return with a pause after each one. The fix is a prompt-layer join, applied in the Suno lyrics field only. Bound and evidence: `lyrics.md` "Line breaks cut both ways".

### Manual repetition (vs `(x2)` notation)

**Effect:** `(x2)` after a line is largely ignored; writing the line twice gives real repetition. MEDIUM, observed pre-v6, untested on v6.

```text
Bad:   Take me higher (x2)

Good:  Take me higher
       Take me higher, oh

Best:  Take me higher
       (Take me higher)
       Higher than I've ever been
```

Small variation in the second line (a backing echo, an ad-lib, a changed word) sounds more natural than literal duplication.

### Punctuation as rhythm notation

**Ours:** punctuate the Suno lyrics field for the singer's breath, not only for grammar. Put a comma where the phrase should breathe and end the line where the phrase should close.

## Style-prompt micro-tricks

When the exact style wording matters (a tested tag set, a sequel), set the generation settings to keep it as written first: [Generation settings](../SKILL.md#generation-settings).

### Use sound descriptors instead of artist names

**Ours:** never put an artist's or any person's name in any field; describe the sound instead. Why a named prompt can be blocked: [3198209](https://help.suno.com/en/articles/3198209) "Does Suno moderate songs?".

| Want | Use instead |
|------|-------------|
| "like Drake" | `Toronto trap bounce, melancholic melodic flow` |
| "like Billie Eilish" | `whispered female vocals, dark bedroom-pop, sub-bass, sparse production` |
| "like Daft Punk" | `French house, vocoder vocals, filter-house chord stabs, side-chained pump` |
| "like Adele" | `belted female vocals, soulful piano ballad, rich room reverb` |
| "like Skrillex" | `aggressive dubstep, growly wobble bass, vocal chops, half-time drop` |

For an artist not in the table, run the `research` action.

### Steer by reference instead of by name

**Ours:** when the user has a reference they have the rights to use (a Suno song, a playlist, an upload), attach it as an input instead of naming an artist. What a prompt can take as input: [13924481](https://help.suno.com/en/articles/13924481) "Can I give v6 multiple directions at once?". With Suno's tools connected, attach the library song or upload directly ([Acting in Suno](../SKILL.md#acting-in-suno)).

### Anchor BPM with groove

**Ours:** pair the number with a groove word: `128 BPM, four-on-the-floor`, not `128 BPM` alone. Tempo and groove vocabulary: [9010177](https://help.suno.com/en/articles/9010177) "Tempo & Rhythm".

MEDIUM: community guides report that pairing the number with a groove word lands the tempo more often. No rate is published, and the pairing is not a tempo lock.

### "Polished radio-ready" vs "lo-fi bedroom"

**Ours:** two production-layer shorthands that cover many pop and rock prompts:

- `polished radio-ready production`: clean, compressed, modern, balanced
- `lo-fi bedroom production`: warm, intimate, slightly muddy, low-budget feel

## Iterative workflow tips

### 1. One Create, then judge

**Ours:** judge every take a Create returns before running another. Run another Create only when no take is a keeper and the plan's credits allow it. When the failure is local, prefer a targeted edit (tip 4). Credits, model choice and Max Mode as an alternative to more re-rolls: [Generation settings](../SKILL.md#generation-settings). The full loop, one variable at a time and when to stop: [troubleshoot.md](troubleshoot.md#regeneration-strategy).

### 2. A reusable template for a multi-song set

**Ours:** for songs that should sound related, save the winning song's setup as a reusable template and reuse it across the set. Keep a Voice (a singer's voice) apart from a saved style. [11362433](https://help.suno.com/en/articles/11362433) "Does Voices replace Personas?" and [3484161](https://help.suno.com/en/articles/3484161) "What are Personas?" disagree on where Personas live in Create, so check the live form.

### 3. Custom Model curation

What a Custom Model takes and who can build one: [11362497](https://help.suno.com/en/articles/11362497) "Using Custom Models". Our curation rule: [voices.md Custom Models](voices.md#custom-models).

### 4. Repair the weak section, not the song

**Ours:** when one section is weak, repair that section rather than re-rolling the whole song. Routes:

- Replace one section: [3271873](https://help.suno.com/en/articles/3271873) "Can I replace a section of a song?", and the Song Editor's [6141505](https://help.suno.com/en/articles/6141505) "Replace a Section".
- Plain-language section edits and single-lyric swaps: [13924481](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn’t before?".
- Whole-song Edit Lyrics, which makes new songs from this one, keeps the original, and may shift the music: [15021953](https://help.suno.com/en/articles/15021953) "How do I edit the lyrics in an existing song?".

With Suno's tools connected, run the section edit yourself when the tool list has one ([Acting in Suno](../SKILL.md#acting-in-suno)).

### 5. Reuse exact metadata for sequels

**Ours:** for a sequel-sounding follow-up, reuse the exact mood, key, BPM and production tags and change only the topic and lyrics. Keep the style text as written ([Generation settings](../SKILL.md#generation-settings)). To carry a song's setup over in one step: [2417409](https://help.suno.com/en/articles/2417409) "Can I change the voice or lyrics in my song?". With Suno's tools connected, read the source song's tempo and key through song analysis when the tool list offers it, instead of asking the user.

### 6. Voice cloning prep

Recording a Voice: [voices.md](voices.md#best-practice-recording-session).

### 7. Acting in Suno

With Suno's tools connected, act instead of describing clicks: [Acting in Suno](../SKILL.md#acting-in-suno).
