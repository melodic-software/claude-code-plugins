# Lo-fi template

Lo-fi hip-hop / chillhop instrumental. The "study beats" canonical sound. For lo-fi indie or bedroom-pop variants, see `pop.md` "Bedroom pop" common variant.

## Style prompt

```text
lo-fi chillhop, relaxing study beats,
warm electric piano, soft brushed drums, vinyl crackle,
72 BPM, tape hiss saturation,
mellow and nostalgic
```

## Lyrics shell

Lo-fi is **typically instrumental.** Turn on the Create form's Instrumental switch, or pass the create tool's instrumental option when Suno's tools are connected and the tool lists one. Otherwise add `instrumental, no vocals` to the style prompt and use the `[Instrumental]` tag fallback in [lyrics.md](../context/lyrics.md#section-labels). Whether the Lyrics field still takes this shell while the switch is on is unverified. For chopped vocal samples, leave the switch off and add `chopped vocal sample` to one section's override.

```text
[Intro: vinyl pop and dust, drums fade in]

[Verse 1: main loop, repetitive and hypnotic]

[Bridge: saxophone lead over the loop, slight harmonic shift]

[Verse 2: drums drop out, electric piano and bass only]

[Interlude: drums return, lead instrument solo]

[Outro: fade with vinyl crackle]
[Fade Out]
```

## Tweak knobs

- **Subgenre swap:** `lo-fi chillhop` → `lo-fi jazz hop`, `lo-fi house`, `lo-fi indie`, `study beats`, `vaporwave`, `sleepy beats`
- **Lead instrument swap:** `electric piano` → `Rhodes piano`, `electric guitar`, `saxophone`, `vibraphone`, `acoustic guitar`, `flute`, `piano`
- **Mood:** `mellow and nostalgic` → `melancholic and rainy`, `warm and sleepy`, `bittersweet`, `cozy and intimate`. With Suno's tools connected and several moods asked for, run one Create per mood the user names ([Spending](../SKILL.md#when-to-act)).
- **Tempo:** 72 BPM (chillhop default) → 60 BPM (sleep beats) → 85 BPM (slightly more energetic)
- **Texture additions:** `rain sounds`, `coffee shop ambience`, `vinyl crackle`, `tape wow and flutter`, `cassette warble`. For a separate ambience bed to layer in Studio, make a Sounds loop at the song's BPM and key, such as `gentle rain on window ambiance` or `background chatter and clinking cups ambiance`, instead of prompt words.
  - **Pointer**: when making an ambience bed, fetch [How to Generate a Sound](https://help.suno.com/en/articles/10625537#how_to_generate_a_sound) live.

## Common variants

**Lo-fi house:** `lo-fi house, washed-out four-on-the-floor kick, tape-saturated synth chords, sub bass, 120 BPM, hazy and warm, no vocals`

**Vaporwave:** `vaporwave, slowed 80s pop sample, chopped and screwed vocals, lush pads, 75 BPM, VHS warmth, nostalgic and dreamy`

**Sleepy beats:** `sleep-aid lo-fi, soft ambient piano, brushed drums, deep sub bass, 60 BPM, rain sounds, no melody changes, peaceful`

**Lo-fi jazz hop:** `lo-fi jazz hop, sampled bebop horn line, head-nodding drums, walking upright bass, 78 BPM, vinyl crackle, smoky and warm`

**Focus beats:** `lo-fi focus beats, simple electric piano loop, soft drums, no melodic surprises, 72 BPM, calm and focused, no vocals`
