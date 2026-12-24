# songwriting

A Claude Code plugin for **songwriting craft**. One cohesive capability covering the two halves of
getting a song written with AI in the loop: writing the lyric well, and getting Suno to perform it,
as a prompt or, when Suno's MCP server is connected, as the song itself.

The lyric-craft side is decomposed **by concern** into focused skills, each a thin router over a
shared reference corpus. Start with `/songwriting:workflow` if you have a situation ("blank page",
"co-write tonight", "half a song") and it routes you; invoke a concern skill directly when you know
the craft term.

| Skill | Invoke | Answers |
|---|---|---|
| `workflow` | `/songwriting:workflow <action>` | Start-here situation router (11 scenarios), step-by-step coaching dialog, blank-page/idea/fragment starts, the response-filter diagnostic, and going-deeper resources. |
| `rhyme` | `/songwriting:rhyme <action>` | Rhyme generation and stress-testing. Identity check, stability tiers, rhyme types, mosaic/multi-word rhyme, worksheets, and the Datamuse lookup supplement. |
| `object-writing` | `/songwriting:object-writing <action>` | Sensory raw material. Object writing, cliche repair, and point of view. |
| `metaphor` | `/songwriting:metaphor <action>` | Metaphor generation and diagnosis. Three metaphor types, collision drills, playing in keys, participles, and simile. |
| `meter-prosody` | `/songwriting:meter-prosody <action>` | Sound and motion. Scansion/meter, prosody, phrasing, section stability, and lyric-melody alignment. |
| `song-form` | `/songwriting:song-form <action>` | Structure. Form and song forms, hook placement, repetition/repainting, verse development, the box model, and bridges. |
| `co-write` | `/songwriting:co-write <action>` | Collaboration and volume, the No-Free-Zone co-write protocol, the Title Game, title generation, and high-volume line/section dumps. |
| `revise` | `/songwriting:revise <action>` | Review and revise. Report-only full-draft diagnosis (the default), demo review and pre-lock audit checklist; variations and rewrite change the lyric. |
| `practice` | `/songwriting:practice <action>` | Habit, the daily craft routine and numbered exercises across all four Pat Pattison books. |
| `suno` | `/songwriting:suno <action>` | Suno prompt craft for the style and lyrics fields, 12 genre templates, genre research, troubleshooting, and feature routing (Voices, Personas, Custom Models, Studio, recipes). When Suno's MCP server is connected, it also makes, edits and manages songs in Suno. |
| `setup` | `/songwriting:setup` | `check` (default) reports the Suno server status, inventories the project-level prompt-template overrides under `songwriting/templates/pat-pattison/` and reports the effective artifact layout; `apply scaffold <name>` copies a bundled default into an override, `apply remove <name>` clears one. Idempotent; scaffold only the templates you intend to customize. |

The lyric-craft skills and `suno` are deliberately paired: the lyric-craft skills develop the lyric;
`/songwriting:suno` formats the finished lyric for Suno and, when Suno's MCP server is connected and
signed in, makes the song there; otherwise it hands over the prompt as text. Each works standalone.

## Method content and the author seam

Every lyric-craft skill is **concern-scoped and author-neutral**. The skill is the stable interface
(what you invoke); the opinionated method behind it is content. Today that method is **Pat
Pattison's**, held once under `context/pat-pattison/` (the full reference corpus, its templates, the
Datamuse script, and the mandatory response filter). A future author's method for the same concern
plugs in at `context/<author>/` without changing the concern skills. The concern skills are open for
extension, closed for modification.

Every craft output first runs the applicable section of the response filter
(`context/pat-pattison/research/response-filter.md`), the gate that replaces generic LLM defaults
(perfect rhymes, abstract telling, single-winner picks) with Pat's craft.

## Artifacts

Per-song work persists under your project root at `songwriting/songs/<slug>/` by default
(`LYRIC.md`, `BRIEF.md`, `ideation/`, `variations/`, `worksheets/`, `decisions/`), with daily
practice (`songwriting/practice/<YYYY>/<date>.md`), cross-song research, and shared worksheets in
sibling `songwriting/` folders. If your project's own `CLAUDE.md` or rules define a different
songwriting layout, that layout wins.

You can override any prompt template without forking the plugin: a file at
`songwriting/templates/pat-pattison/<name>.md` in your project takes precedence over the bundled
default.

## Install

```shell
/plugin marketplace add melodic-software/claude-code-plugins
/plugin install songwriting@melodic-software
```

## Configuration

This plugin has no `userConfig`. Its inputs are conversational (the action and material you pass),
plus the project-level template override and layout override described above. Run `/songwriting:setup`
to inventory your overrides and confirm your artifact layout (the read-only `check` default), then
`/songwriting:setup apply scaffold <name>` to scaffold a template override from its bundled default, idempotent and safe to re-run to reconfigure.

A repository can also commit `songwriting.yaml` in its convention home (default `docs/conventions`),
checked against [`schemas/songwriting.schema.json`](schemas/songwriting.schema.json):

| Key | Values | Default | What it controls |
|---|---|---|---|
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | Whether `/songwriting:co-write` and `/songwriting:revise` dispatch the skeptic refutation pass. `standard` keeps it a row the writer may skip with a reason; `strict` runs it on every batch; `light` and `off` skip it and name the skip `verification: skipped (<level>)`. The rubric's counted passes run at every level. Read from the default branch only, through `lib/read-verification.sh`; a skill entry beats the plugin value ([verification level](../../docs/contracts/verification-level/README.md)). |

- **Datamuse key.** Set `DATAMUSE_API_KEY` in your shell environment. The
  [Datamuse API](https://www.datamuse.com/api/) requires a key in every request from 2027-02-01 and
  issues keys through its feedback form. `datamuse.sh` reads the key from the environment only,
  checks its shape, and never stores, prints or logs it or takes it as an argument. Datamuse does
  not yet document how a request carries the key, so the script does not send it yet. From
  2027-02-01 an unset key makes the script exit 3. A failed request exits 4. On either, the skills
  continue without Datamuse and label syllable counts as hand counts with the reason
  ([ai-tools](context/pat-pattison/research/ai-tools.md#when-datamuse-is-unavailable)).

## Requirements

None beyond Claude Code for the core skills. The optional Datamuse rhyme/vocabulary helper
(`context/pat-pattison/scripts/datamuse.sh`, a supplement in `/songwriting:rhyme` and the syllable
counter in `/songwriting:co-write`, `/songwriting:revise` and `/songwriting:workflow`) needs
`bash`, `curl`, and `jq`, and calls the [Datamuse API](https://www.datamuse.com/api/), the only
network egress in the plugin. From 2027-02-01 it also needs `DATAMUSE_API_KEY` (see Configuration).
Without those tools or the key, the skills fall back to internal rhyme generation and labeled hand
counts.

## License

MIT (SPDX-License-Identifier: MIT) covers **this plugin's own code, skills and
prompts**. It does not extend to material quoted from other authors.

The research files
under `context/pat-pattison/research/` reproduce Pat Pattison's examples, worked
analyses, exercise wording and printed answer keys **verbatim**, along with the
song lyrics he analyses, because a summarized exercise is not an exercise, and
a described worked example is not an example.

That is a deliberate decision by the repository owner, who owns all four books
and maintains this as a **personal craft reference for his own use**. It is
recorded on [#2183](https://github.com/melodic-software/claude-code-plugins/pull/2183)
and [#2189](https://github.com/melodic-software/claude-code-plugins/pull/2189).

**Pat Pattison's writing remains his, and the song lyrics remain their writers'.**
Where Pat quotes a lyric, his publisher licensed it; that license is theirs, not
this repository's. Nothing here is relicensed, and the MIT header above grants
you no rights to any of it.

**If you are not the owner, do not treat the reproduced book text or lyrics as
MIT-licensed material.** Buy the books. They are the source, and they are worth
it:

- *Songwriting: Essential Guide to Lyric Form and Structure* (1991)
- *Writing Better Lyrics* (2009)
- *Songwriting Without Boundaries* (2011)
- *Pat Pattison's Songwriting: Essential Guide to Rhyming* (2014)

Titles here are the cover names, kept longer than the short names used elsewhere
in this plugin so they are searchable in a bookshop. See
[`context/pat-pattison/research/book-references.md`](context/pat-pattison/research/book-references.md)
for the citation convention. **This list is a deliberate exception to it.**
