# Suno Studio

Suno Studio is a generative audio workstation: a multitrack DAW in the browser with generation built into the timeline.

- **Pointer**: when the user asks what Studio can do now, fetch the [Studio Essentials collection](https://help.suno.com/en/categories/1708865) live.

**Plan.** Before sending a user to Studio, Suno Bridge or a credit-spending Studio step, read their plan and credits through the Suno tools when they are connected.

- **Pointer**: otherwise, when deciding whether the user can open Studio, fetch the [pricing page](https://suno.com/pricing) table "Compare Suno plans", row "Suno Studio", live.
- Pages [13670529 "Overview"](https://help.suno.com/en/articles/13670529#overview), the FAQ on the same page ("Is Studio included in my Suno subscription?") and the [Studio landing page](https://suno.com/studio-welcome) FAQ ("How do I access Suno Studio?") disagree on which plans include Studio.

**When to move from Create to Studio:** rearranging sections, comping across takes, isolating or replacing one part, fixing timing, drying a reverb-heavy clip, exporting stems, or building a song from generated parts on separate tracks. Studio is also the place to add effects or automation, play or program MIDI, design a sound, or direct production by chat.

## Studio Chat

Studio Chat is the main way to generate and produce in Studio. Draft a chat request the way you draft a style prompt: name the part, its role, what it follows, the section, and the feel ("add a laid-back bass line that follows the kick through the verses, warm and round"). To generate a part, select the track or range first, then ask.

- **Pointer**: when writing or explaining a Studio request, fetch Studio Chat ["What chat can do"](https://help.suno.com/en/articles/13670721#what_chat_can_do) and ["Your first request"](https://help.suno.com/en/articles/13670721#your_first_request) live.

[What is Suno MCP?](https://help.suno.com/en/articles/14551361) lists no Studio capability, so the agent hands the user a ready-to-paste request (see [Suno MCP versus Studio](#suno-mcp-versus-studio)).

## Tracks, clips and takes

- **One track per part.** Keep each instrument or vocal on its own track so it can be replaced, muted or processed alone. Chat can add tracks for you.
  - **Pointer**: when the user asks how to add a track, fetch MIDI in Studio ["Create a MIDI track in Studio"](https://help.suno.com/en/articles/13670593#create_a_midi_track_in_studio) live.
- **Per-clip actions** (a dry version, a single-clip download, Clip Info, Split Stems) live in the clip's right-click menu. Each has its own section below.
- **Transport, tempo and meter.**
  - **Pointer**: when the user cannot find the transport, tempo or time signature, fetch ["Navigation differences between old Studio and Studio 2.0"](https://help.suno.com/en/articles/13670529#navigation_differences_between_old_studio_and_studio_2_0) live.
- **Takes.** Audition every take of a generation, rate it, and commit the better one to the main track. Arming a track is for recording your own audio or MIDI, not for generating.
  - **Pointer**: when the user needs the take mechanics, fetch Take Lanes ["How to use it"](https://help.suno.com/en/articles/13670913#how_to_use_it) live.
- **Comp across takes.** Splice the best parts of each take onto the main track, section by section.
- **Recovering work.** Undo and take lanes are the safety net. Check the project menu for a version history before promising the user a rollback.
  - **Pointer**: when the user wants to step back a change, fetch Studio Chat ["Good to know"](https://help.suno.com/en/articles/13670721#good_to_know) and Take Lanes ["Overview"](https://help.suno.com/en/articles/13670913#overview) live.

## Timing and warp markers

Fix timing inside the clip editor with warp markers, or stretch a whole clip.

- **Pointer**: when the user needs to retime audio, fetch Editing Clips in Studio ["How to use it"](https://help.suno.com/en/articles/13670977#how_to_use_it) live.

Uses: align drums to the grid, pull back a vocal that lands early on a downbeat, add swing to a straight rhythm.

**Odd meters.** Do not assume a generated take follows the project's time signature. Check it against the metronome, then warp it or regenerate.

## Remove FX

Remove FX before you add your own space or effects, whether in Studio or in another DAW, or when a generated clip carries more room sound than the mix wants. With split stems, dry only the stems you will re-process and keep the production on the ones you like.

- **Pointer**: when the user needs the steps, fetch Remove FX (Get Dry) in Studio ["How to use it"](https://help.suno.com/en/articles/13671105#how_to_use_it) live.

## MIDI and the synth

- **Exact notes.** When the user wants to draw, play or fix the notes of a part, offer a MIDI track, then turn the MIDI into audio through chat. Users can play parts in with a controller or the computer keyboard, and those parts can drive generation.
  - **Pointer**: when the user works with MIDI, fetch MIDI in Studio ["MIDI Tracks"](https://help.suno.com/en/articles/13670593#midi_tracks), ["Piano Roll"](https://help.suno.com/en/articles/13670593#piano_roll), ["Musical Typing and the Playable Keyboard"](https://help.suno.com/en/articles/13670593#musical_typing_and_the_playable_keyboard) and ["External MIDI Input, MIDI Learn and Transport Control"](https://help.suno.com/en/articles/13670593#external_midi_input_midi_learn_and_transport_control), and the 2.0 introduction ["MIDI"](https://help.suno.com/en/articles/13670529#midi), live.
- **Synth parts.** Describe the sound to chat on a MIDI track instead of hand-tuning the patch.
  - **Pointer**: when the user wants a synth sound, fetch The Wavetable Synth in Studio ["How to use it"](https://help.suno.com/en/articles/13670657#how_to_use_it) live.
- **MIDI from a stem.** When the user wants the notes of a generated part for re-voicing, notation, chord analysis or a sampler in another DAW, send a single-instrument stem to MIDI. When the Suno tools list a MIDI conversion, the agent can run it itself.
  - **Pointer**: when the user needs the steps or asks what an extraction costs, fetch [Exporting from Studio](https://help.suno.com/en/articles/13925249), "Exporting MIDI from Stems", live.

## Effects and automation

- **Effects.** Shape sound in Studio with the built-in effects, or have chat build a custom effect. Third-party plugin work stays in the user's own DAW (see [Where Studio stops](#where-studio-stops)).
  - **Pointer**: when the user shapes a sound, fetch Audio Effects and Plugins ["Built-in audio effects"](https://help.suno.com/en/articles/13670785#built_in_audio_effects), ["Effects chains"](https://help.suno.com/en/articles/13670785#effects_chains) and ["Design your own plugins"](https://help.suno.com/en/articles/13670785#design_your_own_plugins) live. For what a custom build costs, fetch its ["FAQs"](https://help.suno.com/en/articles/13670785#faqs).
- **Automation.** Suggest automation for builds and drops: volume swells, filter sweeps, a send that opens up into the chorus.
  - **Pointer**: when the user automates a parameter, fetch Automation in Studio ["How to use it"](https://help.suno.com/en/articles/13674305#how_to_use_it) live.

## Recording

A user who can hum, sing or play records the idea in Studio, then has chat re-voice it (a sung line into strings, a beatboxed groove into drums). Calibrate latency before the first take.

- **Pointer**: when the user records, fetch Recording in Studio ["How to Record in Studio"](https://help.suno.com/en/articles/13671041#how_to_record_in_studio) and ["How to Calibrate Latency"](https://help.suno.com/en/articles/13671041#how_to_calibrate_latency) live.

## Bringing audio in

- **Uploads.** Bring audio in by dropping files onto the timeline or from the Library dock's Uploads view. Before relying on the original timing, check the clip's stretch setting, because added library or uploaded audio can be auto-stretched to the project tempo.
  - **Pointer**: when the user adds outside audio, fetch [Access your Library in Studio](https://help.suno.com/en/articles/13670849#how_to_use_it) and Auto-stretch ["Turn auto-stretch on or off"](https://help.suno.com/en/articles/14557057#turn_auto_stretch_on_or_off) live. For upload formats, fetch the [2.0 introduction](https://help.suno.com/en/articles/13670529) FAQ "What file formats can I upload in Studio?".
- **Uses:** develop a demo, generate vocals over an outside instrumental, or keep a reference for timing.
- **Songs from Create.** Songs made in Create or through the Suno tools reach Studio through the Library dock: drag one to the timeline, or into chat as a reference.
- **Re-prompting from a clip.** Clip Info recovers the style tags and lyrics that made a clip, so the skill can re-prompt from them. Fine pitch and auto-stretch are for fitting outside audio to the project.
  - **Pointer**: when the user needs those panels, fetch [View lyrics, style tags and stems in Clip Info](https://help.suno.com/en/articles/14556737), [Use the Clip Settings sidebar](https://help.suno.com/en/articles/14556673) and [Fine-tune a clip's pitch](https://help.suno.com/en/articles/14557185) live.

## Split Stems

Split a clip in place when you need its parts on the timeline. The stems land on new tracks beside the original, so mute the original full-mix track before working with them.

| Need | Mode |
|---|---|
| A full external mix: replace any part, automate per stem, master each lane on its own | Auto Split |
| Pull out one part (any instrument or vocal) and keep the rest as its complement | Split from Mix |
| Choose exactly which instruments to separate | Advanced Split |

- **Pointer**: when choosing a mode, fetch Advanced Stem Separation ["Choosing how to split your song"](https://help.suno.com/en/articles/12702337#choosing_how_to_split_your_song) live. For the in-Studio steps and the credits each mode spends, fetch [How do I get stems?](https://help.suno.com/en/articles/13925185), "From Suno Studio", live. For which plans include which mode, use the plan check at the top of this file.

## Export and download limits

- **Scope.** Export Multitrack for an external mix, and a selected time range for one section.
  - **Pointer**: when the user exports, fetch [Exporting from Studio](https://help.suno.com/en/articles/13925249) live.
- **Formats.** Pages [13925249](https://help.suno.com/en/articles/13925249), the [2.0 introduction](https://help.suno.com/en/articles/13670529) FAQ ("What can I export?") and the [Studio landing page](https://suno.com/studio-welcome) FAQ ("What can I export from Suno Studio?") disagree on Studio export formats and bit depth. For download formats outside Studio, fetch [What types of files can I download?](https://help.suno.com/en/articles/13926081) live.
- **Handing off to another DAW.** Settle one project tempo in Studio and set the DAW to the same tempo before importing stems. When the Suno tools list song analysis, read the song's tempo and key there and give the user the numbers.
  - **Pointer**: for where the tempo control sits, use the transport pointer in [Tracks, clips and takes](#tracks-clips-and-takes).
- **Download caps.** When the user is near their monthly download cap, route the export through Studio. Download only when the user asks for the file. The downloads pages do not say whether a download through the Suno tools counts against the cap.
  - **Pointer**: when the user asks about download limits, fetch [How many downloads come with my subscription?](https://help.suno.com/en/articles/13926209) and [How do downloads work?](https://help.suno.com/en/articles/13876865) live.

## Where Studio stops

- **Third-party plugins.** Do third-party plugin work in the user's own DAW after a stem export, or through Suno Bridge. Inside Studio, use the built-in effects or a chat-built one.
  - **Pointer**: when the user asks about their own plugins, fetch Audio Effects and Plugins ["FAQs"](https://help.suno.com/en/articles/13670785#faqs) live.
- **DAW sync.** Studio is a source of parts, stems and ideas for another DAW, not a synced partner. For generation inside a DAW, see Suno Bridge below.
  - **Pointer**: fetch the [2.0 introduction](https://help.suno.com/en/articles/13670529) FAQ "Can I use Studio with my existing DAW?" live.
- **Co-editing.** Do not promise that two people can edit one Studio project. To collaborate, share the source songs through a Workspace, which shows in Studio's Library dock.
  - **Pointer**: when the user wants to collaborate, fetch [Getting Started with Shareable Workspaces](https://help.suno.com/en/articles/14616961) and [Access your Library in Studio](https://help.suno.com/en/articles/13670849#how_to_use_it) live.
- **Devices and browsers.** Do not route a phone-only user to Studio, and check the browser before a user plugs in a MIDI controller.
  - **Pointer**: when the user asks what Studio runs on, fetch the 2.0 introduction ["Overview"](https://help.suno.com/en/articles/13670529#overview) and its FAQ "What do I need to run Suno Studio?" live.

## Suno Bridge

When the user produces in a DAW that Suno Bridge supports and their plan includes it, offer Bridge to generate straight into the DAW timeline instead of exporting and importing.

- **Pointer**: when the user asks about Bridge, fetch [Getting started with Suno Bridge](https://help.suno.com/en/articles/14695169) live.

## Studio-only patterns

Multi-step recipes that start outside Studio live in `workflow-recipes.md`: [Recipe 3: add an instrument](workflow-recipes.md#recipe-3-add-an-instrument-to-existing-track), [Recipe 4: replace one instrument](workflow-recipes.md#recipe-4-replace-one-bad-instrument) and [Recipe 7: comp a vocal](workflow-recipes.md#recipe-7-comp-the-perfect-vocal).

**Build a song from scratch.**

1. Start an empty project.
2. Drums first: ask chat for a short groove.
3. Bass against the drums.
4. Chords: keys or pads.
5. Lead: melody or vocals.
6. Arrange the clips into sections (intro, verse, chorus).
7. Comp, then export.

Each part is a chat request ("add a bass line that follows the drums"), or a MIDI track on the synth when the user wants to play or draw it. Pointers: [Studio Chat](#studio-chat) and [MIDI and the synth](#midi-and-the-synth).

**Tighten timing on a generated track.**

1. Find the section that slips.
2. Place warp markers at the downbeats.
3. Snap the markers to the grid.
4. Repeat for every drifting clip.
5. Settle one project tempo, then export Multitrack.

Audition each new generation against the metronome with the part soloed.

- **Pointer**: fetch the [2.0 introduction](https://help.suno.com/en/articles/13670529) troubleshooting entry "Timing issues with Studio 2.0" and Editing Clips in Studio ["How to use it"](https://help.suno.com/en/articles/13670977#how_to_use_it) live.

## Suno MCP versus Studio

The agent does itself whatever the session's Suno tools cover, such as splitting stems, converting to MIDI, uploading audio or MIDI, analyzing a song, or reading the plan and credits (see [Acting in Suno](../SKILL.md#acting-in-suno)). It hands the Studio-only steps (timeline editing, take lanes, warp markers, Remove FX, effects, automation and Studio Chat) to the user, with a ready-to-paste chat request.

- Read the real tool list from the session. A step the list does not show stays with the user.
- When the agent splits stems or uploads audio through the tools before the user opens Studio, tell the user the result is in their Library. Whether it also shows in the Studio dock's Stems or Uploads view is unverified.
- **Pointer**: when deciding which side a step falls on, fetch [What is Suno MCP?](https://help.suno.com/en/articles/14551361) live. For setup, fetch [How do I connect Suno MCP to an AI assistant?](https://help.suno.com/en/articles/14551425#claude_code) live.
