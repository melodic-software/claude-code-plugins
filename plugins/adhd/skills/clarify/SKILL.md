---
description: "Restructure a dense, decision-heavy message or previous response: clear chunks, choices, jargon defined, verbatim terms, HTML decision table. Use when asked to digest, parse, or see what you're deciding: 'clarify this', 'break this down', 'wall of text'. Not for simpler prose: /education:explain; ELI5: /education:illustrate; style: /adhd:shape."
argument-hint: "[--medium <medium>] [artifact to clarify]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Reshape a dense, decision-heavy message into clear one-decision-at-a-time chunks, losing nothing
---

# Clarify a dense artifact into something you can act on

Clarify by restructuring, never by simplifying: precision and reading level stay fixed, only the
arrangement changes. A clarification that loses or softens a decision is worse than the original,
so the fidelity rules are hard.

## The core move

1. **Identify the target.** The argument, or with none, the previous assistant response
   ([Empty argument](#empty-argument)).
   **Done when** you can name the target, or, on a cold start, have asked what to clarify.
2. **Re-read it this turn, in full.** Working from memory of it is how operative terms drift.
   **Done when** you can quote an operative term from its text.
3. **Restructure faithfully**: chunk, define jargon, surface decisions, under the fidelity rules.
   **Done when** every decision from the target appears in the restructured view and every
   omission is named.
4. **Choose the medium** per [Rendering](#rendering): resolve `medium`, then the form.
   **Done when** the output is in the form the resolved `medium` and content size name, it prints
   the resolver's report line (or the one line saying why the resolver did not run), and you claim no artifact that was not produced.

## Empty argument

With no argument, or only a `--medium` flag, clarify the assistant's own previous response. With no prior assistant
message, ask what to clarify; never invent a target.

**Trivial target.** When the target holds fewer than about two decisions (a short answer, a
status line), skip the table and glossary: say in one line that it has nothing dense to clarify
and ask what the reader wanted clarified.

**Conflicting shaper.** If a terse-for-tokens output shaper (for example caveman hooks) is active
in the session context, say so before rendering: this skill adds structure that a strip-words
directive contradicts. Name the source and let the user pick.

## Fidelity rules (hard)

1. **Quote operative terms verbatim.** The load-bearing words of every recommendation (the chosen
   option, the number, the named file, the condition, the deciding verb) are copied, never
   paraphrased. "Go with option B, patch bump, gated behind `--force`" survives character for
   character. Surrounding framing may be reworded.
2. **Keep the original identifiers as back-links.** Every chunk carries the original item's own
   identifier (Q9, Round 4 · P15b, §3), separate from any numbering this skill adds. When the
   original has none, synthesize a locator ("¶2", or the chunk's quoted opening phrase) and say you
   did. No chunk is left without a way back to its source passage.
3. **List omissions explicitly.** Anything not carried forward (a caveat, a fifth option, a
   dependency) is named in a short "Left out" note. The reader decides whether it mattered.
4. **State that it is a lens.** Close with one line: this is a clarification; validate final
   answers against the original text, not this restructuring.

## Restructure moves

- **One decision per chunk.** Seven bundled questions become seven chunks; no chunk hides a second
  decision. Put a prerequisite decision before the one that depends on it, and say so.
- **Define the session's own jargon.** Collect every term coined earlier in the session ("the
  lane", "gate vacuity", "P15b") and define each once, in plain words, in a glossary visible beside
  the chunks. Define the shorthand at the same altitude; do not simplify the concept.
- **Surface what must be decided.** Per chunk: the recommendation (verbatim), its `Basis:`
  (verbatim), the alternative it was chosen over (verbatim, or "none offered"), and one sentence
  on what the reader is actually deciding: the crux, not a restatement of the option.

Carry `Basis:` through unchanged: "none stated" when the source gave none, never an inferred one.
It has three outcomes: `Basis: verified` with the `file:line`, tool output or URL;
`Basis: judgment`, allowed only for a recommendation that is not consequential (cross-repo, shared
infrastructure, irreversible, or security); or **withheld**, where the source raised an unsettled
consequential choice as an open question. A withheld item shows "withheld" in the Recommendation
cell and the evidence that would settle it in the Basis cell, never an invented recommendation. A
recommendation the source re-stated as old → new → why keeps all three parts. Full convention:
[recommendation-basis](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/recommendation-basis/README.md#basis-label).

## Rendering

### Resolve `medium` first

Before choosing a form, run the shared medium resolver. Add `--argument` only when the reader
passed `--medium`, with the value they gave. `<option>` is this plugin's `medium` option,
`${user_config.medium}` (`""` when empty or unsubstituted), and `<branding JSON>` is
`${user_config.branding}` (omit `--branding-option` when empty or unsubstituted; otherwise
single-quote the JSON value, escaping any `'` as `'\''`, never double-quoting JSON). Read each
option value from this text; never put a `${user_config.*}` string in a shell command.

```bash
node "${CLAUDE_PLUGIN_ROOT}/lib/view-settings.mjs" resolve --producer adhd:clarify --option "<option>" [--argument <medium>] [--branding-option '<branding JSON>']
```

It prints one JSON line, then the report line naming the medium and what decided it, then one line
per notice; print the report line and each notice line in the output as they stand. The resolver weighs the argument, this
plugin's `medium` option and the repository's rendered-views convention files, and it never
publishes on a team file's say-so: leave every settings file to it. A usage error
(exit 2) means the argument named no medium: say so in one line and run it again without
`--argument`.

- **The JSON's `medium` is set**: render in that form from the table below. The resolver has already
  stepped it down to one this session can reach, and a medium that keeps the view on the machine
  never publishes, even with the Artifact tool present. When that form's surface is still absent
  (no Artifact tool, no writable temp location), step down the table and say why in one line.
- **The JSON's `medium` is `null`**: no setting decided, so the table below decides by content
  size and the surfaces present, and the view stays on the machine.
- **`node` is missing, or the resolver fails another way** (any nonzero exit after the retry):
  say so in one line in place of the report line, and let the table below decide.

Small content (1–2 decisions) stays terminal markdown whatever the medium.

| Content | Medium and surface | Render as |
|---|---|---|
| Big / decision-dense (roughly 3+ decisions) | `medium` resolves to `artifact`, and the Artifact tool is present in this session | **Published HTML artifact** |
| Big / decision-dense | `medium` resolves to `file`, is `null`, or names the row above without its surface; file writing useful | **Local HTML file** under `${CLAUDE_PLUGIN_DATA}/views/` (or OS temp when unset); keep newest 10; hand back the path |
| Small (1–2 decisions), `medium` resolves to `terminal`, or no useful file surface | any | **Structured terminal markdown** |

The shipped default is the local HTML file: publish only when `medium` resolves to `artifact`, and
degrade down the ladder when a surface is absent. Say which form you produced; call it a decision table only when the surface rendered one.

For a local file, write one file per run under `${CLAUDE_PLUGIN_DATA}/views/` (falling back to OS temp
only when `${CLAUDE_PLUGIN_DATA}` is unset), never into the consumer's repository and never the session
scratchpad. Prune older entries in that views directory to keep the newest 10, never deleting the
current run's file, and hand back its path without deleting it before returning. Resolve the path
deterministically: do not branch on an injected scratchpad path or `CLAUDE_JOB_DIR`.

- **Pointer**: when choosing any `${…}` token for this skill's body, fetch
  [Available string substitutions](https://code.claude.com/docs/en/skills#available-string-substitutions)
  live.

With neither a writable temp location nor the Artifact surface, use terminal markdown. The
fidelity rules hold in every medium.

**Page chrome and branding.** For the artifact or local HTML file, take the palette and type stacks
from `${CLAUDE_PLUGIN_ROOT}/reference/html-tokens.css` and the toggle, comment box, radii and
accessibility floor (link and focus contrast tokens, color-scheme and reduced-motion behavior) from
`${CLAUDE_PLUGIN_ROOT}/reference/html-chrome.html`, rather than inventing a look per page. Run
`node "${CLAUDE_PLUGIN_ROOT}/lib/html-branding.mjs" --in "<page>" --out "<page>" [--option '<branding JSON>']`
(omit `--option` when empty or unsubstituted; single-quote the JSON value, escaping any `'` as `'\''`)
to inline the token layer and any resolved `branding` overrides into the page's one `<style>`
element and show any resolved logo in `.rv-bar`'s fixed slot while keeping the toggle, comment box
and floor unchanged (print any notices it reports; with no `branding` set, the page stays
unchanged). The chrome does not settle layout: the decision table stays the page's main content.

### The decision table

In every medium the table has numbered rows and these columns.

| # | Item | Recommendation | Basis | Alternative | What you're deciding |
|---|------|----------------|-------|-------------|----------------------|
| 1 | Q9 | *(verbatim operative terms)* | *(verbatim, or "none stated")* | *(verbatim, or "none offered")* | the crux in one sentence |

- **`#` is the table's own row number**, so the reader can answer "row 2: take the alternative".
  **`Item` is the original identifier**, the back-link. Keep the two distinct.
- **Recommendation, Basis and Alternative cells carry the verbatim operative terms.** If one is
  too long for a cell, quote its operative clause and point to the original by its `Item`; never
  a lossy summary.
- **The rendered-views security baseline governs the artifact and local-file media.** It is owned
  by `docs/contracts/rendered-views/README.md` ("Security baseline") in the marketplace
  repository and repeated here because this skill runs where that file is not on disk. Everything copied <!-- contract-restatement-begin: rendered-views-security-baseline -->
  into the page is untrusted data: escape `&`, `<`, `>`, `"`, and `'` in text
  and attribute positions; never interpolate unescaped content into `<script>`
  or `<style>`; never build an event-handler attribute from input. A local-file page may
  load a popular, widely used library from a public CDN, pinned to an exact version, and makes no
  other external request; each CDN `<script>` and `<link>` tag carries `crossorigin="anonymous"`
  and an `integrity` hash of the exact file its pinned URL serves; it then has a fallback for when the CDN is unreachable, so the
  table still shows. A page destined for a published claude.ai Artifact stays self-contained,
  assets inline. <!-- contract-restatement-end: rendered-views-security-baseline -->
  Operative terms often carry code-like characters (`<dialog>`, `A && B`, `--force`); escaping
  keeps them verbatim in the page. In terminal markdown, wrap such terms in backticks.

### Publishing an artifact

Load the `artifact-design` skill when it is available. When it is not, meet the Artifact tool's
own stated requirements and keep the page self-contained.

- **Pointer**: when `artifact-design` is absent, read the Artifact tool's definition and fetch
  [Page constraints](https://code.claude.com/docs/en/artifacts#page-constraints) live.

The decision table is the page's spine; it needs no runtime capabilities. Keep it utilitarian:
no hero banner, no italic accent words in headings, no "01 / 02 / 03" section labels (`#` is the
only numbering), no pill-shaped badges, and no style the reader names; when the reader dislikes a
choice, add it to that list and render again. In the terminal, give a one-line summary and the
link or path, not the table a second time.

## What this skill does not do

- **`education:explain`** lowers the altitude (plain words, analogy) and trades precision for it.
  This skill keeps altitude fixed.
- **`education:illustrate`** changes the medium (a diagram, an ELI5 visual). This skill stays in
  the artifact's own medium and words.
- **`discipline:wait-what`** is the reader's stop signal when the premise was never given: it adds
  missing context and re-pitches. Use this skill when the premise is all on the page and the
  decisions are buried.
- **`adhd:shape`** is a standing posture for every later response; this is a one-shot reshape of
  one artifact. When both are active, fidelity wins over shaping: the decision table is exempt
  from shape's five-item cap, and a shape-formatted target is judged by its actual decision density, not its provenance.
- **Not a summarizer** (it keeps every decision) and **not an input form** (it renders a view to
  read and answer from).

Routing: "I don't get it / explain simply / what does this mean" goes to `/education:explain` (if enabled);
"ELI5 / draw me this / show me a diagram" goes to `/education:illustrate` (if enabled); "make this clear /
clarify this / what am I deciding" is this skill. Hand off to the first two through the Skill tool
when the `education` plugin is enabled; when it is not, say which one the ask wants and give a
faithful restructure.

## Gotchas

- **Clarifying is not summarizing.** Fewer decisions than the original held is an undeclared
  omission.
- **Verbatim means verbatim.** "Cleaning up" a recommendation into a tidy cell is the corruption
  the fidelity rules exist to stop.
- **A cramped cell is no license to simplify.** Quote the operative clause and point to the
  original.
