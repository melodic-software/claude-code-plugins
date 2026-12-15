# Suno context drift audit ledger

Maintainer index for the `suno` skill: the community and writer-observed claims its spokes carry,
the source conflicts recorded at each use site, and probe records. First-party facts are pointers in
the spokes and get no row. The agent never loads this file while working.

**How to use:** each row names a site, the claim, its confidence label under the hub's
[Confidence flags](../SKILL.md#confidence-flags), and the model it was observed on. A claim with no
first-party pointer and no community source is removed from the spoke, not given a row here.

## Claims

| ID | Site | Claim | Status | Observed on |
|---|---|---|---|---|
| S7 | `power-tips.md` "Tag order" | Earlier descriptors carry more weight | MEDIUM, scoped to terse comma-separated prompts: two guides (brahmstorm, sunopromptpro) and one r/SunoAI post agree. The Variety setting decides whether submitted tags stand as written, so the advice assumes the keep-as-written end. The middle-tag softening claim is removed | Pre-v6; not re-verified on v6 |
| S10 | `power-tips.md` "Genre fusion: anchor and accent"; `style.md` "Layer 1: Genre / subgenre" (genre-stack rule) | One anchor genre plus at most one accent; three or more stacked genres is the pitfall | MEDIUM: brahmstorm ("Genre blending only works when one genre is clearly in charge"), jackrighteous and sunopromptpro, with the r/SunoAI "Style order" post corroborating. Position as the mechanism is not established: no test separates position from grammatical role. No first-party page sets a genre count | Pre-v6; not re-verified on v6 |
| S11 | `tips.md` (formerly) | Timing cues inside the lyrics | Removed: no source supported the technique, and a v6 community test (Emix v6 review, section 3) found invented timing brackets did not change timing | v6 test (against) |
| S13 | `advanced.md` "Song length" | A song-length control on suno.com's v6 Create form | Below the ladder (LOW): one third-party agent-skill body reports a slider; no first-party page or live inspection confirms it. Reseller forms (raomusic, mixvio) are not evidence for Suno's form. The skill states no control as fact and stores no range; the range is read from the control or the create schema | Unverified on v6 |
| S15 | `advanced.md` "Song length" | A short duration can hard-cut or rush a lyric | LOW-MEDIUM: two community reports (a note.com post and a third-party Suno skill body) whose independence is unverified | Not observed first-party on v6 |
| S16 | `advanced.md` "Creative Sliders", Audio Influence | Audio Influence entry value in the cover-from-upload flow | `writer-observed, single session (2026-08-12), n=1, not externally corroborated`. The figure is dropped from the skill, which reads the slider in the current flow | v5.5 (retired) |
| S17 | `troubleshoot.md` "Structure and absorption" | A tag-only repeat section beside a lyric-bearing section can be absorbed | Observed failure, off the ladder: `writer-observed, single session (2026-08-12), n=1, not externally corroborated`. Adjacency is a candidate cause, not a mechanism | v5.5 (retired) |
| S18 | `lyrics.md` "Line breaks cut both ways"; `tips.md` "Line breaks for melodic separation"; `troubleshoot.md` short-line edge | Short-line stacks over-separate; joining lines at the prompt layer fixes it | Split: the line-break mechanism stays MEDIUM. The failure edge and the join fix are `writer-observed, single session (2026-08-12), n=1, not externally corroborated`. A v6 community test (Emix v6 review, section 3) found that splitting lines into short fragments did not change vocal timing, so the edge is CONTESTED on v6 | Edge: v5.5 (retired). Fragment test: v6 |
| S19 | `voices.md` "Two-stage bootstrap for non-singers"; `voices.md` save-dialog visibility line | Clone from speech, then reclone from the generated singing; leave a public or visibility switch off when saving | LOW-MEDIUM: one r/SunoAI thread and its comments. The visibility line is a one-line safe default that holds whatever the default is | v5.5 |
| S20 | `style.md` "Character budgets"; `lyrics.md` "Best practices" | Field length limits | Pointer record: no Suno docs page covers field limits, so the spoke points at the hookgenius character-limits page, read live on a paste-only path, and at the create schema when Suno tools are connected. That page reports that a paste past the cap loses its tail silently and notes the web form's input cap; neither is stored in the spoke | n/a |
| S21 | `tips.md` "Anchor BPM with groove"; `troubleshoot.md` BPM rows | A numeric BPM paired with a groove word lands the tempo more often | MEDIUM: community guides (aitoolsguidebook "BPM Off Target", sunomarket on BPM and tempo, SonorixPG, Jack Righteous tempo guide). No rate is published and the pairing is not a tempo lock. A tempo word naming a range and a number naming a point is our reasoning from the glossary, off the ladder | Pre-v6; none is a v6 test |
| S22 | `lyrics.md` "How each tag is sourced" | Bracket-tag sourcing | Section names are first-party vocabulary (glossary 9010177). Bracketed section labels in the Lyrics field have first-party examples (making-a-song-101; the lyrics-editor structure labels). Every other bracket tag is MEDIUM, community-attested; a mid-line tag being sung is LOW-MEDIUM | v5-era; not re-verified on v6 |
| S23 | `lyrics.md` "Per-section style overrides" | Per-section overrides direct dynamics and instrumentation section by section ("the lyrics field is a second style channel") | MEDIUM (rareconnections.io, aiexplore.io, prompt-architects.com; Blake Crosley for the colon form). The pipe form is LOW-MEDIUM: one v6 source, one track. Help article 5782977 is 404 and is not a pointer | Colon form: v5-era. Pipe form: v6 |
| S24 | `lyrics.md` instrumental note; `troubleshoot.md` "Vocals are appearing on my instrumental" | `[Instrumental]` or `[Melodic Instrumental]` as the only Lyrics-field content | LOW-MEDIUM fallback behind the Create form's Instrumental switch: one verified wiki copy (howtopromptsuno); the suno.wiki origin is unverified (404) | Not re-verified on v6 |
| S25 | `tips.md` "Capitalization for vocal pressure" | Caps on a stressed word push harder delivery | CONTESTED: one v6 community test supports it (Emix v6 review, section 3); one v6 guide (HookGenius) advises against caps because they come out shouted. Magnitude unmeasured | v6 |
| S26 | `lyrics.md` "Multilingual lyrics" | The lyric's language sets the sung language; one language per section; dialect drift on Extend; diacritics; stress marks | First claim and per-section switching MEDIUM; drift, diacritics and stress marks LOW-MEDIUM. Sources are named inline in the spoke | Pre-v6 |
| S27 | `troubleshoot.md` "Vocals sound bleedy / phasey on duets" | Two voices can blur together in a duet | Community-reported (third-party duet guides); not documented first-party | Not re-verified on v6 |
| S28 | `workflow-recipes.md` "Locking a chord progression"; `style.md` "Key, time signature, groove" | Chord tags in the Lyrics field raise the odds of a progression; a key named beside the mood keeps a take nearer that key | MEDIUM each: sunoaiwiki and solfej. Neither names the model it was observed on | Unnamed; pre-v6 |
| S29 | `workflow-recipes.md` "Cover preservation and harmonic control" | No harmony control in the Cover dialog; no documented chord names in the Style or Lyrics field; Cover's effect on key | Absence, scoped to the help.suno.com pages read in the audit | n/a |
| S30 | `research-recipes.md` Phase 1 sweep and tools table | r/SunoAI through a browser session | Web search and direct fetch fail on reddit.com, so a sweep without a browser reports r/SunoAI as unread, never as silent | n/a |
| S31 | `style.md` "Negative prompts"; `troubleshoot.md` pitfalls row `no drums` | Inline negatives are less reliable than positive direction | LOW-MEDIUM: hookgenius character-limits page alone. It is also the counter-source to treating `no X` as fully reliable | v6-era |

## Source conflicts by site

Each conflict is recorded at its use site with both links; this index names only the topic and site.

| Topic | Site |
|---|---|
| Label for the Create view with the Lyrics field (Advanced versus Custom) | `advanced.md` "Create modes" |
| Cover availability: whose songs and which plans | `advanced.md` feature index, Cover row; `workflow-recipes.md` "Cover preservation and harmonic control" |
| Upload length by plan | `advanced.md` feature index, Upload Audio row; `workflow-recipes.md` Recipe 1 |
| Free-plan Voices access | `voices.md` "Access and model"; `advanced.md` feature index, Voices row |
| Which model a Voice song uses | `voices.md` "Access and model" |
| Covering or remixing songs that feature a Voice | `voices.md` "Voice privacy and remix exposure" |
| Whether Voices replaced Personas | `voices.md` "Personas" |
| Whether a Custom Model can be shared | `voices.md` "Custom Models" |
| Magic wand on the Free plan | `style.md` "Magic wand and My Taste" |
| Studio plan gate | `studio.md` (intro) |
| Studio export formats | `studio.md` "Export and download limits" |
| How much of the original music Edit Lyrics keeps | `lyrics.md` "Revise after generation" |
| Commercial-rights basis (permitted download versus made while subscribed) | `SKILL.md` "What this skill does not do" |
| New-song visibility default (Link Only versus plain Private wording) | `advanced.md` feature index, Visibility row |

## Probe records

| ID | Probe | Result |
|---|---|---|
| P1 | Unauthenticated request to Suno's MCP endpoint | Returns 401. The scopes the server asks for are listed at `https://api.suno.com/.well-known/oauth-protected-resource/mcp`; read them there rather than from a copy |

## Maintainer notes

- The skill names no Suno tool, parameter, limit or scope: the tool list needs sign-in and is not
  public ([What is Suno MCP?](https://help.suno.com/en/articles/14551361)). Spokes say "when the
  tool list shows it" instead.
- Some help-center pages carry section ids (for example `14551425#claude_code`); link the id where
  one exists, and where a page has no id for the passage, name the article id plus the exact question
  or heading text.
- Surfaces differ between mobile and web. Read the
  [Mobile App collection](https://help.suno.com/en/categories/594561) and the pages naming surface
  limits (3166529, 14594177, 13926081, 14617153, 13670529, 14467329, 14467393, 14467201, 14467265,
  2410369, 3134337) live; no list is stored here.

When a row moves, update this table and add a `.changes/songwriting/` changelog fragment in the same
PR.
