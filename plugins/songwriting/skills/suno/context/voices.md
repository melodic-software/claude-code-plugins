# Voices, Personas and Custom Models

Voices clones your singing identity. Personas carry a song's sound. Custom Models tune a model to your catalog.

## Access and model

Never promise Voices for a plan from memory. With Suno tools connected, read the user's plan through them first; on a plan where access is unclear, try it and report what happened without promising access. Plan and credit reading is the hub's ([Generation settings](../SKILL.md#generation-settings)).

- **Pointer**: when checking whether a plan includes Voices, fetch <https://suno.com/pricing> "Compare Suno plans", Voices row, live.
- **Pointer**: when Voices is missing for a user, fetch <https://help.suno.com/en/articles/11362369> "Why Aren't Voices Available in My Location?" and the <https://suno.com/voices> FAQ "Why isn't Voices available in my location?" live.
- **Source conflict**: <https://suno.com/pricing> ("Compare Suno plans", Voices row), <https://suno.com/voices> (FAQ "Why can't I find the option to record/ upload my Voice?"), the release note <https://suno.com/release-notes/updates-to-voices> and <https://suno.com/tools/lyrics-generator> ("Free to start, every day") disagree on Free-plan Voices access.

Generate a Voice song only on a model the model picker, or the connected create tool, accepts for a Voice. Name no mode for it.

- **Pointer**: when choosing a model for a Voice song, fetch <https://help.suno.com/en/articles/11362369> "Step 6: Generate a Song with Your Voice" and the tip at the end of <https://help.suno.com/en/articles/13924993> live.
- **Source conflict**: <https://help.suno.com/en/articles/11362433> (Troubleshooting), <https://help.suno.com/en/articles/11362369> ("Step 6: Generate a Song with Your Voice"), <https://help.suno.com/en/articles/13924481> ("What happens to old Suno models?") and <https://help.suno.com/en/articles/13924993> disagree on which model a Voice song uses.

## What a Voice is

- **Pointer**: when explaining what a Voice keeps from the recording, fetch <https://suno.com/voices> "Turn your voice into music." live.
- **Pointer**: when explaining how a Voice is used on a song, fetch <https://suno.com/voices> "Hear yourself shine in any style." and <https://help.suno.com/en/articles/11362369> "Step 6: Generate a Song with Your Voice" live.
- **Pointer**: when the user asks who else can use their Voice, fetch <https://suno.com/voices> "For your use only." and its FAQ "Can someone cover or remix my songs that feature my Voice?" live.

For a steady project sound, pair a Persona for the sound with the Voice for the vocal ([Personas](#personas)). Whether a Voice and a Custom Model can drive one song together is untested: both are picked from the model dropdown, so test before promising the combination.

## Voice privacy and remix exposure

On a song that features the user's Voice, turn Allow remixes off unless the user wants others to reuse that song. With Suno tools connected and a tool that sets remix permission listed, the agent sets it itself and reports the setting. Leave song visibility at the account default; change it to Public only when the request names that action (the hub's [Acting in Suno](../SKILL.md#acting-in-suno)).

- **Pointer**: when turning remixing off for a song, fetch <https://help.suno.com/en/articles/5663873> "Can I control which of my songs can be remixed?" live.
- **Source conflict**: <https://help.suno.com/en/articles/11362433> ("Can someone cover or remix my songs that feature my voice?") and <https://suno.com/voices> (FAQ "Can someone cover or remix my songs that feature my Voice?") disagree on whether others' covers or remixes of a Voice song carry the owner's voice. The decision above holds under either reading.

**LOW-MEDIUM, one r/SunoAI thread, observed on v5.5:** when saving a voice, if the dialog shows a public or visibility switch, leave it off. Source: [r/SunoAI, "Another useful trick to use your own voice in Suno, even if you cannot sing well"](https://www.reddit.com/r/SunoAI/comments/1ujzbqj/another_useful_trick_to_use_your_own_voice_in/).

Our inference, untested: that report may describe Personas, whose default visibility <https://help.suno.com/en/articles/3484161> "Create a Persona" covers, and which are now reached from the Voices menu (<https://help.suno.com/en/articles/11362433> "Does Voices replace Personas?").

## Creating a Voice

Recording, the spoken verification and the rights confirmation are the user's own acts. The agent prepares the user for them and never performs or attests to them, through Suno tools or otherwise. Anything else in the flow, such as the visibility switch at save, is a human step unless the connected server's tool list covers it.

- **Pointer**: when deciding which Voice steps the agent can run, read the connected server's tool list; for a summary of what Suno's MCP covers, fetch <https://help.suno.com/en/articles/14551361> live.

When the user already has a Suno song in their own voice, offer it as the source. With Suno tools connected, the agent can browse the library for candidates; the user creates the voice.

- **Pointer**: when choosing a voice source, fetch <https://help.suno.com/en/articles/11362369> "Step 2: Create or Select a Voice" and <https://help.suno.com/en/articles/11362433> "Does Voices replace Personas?" (the path from a library song) live.

### Recording requirements

After the upload, the user picks the 2-minute window: choose the one with the widest dynamic and emotional range.

- **Pointer**: when preparing a recording, fetch <https://help.suno.com/en/articles/11362369> "Before You Begin" and "Step 3: Upload or Record Your Audio" (with its tip) live. Correlate with <https://suno.com/blog/6-tips-for-voices> "1. Find a Quiet Place to Record." and "4. Record as Long as You Can."

### Verification and rights

- **Pointer**: when the user reaches verification, fetch <https://help.suno.com/en/articles/11362369> "Step 4: Verify Your Voice" live. On a failed verification, fetch the <https://suno.com/voices> FAQ "My Voice verification failed?" and <https://help.suno.com/en/articles/11362433> Troubleshooting live.
- **Pointer**: when the user completes the profile, fetch <https://help.suno.com/en/articles/11362369> "Step 5: Complete Your Voice Profile" live. The user ticks the rights confirmation.

## Best-practice recording session

Record one continuous acapella take covering three dynamics, then pick a 2-minute window that holds all three:

1. **Gentle / quiet section (~30s)**: soft, intimate, conversational
2. **Mid-dynamic section (~30s)**: standard performance, melodic line
3. **Intense / belted section (~30s)**: powerful, emotional peak

Same mic, same room, same distance across the whole take. Record dry: no reverb, no compression, no autotune.

Record in the delivery the songs will use: sing for sung songs, rap for rap.

Three separate clips is retired advice; use the one varied take.

### Two-stage bootstrap for non-singers

**LOW-MEDIUM, one r/SunoAI thread, observed on v5.5, untested here:** [r/SunoAI, "Another useful trick to use your own voice in Suno, even if you cannot sing well"](https://www.reddit.com/r/SunoAI/comments/1ujzbqj/another_useful_trick_to_use_your_own_voice_in/). Re-read the thread through the browser route ([research-recipes.md](research-recipes.md#phase-1-cheap-lookup), the r/SunoAI browser route) before relying on it.

For a writer who cannot deliver the sung session above, the reported route is to clone twice:

1. Record **30-60s of ordinary speech**, read anything with no singing, clean and dry, exported as WAV. Save it as a voice through the normal creation flow.
2. Generate a short a cappella test using that voice as the lead, with a style prompt asking for unaccompanied vocal and clipped, on-beat delivery. With Suno tools connected, the agent can run this generation.
3. Reported slider settings for that test: **Weirdness 0%, Style Influence 100%, Audio Influence ~95-100%.**
4. From the generated take, **create a second voice from the part where the voice actually sings**, using the library-song source ([Creating a Voice](#creating-a-voice)). That second voice is the one to use. The poster notes you can also try the whole generated piece.

Steps 1 and 4 are voice creations, so they stay with the user. Voice #2 learns Suno's synthesized singing, not the writer's; if the writer can sing the session above, prefer it. Whether a synthesized take passes verification is untested here (<https://help.suno.com/en/articles/11362369> "Step 4: Verify Your Voice").

**Reported failure mode:** the test generation usually arrives with a beat or backing behind the vocal. The poster reports that selecting only the cleanest sung span works better, and that the backing can be pushed back through Exclude or the style field. Upload-time vocal isolation is in <https://help.suno.com/en/articles/11362369> "Before You Begin"; Exclude is in <https://help.suno.com/en/articles/3161921>.

## Generating with a Voice

With Suno tools connected, the agent generates Voice songs itself, choosing the model per [Access and model](#access-and-model) and Audio Influence per the section below; the UI steps are the fallback. Read the plan and credits before promising Voices or spending Max Mode credits (hub [Generation settings](../SKILL.md#generation-settings) and [Acting in Suno](../SKILL.md#acting-in-suno)).

- **Pointer**: when the user generates in the UI, fetch <https://help.suno.com/en/articles/11362369> "Step 1: Open the Add Voice Dialog" and "Step 6: Generate a Song with Your Voice" live.

When a long Voice song drifts in vocal identity, offer Max Mode, weighed against credits per the hub.

Our inference, untested: with a Voice active and no vocal descriptors in the style, set Variety to its keep-as-written end so the style prompt is not rewritten with vocal descriptors added back. Likewise, if the magic wand adds vocal descriptors to the style, strip them ([style.md "Magic wand and My Taste"](style.md#magic-wand-and-my-taste)).

When the user wants a cover in their own voice, try Cover with their Voice added.

- **Pointer**: when adding a Voice to a Cover, correlate with the release note <https://suno.com/release-notes/remix-holiday-classics> and <https://suno.com/blog/remix-the-holiday-classics-on-suno>; no docs page covers adding a Voice to a Cover.

### Audio Influence with an active Voice

When resemblance is poor, raise Audio Influence in steps and compare takes. If a take starts carrying the recording's room or mic noise, back down and improve the source recording instead of pushing the slider further.

- **Pointer**: when tuning Audio Influence for a Voice, fetch <https://help.suno.com/en/articles/11362369> "Step 6: Generate a Song with Your Voice" and the <https://help.suno.com/en/articles/11362433> Troubleshooting entry "My voice doesn't sound like me" live.

## Critical rule: drop conflicting descriptors

When a Voice is active, keep vocal-identity words out of the style prompt so the prompt does not pull against the Voice. This rule covers an active Voice only.

**Drop these from the style prompt:**

- Gender markers (`female vocals`, `male vocalist`, `androgynous`)
- Tone descriptors (`raspy`, `breathy`, `airy`, `nasal`)
- Register descriptors (`falsetto`, `chest voice`, `belted`, unless the Voice was trained on belted material)

Also leave the Vocal Gender control unset (where it sits: <https://help.suno.com/en/articles/10153473>).

**Keep these:**

- Style/genre tags (genre, mood, instrumentation, BPM, production)
- Section tags in lyrics
- Performance directives in lyrics: these tell the cloned voice how to deliver, not what to be

Tag and directive syntax lives in [lyrics.md](lyrics.md#brackets-vs-parentheses).

Example style prompt with active Voice:

```text
indie folk, fingerpicked acoustic guitar, warm upright bass,
sparse brushed drums, 94 BPM, key of D minor,
no reverb wash, no synths, vintage tube warmth
```

Notice: zero vocal descriptors. The Voice handles vocal identity entirely.

## Multi-voice workflows

For duets or call-and-response across two cloned voices, put both singers in one shared Workspace. Each generates their parts with their own Voice, and a member whose plan includes Studio assembles them on separate tracks from the Studio library dock, then exports one mix. With Suno tools connected, the agent can split stems and organize workspaces when the tool list covers them; Studio assembly stays with the user.

- **Pointer**: when setting up the shared Workspace, fetch <https://help.suno.com/en/articles/14616961> live.
- **Pointer**: when checking who can open Studio, fetch <https://help.suno.com/en/articles/13670529> "Overview" live; for the library dock, fetch <https://help.suno.com/en/articles/13670849> live.

No page read (11362369, 11362433, suno.com/voices, 13924481) documents choosing a different Voice per section in one generation. Whether a plain-language section edit can switch the Voice is untested, so Studio assembly stays our route.

## Personas

Pick a Persona for the sound and a Voice for who sings; do not treat them as the same thing. Check a Persona's visibility before sharing it; make a Persona public through a Suno tool only when the live tool list shows one for it; otherwise it is a suno.com step for the user ([no-tool rule](../SKILL.md#detecting-the-tools)).

- **Pointer**: when creating a Persona or checking its visibility, fetch <https://help.suno.com/en/articles/3484161> "Create a Persona" live.
- **Pointer**: when finding where Style Personas are picked in Create, fetch <https://help.suno.com/en/articles/11362433> "Does Voices replace Personas?" live.
- **Pointer**: when checking whether a plan includes Personas, fetch <https://suno.com/pricing> (plan cards and "Compare Suno plans") live.
- **Source conflict**: <https://help.suno.com/en/articles/11362433> ("Does Voices replace Personas?") and <https://suno.com/voices> (FAQ "Does Voices replace Personas?") disagree on whether Voices replaced Personas.

## Custom Models

Train one Custom Model per coherent style, on a catalog the user owns. Mixing unrelated styles in one training set works against the reason to train a model.

- **Pointer**: when building a Custom Model or checking its requirements, fetch <https://help.suno.com/en/articles/11362497> live. Correlate with the <https://suno.com/custom-models> FAQ "How many Custom Models can I have?"
- **Pointer**: when checking whether a plan includes Custom Models, fetch <https://suno.com/pricing> "Compare Suno plans", Custom Models row, live.
- **Pointer**: when the user asks which model generation a Custom Model runs on, fetch <https://help.suno.com/en/articles/13924481> "How does old model deprecation impact custom models?" live.

When the user wants a collaborator to use their model, send them to the sharing steps. Use a Custom Model through Suno tools only when the create tool's model choice lists it.

- **Pointer**: when sharing a Custom Model, fetch <https://help.suno.com/en/articles/14616897> "How to Share Your Custom Model" and "Custom Model Access & Availability" live.
- **Source conflict**: <https://help.suno.com/en/articles/14616897> ("Custom Model Access & Availability") and the <https://suno.com/release-notes> entry "Collaboration on Suno", against the <https://suno.com/custom-models> FAQ "Who can use my Custom Model?", disagree on whether a Custom Model can be shared.

## Reporting / misuse

- **Pointer**: when someone's Voice is misused, fetch the <https://suno.com/voices> FAQ "Can I report a Voice?" and <https://help.suno.com/en/articles/11362433> "How can I report a Voice?" live.

## What's not documented

The pages read (11362369, 11362433, suno.com/voices) do not cover these. Test before relying on them, and send the user to support (the contact line at the end of <https://help.suno.com/en/articles/11362369>) when one matters:

- Max voices per account
- Voice retraining or editing
- Voice deletion
- What happens to voices after a plan downgrade
- Whether a Voice stays consistent when its source recordings come from different mics or rooms
