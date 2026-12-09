# Stable / Unstable: the Song-Wide Diagnostic

Pat Pattison, primary source *Writing Better Lyrics* (2009), Chapter 18
"Prosody: Structure as Film Score" and Chapter 21 "The Great Balancing Act",
with supporting material from *Essential Guide to Lyric Form and Structure*
(1991), Chapters 1-3 and 5, and *Songwriting Without Boundaries* (2011),
Challenge 4. Stable/unstable is Pat's own umbrella term: it is not a rhyme
tool he extended, it is the lens he applies to every element of a section.

Use this when a draft is "missing something" but the writer cannot name what.
Stable/unstable is the meta-question that surfaces prosody mismatches without
diagnosing rhyme, meter, form, or melody in isolation.

<!-- ai-slop-ignore-start: verbatim Pat Pattison quotation, Writing Better Lyrics Chapter 18; carries the book's em dash -->
> "Looking at your sections through the lens of stability or instability is a
> practical tool for creating prosody because you'll be able to use it for
> every aspect of your song: the idea, the melody, the rhythm, the chords, the
> lyric structure — everything. It governs the choices you make. Ask yourself:
> Is the emotion in this section stable or unstable? Once you answer that
> question, you have a standard for making all your other choices."
>
> *Writing Better Lyrics* (2009), Chapter 18
<!-- ai-slop-ignore-end -->

## Contents

- [Core idea](#core-idea)
- [The five elements of structure](#the-five-elements-of-structure)
- [Lyric stability levers](#lyric-stability-levers)
- [How to diagnose](#how-to-diagnose)
- [Matching, mismatching, and deliberately mismatching](#matching-mismatching-and-deliberately-mismatching)
- [Stability as section design](#stability-as-section-design)
- [Worked diagnostic](#worked-diagnostic)
- [Coaching prompts](#coaching-prompts)
- [Anti-patterns](#anti-patterns)
- [Provenance of this file](#provenance-of-this-file)
- [Cross-references](#cross-references)

## Core idea

Stability and instability are the practical lens Pat puts over prosody. In his
words:

<!-- ai-slop-ignore-start: verbatim Pat Pattison quotation, Writing Better Lyrics Chapter 18; carries the book's em dashes -->
> "Every section of every lyric you write uses five elements — always the same
> five elements — of structure. These elements conspire to act like a film
> score and, in and of themselves, create motion. And motion always creates
> emotion, completely independent of what is being said. Ideally, structure
> should create prosody — support what is being said — strengthening the
> message, making it more powerful."
>
> *Writing Better Lyrics* (2009), Chapter 18
<!-- ai-slop-ignore-end -->

> "The elements all join together to support the central intent, idea, and
> emotion of the work. Everything fits. Prosody: the appropriate relationship
> between elements."
>
> *Writing Better Lyrics* (2009), Chapter 18 "Prosody: Structure as Film Score"

## The five elements of structure

Pat's list, verbatim: "number of lines / length of lines / rhythm of lines /
rhyme scheme / rhyme type."

<!-- Pat's scansion vocalization; not a misspelling --><!-- spellchecker:off -->

| Element | Stable | Unstable |
|---|---|---|
| **Number of lines** | Even: "solid, resolved, balanced, stable" | Odd: "off balance, unresolved, incomplete, unstable" |
| **Length of lines** | "Two lines of equal length, because they're balanced, tell you to stop." | "Lines of unequal length, because they do not reach a point of balance, tell you to keep moving" |
| **Rhythm of lines** | Regular: moves along in even groups of two (da DUM) | Variations that throw the pattern off kilter |
| **Rhyme scheme** | Rhyme close together: "This sounds finished. It stops us. It feels resolved, stable." | Rhyme delayed or absent: "Now we feel the push forward"; no rhyme leaves "our ear ... a little lost" |
| **Rhyme type** | Perfect rhyme: full resolution; family, additive and subtractive come close | Assonance, consonance: leave things hanging ([stability scale](rhyme-types.md#stability-scale)) |

<!-- spellchecker:on -->

Pat's caution on line length: "the length of a line is not determined by the
number of syllables, but by the number of stressed syllables, because the
number of stressed syllables helps determine the number of musical bars."

## Lyric stability levers

Lyric stability is not one thing. It is the sum of several smaller choices.

| Lever | Stable | Unstable |
|---|---|---|
| Rhyme type | Perfect, then family, additive, subtractive | Assonance, consonance |
| Rhyme scheme | Couplets (aabb): closes each pair | Alternating (abab), enclosed (abba), abbb, no rhyme |
| Closure | Expected closure | Deceptive closure, unexpected closure |
| Number of phrases | Even | Odd |
| Length of phrases | Balanced (equal stress counts) | Unbalanced (unequal stress counts) |
| Rhythm | Regular, paired feet | Deliberate variations that throw it off kilter |

Pat's rule for the whole table, verbatim from *Essential Guide to Lyric Form
and Structure* (1991), Chapter 1:

> "The answer is that unbalanced sections create a sense of forward movement,
> while balanced sections stop the motion. Like a juggler, you rely on moving
> and stopping to create special effects in your act."

<!-- unaudited: tone of voice as a stability lever is not in any of the four
books; "tone of voice" returns 0 hits across all four. Attributed to Berklee
Online / Coursera material that has not been read. Source unverified. -->

Unaudited (non-book) lever: tone of voice. Two recordings of the same lyric
can carry opposite stability, so sing the draft both ways.

## How to diagnose

Ask the meta-question of each section, then of each line:

1. **Ask Pat's question first**: "Is the emotion in this section stable or
   unstable? Once you answer that question, you have a standard for making all
   your other choices."
2. **Walk the five elements** of that section and mark each stable or
   unstable: number of lines, length of lines, rhythm of lines, rhyme scheme,
   rhyme type.
3. **For each line**, ask the same question, and check the moment it sits in.
4. **Flag the mismatches.** Pat's test case: "Baby, you're the answer to all
   my prayers. I'll be with you forever. I'm your rock. You can count on me,"
   said in an odd number of lines. His verdict:

   <!-- ai-slop-ignore-start: verbatim Pat Pattison quotation, Writing Better Lyrics Chapter 18; carries the book's em dash -->
   > "Do you trust this guy? I don't think so. Something doesn't feel right —
   > there's a mismatch between what is being said and how it's put together,
   > how it moves. Though the message promises stability, the motion creates
   > instability, which pulls the rug out from under the narrator. It creates
   > irony."
   <!-- ai-slop-ignore-end -->

Diagnosis output template:

```text
Section: <verse 1 | chorus | etc.>
Emotion in this section: <one phrase>  ->  <stable | unstable>

- Number of lines:   <count> <even = stable | odd = unstable>
- Length of lines:   <stress counts per line> <balanced | unbalanced>
- Rhythm of lines:   <regular | variations, and where>
- Rhyme scheme:      <aabb | abab | abbb | none> <stops | pushes forward>
- Rhyme type:        <perfect | family | additive | subtractive |
                      assonance | consonance> <resolves | hangs>
- Closure:           <expected | deceptive | unexpected>

Verdict: structure supports / fights / ironizes the emotion
```

Repeat per section.

## Matching, mismatching, and deliberately mismatching

Three modes:

1. **Match**: stability of writing aligns with stability of the emotion.
   The lyric "feels right" because nothing fights the meaning.
2. **Mismatch**: the structure contradicts the message, and the structure
   wins. In "Can't Be Really Gone" the narrator's message and Pat's reading
   of the unstable five-line verse pull apart. The message:

   <!-- ai-slop-ignore-start: verbatim Pat Pattison wording of the narrator's message in "Can't Be Really Gone", Writing Better Lyrics Chapter 18; carries the book's em dash -->
   > "look at the evidence — it proves she'll be coming back"
   <!-- ai-slop-ignore-end -->

   Pat's reading: "the feeling we get from the unstable structure (which is
   acting like a film score) is that he's wrong and perhaps a bit hysterical
   or, at least, in denial."
3. **Mismatch used on purpose**: the same move, chosen. "It creates irony."

Pat's framing of the whole question: "There are no rules, only tools." And on
whether the original writer planned it: "So, did Gary Burr think about all
this stuff as he wrote 'Can't Be Really Gone'? Maybe, maybe not. The important
issue is: You can."

## Stability as section design

> "Writing lyrics is a high-wire act: The way you keep or lose your balance
> makes all the difference to your audience. Sometimes a little aerial drama
> may be just what you need to get and keep your listeners' undivided
> attention.
>
> Here's a very simple balancing (or unbalancing) technique: Control the
> number of phrases in your sections, and you can learn to keep or lose your
> balance in just the right places.
>
> In general, assuming that phrase lengths are more or less equal, and the
> rhyme scheme moves more or less evenly, an even number of phrases creates a
> balanced section; an odd number, an unbalanced section."
>
> *Writing Better Lyrics* (2009), Chapter 21 "The Great Balancing Act"

Pat's simplest case is bare repetition. An even number of phrases is stable:

```text
Your body is a wonderland
Your body is a wonderland
```

An odd number is unstable:

```text
Your body is a wonderland
Your body is a wonderland
Your body is a wonderland
```

"Not a hard concept, but a very useful one." The same effect without
repetition, in a three-phrase section:

```text
How am I to reach you
When am I to touch you
How am I to hold you
```

<!-- ai-slop-ignore-start: table quotes Essential Guide to Lyric Form and Structure verbatim; the Chorus row carries the book's em dashes, and a table cannot be fenced any narrower -->
| Section | Default | Pat's reason, from the books |
|---|---|---|
| Verse | **Closes down**: it sets the standard | Ch 5's verse job list ends "4. To set structural standards for the lyric, / thus, 5. Verses should close down." A verse is the point of comparison, not automatically the unstable section: "Verses establish BALANCE, PACE, FLOW, CLOSURE, AND CLOSURE TYPE for the lyric, setting a point of comparison for other structures in the lyric." |
| Chorus | Stable | "Because the Chorus is a CENTRAL SECTION — a place where ideas are completed — the end of the Chorus should stop forward motion. This creates the feeling of 'starting over again' in the next section." Ch 5's chorus list: "4. Is typically the lyric's most balanced section. / thus, 5. Stops forward motion." |
| Refrain | Not a section, so no stability of its own | "This is not a section at all. It is just a name for the part of a Verse that contains the CENTRAL IDEA and gets repeated in the other Verses." Scan the verse it lives in, not the refrain. |
| Bridge | Unstable | "3. It unbalances the section by moving away from established structures, creating structural tension. … thus, 5. It is frequently the lyric's most unbalanced section." |
| Transitional bridge | Unstable, and shortest | "Thus, 5. It is usually the lyric's shortest and most unbalanced section." And from Chapter 1: "Using an odd number of phrases to unbalance a section works wonders if you want to build up pressure, for example, in a transitional section between verse and chorus." |
<!-- ai-slop-ignore-end -->

Quotes above from *Essential Guide to Lyric Form and Structure* (1991),
Chapter 5, except the "works wonders" sentence, which is Chapter 1.

Two readings this table rules out: the verse is not the unstable section by
default, because Chapter 5's own verse list says verses close down; and "the most
balanced element in the lyric" is what Chapter 5 says about the **chorus** of
"Years", not about a refrain.

Pat's technique for pushing a second verse forward, from *Essential Guide to Lyric
Form and Structure* (1991), **Chapter 1**, not 2009:

> This unbalancing strategy is also useful when you have two verses that lead
> into a chorus. Make the first verse completely balanced, then unbalance the
> second verse by adding an extra phrase. This unbalancing will make it move
> forward into the chorus. The first and second verses of Kevin Cronin's "CAN'T
> FIGHT THIS FEELING" provide a good example.

> Unbalancing the second verse makes it move forward. It throws it into the air,
> just like juggling. Notice that if you reverse the two verses, the motion
> stops.

Chapter 5 returns to the same verse 2 to make a rhythm point instead. See
[section building](section-building.md), "The same trick in 'Can't Fight This
Feeling'".

## Worked diagnostic

A two-verse / chorus / verse / chorus draft where verse 1 lands fine but
the chorus feels weak:

- Central intent, idea, and emotion: defiant relief after walking out.
- Character: stable (resolved).
- Verse 1: unstable (image-driven, fragments, family rhyme, suspended
  closure). Matches the "before-the-decision" moment. Verdict: supports.
- Chorus: also unstable (alternating rhyme abab, kissin'-cousin rhyme on
  title, conditional phrasing). Verdict: mutes the emotion.
- Fix: stabilize the chorus. Switch the title-rhyme pair to perfect or
  family. Switch the chorus rhyme scheme to a couplet. Switch the chorus
  verb tense to present declarative. Test the new chorus against the same
  verse 1.

The diagnosis names where to push. The fix is craft choices in the
[rhyme strategy](rhyme-strategy.md), [form](form.md), and
[prosody](prosody.md) files.

## Coaching prompts

Use these when a writer says "something's off":

- What is the central intent, idea, and emotion in one phrase?
- Is that emotion stable or unstable in character?
- For each section: is the lyric stable or unstable, and how do you know?
- Where does the rhyme stability fight the lyric stability?
- Where does the phrase count or length contradict the section's job?
- Where does verb tense or POV fight the moment?
- If you sang the chorus in a different tone of voice, would its stability
  change? Does the recording match the printed page?

## Anti-patterns

- **Treating stable/unstable as a property of the writer's style**: it is
  a property of each lever, each section, each line. Reset per song.
- **Defaulting all verses to unstable and all choruses to stable** without
  checking the central intent, idea, and emotion. Some emotions want a stable
  verse and an unstable chorus.
- **Picking remote rhyme types because they sound fresh** without asking
  whether the moment wants more or less closure.
- **Ignoring the tone-of-voice axis** because it cannot be seen on the
  page. Tone overrides typography.
  <!-- unaudited: "tone of voice" returns 0 hits across all four books; this
  axis is non-book (attributed to Berklee Online in prosody.md). Retained as
  paraphrase, not presented as Pat's printed guidance. -->

<!-- The "different tone of voice" coaching prompt above carries the same
non-book caveat. -->

## Provenance of this file

Pat's printed text is quoted and cited. Two things here are **not** his: the
**tone-of-voice axis** (marked inline; non-book, attributed to Berklee
Online in `prosody.md`; 0 corpus hits), and the **worked diagnostic**, which is
this file's own applied example rather than a case Pat prints.

Do not attribute a "central emotion" quote to Pat: no such quote appears in
any of the four books (0 hits). His sentence is in *Writing Better Lyrics* (2009),
Chapter 18, and the phrase is used in his wording, "central intent, idea, and emotion".

## Cross-references

- [rhyme strategy](rhyme-strategy.md): picking rhyme types by stability intent
- [prosody](prosody.md): motion as the umbrella concept; this file gives
  the diagnostic discipline that prosody decisions answer to
- [meter](meter.md): defines the deceptive / unexpected closure the Closure
  row sorts by
- [form](form.md): section-level stability defaults
- [phrasing](phrasing.md): front-heavy / back-heavy as another stability
  lever at the bar level
- [point of view](point-of-view.md): POV and tense as stability levers
- [hook](hook.md): title's stability character vs hook position
- [Five Compositional Elements](five-compositional-elements.md): the
  five-row diagnostic that pairs with this file's lever table
- [lyric-melodic roadmaps](lyric-melodic-roadmaps.md): when lyric stability
  fights the melody's stability shape
