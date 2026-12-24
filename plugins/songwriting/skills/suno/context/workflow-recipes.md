# Workflow recipes: demo to finished track

End-to-end paths from "I have an idea" to "I have a finished song." Each recipe names when to use it, the Suno features it uses, and the steps. With Suno's tools present, the agent runs every step a listed tool covers and hands the user only the rest ([Acting in Suno through the MCP](#acting-in-suno-through-the-mcp)).

## Before any recipe

- **Generation count.** Run one Create, judge every take it returns, and run another only when no take is a keeper and the credits allow. When the failure is local, prefer a targeted edit from the decision tree over a new Create. For takes per Create and their cost, fetch [13924481](https://help.suno.com/en/articles/13924481) "Do v6 song generations cost more credits than v5.5 song generations did?" live.
- **Plan and credits first.** Before multi-generation work (a cover chain, Max Mode, stem splits, downloads), read the plan and credits through the MCP, then take the route that plan includes. Without the MCP, check the [suno.com/pricing](https://suno.com/pricing) "Compare Suno plans" table. Whether an MCP call spends credits: [suno.com/mcp](https://suno.com/mcp) FAQ "Does it use my Suno credits?".
- **Generation settings** (model, Variety, Max Mode, song length) are set once, per [the hub](../SKILL.md#generation-settings).
- **Model-dependent routes.** Where a recipe depends on the model (Voices, Custom Models, MIDI), read the compatible model from the picker or the tool schema. Pointers: [13924993](https://help.suno.com/en/articles/13924993) (the compatible-model tip) and [13924737](https://help.suno.com/en/articles/13924737).
- **Downloads only when asked.** Export or download a file only when the user asks for it; judging a take never needs one. Downloads draw on a plan allowance: fetch [13926209](https://help.suno.com/en/articles/13926209) and [13876865](https://help.suno.com/en/articles/13876865) "How do downloads work?" live, the latter also for the Studio-export route when the user is near the cap.

## Decision tree: which tool for a finished take

You have a generated song or an uploaded demo. Now what?

| Want | Use | Read live |
| --- | --- | --- |
| The melody is the asset and the style should change | **Cover** | [8105281](https://help.suno.com/en/articles/8105281) "How Remaster and Cover are related"; [6050497](https://help.suno.com/en/articles/6050497) "How do I make a Remix?" |
| More song after a chosen point | **Extend** | [2409601](https://help.suno.com/en/articles/2409601) "How do I make my song longer?"; [6141505](https://help.suno.com/en/articles/6141505) "Extend the Song" for Quick Extend |
| Fix one bad section and keep the rest | **Replace Section** | [3271873](https://help.suno.com/en/articles/3271873) "Can I replace a section of a song?"; pricing row "Advanced editing (replace or add section)" |
| Change one section or one lyric by describing it | **Plain-language edit**, in Create or through the MCP | [13924481](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?"; correlate with [Introducing v6](https://suno.com/release-notes/introducing-v6) |
| Change the words of a finished song | **Edit Lyrics**, the whole-song one, not the section-level edit in the Song Editor | [15021953](https://help.suno.com/en/articles/15021953) "How do I edit the lyrics in an existing song?"; correlate with [Edit Lyrics](https://suno.com/release-notes/edit-lyrics) |
| Structure, lyrics and performance are right; the mix or clarity needs work | **Remaster** | [8105281](https://help.suno.com/en/articles/8105281) "Variation strength options" |
| Blend two songs | **Mashup** | [6050497](https://help.suno.com/en/articles/6050497); correlate with [suno.com/remix-welcome](https://suno.com/remix-welcome) |
| Build a new track from a piece of audio | **Sample** | [6050497](https://help.suno.com/en/articles/6050497); correlate with [suno.com/remix-welcome](https://suno.com/remix-welcome) |
| Have an instrumental, want vocals on it | **Add Vocals** (an upload is only how the instrumental gets in) | [6882817](https://help.suno.com/en/articles/6882817) "Where to Find It" and "Tips & Tricks"; pricing row "Add vocals" |
| Have a vocal, want the band | **Add Instrumental** | Pricing row "Add instrumental"; no help.suno.com page read covers it |
| Start over from the same text inputs | **Reuse Prompt** | [2417409](https://help.suno.com/en/articles/2417409) for what it prefills; [2551041](https://help.suno.com/en/articles/2551041) when the source song is someone else's |

- **Check what Edit Lyrics created before keeping a take**: read [15021953](https://help.suno.com/en/articles/15021953) live for what it creates and keeps, and listen, since the music can shift with the words.
- **Song length.** Get the full length from one generation first. Use Extend only for a new ending or to go past the single-generation maximum ([13924929](https://help.suno.com/en/articles/13924929) "How long can a song be on Suno?").
- **Max Mode** for a cover that must stay close or vocals that must stay steady through a long song, weighed against credits: per [the hub](../SKILL.md#generation-settings).
- **Plan gates.** Several of these tools are plan-gated. Read the plan live through the MCP, or check the pricing "Compare Suno plans" table.

## Cover preservation and harmonic control

Choose Cover when the melody must survive and the style should change. When structure and arrangement must survive, choose Remaster, not Cover ([8105281](https://help.suno.com/en/articles/8105281) "How Remaster and Cover are related").

When the user asks what a Cover keeps or changes, read the element's page live instead of answering from memory:

| Element | Read live |
| --- | --- |
| Melody | [2872257](https://help.suno.com/en/articles/2872257) "What is a Cover?" |
| Lyrics | The [release notes](https://suno.com/release-notes) entry "Covers - Reimagine the music you love"; no help.suno.com page read covers it |
| Production, instrumentation, vocalist, timing | [8105281](https://help.suno.com/en/articles/8105281) "How Remaster and Cover are related"; [2872257](https://help.suno.com/en/articles/2872257) for the style step |
| Key | Not addressed for Cover on any help.suno.com page read on 2026-12-13. Studio's pitch control ([13670977](https://help.suno.com/en/articles/13670977#overview)) transposes; transposing keeps the interval pattern, so it is not reharmonization |

Pages [2872257](https://help.suno.com/en/articles/2872257) and [6050497](https://help.suno.com/en/articles/6050497) disagree with [suno.com/pricing](https://suno.com/pricing) on whose songs can be covered and on which plans.

### Locking a chord progression

To lock a progression, give Suno the notes: upload a MIDI file in Create, or write a MIDI clip in Studio and have the chat bar render it as audio. No help.suno.com page read on 2026-12-13 names a harmony control in the Cover dialog or documents chord names in the Style or Lyrics field.

- **Pointer**: when locking a progression, fetch [14594177](https://help.suno.com/en/articles/14594177#how_to_upload_a_midi_file) "How to upload a MIDI file" and [its tips](https://help.suno.com/en/articles/14594177#tips_for_better_results), [13670593](https://help.suno.com/en/articles/13670593#piano_roll) "Piano Roll", and [13670529](https://help.suno.com/en/articles/13670529#midi) "MIDI" live. Correlate with [MIDI in Create](https://suno.com/blog/MIDI-in-create) and [Studio improved MIDI](https://suno.com/release-notes/studio-improved-midi). Page 14594177 carries an unfinished editor placeholder, so its wording may change.

**Fallback without MIDI input:** re-record the demo with the chords you want, then Cover that recording. Expecting the new progression to carry through is our inference from Cover working on the audio, not a Suno promise, so check the result by ear.

**Last resort, chord tags in the Lyrics field** (MEDIUM: two community guides agree; neither names the model it was observed on; not re-verified on v6). Use it only after the routes above.

- Put bracketed chord names at the start of the lyric line they belong to (`[Am]`), or in a labeled block (`Chord progression: [Am] [F] [G] [Em]`).
- Both guides report that chord names can be sung as lyrics instead of played; the sunoaiwiki guide reports that labeling the block helps.
- The solfej guide reports that extended harmony, specific voicings and mid-song key changes do not follow reliably, so keep to simple progressions.
- Treat it as raising the odds, never as a guarantee.

Sources: sunoaiwiki, ["How to Specify Chord Progressions in Suno AI"](https://sunoaiwiki.com/tips/2024-05-07-how-to-specify-chord-progressions-in-suno-ai/); solfej, ["Suno AI Chord Progressions"](https://www.solfej.io/blog/suno-ai-chord-progressions/). Naming the key in the Style field lives in [style.md](style.md).

## Recipe 1: Demo upload → finished track

**Starting point:** you have a recorded demo (vocal acapella, instrumental sketch, melody hum, full rough demo).

**Steps:**

1. **Get the demo into Suno.** Upload it, drag it into the Create form's audio section, or send a phone recording through Voice Memos. With the MCP, the agent uploads a local file itself. Pointers: [6141569](https://help.suno.com/en/articles/6141569) for uploads and where they land, [6050497](https://help.suno.com/en/articles/6050497) for the Create form, [14467329](https://help.suno.com/en/articles/14467329) "How do I upload Voice Memos to Suno?".
2. **Analyze before prompting.** When the tool list has song analysis, read the demo's tempo, key and instruments and write them into the style prompt instead of guessing.
3. **Choose a path:**
   - Full re-imagining: **Cover** in the target style (decision tree, Cover row).
   - Vocals over your instrumental: **Add Vocals**. Describe the whole finished song in the style box, the existing instrumental included ([6882817](https://help.suno.com/en/articles/6882817) "Tips & Tricks").
   - Melodic seed: Cover the upload, Sample part of it, or attach it to a Simple-mode prompt. Pointers: [6050497](https://help.suno.com/en/articles/6050497); [13924481](https://help.suno.com/en/articles/13924481) "Can I give v6 multiple directions at once?". Correlate with the [suno.com/v6.1](https://suno.com/v6.1) card "Go from soundbite to full composition."
   - The demo exists as MIDI (a DAW sketch or a score): upload the MIDI in Create and describe the instrumentation ([14594177](https://help.suno.com/en/articles/14594177#who_this_is_for) "Who this is for" and [How to upload a MIDI file](https://help.suno.com/en/articles/14594177#how_to_upload_a_midi_file)).
   - Not sure which tool fits: attach the demo, plus any images or text, to a Simple-mode prompt and describe the result you want instead of picking a tool ([13924481](https://help.suno.com/en/articles/13924481) "Can I give v6 multiple directions at once?" and "What's different about creating with v6 models?").
4. **Audio Influence.** When the upload shows the slider, read its current value rather than assuming one, and set it by the trade-off in [advanced.md](advanced.md#creative-sliders) ([6141377](https://help.suno.com/en/articles/6141377)).
5. **Generate** per [Generation count](#before-any-recipe).
6. **Refine the keeper** in the Song Editor ([6141505](https://help.suno.com/en/articles/6141505)) or in Studio ([13670529](https://help.suno.com/en/articles/13670529#overview)), whichever the plan includes.
7. (Optional) Fix weak spots with the narrowest tool: Replace Section ([3271873](https://help.suno.com/en/articles/3271873)), Edit Lyrics for word-only fixes, or a plain-language edit (decision tree).
8. (Optional) Split stems for an external DAW: [13925185](https://help.suno.com/en/articles/13925185) "How do I get stems?" for split types, [13925249](https://help.suno.com/en/articles/13925249) for Studio's multitrack export.
9. Export the full mix only when the user asks for the file ([Before any recipe](#before-any-recipe), downloads).

**Upload length.** When sizing an upload, fetch the [suno.com/pricing](https://suno.com/pricing) "Compare Suno plans" row "Upload Audio" live. Pricing, [6141569](https://help.suno.com/en/articles/6141569) and [2477633](https://help.suno.com/en/articles/2477633) disagree on upload length.

## Recipe 2: Edit / rearrange an existing song

**Starting point:** you generated a song. Verses are in wrong order, or you want to add a new section.

**Steps:**

1. **Pick the surface.** Reorder or add sections in the Song Editor first, or describe the change as a plain-language edit. Keep Studio for multitrack work. Pointers: [6141505](https://help.suno.com/en/articles/6141505) "How to Use: Song Editor"; pricing row "Advanced editing (replace or add section)"; [13924481](https://help.suno.com/en/articles/13924481); [13670529](https://help.suno.com/en/articles/13670529#overview). Through the MCP, reorder only when the tool list shows a tool for it.
2. **Song Editor:** move section blocks to rearrange, and add a new section between two others, then commit the version you keep ([6141505](https://help.suno.com/en/articles/6141505) "Replace a Section").
3. **Studio:** split clips at the playhead ([13670977](https://help.suno.com/en/articles/13670977#overview)). For a new section, ask the chat bar to generate it ([13670721](https://help.suno.com/en/articles/13670721#what_chat_can_do) "What chat can do"; the [13670529](https://help.suno.com/en/articles/13670529) FAQ), audition the takes and commit one ([13670913](https://help.suno.com/en/articles/13670913#overview)). Arming a track is for recording your own input ([13671041](https://help.suno.com/en/articles/13671041)).
4. (Optional) Remove FX per clip so the sections match ([13671105](https://help.suno.com/en/articles/13671105#how_to_use_it)).
5. Tighten section transitions with warp markers ([13670977](https://help.suno.com/en/articles/13670977#how_to_use_it)).
6. Export the full song or the multitrack when the user asks for the file ([13925249](https://help.suno.com/en/articles/13925249) "Using the Export Dropdown Menu").

## Recipe 3: Add an instrument to existing track

**Starting point:** existing song needs a new instrument layer (sax solo, string pad, harmony vocal, percussion fill).

**Steps:**

1. Open the song in **Studio** and ask the chat bar for the part; it creates the track ([13670721](https://help.suno.com/en/articles/13670721#your_first_request) "Your first request" and [What chat can do](https://help.suno.com/en/articles/13670721#what_chat_can_do)). Arm a track only to record your own playing ([13671041](https://help.suno.com/en/articles/13671041)).
2. Describe just the instrument:

   ```text
   tenor sax solo, smooth jazz phrasing, breathy mid-register, 8-bar lead
   ```

3. Audition each take against the playing track and commit the winner ([13670913](https://help.suno.com/en/articles/13670913#how_to_use_it)).
4. (Optional) Comp across takes if no single take is right: splice the best phrases from each. No Studio 2.0 page read on 2026-12-13 gives steps for comping audio.
5. Export when the user asks for the file ([13925249](https://help.suno.com/en/articles/13925249)).

**Tip:** generate the new instrument over a short loop region first (8-16 bars). Once a take works, generate over the full song length.

**Ableton Live users:** Suno Bridge is the route into the DAW timeline ([14695169](https://help.suno.com/en/articles/14695169) "What you need" and "Advanced controls"). That page carries an unfinished editor placeholder, so its wording may change.

## Recipe 4: Replace one bad instrument

**Starting point:** the drums are wrong / the bass is muddy / the lead synth doesn't fit.

**Steps (Studio):**

1. Open the song in **Studio** from the Library ([13670529](https://help.suno.com/en/articles/13670529) FAQ "Can I edit songs I've already made on Suno?"). With the MCP, the agent can split the stems first when the tool list shows a split tool.
2. Split the one instrument out with Split from Mix: it and the rest of the mix land on new aligned tracks ([12702337](https://help.suno.com/en/articles/12702337#split_from_mix) "Split from Mix"; [13670529](https://help.suno.com/en/articles/13670529#advanced_stem_separation_in_studio) "Advanced Stem Separation in Studio").
3. **Mute the original full-mix track**, or the unwanted part keeps playing from it. Then mute or delete the isolated part and keep the rest.
4. Ask the chat bar for the replacement, prompting narrowly for just the instrument:

   ```text
   punchy 808 trap drums with hi-hat triplets, no other percussion, 140 BPM
   ```

5. Audition the takes and commit one ([13670913](https://help.suno.com/en/articles/13670913)).
6. Re-balance the track levels, then export when the user asks for the file ([13925249](https://help.suno.com/en/articles/13925249)).

**Without Studio:** split the one instrument out with Split from Mix ([12702337](https://help.suno.com/en/articles/12702337#split_from_mix)), then describe the replacement as a plain-language edit or a Mashup ("take the drums from my other song") ([13924481](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?"). Listen to the whole result; the rest of the mix can change too.

**Finishing in an external DAW:** split the stems and polish there. When choosing a split mode, fetch [13925185](https://help.suno.com/en/articles/13925185) "What is Advanced Stem Separation?" live.

## Recipe 5: Vocal cloning + custom backing

**Starting point:** you created a Voice (your singing identity) and want a song featuring it.

**Steps:**

1. In the Create form's route with a Lyrics field, add your Voice and confirm the model accepts it ([11362369](https://help.suno.com/en/articles/11362369) "Step 6: Generate a Song with Your Voice"; [13924993](https://help.suno.com/en/articles/13924993) compatible-model tip; [10625537](https://help.suno.com/en/articles/10625537) for the Create tabs). The mode-name conflict is recorded in [advanced.md](advanced.md).
2. **Drop all gender and tone descriptors** from the style prompt ([voices.md](voices.md)).
3. The style prompt describes only the backing (genre, instrumentation, BPM, production).
4. Lyrics field: full song lyrics with section tags and performance directives in `()` ([lyrics.md](lyrics.md)).
5. Audio Influence: per [voices.md "Audio Influence with an active Voice"](voices.md#audio-influence-with-an-active-voice).
6. Generate per [Generation count](#before-any-recipe).
7. (Optional) Refine and split stems as in Recipe 1, steps 6 and 8.

## Recipe 6: Iterative cover chain

**Starting point:** you have a melody you love but want to test multiple genres.

**Steps:**

1. Read the credits first: every pass is a generation ([Before any recipe](#before-any-recipe)).
2. Generate or upload the original.
3. **Cover** the original in style A (for example, orchestral), then in style B (trap), then in style C (bossa nova). Always cover the original, never the previous cover.
4. With the MCP, the agent runs the passes and, when the tool list has playlists, collects the results in one playlist for comparison.
5. Compare the versions. A melody sometimes shines in an unexpected genre.
6. Refine the winner in the Song Editor or Studio, whichever the plan includes (Recipe 1, step 6).

**Audio Influence on an uploaded original:** leave it low to change genre; raise it on any pass where the melody has to survive ([advanced.md](advanced.md#creative-sliders)).

**Attribution and rights.** For the remix attribution chain, fetch [5663873](https://help.suno.com/en/articles/5663873#what_happens_if_someone_remixes_my_song) "What happens if someone remixes my song?" live. For commercial use of covers, fetch [5663873](https://help.suno.com/en/articles/5663873#are_remixes_eligible_for_commercial_use) "Are remixes eligible for commercial use?" and [9604993](https://help.suno.com/en/articles/9604993) "Can I monetize a Remix?" live; the skill makes no rights determination. The [suno.com/remix-welcome](https://suno.com/remix-welcome) FAQ and 5663873 disagree on commercial use of remixes of your own songs.

## Recipe 7: Comp the perfect vocal

**Starting point:** every take of the vocal has some good moments and some bad.

**Steps:**

1. Open the song in Studio and go to the vocal track. Its take lanes hold the takes ([13670913](https://help.suno.com/en/articles/13670913#overview)); for more, generate again or ask the chat bar for alternate takes.
2. Split each take at the section boundaries (verse, chorus, bridge) at the playhead, or in the clip editor ([13670977](https://help.suno.com/en/articles/13670977#overview)).
3. Audition each section across the takes.
4. Move the best section from each take onto the main track. No Studio 2.0 page read on 2026-12-13 documents moving sections out of take lanes, so commit whole takes ([13670913](https://help.suno.com/en/articles/13670913#how_to_use_it)) where that is the only route.
5. (Optional) Crossfade at the splice points to avoid clicks.
6. Remove FX on spliced sections whose reverb tails clash ([13671105](https://help.suno.com/en/articles/13671105#how_to_use_it)).
7. Export the multitrack for external polish, or the full song, when the user asks for the file ([13925249](https://help.suno.com/en/articles/13925249)).

## Recipe 8: Build from a hummed melody

**Starting point:** you hummed a melody into your phone.

**Steps:**

1. Upload the hum, or send it through Voice Memos ([6141569](https://help.suno.com/en/articles/6141569); [14467329](https://help.suno.com/en/articles/14467329)). With the MCP, the agent uploads a local file itself (the [suno.com/mcp](https://suno.com/mcp) card "Upload your own audio").
2. When the tool list has song analysis, read the hum's tempo and key and write them into the style prompt.
3. Route: Cover the hum, or attach it to a Simple-mode prompt. Set Audio Influence by the trade-off in [advanced.md](advanced.md#creative-sliders). Pointers: the [release notes](https://suno.com/release-notes) entry "Covers - Reimagine the music you love"; [13924481](https://help.suno.com/en/articles/13924481) "Can I give v6 multiple directions at once?". Correlate with the [suno.com/v6.1](https://suno.com/v6.1) card "Go from soundbite to full composition."
4. The style prompt describes the target arrangement (full band, instrumentation, mood, BPM).
5. Lyrics field with section structure and the actual lyrics.
6. Generate per [Generation count](#before-any-recipe).
7. Refine the keeper as in Recipe 1, step 6.
8. (Optional) For a release, build an album from a playlist ([14227457](https://help.suno.com/en/articles/14227457) "Migrating a Playlist to an Album"). Publish through a Suno tool only when the live tool list shows one for it; otherwise publishing is a suno.com step the user takes ([no-tool rule](../SKILL.md#detecting-the-tools); [14227585](https://help.suno.com/en/articles/14227585)).

## Recipe 8a: Demo as Custom Model training data

Custom Models train on finished tracks you own, not on demos. For the minimum track count and ownership requirement, fetch [11362497](https://help.suno.com/en/articles/11362497) "Using Custom Models" live; the decision lives in [voices.md](voices.md#custom-models). Demos and unfinished sketches are the wrong input: route them through Cover, Sample or a Simple-mode prompt (Recipe 1, step 3).

**New songs in your catalog's style without training a model:** use Inspire with a short playlist of your songs ([6882753](https://help.suno.com/en/articles/6882753) "Tips & Tricks").

## Acting in Suno through the MCP

With Suno's tools present, the agent runs every recipe step a listed tool covers and hands the user only the steps no listed tool covers. The live tool list decides both sets, not a fixed list here. Sample, section reorder, precise fades and an Extend-from point run through the MCP only when the tool list shows them. The rules for when to act, spending, visibility and downloads are in [the hub](../SKILL.md#acting-in-suno).

- **Pointer**: when choosing what to run through the MCP, fetch [14551361](https://help.suno.com/en/articles/14551361) "What is Suno MCP ?" live.
