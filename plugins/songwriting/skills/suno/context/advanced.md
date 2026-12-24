# Suno features: index and routing

This file indexes the Create-form modes and the post-generation tools. Each row gives our routing decision and a live pointer; the specifics live on the linked page.

- **Pointer**: when the current model family matters, fetch [What music models are available on Suno?](https://help.suno.com/en/articles/13924737) and [How do I change models?](https://help.suno.com/en/articles/13924993) live.

When Suno tools are connected, run a feature through them whenever the live tool list covers it, following [Acting in Suno](../SKILL.md#acting-in-suno). A capability the list does not show stays a manual step for the user.

## Create modes

This skill names a mode by the fields it shows, not by its label. Help pages disagree on the label for the view with the Lyrics field: [15021953](https://help.suno.com/en/articles/15021953), [10625537](https://help.suno.com/en/articles/10625537) and [suno.com/tools/lyrics-generator](https://suno.com/tools/lyrics-generator) call it Advanced, while [10153473](https://help.suno.com/en/articles/10153473) and [3484161](https://help.suno.com/en/articles/3484161) call it Custom. Match whichever label the user's screen shows.

| View | Our decision | Pointer |
|------|--------------|---------|
| **Simple** (one description) | Route here for plain-language or multi-input requests (a song plus an image plus a voice memo, "edit the chorus"), as well as quick sketches | [v6 FAQ](https://help.suno.com/en/articles/13924481) "Can I give v6 multiple directions at once?" and "What's different about creating with v6 models?"; [Make a song in Simple Mode](https://help.suno.com/en/articles/2462273) |
| **Lyrics-field view** (Advanced or Custom) | Use whenever the user's own lyrics and tags must be sung as written. Tags live in the Lyrics field, so any tagged lyric needs this view | [Can I use my own lyrics?](https://help.suno.com/en/articles/2415873) |
| **Sounds** and **Speech (beta)** tabs | Separate tabs on the Create page; see the Sounds and Speech row below | [10625537](https://help.suno.com/en/articles/10625537), [14617089](https://help.suno.com/en/articles/14617089) |

**Lyrics in the Lyrics-field view.** The user can type their own lyrics or have Suno draft them. Write the lyrics yourself for anything production-grade; let Suno draft only sketches or starters you will then rewrite. **Pointer**: [2415873](https://help.suno.com/en/articles/2415873) and [iOS Create: Custom Mode](https://help.suno.com/en/articles/3197377).

## Advanced Options

Exclude and the vocal gender control sit under Advanced Options. **Pointer**: [How do I exclude elements of a song?](https://help.suno.com/en/articles/3161921).

- **Exclude.** The roles of Exclude versus inline negatives and the bare-noun convention live in [style.md Negative prompts](style.md#negative-prompts).
- **Vocal gender.** Set the control whenever the singer's gender matters, and pair it with a matching vocal descriptor in the Style field. When Suno tools are connected, pass the gender parameter only if the create tool lists one. Leave the control unset while a Voice is active; that is our cheap safe default. **Pointer**: [Can I choose the gender of the singer in my song?](https://help.suno.com/en/articles/10153473).

## Creative Sliders

**Pointer**: when a slider's endpoints or meaning matter, fetch [How to Use: Creative Sliders](https://help.suno.com/en/articles/6141377) live, plus "ADVANCED CONTROLS" on [Getting started with Suno Bridge](https://help.suno.com/en/articles/14695169). This skill stores no slider figures.

- **Weirdness.** Raise it to explore; lower it to protect a known-good shape. When replacing a chorus, keep it low to hold the established hook; push it higher in a bridge where contrast is welcome.
- **Style Influence.** Raise it when the written style must hold; lower it when you want Suno to interpret.
- **Audio Influence** (only with an uploaded file). Read the slider in the flow you are in rather than assuming a starting value. Set it by what you are protecting:
  - **The melody** (the demo's tune is the asset and you want new production around it): raise it. The cost is that the target genre lands closer to a re-skin than a re-imagining.
  - **The new arrangement** (you want the target genre to reshape the song): keep it low. The cost is that what you liked about the demo may not survive.
  - **Undecided**: pick the side you would regret losing, and move the slider on the next Create only if the take misses.

## Song length

When the user wants a target length, set the form's length control if the form shows one. With Suno tools connected, pass a duration only when the create tool lists that parameter, and read the allowed range from the control or the tool's schema; this skill stores no range. For a lyric track, leave length on automatic and set a duration only when exact length matters, because a short value can hard-cut or rush the lyric (LOW-MEDIUM: community, not observed first-party on v6; two reports whose independence is unverified). When the connected song data includes length, check the real runtime there.

- **Pointer**: for the per-generation maximum and lengthening a song, fetch [How long can a song be on Suno?](https://help.suno.com/en/articles/13924929) live.

## Feature index

| Feature | Our decision | Pointer and owner |
|---------|--------------|-------------------|
| **Current models**, **Variety**, **Max Mode** | Settle the model and settings before writing the prompt | [Generation settings](../SKILL.md#generation-settings); [13924737](https://help.suno.com/en/articles/13924737), [Introducing v6](https://suno.com/release-notes/introducing-v6) |
| **Plain-language edits** | For a small change, try a plain-language request first (one section, one lyric, a mashup, sample and isolate) before Replace Section or a full regeneration | [v6 FAQ](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?"; correlate with the [v6 release note](https://suno.com/release-notes/introducing-v6) |
| **Edit Lyrics** (whole song) | Route a words-only change here, not to the Song Editor's section-level Edit Lyrics. Describe the result from what the call returned and the pointer, read live: what it creates and keeps can change | [How do I edit the lyrics in an existing song?](https://help.suno.com/en/articles/15021953); correlate with the [Edit Lyrics release note](https://suno.com/release-notes/edit-lyrics) |
| **Replace Section** | The fix for "the second verse is bad but the rest is right". Words only: Edit Lyrics. Try a plain-language section edit first | [Can I replace a section of a song?](https://help.suno.com/en/articles/3271873); [Song Editor](https://help.suno.com/en/articles/6141505) "Replace a Section"; pricing "Advanced editing (replace or add section)" |
| **Extend** | Lengthen a finished song. Put a section label (`[Bridge]`, `[Outro]`) in the extension lyrics to steer what comes next ([lyrics.md](lyrics.md)). Through Suno's tools, whether an extend-from point or a stitched whole song is available depends on the live tool list | [How do I make my song longer?](https://help.suno.com/en/articles/2409601); [Song Editor](https://help.suno.com/en/articles/6141505) "Extend the Song"; pricing "Remix songs (extend, cover, adjust speed)" |
| **Cover** | Restyle a song while keeping its melody; chain covers as in [Recipe 6](workflow-recipes.md#recipe-6-iterative-cover-chain). [2872257](https://help.suno.com/en/articles/2872257) and pricing "Remix songs (extend, cover, adjust speed)" disagree on Cover's plan gating | [How do I make a Remix?](https://help.suno.com/en/articles/6050497) "Cover"; [Remix FAQ's](https://help.suno.com/en/articles/5663873) "What happens if someone remixes my song?" |
| **Remaster** | Remaster to polish a take; Cover to restyle it | [Remaster](https://help.suno.com/en/articles/8105281) "How Remaster and Cover are related" |
| **Reuse Prompt, Mashup, Sample, Inspo** | Pick by what the new song should keep from the old one; the [decision tree](workflow-recipes.md) routes between them | [6050497](https://help.suno.com/en/articles/6050497); [Can I change the voice or lyrics in my song?](https://help.suno.com/en/articles/2417409); [Inspire](https://help.suno.com/en/articles/6882753); pricing "Inspire" |
| **Add Vocals, Add Instrumental** | Start from an instrumental you like: Add Vocals. Start from an a cappella: Add Instrumental | [Add Vocals](https://help.suno.com/en/articles/6882817); pricing "Add vocals" and "Add instrumental" |
| **Upload Audio** | Seed a song from the user's demo, as in [Recipe 1](workflow-recipes.md#recipe-1-demo-upload--finished-track). [6141569](https://help.suno.com/en/articles/6141569) and pricing "Upload Audio" disagree on upload length | pricing "Upload Audio" |
| **MIDI input** | Use when the user has the melody or chords as a MIDI file | [Using MIDI files in Create](https://help.suno.com/en/articles/14594177) |
| **Stems** | Auto Split for a full mix headed to a DAW; Split from Mix to pull one part plus the rest; Advanced Split to choose specific instruments. Stems also come from the Library and Suno's tools, not only Studio ([studio.md](studio.md)) | [Advanced Stem Separation](https://help.suno.com/en/articles/12702337) "Choosing how to split your song"; [How do I get stems?](https://help.suno.com/en/articles/13925185) "What is Advanced Stem Separation?"; pricing "Extract Stems" |
| **Suno Studio** | Multitrack editing once a song needs part-level work ([studio.md](studio.md)) | [Introducing Suno Studio 2.0](https://help.suno.com/en/articles/13670529); pricing "Suno Studio" |
| **Bridge** | Generating straight onto a DAW timeline ([studio.md](studio.md)) | [Getting started with Suno Bridge](https://help.suno.com/en/articles/14695169) |
| **Lyric assistance** | When the lyric editor offers a lyric-model choice or tools such as Lyricist or rhyme Variations, see [lyrics.md](lyrics.md) | pricing "Co-write with Suno"; correlate with the [Lyrics improvements release note](https://suno.com/release-notes/lyrics-improvements-on-web) |
| **Sounds** and **Speech (beta)** | A loop, one-shot or sound effect goes to Sounds; a fully spoken piece goes to Speech (beta). Both sit outside lyric craft, so route only | [Suno Sounds](https://help.suno.com/en/articles/10625537); [What is Suno Speech (beta)?](https://help.suno.com/en/articles/14617089) |
| **Visuals** | Cover art and video sit outside lyric craft, so route only. Make visuals through Suno's tools only when the request names them and a listed tool covers them | [What is Suno MCP?](https://help.suno.com/en/articles/14551361) (the Visuals bullet); [How do I create videos with Suno Visuals?](https://help.suno.com/en/articles/14662785); correlate with [suno.com/mcp](https://suno.com/mcp) |
| **Visibility, publishing and Albums** | Leave visibility at the account default when creating. Make a song Public only when the request names that action; sharing works by link without Public. Publish an album or make a Persona public through a Suno tool only when the live tool list shows one for it; otherwise each is a suno.com step for the user ([no-tool rule](../SKILL.md#detecting-the-tools)). Before an album is published, list the songs in it that are not yet public, and read what publishing does to their visibility from [Publishing & Sharing your Album](https://help.suno.com/en/articles/14227585) live; do not state that effect from memory. [2565761](https://help.suno.com/en/articles/2565761) and [2481537](https://help.suno.com/en/articles/2481537) disagree with [2551041](https://help.suno.com/en/articles/2551041) on a new song's default visibility. | [How do I share my music?](https://help.suno.com/en/articles/2565761) "Private/Link Only"; [Publishing & Sharing your Album](https://help.suno.com/en/articles/14227585); [How to Add Songs to My Album](https://help.suno.com/en/articles/14227329) |
| **Commercial use** | This skill makes no commercial-use determination ([What this skill does not do](../SKILL.md#what-this-skill-does-not-do)) | [Can I monetize a Remix?](https://help.suno.com/en/articles/9604993); [Remix FAQ's](https://help.suno.com/en/articles/5663873) "Are remixes eligible for commercial use?" |
| **Voices** | Train and use a Voice per [voices.md](voices.md). [suno.com/voices](https://suno.com/voices) and pricing "Voices" disagree on Voices for Free accounts | [voices.md](voices.md) |
| **Personas** | Pick a Persona for the sound and a Voice for who sings ([voices.md](voices.md)) | [What are Personas?](https://help.suno.com/en/articles/3484161) |
| **Custom Models** | See [voices.md Custom Models](voices.md#custom-models) | [Using Custom Models](https://help.suno.com/en/articles/11362497) |
| **My Taste** and the magic wand | See [style.md Magic wand and My Taste](style.md#magic-wand-and-my-taste) | [My Taste](https://help.suno.com/en/articles/11362561) |

**Plan gating.** With Suno tools connected, read the user's plan and credits live. Otherwise, when gating matters, fetch [suno.com/pricing](https://suno.com/pricing) "Compare Suno plans" live. The "pricing" entries above name rows in that table.

**Checking a result.** With Suno tools connected, check a finished take through the song analysis before calling it done, and use its tempo reading for BPM troubleshooting. **Pointer**: [What is Suno MCP?](https://help.suno.com/en/articles/14551361). Credit checks before spending follow [Acting in Suno](../SKILL.md#acting-in-suno).

## Where to go from here

| Need | File |
|------|------|
| Train a Voice and use it without conflicts | [voices.md](voices.md) |
| Edit, rearrange or add instruments to existing songs | [studio.md](studio.md) |
| End-to-end workflow recipes (demo to finished track) | [workflow-recipes.md](workflow-recipes.md) |
| Current models and generation settings | [SKILL.md Generation settings](../SKILL.md#generation-settings) |
| Look up an artist, song or current trend | [research-recipes.md](research-recipes.md) |
