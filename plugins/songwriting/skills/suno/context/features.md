# Suno v6: models and features

Suno released v6 on September 9, 2026 ([Introducing v6](https://suno.com/blog/introducing-v6)). The [v6 FAQ](https://help.suno.com/en/articles/13924481) states: *"All models prior to v6 have been retired, but your songs will still be in your library and remain unchanged."* New generations, including new iterations of older songs, run on v6 models only. This skill targets v6.

## The three v6 models

| Model | Character (Suno's wording, condensed) | Plans |
|-------|----------------------------------------|-------|
| `v6` | Flagship; "reliable, precise"; "The core model… Great for everyday creation." | Pro / Premier |
| `v6-wild` | "Built for exploration"; less predictable, pushes further from the prompt | Pro / Premier |
| `v6-mini` | Faster, lighter; the Free-plan model | All plans |

All three support up to 8 minutes per generation. Pick the model from the model picker at the top right of the Create form. Sources: [Current Models: v6](https://help.suno.com/en/articles/13924737), [What's new in v6?](https://help.suno.com/en/articles/13924801), [How do I change models?](https://help.suno.com/en/articles/13924993), [How long will my song be?](https://help.suno.com/en/articles/13924929).

## What v6 changes for prompting

- **Descriptive language is the target.** The FAQ: *"v6 understands more of the language and building blocks musicians use, from vocals, instrumentation and structure to mood, references and the overall feel of a song."* and *"Describe what you want and v6 figures out how to get there."* Suno's [llms.txt](https://suno.com/llms.txt), last updated May 29, 2026 (before v6), already said Custom mode reads "rich, conversational prompts". Style-field detail: [style.md](style.md).
- **Plain-language edits.** v6 edits part of an existing song from a plain-language request ("Change the chorus so it's sung by a gospel choir") and updates a single lyric without rebuilding the song (FAQ).
- **Variety slider.** In the FAQ's words: *"The Variety slider is designed to introduce variety in your outputs by adjusting and updating your style prompts. If you'd like to retain full control of your style tags, reduce the Variety slider to 0."* Set it to 0 when the style prompt this skill writes must reach the model as written.
- **Max Mode.** Per the FAQ, an option that costs more credits and is "best for: songs longer than two minutes, covers where you want the result to stay close to the original, transferring the style of one song onto another, and keeping vocals and style consistent through the whole track."
- **Credits.** A standard v6 generation costs the same as earlier models: two songs for 10 credits (FAQ).

The Duration slider predates v6; its v6 status is in [advanced.md](advanced.md#duration-slider-create-form).

## Personalization layers

### 1. Voices (clone your singing identity)

**Pro / Premier. Free plans got a *trial* on Aug 7 2026, with an unresolved platform caveat (see below).** Clone your own vocals so generated songs sound like YOU singing.

| Detail | Spec |
|--------|------|
| Audio sources | Existing Suno songs, microphone recording, uploaded file |
| Length per clip | 15 seconds minimum, 4 minutes maximum |
| Auto-selection | System picks the best 2-minute window |
| Preferred input | Acapella recordings (no music underneath) |
| Stem extraction | Applied automatically if file contains music |
| Verification | Speak a random phrase, which proves voice ownership |
| Privacy | Private by default, account-locked, non-shareable |
| Activation | Select voice from dropdown in Custom mode + raise Audio Influence |

Clip length, 2-minute auto-selection, verification, and privacy rows come from <https://help.suno.com/en/articles/11362369>. Suno's model-switching article says to stay on a compatible model when using Voices, Custom Models, or My Taste ([How do I change models?](https://help.suno.com/en/articles/13924993)).

**Tier.** Pro / Premier, plus a free-plan trial: <https://suno.com/release-notes>, Aug 7 2026: "We brought Voices to both iOS and Android. Record your voice once and use it on any song. Now available to try on free plans."

**Unresolved platform caveat: do not assume free Voices on web.** That release-note entry is tagged *Improvement, iOS, Android, Create* with **no `Web` tag**, while every other web-touching entry in the same window carries one. <https://suno.com/pricing> shows no Voices bullet under Free, and both Voices help articles are silent on plan gating. Free-plan Voices may therefore be mobile-only. Verify in-app before relying on it.

**Critical prompting rule when a Voice is active:**

> **Drop gender/tone descriptors from the style prompt.** They conflict with the cloned voice and degrade output quality.

**MEDIUM confidence, community-derived; Suno does not publish a recommendation for clip count or target length.** For best clone quality, record one continuous 90-120s acapella clip covering the full dynamic range, which sits within the 15-second-to-4-minute input limit and 2-minute auto-selection behavior above. Do not substitute three separate clips: community reports say Suno's auto-selection favors the most-frequent dynamic, so variety inside one clip beats several flat-dynamic ones. Full detail, with the mechanism, in [voices.md](voices.md#best-practice-recording-session).

### 2. Custom Models (fine-tune on your catalog)

**Pro / Premier only.** Train a personal model on your own original tracks. Existing Custom Models were upgraded automatically so that v6 powers them (v6 FAQ).

| Detail | Spec |
|--------|------|
| Min input | At least six owned original tracks |
| Max models | 3 per account |
| Bulk upload | Supported |
| Training time | About 2-5 minutes |
| Result | A v6-powered model reflecting YOUR production patterns, instrumentation, harmonic preferences |
| Sharing | Premier only: invite up to 10 people per model; collaborators create with it but cannot edit, delete, or re-share it |

Min input, max models, bulk upload, and training time come from [Using Custom Models](https://help.suno.com/en/articles/11362497); sharing from [Sharing Custom Models](https://help.suno.com/en/articles/14616897).

**Key behavior:** style tags operate **relative to your baseline**, not generic averages. If your catalog is heavy on lo-fi tape saturation, "polished mix" might still come out warmer than generic Suno polished mix.

**Best practice:** **train separate models for separate sounds.** Don't mix genres in one training set. The model averages across them and loses the per-style signal.

**Break-in period (community-validated empirical, reported before v6):** first 5-10 generations from a freshly-trained Custom Model feel generic. Quality "activates" after 5-10 exposures as Suno calibrates the model's response. **Don't judge model quality on the first 3 generations.** Burn through 10 before evaluating.

### 3. My Taste (passive preference learning)

**All tiers, including free.** Suno tracks your thumbs up/down votes and which songs you keep, then biases default model behavior toward your preferences.

- No explicit action needed beyond normal voting
- Powers the **Magic Wand** style suggestions
- Effect builds over time. Early sessions feel generic; after 50-100 votes the bias is noticeable (reported before v6; unverified on v6)
- **Override:** explicit detailed prompts override My Taste preferences. If you want a specific output, prompt explicitly; My Taste is the silent default-shifter

**Creative flattening debate (MEDIUM confidence, reported before v6):** community blind tests show disabled-MyTaste batches produce more instrumentation/tonal variety than enabled-MyTaste batches. Effect is bounded: verbose detailed prompting neutralizes it. Casual users with terse prompts get flattened toward voting history. For diversity: prompt verbosely OR temporarily disable My Taste in settings (if exposed in your tier).

## Field limits

Style-prompt, lyrics, and title limits, and how far they are verified for v6: [style.md](style.md#character-budgets-reported-limits).

## Multilingual

Everything in this section was reported before v6 and is unverified on v6.

- ~50 languages supported with varying quality
- **Best**: English, Spanish, Portuguese, French, Japanese, Korean, Mandarin. These seven are the sourceable set. German, Italian, Russian and Arabic are also commonly listed here but are **unsourced**: no source was found placing them in the top tier, and none was found placing them outside it either. Retained, unverified.
- **Auto-detected** from lyrics text. No explicit language specification needed
- Optional reinforcement: name the language in style prompt (`Spanish flamenco`, `Mandarin pop ballad`)
- Language tags (`[Spanish]`, `[Spanglish]`) work as **soft hints** but aren't reliable controllers. Write in the target language for actual control
- Section tags (`[Verse]`, `[Chorus]`) are language-agnostic
- Pronunciation, rhyme, and cultural phrasing are strongest in major languages; folk styles in low-resource languages may falter

## Subscription tier matrix

| Feature | Free | Pro | Premier |
|---------|------|-----|---------|
| Model | `v6-mini` | `v6`, `v6-wild`, `v6-mini` | `v6`, `v6-wild`, `v6-mini` |
| Custom mode | ✓ | ✓ | ✓ |
| My Taste | ✓ | ✓ | ✓ |
| Personas | ✓ | ✓ | ✓ |
| Cover | ✓ | ✓ | ✓ |
| Extend | ✓ | ✓ | ✓ |
| Audio upload | up to 8 min | up to 30 min | up to 30 min |
| Stem separation: Split from Mix (2 stems) | no | ✓ | ✓ |
| Stem separation: Auto Split (up to 12 stems) | no | ✓ | ✓ |
| Stem separation: Advanced Split (~100 instruments) | no | no | ✓ |
| Voices | trial only (see caveat above) | ✓ | ✓ |
| Custom Models (up to 3) | no | ✓ | ✓ |
| Sharing Custom Models | no | no | ✓ |
| Replace Section | no | ✓ | ✓ |
| Suno Studio | no | no | ✓ |

(Verify against the current Suno pricing page. Tier feature lists drift.)

- Model row: [Current Models: v6](https://help.suno.com/en/articles/13924737).
- Studio row: **Premier-exclusive** per <https://suno.com/pricing>. Pro has no Studio access.
- Audio-upload row: <https://suno.com/pricing>, Free up to 8 minutes, Pro/Premier up to 30 minutes.
- **Stem rows** per <https://suno.com/pricing>. Free reads "No stem separation". Pro carries "2 stem separation types (Auto; Split from mix)"; Premier carries "3 stem separation types (… and Advanced split)". Auto Split / Split from Mix / Advanced Split are three **modes**, not track counts; Auto Split yields up to 12 stems.

**Recheck trigger:** Suno publishes a release note or help article naming a model after the v6 family, **or** `suno.com/pricing` changes any row in the Subscription tier matrix above, **or** `suno.com/release-notes` resolves the Free-plan Voices trial's missing `Web` tag one way or the other, **or** the v6 FAQ changes its Variety slider, Max Mode, or retirement wording, **or** the v6 FAQ changes its credit-cost answer, **or** `help.suno.com` articles 11362369, 11362497, 14616897, 13924737, 13924801, 13924929, or 13924993 change the Voices, Custom Models, sharing, model-tier, song-length, or model-picker facts cited above. Not a date.
