# Lyrics lane: full reference

The Lyrics field takes a structured lyric sheet: section labels mark the parts of the song, and short bracket directions shape each part. It is not a prose-prompt field: describe the song in the style field ([style.md](style.md)), not here. This file owns the Lyrics field: the tags and how each is sourced, per-section overrides, the length budget, multilingual lyrics, Suno's lyric tools and revising after generation. Performance tricks inside a lyric line (caps, vowel stretch, ellipsis) live in [tips.md](tips.md#performance-shaping-in-lyrics).

Rungs are defined in [Confidence flags](../SKILL.md#confidence-flags). **Ours** marks house craft, off the ladder, with no claim about how Suno behaves.

## Where the lyric sheet goes

**Ours:** a tagged lyric sheet goes in the Create form's Lyrics field. Name the view by that field, not by a mode label ([advanced.md](advanced.md#create-modes) records the label conflict). Put each section label on its own line at the start of its section, with the sung lines below it.

- **Pointer**: when naming the view that shows the Lyrics field, fetch [How do I edit the lyrics in an existing song?](https://help.suno.com/en/articles/15021953) live.
- **Pointer**: when deciding whether Suno reads section labels, fetch the [Lyrics improvements release note](https://suno.com/release-notes/lyrics-improvements-on-web) "Real writing environment" live; no help article covers structure labels. For what each structure term means, fetch the [Music Glossary](https://help.suno.com/en/articles/9010177#song_structure) "Song Structure" live.

**Ours:** when the user has no lyrics, describe the structure in words in a Simple description ("verse-chorus-verse with an extended bridge"). When they bring lyrics, use the Lyrics field.

- **Pointer**: when giving structure without lyrics, fetch [Make a song in Simple Mode](https://help.suno.com/en/articles/2462273), the [lyrics generator page](https://suno.com/tools/lyrics-generator) "Verse, chorus, bridge: give your lyrics a shape" and the [Music Glossary](https://help.suno.com/en/articles/9010177#tips_for_using_musical_terms_in_prompts) "Tips for Using Musical Terms in Prompts" live.

With Suno's tools connected, the finished lyric sheet is the lyrics input of the create, Edit Lyrics or section-edit call. Keep it in the exact form the field takes: labels on their own lines, no Markdown fences inside the field. When and how the agent acts: [Acting in Suno](../SKILL.md#acting-in-suno).

## How each tag is sourced

Templates and other spokes point here and restate no rung.

1. **Section names** (Verse, Chorus, Bridge, Pre-Chorus, Intro, Outro, Hook, Refrain, Break, Drop) are Suno's own vocabulary: [Music Glossary](https://help.suno.com/en/articles/9010177#song_structure) "Song Structure".
2. **Bracketed section labels** in the Lyrics field have first-party examples: [Making a song 101](https://suno.com/making-a-song-101) shows a bracketed `[Verse]`, and the lyrics editor adds structure labels ([release note](https://suno.com/release-notes/lyrics-improvements-on-web) "Real writing environment"). No help article documents the bracket syntax.
3. **Every other bracket tag** (vocal, instrument, mood, dynamics and ending tags) and the `[Section: descriptors]` override are community-attested: **MEDIUM, v5-era, not re-verified on v6**. The pipe form of the override is **LOW-MEDIUM** (one source).

Placement, community-rated, v5-era, not re-verified on v6:

- A structural label on its own line reads as structure: **MEDIUM** ([Blake Crosley's guide](https://blakecrosley.com/guides/suno#structural-tags), [HookGenius formatting guide](https://hookgenius.app/learn/suno-lyrics-formatting/) "Common Mistakes", [HookGenius metatags reference](https://hookgenius.app/learn/suno-metatags-complete-list/) "Where do I put metatags in Suno?").
- A tag placed mid-line gets sung as a lyric: **LOW-MEDIUM**. The sources disagree for delivery tags: the HookGenius formatting guide says a tag off its own line fails, and the metatags reference allows delivery tags inline.
- **Ours:** keep every tag on its own line, which is safe under either reading, and test a community tag on the current model before building a song around it.

**Ours:** use a tier-3 tag or override when the request asks for the effect it gives, such as section-level instrumentation, dynamics or a whispered verse. Never add one to a request that did not ask for that effect.

## Section labels

| Label | Tier | Ours: how to use it |
|-------|------|---------------------|
| `[Intro]` | 1-2 | Keep it sparse or instrumental |
| `[Verse]`, `[Verse 1]`, `[Verse 2]`, `[Verse 3]` | 1-2 | Change the lyric each time; number verses when the melody should vary between them |
| `[Pre-Chorus]` | 1-2 | Two to four lines that raise energy into the chorus |
| `[Chorus]` | 1-2 | The hook. Write its lyric out under every `[Chorus]` (see [Best practices](#best-practices)) |
| `[Hook]` | 1-2 | Use when the song has a short repeated phrase but no full chorus |
| `[Refrain]` | 1-2 | Use when one line closes each verse instead of a separate chorus |
| `[Bridge]` | 1-2 | Place before the last chorus; strip it back or change the angle |
| `[Break]` | 1-2 | A gap before a return (see [Gaps and breathing room](#gaps-and-breathing-room)) |
| `[Drop]` | 1-2 | Electronic genres; put a `[Build]` before it |
| `[Outro]` | 1-2 | Close with `[End]` or `[Fade Out]` on the last line |
| `[Post-Chorus]`, `[Breakdown]`, `[Build]`, `[Build-Up]`, `[Interlude]` | 3 | Names only |
| `[End]`, `[Fade Out]`, `[Fade In]` | 3 | `[End]` for a hard stop, `[Fade Out]` as the last line for a fade |
| `[Instrumental Break]`, `[Guitar Solo]`, `[Piano Solo]`, `[Drum Solo]`, `[Bass Solo]`, `[Saxophone Solo]`, `[Synth Solo]` | 3 | An instrumental passage inside a sung song |
| `[Spoken Word]` | 3 | A spoken passage inside a sung song |

Tier-3 labels are listed in [Blake Crosley's guide](https://blakecrosley.com/guides/suno#structural-tags) (compiled on v5.5 and earlier) and the [HookGenius formatting guide](https://hookgenius.app/learn/suno-lyrics-formatting/) "What bracket tags does Suno actually recognize?": MEDIUM, community-attested pre-v6, not re-verified on v6.

**Ours:** for a precise fade, apply it in the Song Editor after generation; the lyric fade tags are the community route.

- **Pointer**: when a fade is wanted, fetch [How to Use: Song Editor](https://help.suno.com/en/articles/6141505) "Fade In / Fade Out" live.

**Ours:** for a whole song with no vocals, use the Create form's Instrumental switch (or the word "instrumental" in a Simple description), not a tag. `[Instrumental]` or `[Melodic Instrumental]` in the Lyrics field is a community fallback only: LOW-MEDIUM, one source. For a finished song with an unwanted vocal, remove the vocal stem instead.

- **Pointer**: when the user wants no vocals, fetch the [instrumental generator page](https://suno.com/tools/instrumental-generator) FAQ "How do I make a song without vocals?" live. For a finished song, fetch [suno.com/tools/vocal-remover](https://suno.com/tools/vocal-remover) live.

**Ours:** for a fully spoken piece (narration, a story, a spoken intro), route to Speech (beta) rather than writing `[Spoken Word]` over a whole song.

- **Pointer**: when the whole piece is spoken, fetch [What is Suno Speech (beta)?](https://help.suno.com/en/articles/14617089) "Advance Mode" live; correlate with the [Speech (beta) release note](https://suno.com/release-notes/introducing-speech-beta).

### Gaps and breathing room

**Ours:** do not cram lyrics wall to wall. Leave deliberate room between sections with a gap label: `[Break]`, `[Silence]`, or an `[Instrumental Break: ...]` that names what plays. Describe the gap; do not count it in bars or seconds inside the bracket. For a gap of a set length in a song that already exists, use the Song Editor ([power-tips.md](power-tips.md#structural-gaps-in-an-existing-song)).

```text
[Verse 1]
First narrative beat
Second line landing the image

[Instrumental Break: synth solo, layered leads]

[Pre-Chorus]
Tension building
```

## Vocal and dynamics tags

**Ours:** set the singer's gender for the whole song with the Vocal Gender control plus voice words in the Style field. Use `[Male Vocal]` or `[Female Vocal]` only to switch singers section by section, as in a duet (MEDIUM). An androgynous request goes in Style wording. With Suno's tools connected, pass gender or instrumental as the create call's own option when the tool lists one.

- **Pointer**: when choosing the singer's gender, fetch [Can I choose the gender of the singer in my song?](https://help.suno.com/en/articles/10153473) live.

**Delivery tags we use**, each on its own line before the lines it shapes: `[Duet]`, `[Choir]`, `[Harmony]`, `[Backing Vocals]`, `[Whisper]`, `[Ad-lib]`, `[Humming]`, `[Spoken Word]`. MEDIUM, community-listed in [Blake Crosley's guide](https://blakecrosley.com/guides/suno#vocal-tags) (v5.5-era) and the [HookGenius formatting guide](https://hookgenius.app/learn/suno-lyrics-formatting/); not re-verified on v6. For the long tail (rap flows, registers, intensity words), fetch the [HookGenius metatags reference](https://hookgenius.app/learn/suno-metatags-complete-list/#vocal-delivery) "Vocal Delivery" live (v5-era).

**Ours:** a technique word (raspy, breathy, falsetto, belted, vibrato) works best in the Style field or a section override, not as a standalone tag: `[Verse: whispered, breathy]`.

- **Pointer**: when choosing vocal vocabulary, fetch the [Music Glossary](https://help.suno.com/en/articles/9010177#vocal_techniques) "Vocal Techniques" live.

**Dynamics tags**, on their own line as section markers: `[Crescendo]`, `[Decrescendo]`, `[Silence]` ([Blake Crosley's guide](https://blakecrosley.com/guides/suno#dynamic-and-production-metatags)) and `[Swell]` ([HookGenius metatags reference](https://hookgenius.app/learn/suno-metatags-complete-list/#structure)). MEDIUM, v5-era, not re-verified on v6. Production words such as reverb, echo and distortion go in the Production axis of a section override, never as standalone tags.

- **Pointer**: when choosing dynamics or effect vocabulary, fetch the [Music Glossary](https://help.suno.com/en/articles/9010177#dynamics_expression) "Dynamics & Expression" and "Production & Effects" live.

## Per-section style overrides (the lyrics field as a second style channel)

The global style prompt sets the song's character. Per-section overrides in the Lyrics field direct **dynamics, instrumentation and production section by section**, which is how a song gets verse-chorus contrast, a stripped bridge and a bigger final chorus.

**Confidence:** colon form MEDIUM, community-attested, v5-era, not re-verified on v6; pipe form LOW-MEDIUM, one v6-era source ([Blake Crosley's guide](https://blakecrosley.com/guides/suno#parameterized-metatags) for the colon form; [HookGenius v6 guide](https://hookgenius.app/learn/suno-v6-guide/) for the pipe form). No help article documents the override form.
A second, independent community guide, the v5-era [Suno Field Guide](https://github.com/mttkllr/suno-field-guide), also uses the colon form.

### Syntax

Both forms go on the `[Tag]` line itself:

```text
[Verse: whispered, acoustic guitar only]
[Bridge | dark | introspective | sparse]
[Chorus: belted, layered harmonies, full band]
```

- `[Tag: descriptor, descriptor]`: colon and comma list. MEDIUM. Prefer this form.
- `[Tag | descriptor | descriptor]`: pipe-separated. LOW-MEDIUM, one v6 source.

The sources do not all agree: the HookGenius formatting guide advises keeping the tag simple and putting directions in parentheses on the next line ("Song ignores structure tags"). This skill leads with the bracket override because parenthetical directives are contested on v6 ([Brackets vs Parentheses](#brackets-vs-parentheses)).

### What you can override per section

<!-- ordinal note-value notation in table trips the spell-checker --><!-- spellchecker:off -->
| Axis | Examples |
|------|----------|
| **Instrumentation** | `piano only`, `no drums`, `full band`, `add strings`, `acoustic guitar only`, `add saxophone solo`, `808s and hi-hats only` |
| **Dynamics** | `quiet`, `building`, `explosive`, `stripped`, `intense`, `whispered`, `belted` |
| **Production** | `dry mix`, `heavy reverb`, `echo on the last line`, `lo-fi`, `tape saturation`, `distorted`, `gated drums` |
| **Vocal** | `whispered`, `harmonized`, `double-tracked`, `gang vocals`, `solo voice`, `melismatic`, `staccato` |
| **Energy / mood** | `dark`, `triumphant`, `melancholic`, `aggressive`, `intimate`, `cinematic` |
| **Tempo feel** | `half-time feel`, `double-time`, `swing`, `straight 8ths` |
<!-- spellchecker:on -->

### Working example: full song with section overrides

```text
[Intro: ambient pad, no rhythm]

[Verse 1: piano only, no drums, intimate]
First narrative beat, vocals carry it
Quiet, conversational, single-mic feel

[Pre-Chorus: drums enter, building tension]
Energy rising
Energy rising

[Chorus: full band kicks in, distorted guitar lead, gang vocals, big reverb]
THE HOOK
THE HOOK with backing layers

[Verse 2: piano + soft brushed drums, slightly fuller than verse 1]
Second narrative beat
Building from where we were

[Pre-Chorus: drums double, snare rolls]
Energy rising again
Higher this time

[Chorus: bigger than before, double-tracked vocals, layered harmonies]
THE HOOK
THE HOOK explosive

[Bridge: stripped to vocals + acoustic guitar, dry mix, no reverb]
Most vulnerable moment
Reveal

[Chorus: everything, key change up a step, choir backing]
THE HOOK
THE HOOK final blowout

[Outro: ambient pad returns, fade]
[Fade Out]
```

### Why this technique matters

- **Solves the dynamics problem**: without overrides, every section tends toward the same density
- **Cheap to apply**: a few characters per section, spent from the lyrics budget ([Best practices](#best-practices)), not the style prompt's
- **Composable with global style**: global = song character, per-section = movement within
- **Direct**: describe what each section should do in the lyrics rather than leaning on a slider to interpret the style text

- **Pointer**: when tuning how closely Suno follows the style text, fetch [How to Use: Creative Sliders](https://help.suno.com/en/articles/6141377) (Style Influence) and the [v6 FAQ](https://help.suno.com/en/articles/13924481) "What does the Variety slider do?" live.

### Keeping overrides effective

- **Keep each override short and specific**: one or two clear changes per section, not a stack of instructions, and do not repeat the global genre, vocal and production direction in every section. LOW-MEDIUM ([Jack Righteous meta-tags guide](https://jackrighteous.com/en-us/pages/suno-ai-meta-tags-guide) "What not to do"; HookGenius formatting guide "Song ignores structure tags").
- **Name an audible behavior, not a vague adjective**: `[Verse: piano only, no drums]`, never `[Verse: better]`. LOW-MEDIUM ([Jack Righteous meta-tags guide](https://jackrighteous.com/en-us/pages/suno-ai-meta-tags-guide) "What not to do").
- **Put the override on the section's own label line**, at the start of the section, never on a lyric line below it. LOW-MEDIUM ([HookGenius metatags reference](https://hookgenius.app/learn/suno-metatags-complete-list/) "Where do I put metatags in Suno?").
- **Ours: keep the override consistent with the global style.** Make each section a specific instance of the song's character, not a different genre: under an electronic dance style, `[Verse: filtered synths only]` rather than `[Verse: acoustic guitar only]`.
- **Ours: fit the override to the section's lyric density.** A sparse arrangement wants fewer, shorter lines; eight dense lines under `[Verse: piano only]` work against it.

### Describe a variation; do not invent a label

**Use recognized section labels, and describe a variation with the colon form rather than inventing a label.** MEDIUM ([HookGenius formatting guide](https://hookgenius.app/learn/suno-lyrics-formatting/) "What bracket tags does Suno actually recognize?"). A non-standard label such as `[Hook Variation]` or `[Emotional Moment]` is read unpredictably.

- Want a synth solo inside a section: `[Instrumental Break: synth solo, layered leads]`, not `[Synth Solo Variation]`
- Want a hook variation: `[Chorus: stripped down, key change up a step]`, not `[Hook Variation]`

### Brackets vs Parentheses

| Syntax | Ours: what it is for | Example |
|--------|----------------------|---------|
| `[Section]` | **Structural label**: a recognized label on its own line | `[Verse]`, `[Chorus]`, `[Bridge]` |
| `[Section: descriptors]` | **Section override**: delivery, arrangement and production for that section, including a short delivery cue | `[Verse: whispered]`, `[Chorus: belted, layered harmonies]` |
| `(text)` | **Sung backing words**: echoes, answers and ad-lib words that should be heard | `(calling)`, `(home, home)` |

**Parenthetical directives are CONTESTED on v6** (LOW-MEDIUM at most): an instruction in parentheses may be sung, often as a backing vocal. **Ours:** put a delivery cue in the section's bracket override, and keep parentheses for words that should be sung. Evidence and the community tests: [tips.md](tips.md#delivery-cues-brackets-first) "Delivery cues: brackets first".

Combine all three for arrangement-level precision:

```text
[Chorus: full band, layered harmonies]
The night is calling (calling)
The night is calling (calling you home)
Take me home (home, home)
```

## Line breaks cut both ways: the short-line edge

Suno phrases at line breaks: each line ending marks a melodic boundary, so "one idea per line" is the default ([tips.md](tips.md#line-breaks-for-melodic-separation)). The same mechanism has a failure edge: **separation is what the break buys, so short lines buy too much of it.** A stack of clipped fragments can return with a pause after each one and a delivery that reads as choppy rather than sung. One mechanism, two directions.

**There is no tested line-length floor.** One community source suggests about 4-8 words per line as a target, not a tested floor (LOW-MEDIUM, v5-era; [HookGenius formatting guide](https://hookgenius.app/learn/suno-lyrics-formatting/) "Should I use line breaks between every line?"). **Ours:** judge each line by whether someone would sing it in one breath: a clause holds, a fragment over-instructs. The one case observed here was a five-line bridge whose lines were fragments rather than clauses.

**The fix lives at the prompt layer, not in the lyric.** Join the lines that should sing as one phrase in the **Suno lyrics field**; the page lyric keeps its artistic lineation. These are two artifacts, the song and the Suno input, and only the second one changes. Nothing here asks a writer to un-write a line.

**Basis.** The line-break mechanism carries its MEDIUM rung and is not rated down. The failure edge and the join fix are `writer-observed, single session (2026-08-12), n=1, not externally corroborated`: one v5.5 session, one section, fixed on regeneration, not re-observed on v6. A v6 community test (Emix v6 review, section 3) found that splitting lines into short fragments did not change vocal timing, so the edge is CONTESTED on v6. What would settle it: the same section joined and un-joined across several generations each, plus one external report of the same edge. Diagnosis and fix steps: [troubleshoot.md](troubleshoot.md#short-line-edge-choppy-delivery-too-much-pause-between-lines) "Short-line edge".

## Hallucinated-lyrics prevention

**Ours:** prevent garbled or invented lines at writing time, then repair a bad line with the narrowest edit ([Revise after generation](#revise-after-generation)). Before submitting:

- Use **clear punctuation** (commas, periods), not run-on phrases
- Keep **rhyme simple** in the lines that must be sung exactly
- Keep **sentences short**, and break a long one across lines
- For a song with no vocals, use the Instrumental switch, not an empty Lyrics field ([Section labels](#section-labels))

## Revise after generation

**Ours:** change the least that fixes the problem, so the rest of the take survives: one lyric, then one section, then the whole song's words. The music may shift with an Edit Lyrics; describe what it created from the call's result and the pointer below. Name which Edit Lyrics is meant: the whole-song one, not the section-level one in the Song Editor. With Suno's tools connected, the agent makes the edit itself when a listed tool covers it ([Acting in Suno](../SKILL.md#acting-in-suno)).

- **Pointer**: when a single line or section needs changing, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?" and [Can I replace a section of a song?](https://help.suno.com/en/articles/3271873) live; the plan gate lives on those pages.
- **Pointer**: when the whole song's words need changing, fetch [How do I edit the lyrics in an existing song?](https://help.suno.com/en/articles/15021953) live. That article and the [Edit Lyrics release note](https://suno.com/release-notes/edit-lyrics) disagree on how much of the original music Edit Lyrics keeps; read both before promising the user anything.

## Lyric tools and moderation

**Ours:** when the lyric editor offers a lyric-model choice, pick the less polished option for rap, punk or metal, where polished pop phrasing feels wrong, then edit the draft. When the lyric editor offers Lyricist or rhyme Variations, use them for a first pass or a stuck line, not for the final text.

- **Pointer**: when the user wants Suno to draft or rework lyrics, fetch the [pricing page](https://suno.com/pricing) "Co-write with Suno" row live; correlate with the [Lyrics improvements release note](https://suno.com/release-notes/lyrics-improvements-on-web).

**Ours:** before submitting, flag real artist or person names, brands, slurs and heavy profanity in the lyric, and offer a rewrite.

- **Pointer**: when a lyric names people or brands or is profane, fetch [Does Suno moderate songs?](https://help.suno.com/en/articles/3198209) live.

**Ours:** when the user brings lyrics someone else wrote, say that permission is needed and point at the page; make no rights call.

- **Pointer**: when lyrics come from another writer, fetch [What if someone else wrote lyrics in my song?](https://help.suno.com/en/articles/2478529) and, for a reused song's lyrics, [Can I use Reuse Prompt with someone else's song?](https://help.suno.com/en/articles/2551041) live. For the user's own lyrics, fetch [What if I have a free plan but wrote my own lyrics?](https://help.suno.com/en/articles/2478401) live.

## Multilingual lyrics

**Ours:** write the lyric in the target language, and treat naming the language in the style prompt (`Spanish flamenco`, `Mandarin pop ballad`) as optional reinforcement. Write section labels in English: the documented structure vocabulary is English ([Music Glossary](https://help.suno.com/en/articles/9010177#song_structure) "Song Structure").

- **Pointer**: when a user asks whether Suno sings their language, fetch the [lyrics generator page](https://suno.com/tools/lyrics-generator) "Write in your own language" live; no help article covers lyric languages.

Community guidance, untested on v6:

- **The lyric's language sets the sung language.** MEDIUM ([Blake Crosley's guide](https://blakecrosley.com/guides/suno#language-and-multilingual-vocals); [Skyloop pronunciation guide](https://skylooprecords.com/en/suno/pronunciation/)).
- **Prefer one language per section when code-switching**, and let the section boundary mark the switch. Mixing languages within a line, or a language tag such as `[Spanish]`, is an experiment that needs more takes, not a reliable control. MEDIUM ([Jack Righteous pronunciation guide](https://jackrighteous.com/blogs/guides-using-suno-ai-music-creation/suno-v5-multilingual-english-pronunciation-guide) "Start with one-language sections"; [Skyloop pronunciation guide](https://skylooprecords.com/en/suno/pronunciation/); [sunomarket](https://sunomarket.com/blog/suno-songs-other-languages#can-one-suno-song-mix-two-languages) "Can one Suno song mix two languages?").
- **An extension can drift language or dialect.** LOW-MEDIUM (one community post and one Extend guide, pre-v6). **Ours:** restate the intended language in the new lyrics and review the continuation before building on it.
- **Keep standard diacritics** rather than stripping them defensively. Community reports support accented characters in lyrics, with one older dissent. LOW-MEDIUM ([MixingMusic Spanish guide](https://mixingmusic.ai/en/blog/ai-songs-in-spanish-pronunciation-tips) "Keep the accent marks"; [sunomarket](https://sunomarket.com/blog/suno-songs-other-languages#why-does-suno-mispronounce-a-word-in-another-language)). No docs page covers how the fields handle diacritics.
- **A stress mark can repair a word that keeps coming out with the wrong stress**: add the accent on that word and regenerate. A repair to try, not a guarantee. LOW-MEDIUM (the same two guides).

## Best practices

- **Length budget (ours):** about 3,000 characters of lyrics, and scale the line count to the target length rather than to a fixed figure. One community source gives a words-and-lines target for a standard-length song and reports rushing or cut sections past it (LOW-MEDIUM, v5-era; [HookGenius formatting guide](https://hookgenius.app/learn/suno-lyrics-formatting/) "How long can Suno lyrics be?"). The field's hard limit is a live read: [style.md](style.md) holds the field-length pointer record.
  - **Pointer**: when planning a long song, fetch [How long can a song be on Suno?](https://help.suno.com/en/articles/13924929) live for the per-generation maximum and Extend.
- Match section count to song length: **2 verses + 2 choruses + 1 bridge** is a safe default
- **One idea per line**, as a default and not a floor: see [Line breaks cut both ways](#line-breaks-cut-both-ways-the-short-line-edge) for the short-line edge where it backfires and the prompt-layer join that fixes it
- Reuse the **chorus verbatim** (or near-verbatim), since repetition makes a hook stick. Write it out under **every** `[Chorus]`: a bare tag with no lyrics under it is not a reliable repeat instruction. See [troubleshoot.md](troubleshoot.md#structure-and-absorption-a-section-is-missing-or-another-section-sang-its-lyrics) "Structure and absorption"
- For multilingual songs, see [Multilingual lyrics](#multilingual-lyrics)
