# Research recipes (the `/songwriting:suno research` action)

The `research` action does **on-the-fly external lookups** to fill gaps static skill content can't cover: artist sonic profiles, current trends, genre nuances for niche styles, BPM/key for specific reference songs, recording / production technique deep-dives.

## When to invoke

Trigger `research` when the user's intent involves any of:

- **"Sound like `<artist>`"**: need that artist's sonic signature translated to Suno descriptors
- **"Mix of X, Y, Z"** with non-obvious genres (one-off subgenres, regional styles)
- **Reference a specific song** by title: need BPM, key, instrumentation, production characteristics. A song hosted on Suno takes the route in "Reference songs hosted on Suno" below
- **Current trend** ("this year's hyperpop", "what's TikTok hip-hop sounding like right now")
- **Niche genre**: a genre neither `templates/` nor [`genre-taxonomy.md`](genre-taxonomy.md) catalogs. Check both before any web lookup, in the same order the `genre` action uses
- **Recording / mic / production technique**: gear-specific or technique-specific advice
- **Live event-driven**: a Suno feature shipped this month, a model update, a plan or credit change. Phase 1 names where each of these facts lives

### Reference songs hosted on Suno

When the reference lives on Suno, use Suno's own reference tools instead of describing the song from the web, through the Suno MCP when it is connected and the tool list shows the matching action:

- **The user's own songs**: an Inspo playlist. When choosing this route, fetch [help.suno.com article 6882753](https://help.suno.com/en/articles/6882753) ("Inspire", "Accessing the Feature") live.
- **Another creator's song**: the Remix options. When choosing between them, or checking that the song allows remixing, fetch [help.suno.com article 6050497](https://help.suno.com/en/articles/6050497) ("How do I make a Remix?") live. When the user says the song is for commercial use, point at that article's commercial-use line and make no rights determination.
- **Reusing another creator's prompt**: carry the style only. When the source song has lyrics, fetch [help.suno.com article 2551041](https://help.suno.com/en/articles/2551041) ("Can I use Reuse Prompt with someone else's song?") live.
- **Several references in one prompt, or a style transfer**: when choosing either, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) live, questions "Can I give v6 multiple directions at once?" and "What is Max Mode?". The settings decisions are in [Generation settings](../SKILL.md#generation-settings).

With the Suno MCP connected, read the reference's instruments, tempo and key from Suno's own song analysis before any web lookup, when the analysis tool reaches that song. Whether it reaches songs outside the user's library is unverified.

## How the action runs

Research orchestrator. Run these phases in order; stop searching once Phase 1 has enough.

### Phase 1: cheap lookup

Tools (in priority order):

1. **WebFetch** on canonical sources:
   - Suno facts live on three first-party surfaces. For "does X exist" or "did X change", read the page whole with `/discovery:read-docs` (if enabled) instead of a summarizing fetch; without it, state the point as unverified.
     - The [help center](https://help.suno.com/en) for features and how they work. For current model behavior, fetch the [v6 FAQ](https://help.suno.com/en/articles/13924481) live.
     - The [release-notes index](https://suno.com/release-notes) for new features and model changes. Scan it for model entries; a fetch through its product filter is not shown to return model entries only.
     - The [pricing page](https://suno.com/pricing), section "Compare Suno plans", for plan and credit numbers.
     - The user's own plan and credit balance: ask the Suno MCP when it is connected.
   - Wikipedia for artist / genre / song basic facts (genre tags, year; song articles more often carry BPM and key than artist pages do)
   - Genius for a song's section layout. Read third-party lyrics only to learn the layout, and never carry them into the Lyrics field or a reused prompt. When a request involves someone else's lyrics, fetch [help.suno.com article 2478529](https://help.suno.com/en/articles/2478529) ("What if someone else wrote lyrics in my song?") and [article 2551041](https://help.suno.com/en/articles/2551041) live
   - SecondHandSongs for which recording is the original, and who wrote it (cover and sample lineage)
   - AllMusic for genre lineage + influences
2. **A web-search capability, when one is available.** Use whichever the session offers, preferring
   one that returns citations and accepts a recency filter. Where the `firecrawl` plugin is
   enabled, `/firecrawl:firecrawl search` is the bundled route. With no search capability
   available, say so and fall back to the WebFetch sources above plus the clarifying questions in
   "When research finds nothing useful".
3. **r/SunoAI through a browser session, when the session offers one.** Web search and direct
   fetch both fail on reddit.com, so sweep the subreddit in a browser instead. A failed search is
   not a closed corpus: report r/SunoAI as unread, never as silent on the topic.

For artist sonic profile, the canonical query shape:

```text
"Describe the sonic signature of <artist>: typical instrumentation,
production style, vocal characteristics, signature BPM range, key
preferences, mix philosophy, era/influences. Cite primary sources."
```

For current-trend research:

```text
Search restricted to the past month or year:
"Current trends in <genre> production <current year>: instrumentation,
BPM ranges, vocal styles, common signature elements"
```

### Phase 2: synthesis into Suno descriptors

Translate findings into the 6-layer formula vocabulary:

<!-- gear names in the findings column trip the spell-checker --><!-- spellchecker:off -->
| Research finding | Suno descriptor |
|------------------|-----------------|
| "Records to Pro Tools with vintage Neumann U67" | `vintage tube warmth, polished mix` |
| "Songs typically 92-98 BPM in F minor" | `95 BPM, F minor` |
| "Signature blues-rock fingerpicking on Strat" | `blues-rock fingerpicked single-coil electric guitar, warm clean tone` |
| "Layered vocal harmonies, slight pitch correction" | `layered vocal harmonies, slight pitch correction` |
| "Trap with mumble flow, dark moods" | `melodic trap, mumbling flow, dark and melancholic` |
| "Room sound, no compression, raw takes" | `intimate room mic, dry mix, no heavy compression` |
<!-- spellchecker:on -->

**Strip** these before anything reaches a prompt, as our decision:

- Artist names
- Producer names
- Album names
- Song titles
- Studio-gear, software and instrument brand names: write the sound in generic words. A brand
  appears only as an optional tweak knob, and it is the first thing swapped out when a generation
  is blocked

When a prompt is blocked or you need the current moderation categories, fetch [help.suno.com article 3198209](https://help.suno.com/en/articles/3198209) ("Does Suno moderate songs?") live. The in-skill rule is the "Naming artists directly" row in the [master pitfalls table](troubleshoot.md#master-pitfalls-table).

### Phase 3: rated output

Rate each finding on the **research-finding strength** scale. It grades the outside sources behind a
musical fact, and is separate from the hub's [confidence flags](../SKILL.md#confidence-flags), which grade
Suno techniques:

- **Corroborated**: two or more independent, reputable sources agree
- **Single-source**: one source states it
- **Inferred**: no source states it; you derived it from descriptive language or from related findings

Return:

1. **Style prompt block**: full 6-layer formula using research-derived descriptors
2. **Lyrics shell**: section structure matching the artist's typical song format if researched
3. **Strength note**: the research-finding strength of each claim
4. **Source citations**: URLs for the user to verify
5. **Suno-specific caveats**: any name or term that can stop a generation (Phase 2 "Strip" carries the pointer), and the swaps applied

When testing the researched style prompt as written, follow the keep-as-written settings in [Generation settings](../SKILL.md#generation-settings) and skip tag-expansion helpers ([magic wand and My Taste](style.md#magic-wand-and-my-taste)). When exploring around it, raise Variety instead.

## Worked example: "I want a song to sound like John Mayer"

**Phase 1 lookup** (illustrative; each line carries the strength its named sources would give it):

- Genre: blues rock, pop rock, with a blues-guitar foundation (Wikipedia infobox, AllMusic): corroborated
- Lead instrument: single-coil electric guitar, warm clean tone with light overdrive on solos (AllMusic, web search): single-source
- Vocal: breathy male voice, intimate phrasing, conversational delivery (web search synthesis): inferred
- Guitar influences: Stevie Ray Vaughan, Eric Clapton, Buddy Guy (Wikipedia): single-source
- Tempo and key: no named source documents them. Take them from a named reference song's page, or from Suno's analysis of a Suno-hosted reference

**Phase 2 translation:**

```text
blues-rock pop, warm and contemplative,
single-coil electric guitar with light overdrive on leads,
warm acoustic guitar layered,
breathy male vocal with intimate phrasing,
polished but organic mix with room warmth,
no pitch correction, no electronic instruments
```

**Phase 3 output:**

- Strength: corroborated on genre; single-source on the guitar sound; inferred on the vocal and production feel. No tempo or key: ask for a reference song or leave them to the user
- Caveat: never name the artist in Suno. Already stripped
- Sources: Wikipedia `<artist-page>` (fetched `<date>`), AllMusic `<bio-url>` (fetched `<date>`), `<search capability used>` (searched `<date>`)

## Worked example: "Mix of dream pop, modern pop, synthesizer, modern retro throwback"

**Phase 1 lookup:**

- Dream pop: ethereal vocals, reverb-soaked, washy guitars, mid-tempo
- Modern pop: tight production, polished mix, vocal layering
- Synth-driven: analog or digital lead synths, pad layers
- Modern retro throwback: 80s synth-pop, with gated drums, FM bass, neon-colored chord progressions

**Phase 2 translation:**

```text
dream-pop synth-pop fusion, 80s-inspired with modern polish,
nostalgic and euphoric, shimmering reverb-soaked guitar,
warm analog synth bass, gated drum machine, lush layered synth pads,
ethereal female vocals with reverb tail and subtle layered harmonies, 110 BPM,
modern hi-fi production with vintage analog warmth, no pitch correction
```

**Phase 3 output:**

- Strength: corroborated (each genre convention above appears in two or more independent sources)
- Sources: `<dream-pop source URL>`, `<synth-pop source URL>` (each with its fetch date)
- Caveat: `dream-pop` anchors and `synth-pop` accents; check the stack against the stacked-genres row in the [master pitfalls table](troubleshoot.md#master-pitfalls-table)
- Tweak knobs: swap `gated drum machine` → `live drums` for more organic; raise BPM for energy

## When research finds nothing useful

If Phase 1 + Phase 2 return nothing actionable (rare: the genre's too obscure or the artist's catalog too small):

1. Tell the user honestly. Don't fake it
2. Ask 2-3 clarifying questions to anchor the prompt manually:
   - "Pick 1-2 reference songs you like. I'll use those as proxy"
   - "Era + region? (90s UK, 2020s LA, etc.)"
   - "Energy level? (chill / mid / hype)"
   - "Vocal style? (clean / raw / melismatic / spoken)"
3. Build from those answers using standard 6-layer formula

## Tools available

| Capability | Use for | Route |
|------|---------|-------|
| Direct URL fetch | Wikipedia, AllMusic, Genius; a small question one Suno help or pricing page answers | WebFetch |
| Whole-page read | a Suno help page read for "does X exist" or "did X change", a verbatim quote, or a verification | `/discovery:read-docs` when the `discovery` plugin is enabled; otherwise state the point as unverified |
| Suno-side lookups | the user's plan and credits, library and playlist browsing, song analysis | the `suno` MCP server when connected; otherwise report it missing and fall back to the Suno pages in Phase 1 |
| Web search with citations | trends, niche genres, artist profiles | whatever search capability the session offers; `/firecrawl:firecrawl search` when the `firecrawl` plugin is enabled |
| Browser session | r/SunoAI, which web search and direct fetch cannot reach | whatever browser capability the session offers; otherwise report r/SunoAI as unread |
| Scrape a page WebFetch cannot reach | a 403, a rate limit, or a JS-rendered page | `/firecrawl:firecrawl scrape` when the `firecrawl` plugin is enabled; otherwise report the page as unreachable |
| Library or SDK documentation | only when the user names a specific tool, SDK or library (rarely applicable to Suno prompting) | `/context7:lookup` when the `context7` plugin is enabled |

Name the capability you actually used in the Phase 3 strength note. A capability that is not
enabled is reported as missing, never worked around silently.

## Output format

Always return:

```markdown
## Research findings
<bullet list of facts gathered>

## Style prompt
<fenced code block, char count>

## Lyrics shell
<fenced code block with section tags>

## Tweak knobs
<3-5 ways to adjust>

## Strength + sources
<research-finding strength per claim (corroborated / single-source / inferred), source URLs>
```

Don't dump raw research notes. Synthesize them into a usable prompt.

## Auditioning in Suno

The send-to-Suno rule is in [Acting in Suno](../SKILL.md#acting-in-suno). When it applies, audition the
researched style as an instrumental when the create tool offers that option, or generate once the
lyrics are complete. Make one Create, then judge the takes. Analyze each take through Suno's song
analysis and compare its tempo, key and instruments with the research targets before suggesting
tweaks.
