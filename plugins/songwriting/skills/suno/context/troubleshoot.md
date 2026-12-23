# Troubleshooting lane

Maps a symptom to its likely cause and a fix. Many failures are preventable on the prompt side; when most of a finished song works, repair it rather than regenerate. With Suno's tools connected, run the repair, the analysis and the plan read yourself ([Acting in Suno](../SKILL.md#acting-in-suno)).

## Triage first

1. **Which model made the song?** Read it from the song, the picker, or the connected library. The variants relate to the prompt differently, and Voices, Custom Models and My Taste need a compatible model. A song from a retired model: see "An old song sounds different after extend, cover or edit" below.
   - **Pointer**: when the model matters to the diagnosis, fetch [What music models are available on Suno?](https://help.suno.com/en/articles/13924737) and [How do I change models?](https://help.suno.com/en/articles/13924993) live.
2. **Local or global?** Local means one line, one section, the mix or the diction: repair the existing song ([Edit before regenerating](#edit-before-regenerating)). Global means the style or the structure is wrong: rewrite the prompt and regenerate.
3. **Check the plan before choosing the route.** Editing tools are plan-gated, so on a plan without them a local failure routes to regenerate. With Suno's tools connected, read the plan and credits from them; otherwise use the pricing table. Name no plan tier in the answer.
   - **Pointer**: when choosing a repair route, fetch [What is Suno MCP?](https://help.suno.com/en/articles/14551361) ("Once connected, you can") and [Suno pricing](https://suno.com/pricing) ("Compare Suno plans") live.

## Master pitfalls table

`prompt`, `style`, `lyrics` and `clean` check their output against this table before delivering or creating.

| Pitfall | Symptom | Why | Fix |
|---------|---------|-----|-----|
| Vague genre (`pop`, `rock`) | Generic AI sound, no character | Model defaults to genre average | Specify subgenre + era + tonal cue (`synth-pop, 80s-inspired`) |
| 3+ stacked genres | No genre leads the result | Our rule, owned by [style.md](style.md) | Lead with one anchor genre; add at most one accent |
| 9+ mood words | Conflicting emotional signals | Model can't reconcile contradictions | 2-3 related moods (`nostalgic, hopeful` not `happy sad triumphant melancholic dreamy`) |
| `amazing`, `epic`, `beautiful` | The prompt carries no musical information | Our rule: value judgments are not acoustic descriptors | Replace with `raspy`, `breathy`, `intimate`, `belted` |
| BPM as descriptor (`fast`) | Tempo lands away from intent | Our reasoning: a tempo word names a range, a number names a point | Use a number (`128 BPM`). Pairing it with a groove word: [tips.md](tips.md#anchor-bpm-with-groove) |
| Long sentences with internal rhymes | Hallucinated or garbled lyrics | Our writing rule, owned by [lyrics.md](lyrics.md#hallucinated-lyrics-prevention) | Shorter sentences, clear punctuation, simple rhyme in sung-critical lines |
| `(x2)` after a lyric line | The repeat may not be sung | Community report; rung and v6 status in [tips.md](tips.md#manual-repetition-vs-x2-notation) | Write the line out each time it repeats |
| Tag-only section as repeat shorthand (bare `[Chorus]`, no lyrics under it) | Adjacent section absorbed: its lyrics sang in the empty slot, and that section is missing | Writer-observed once on v5.5 (retired), unverified on v6; adjacency is the correlate, mechanism not established | Write full lyrics under every repeated section. See [Structure and absorption](#structure-and-absorption-a-section-is-missing-or-another-section-sang-its-lyrics) |
| ALL-CAPS every word | Emphasis loses its contrast | Community technique; rung and v6 status in [tips.md](tips.md#capitalization-for-vocal-pressure) | Cap only turning-point words |
| `no drums` in drum-heavy genre alone | The negative may not hold | LOW-MEDIUM: one community guide (v6-era) finds inline negatives less reliable than positive direction | Pair each negative with a positive (`piano only, no drums`), or use the Exclude field. Rules: [style.md](style.md#negative-prompts) |
| 5+ exclusions stacked | Some exclusions may not hold | Our rule: fewer negatives keep each one clear; pairing rules in [style.md](style.md#negative-prompts) | Keep the two or three that matter most |
| Style prompt over budget | The tail of the prompt is at risk | Field-length record: [style.md](style.md) | Front-load critical content |
| Lyrics far past the line budget for the target length | Rushed delivery, sections skipped | Community guidance; budget owned by [lyrics.md](lyrics.md#best-practices) | Trim to the budget for the target length. Song length itself: [Generation settings](../SKILL.md#generation-settings) |
| Short-line stacks (clipped fragments) | Excess pauses between lines, choppy delivery | Writer-observed once on v5.5 (retired); CONTESTED on v6 (one v6 test found no timing change) | Join lines in the Suno lyrics field only, leaving the page lyric unchanged. See [Short-line edge](#short-line-edge-choppy-delivery-too-much-pause-between-lines) |
| Naming artists directly (`like Drake`) | The song may not generate | Moderation (pointer below) | Use sound descriptors (`Toronto trap bounce`, `silk-smooth R&B falsetto`) |
| Vocal descriptors in Style with an active Voice | The vocal doesn't sound like the Voice | Our rule, owned by [voices.md](voices.md#critical-rule-drop-conflicting-descriptors) | Drop gender and tone descriptors; let the Voice carry the timbre |
| Same prompt regenerated 3+ times | Diminishing returns, repetitive output | Community-reported; Suno documents no cause | Raise Variety, or rotate synonyms. See [Output is repetitive](#output-is-repetitive--boring-after-several-creates) |
| Settling without judging the takes | A better take is missed | Takes differ, and judging them spends nothing | Judge every take a Create returns. Run another Create only when no take is a keeper and credits allow; for a local failure, [edit](#edit-before-regenerating) instead |

- **Pointer**: when a prompt names a real artist or person, or a song is blocked, fetch [Does Suno moderate songs?](https://help.suno.com/en/articles/3198209) (the list under "your songs may not generate if they include") live.

## Symptom-specific diagnoses

### "Vocals are appearing on my instrumental"

**Fix:**

1. Turn on **Instrumental** on the Create form before creating. In a plain-language song description, the word "instrumental" also works. With Suno's tools connected, set the create tool's instrumental parameter when the tool lists one.
2. Fallback: `[Instrumental]` or `[Melodic Instrumental]` as the only Lyrics-field content, plus `instrumental, no vocals` in Style. LOW-MEDIUM: one community wiki copy, not re-verified on v6.
3. A finished song with an unwanted vocal: separate the stems rather than regenerate. With Suno's tools connected, run the stem split yourself when the tool list has one.

- **Pointer**: when a track must have no vocals, or you need to explain why a vocal appeared, fetch [AI instrumental generator](https://suno.com/tools/instrumental-generator) ("How do I make a song without vocals?") and [Add Vocals](https://help.suno.com/en/articles/6882817) ("What It Does") live.
- **Pointer**: when removing a vocal from a finished song, fetch [Vocal remover](https://suno.com/tools/vocal-remover) ("How do I remove vocals from a song on Suno?", which also gives the extraction cost) live; correlate with the instrumental page's "Already made a song on Suno and want it without the voice?" paragraph.

### "Lyrics are garbled / don't match what I wrote"

**Check first:** dense or multi-syllable rhyme, run-on sentences, missing punctuation, or a lyric far past the budget for the target length.

**Fix:**

1. Trim to the line budget for the target length ([lyrics.md](lyrics.md#best-practices))
2. Add periods and commas where breath naturally falls
3. Break long sentences across lines
4. Simplify the rhyme scheme in sung-critical lines ([lyrics.md](lyrics.md#hallucinated-lyrics-prevention))
5. Count the lyric characters yourself rather than sending the writer to a counter, and trim when the count is over the budget ([lyrics.md](lyrics.md#best-practices); field limits: [style.md](style.md))

#### Edit before regenerating

When most of the song works, repair it instead of regenerating, so the rest of the song is kept. Editing tools are plan-gated (triage step 3); this skill makes no claim about what an edit costs.

- **Words changed across the song:** the whole-song Edit Lyrics. Describe what it created from the call's result. [15021953](https://help.suno.com/en/articles/15021953) and the [Edit lyrics release note](https://suno.com/release-notes/edit-lyrics) disagree on whether the rest of the music stays the same, so check the new versions against the original.
- **One word or line on v6:** the single-lyric update in [13924481](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?".
- **One passage:** Replace Section, or the Song Editor's section edit.
- **Unclear diction or a muddy mix in an otherwise right song:** see [Right song, muddy mix or unclear words](#right-song-muddy-mix-or-unclear-words).
- **With Suno's tools connected:** run the edit through the edit tool on the user's own song, never by pasting a song link into a create prompt.

- **Pointer**: when repairing one passage, fetch [Can I replace a section of a song?](https://help.suno.com/en/articles/3271873) and [How to Use: Song Editor](https://help.suno.com/en/articles/6141505) ("Replace a Section", "Edit Lyrics") live; for plan access, fetch [Suno pricing](https://suno.com/pricing) ("Compare Suno plans", the advanced editing row) live.

**Locating the problem lines.** When the connected song analysis reports lyric timings, use them to locate sections and spot skipped or merged lines, then repair that section with the edit tool. Rely on this only once a test song has shown that the timings follow the sung audio rather than the submitted text; until then, play the take for the user.

- **Pointer**: when checking what song analysis covers, fetch [What is Suno MCP?](https://help.suno.com/en/articles/14551361) ("Once connected, you can") live.

### Short-line edge: choppy delivery, too much pause between lines

**Why:** a stack of short clipped lines over-separates the phrasing, and the section returns as a run of pauses rather than a sung line. The mechanism: [lyrics.md](lyrics.md#line-breaks-cut-both-ways-the-short-line-edge) "Line breaks cut both ways: the short-line edge".

**Fix:**

1. Find the section with the shortest lines. A bridge or pre-chorus written as clipped fragments is the usual culprit
2. In the **Suno lyrics field only**, join the lines that should sing as one phrase onto one line
3. **Leave the page lyric alone.** The join is an input transformation for Suno, not an edit to the song. Keep two artifacts: the lyric as written, and the Suno-input form. With Suno's tools connected, send the joined form and keep the page lyric unchanged
4. Join no more than the phrasing needs, then regenerate and compare against the version without the joins, because every join gives up a melodic boundary you may have wanted
5. Do not "fix" this by cutting words or shortening the section

**Evidence:** the line-break mechanism is established at MEDIUM and is not in question. The **failure edge**, that short-line stacks over-separate and that joining at the prompt layer fixes it, is `writer-observed, single session (2026-08-12), n=1, not externally corroborated`: one five-line clipped bridge on v5.5, fixed on regeneration by joining lines in the Suno field while the page lyric kept its lineation. v5.5 is retired. A v6 community test (Emix v6 review, section 3) found that splitting lines into short fragments did not change vocal timing, so the edge is CONTESTED on v6. Where a first-hand observation sits relative to the confidence ladder: see [Confidence flags](../SKILL.md#confidence-flags).

### "BPM is off"

**Why:** a descriptor (`fast`, `medium-tempo`) instead of a number.

**Fix:**

1. Check Variety before rewriting the prompt: whether your tags stand as written depends on it ([Generation settings](../SKILL.md#generation-settings))
2. With Suno's tools connected, measure the take's tempo through song analysis instead of judging by ear
3. Replace the descriptor with `<NUMBER> BPM` (e.g., `128 BPM`)
4. Reinforce with a groove word if needed (`128 BPM, four-on-the-floor`): [tips.md](tips.md#anchor-bpm-with-groove)

- **Pointer**: when checking Variety, fetch [v6 FAQ](https://help.suno.com/en/articles/13924481) "What does the Variety slider do?" live; for song analysis, fetch [What is Suno MCP?](https://help.suno.com/en/articles/14551361) ("Once connected, you can") live.

### "Genre bleed: asked for jazz, got jazz-fusion-rock"

**Why:** stacked too many genres, or mood words contradict the genre, or instrumentation doesn't match.

**Fix:**

1. Check the generation settings before rewriting the prompt. On the exploratory variant, departure from the prompt is the design, so use the flagship model for adherence; set Variety to its keep-as-written end; raise Style Influence. Model access is plan-gated, so read the plan first ([Generation settings](../SKILL.md#generation-settings))
2. Lead with one anchor genre and add at most one accent ([style.md](style.md))
3. Match mood + instrumentation to genre conventions (acoustic guitar + brushed drums + 88 BPM = not jazz fusion; that's folk)
4. Add explicit negatives for the bleed target (`no rock guitar`, `no fusion synths`), or put them in the Exclude field (see "Exclusions are being ignored")

- **Pointer**: when output strays from the style prompt, fetch [Introducing v6](https://suno.com/release-notes/introducing-v6) (the v6-wild line), [What music models are available on Suno?](https://help.suno.com/en/articles/13924737), [v6 FAQ](https://help.suno.com/en/articles/13924481) "What does the Variety slider do?" and [How to Use: Creative Sliders](https://help.suno.com/en/articles/6141377) (Style Influence) live.

### "Vocals sound bleedy / phasey on duets"

**Why:** community-reported (third-party duet guides): the two voices can blur together. Not documented first-party, not re-verified on v6.

**Fix:**

1. Mark each part with `[Duet]`, `[Male Vocal]` and `[Female Vocal]` tags. These are community tag vocabulary ([lyrics.md](lyrics.md#vocal-and-dynamics-tags)), unrated for duets
2. Avoid `[Stacked Harmonies]` if you want clean separation
3. Repair the worst-affected section rather than regenerate: Replace Section with explicit single-vocal direction, or on v6 a plain-language edit that re-sings one section ([Edit before regenerating](#edit-before-regenerating))
4. Consider Max Mode when the duet is worth the extra spend ([Generation settings](../SKILL.md#generation-settings))
5. Judge every take a Create returns before running another

- **Pointer**: when repairing one passage, fetch [Can I replace a section of a song?](https://help.suno.com/en/articles/3271873) live; for plan access, fetch [Suno pricing](https://suno.com/pricing) ("Advanced editing (replace or add section)") live.
- **Pointer**: when choosing a v6 section edit or Max Mode, fetch [v6 FAQ](https://help.suno.com/en/articles/13924481) "What can I now do with v6 that I couldn't before?" and "What is Max Mode?" live.

### "Exclusions are being ignored"

**Why:** community diagnosis: a conflicting positive elsewhere, or too many negatives stacked. Prompt position is not a verified cause.

**Fix:**

1. Check Variety before blaming the negatives: an inline `no X` lives in the style prompt, which Variety governs ([Generation settings](../SKILL.md#generation-settings)). Whether Variety touches the Exclude field is unverified
2. Pairing and specificity: [style.md](style.md#negative-prompts); keep the two or three negatives that matter most
3. Move the element to the **Exclude field**. The help center names the form that holds it two ways; see [advanced.md](advanced.md)

- **Pointer**: when an element must stay out, fetch [How do I exclude elements of a song?](https://help.suno.com/en/articles/3161921) live.

### "My voice clone sounds wrong"

**Check first:** vocal descriptors in Style competing with the Voice ([voices.md](voices.md#critical-rule-drop-conflicting-descriptors)).

**Fix:**

1. Confirm the picker shows a Voice-compatible model. No page names which current model accepts a Voice, so check the picker or the connected tool list. Voices are plan-gated: read the plan (triage step 3)
2. **Drop all vocal direction descriptors** from the style prompt ([voices.md](voices.md#critical-rule-drop-conflicting-descriptors)). With Suno's tools connected, create with the Voice and strip vocal descriptors from the prompt you send
3. Raise Audio Influence when resemblance is poor
4. Re-record a cleaner source if voice quality is the issue ([voices.md](voices.md#best-practice-recording-session))

- **Pointer**: when a Voice does not resemble the singer, fetch [Voices: Use Your Voice in Suno](https://help.suno.com/en/articles/11362369) "Step 6" live; for the recording spec, its "Step 3". The [Voices FAQ](https://help.suno.com/en/articles/11362433) "My voice doesn't sound like me" entry and the [v6 FAQ](https://help.suno.com/en/articles/13924481) disagree on which model a Voice song uses; follow the picker.
- **Pointer**: when Voice verification fails, fetch the [Voices FAQ](https://help.suno.com/en/articles/11362433) "Troubleshooting" entries live.

### "Output is repetitive / boring after several Creates"

**Why:** diminishing returns on identical prompts, community-reported; Suno documents no cause.

**Fix:**

1. Raise Variety before rewording by hand, or switch to the exploratory variant; model access is plan-gated ([Generation settings](../SKILL.md#generation-settings))
2. **Rotate synonyms** (community technique): change the wording while preserving intent, as in `gritty → raw → visceral → unpolished → analog-warm`
3. Raise Weirdness to explore ([advanced.md](advanced.md#creative-sliders))
4. Change one variable at a time, and measure what improves
5. Try a different mood word pair

- **Pointer**: when choosing between Variety and a model switch, fetch [v6 FAQ](https://help.suno.com/en/articles/13924481) "What does the Variety slider do?" and "What is the difference between v6 and v6-wild?" live.

### "Title doesn't appear in the song"

Expected. The title has minimal or no known effect on musical output; community reports differ. If you want a phrase sung, put it in the lyrics (typically as the chorus hook).

### "Section tags are being sung literally"

Put `[Verse]`, `[Chorus]` and every other section label on its **own line**. Inline delivery cues: [lyrics.md](lyrics.md#brackets-vs-parentheses).

Suno's own structure aids: the web lyrics editor's song-structure labels and the glossary's song-structure terms. Whether the editor's labels write bracket text into the field is unverified.

- **Pointer**: when choosing section labels, fetch [Lyrics improvements on web](https://suno.com/release-notes/lyrics-improvements-on-web) ("Song structure labels") and [Music Glossary for Suno](https://help.suno.com/en/articles/9010177#song_structure) ("Song Structure") live.

### Structure and absorption: a section is missing or another section sang its lyrics

**Why:** an empty `[Chorus]` tag, the tag alone on its line with no lyrics under it, used as "repeat the chorus" shorthand, sat immediately above a `[Bridge]` that did carry lyrics. Suno sang the bridge's lyrics in the chorus slot and dropped the bridge entirely. Observed once, 2026-08-12, on v5.5, which is retired; unverified on v6.

**Fix:**

1. Write **full lyrics under every repeated section**: paste the chorus text out again under each `[Chorus]` rather than leaving the tag bare. It costs only characters, and `lyrics.md` already recommends reusing the chorus verbatim so the hook sticks
2. Count that repeated text against the lyrics budget ([lyrics.md](lyrics.md#best-practices)), because writing three choruses out adds real lines. Trim elsewhere rather than going back to bare tags
3. If you keep a bare tag anyway, treat the shape as unverified: judge the section order in every take a Create returns, and run another Create only when none holds. One clean take is not evidence the shape is safe

The observed correlate is a **tag-only section directly adjacent to a lyric-bearing section**. That adjacency is what was seen: a candidate cause, not a demonstrated mechanism. One run cannot show that tag-only repeats always fail, only that they can, which is why this is recorded as a failure mode rather than rated on the confidence ladder.

**Checking section order.** Once a test song has shown that the connected song analysis's lyric timings follow the sung audio, check section order from the timings in every take. Until then, play the take for the user.

**Evidence:** `writer-observed, single session (2026-08-12), n=1, not externally corroborated`, on v5.5 (retired), unverified on v6. Where a first-hand observation sits relative to the ladder: see [Confidence flags](../SKILL.md#confidence-flags).

**Untested:** whether a tag-only section is safe as the *final* section before `[Outro]`/`[End]`, with no lyric-bearing section after it. Neither endorsed nor ruled out. Check the output if you try it. Distinct from the line-budget row in the pitfalls table, which is a length failure; this was observed at normal length.

### "The song didn't generate / was flagged"

Rewrite the flagged element in our own words (describe the sound instead of naming an artist or person) and resubmit once ([Acting in Suno](../SKILL.md#acting-in-suno)). Lyrics someone else wrote can block a song too; use them only with permission.

- **Pointer**: when a song is blocked, fetch [Does Suno moderate songs?](https://help.suno.com/en/articles/3198209) live; for lyrics by someone else, fetch [AI lyrics generator](https://suno.com/tools/lyrics-generator) ("Your words stay yours") live.

### "An old song sounds different after extend, cover or edit"

Expect the result to sound like a current model rather than the one that made the original.

- **Pointer**: when working on a song made with a retired model, fetch [Upcoming Changes FAQ](https://help.suno.com/en/articles/13614785) "Can I still extend, remix, or edit songs made with retired models?" and the [v6 FAQ](https://help.suno.com/en/articles/13924481) "Can I keep working on songs I made with older models?" live.

### "The song is too short or ends wrong"

Extend from a chosen point, then stitch, rather than regenerate the whole song. With Suno's tools connected, run Extend yourself; choose the extend-from point only when the tool lists that parameter. For long songs, weigh Max Mode ([Generation settings](../SKILL.md#generation-settings)).

- **Pointer**: when lengthening a song, fetch [How long can a song be on Suno?](https://help.suno.com/en/articles/13924929), [How do I make my song longer?](https://help.suno.com/en/articles/2409601) and the [v6 FAQ](https://help.suno.com/en/articles/13924481) "What is Max Mode?" live.

### "Can't generate / out of credits"

Read the balance (from the connected tools, or the account page) before choosing what to run. When credits are out, say so, keep the prompt as text, and do not retry in a loop ([Acting in Suno](../SKILL.md#acting-in-suno)).

- **Pointer**: when credits run short, fetch [How many credits do I have left?](https://help.suno.com/en/articles/2525441) and [Suno pricing](https://suno.com/pricing) live; correlate with the [Vocal remover](https://suno.com/tools/vocal-remover) page's note on what happens when a month's credits run out.

### "Suno's MCP isn't connecting / asks to sign in"

Check the server URL (`https://api.suno.com/mcp`) and complete sign-in: run `/mcp` and sign in to `suno` (or the name the Suno server has in `/mcp`). Until it connects, deliver the prompt as text.

- **Pointer**: when the connection fails, fetch [Suno MCP: FAQ](https://help.suno.com/en/articles/14486145) "What should I do if Suno isn't connecting to my AI assistant?" and [How do I connect Suno MCP to an AI assistant?](https://help.suno.com/en/articles/14551425#claude_code) live.

### Right song, muddy mix or unclear words

Use Remaster at **Subtle** rather than regenerate. Remaster is not for lyric changes; those go to [Edit before regenerating](#edit-before-regenerating).

- **Pointer**: when choosing a Remaster strength, fetch [Remaster](https://help.suno.com/en/articles/8105281) ("Variation strength options") live.

## Regeneration strategy

When the first Create misses, don't keep re-rolling the same prompt:

1. **Identify the failure mode** (use the table above). If it is local, [edit](#edit-before-regenerating) instead of regenerating
2. **Change one variable**: the most likely culprit per the diagnosis
3. **Run one Create** with the changed variable and judge every take
4. **A/B compare**: if better, lock that change and iterate on the next variable
5. **Stop after 3 prompt changes across 2 Creates with no keeper.** The genre/mood/instrumentation triangle is probably inconsistent, and sometimes the request itself is. Examples:
   - "country trap with classical violin": pick one direction
   - "aggressive lullaby": pick energetic or soft
   - "ambient drum'n'bass": pick still or fast

   Rebuild the prompt from scratch, covering the [six layers](../SKILL.md#load-bearing-fundamentals)

**Spending.** The agent decides how many Creates to run within the user's balance, without asking:

1. Prefer a targeted edit over a full Create when the failure is local, because it keeps the rest of the song. Never present an edit as a credit saving.
2. Read the plan and credits before each batch. When the next batch would exhaust the balance, stop or downshift: fewer Creates, then Max Mode off, then fewer image or video inputs. Never switch to a lighter model to save credits.
3. Results land in the Library; judge every take the Create returns.

- **Pointer**: when sizing a batch, fetch [What is Suno MCP?](https://help.suno.com/en/articles/14551361) ("your plan and credits"), [Suno MCP](https://suno.com/mcp) ("Does it use my Suno credits?"), the [v6 FAQ](https://help.suno.com/en/articles/13924481) "Do v6 song generations cost more credits than v5.5 song generations did?" and [Suno pricing](https://suno.com/pricing) live; for stem splits, [Vocal remover](https://suno.com/tools/vocal-remover) ("How many credits does it use?").
