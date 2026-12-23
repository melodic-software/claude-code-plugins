# Classical / cinematic template

Orchestral cinematic by default. For chamber or solo piano variants, swap descriptors.

## Style prompt

```text
cinematic orchestral, sweeping strings, brass fanfare,
timpani, epic and heroic, no vocals,
72 BPM, D minor, adagio building to maestoso,
hi-fi orchestral hall reverb
```

## Lyrics shell

Most classical / cinematic prompts are **instrumental**. For a piece with no vocals, turn on the Create form's Instrumental switch; the bracket tags are only a fallback ([lyrics.md "Section labels"](../context/lyrics.md#section-labels)). If you do want vocals (operatic, choral), use the structure below.

```text
[Intro: solo violin, sparse, sets the emotional theme, no vocals]

[Verse 1]
[Operatic]
<Long phrases on open vowels carry melismatic lines; Latin or Italian are idiomatic for the style>
<Single emotional thread per verse>

[Chorus: SATB choir, soaring, layered voices, orchestral swell]
<Title phrase or thematic phrase>
<Repeat with variation>

[Instrumental Break: full orchestra states the theme, brass and timpani]
[Crescendo]

[Verse 2]
[Operatic]
<Develop from verse 1: more vulnerable or more triumphant>

[Chorus: SATB choir, soaring, layered voices, orchestral swell]
<Chorus lyrics written out in full>

[Bridge: solo voice and cello only, quietest moment, intimate]
[Decrescendo]
<Bridge lyrics>

[Crescendo]
[Chorus]
<Chorus lyrics written out in full>
[Outro]
[End]
```

## Length and score input

- **Length:** plan the piece to fit one generation, and continue it with Extend when it must run longer. Max Mode suits a long piece that must hold one sound; when to spend on it is in [Generation settings](../SKILL.md#generation-settings).
- **From a score:** when the user has the piece or its melody as a MIDI file, upload it in Create and send this template's style prompt for the instruments and feel; the lyrics shell stays out of that route. With Suno's tools connected, the agent uploads the file when the tool list offers a MIDI upload.
- **Pointer**: when a piece runs long, fetch [How long can a song be on Suno?](https://help.suno.com/en/articles/13924929) and the [v6 FAQ](https://help.suno.com/en/articles/13924481) "What is Max Mode?" live.
- **Pointer**: when the user has MIDI, fetch [Using MIDI files in Create](https://help.suno.com/en/articles/14594177#how_to_upload_a_midi_file) "How to upload a MIDI file", "Who this is for" and "Tips for better results" live.

## Tweak knobs

- **Subgenre swap:** `cinematic orchestral` → `Romantic-era symphony`, `Baroque chamber`, `solo piano`, `string quartet`, `minimalist contemporary`, `film score`
- **Mood:** `epic and heroic` → `melancholic and longing`, `dark and ominous`, `serene and pastoral`, `chaotic and fearful`
- **Tempo:** 72 BPM adagio → 60 BPM largo (slow) → 92 BPM andante → 140 BPM allegro → 180 BPM presto
- **Key:** D minor (default dark) → C major (heroic) → A minor (somber) → F major (pastoral)
- **Build pattern:** `building to maestoso` (slow climb) → `staying restrained throughout` → `unexpected fortissimo bursts`
- **Pointer**: when pairing a tempo term with a BPM, fetch the [Music Glossary](https://help.suno.com/en/articles/9010177#tempo_rhythm) "Tempo & Rhythm" live and keep the number inside the term's range.

## Common variants

**Solo piano:** `contemporary solo piano, intimate room mic, melancholic and contemplative, 65 BPM, A minor, no other instruments, soft pedal warmth`

**String quartet:** `string quartet, classical chamber music, two violins viola cello, 100 BPM, G major, dynamic interplay, no other instruments`

**Film score (action):** `cinematic action score, propulsive ostinato strings, brass hits, taiko drums, 130 BPM, D minor, dramatic and urgent, no vocals`

**Choral / sacred:** `sacred choral music, SATB choir, pipe organ, Latin text, 80 BPM, C major, cathedral reverb, hi-fi production`

**Minimalist:** `minimalist contemporary classical, looped piano motif, slow harmonic evolution, 70 BPM, A minor, intimate and meditative, no orchestration`
