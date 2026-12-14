# Slide Generation: PPTX, HTML, PDF

This file documents how to generate presentation slides from ai-briefing output.

**Canonical pipeline = in-tree `output/build/*.js`** (Node ESM, pptxgenjs + playwright direct). Reproduces the deck deterministically from the active brand (default neutral tokens in `output/build/brand.js`, or a declarative profile `brand.json`). Build commands, the `slides-data.js` schema, slide types, and prerequisites: see `reference/build-pipeline.md`.

The `/document-skills:pptx` skill stack is documented as a **fallback path** at the bottom of this file, used only when the in-tree pipeline cannot run.

## Default brand spec

These tokens are defined in `output/build/brand.js` (the neutral engine default) and embedded into the generated `slides-data.js` `theme` + `meta` exports by the emitter. Do not redefine them per run; a consumer profile supplies a schema-validated `brand.json` to rebrand.

### Color palette (default)

| Token | Hex | Use |
|---|---|---|
| `bg` | `#0F1424` | deep navy background |
| `bgAccent` | `#1C2440` | secondary fills |
| `bgCard` | `#2B3358` | card / glow |
| `brandIndigo` | `#23305C` | brand deep indigo |
| `brandRed` | `#C0432E` | accent red, top accent strip |
| `accent` | `#6E8BFF` | periwinkle |
| `accent2` | `#F2B441` | gold, side rail and eyebrow text |
| `accent3` | `#8FB6FF` | sky |
| `text` | `#FFFFFF` | primary text |
| `textMuted` | `#B4BAD4` | secondary text |
| `divider` | `#3C456E` | dividers |

### Fonts (default)

- Heads / body: **Arial** in PPTX; system-font stacks in HTML (`'Segoe UI', system-ui, sans-serif` / `'Open Sans', 'Segoe UI', system-ui, sans-serif`). Remote webfonts are not supported; rendering is offline and deterministic.

### Logos

The neutral default ships **no** org logo (`brand.js` `logoColor` / `logoWhite` are empty), and the build scripts skip logo embedding when empty. A profile's `brand.json` may name local logo files inside that profile directory (base64-inlined in the HTML deck; embedded via pptxgenjs `addImage` in PPTX). Provider logos (Anthropic, OpenAI, …) ship bundled in `output/build/assets/` and are used nominatively per news item.

### Title slide elements

- Eyebrow: `<org>` (from `brand.js`; default `"AI Briefing"`)
- Title: `"AI Meeting #${meta.meetingNumber}"`
- Subtitle: meeting date
- Tagline: `meta.tagline` (default `"AI industry news, aggregated and ranked."`)
- Footer: `"Briefing window: ${meta.window}"` (e.g., "2026-04-24 to 2026-05-05 (~11 days)")

### Content-slide chrome

- Top: 0.1in brand-red strip across full width
- Left: 0.18in gold side rail (full height minus top strip)
- Top-right: org white logo (1.3in × 0.36in)
- Eyebrow text: small uppercase letter-spaced ("AI LATEST NEWS", "REFERENCE", "WELCOME", "MEETING ROADMAP", "SYNTHESIS", etc.) in periwinkle (`accent`)
- Footer: rendered from the `footerTemplate` in `output/build/brand.js` (e.g. `"<org> · AI Meeting #N · {date}"`) muted left + `"N / total"` muted right

## Provider logo registry

Logos are bundled at `output/build/assets/logo-<slug>.svg`. HTML inlines SVG with
`fill: currentColor` so they render white-on-dark. Missing optional assets degrade to a
text-only header; runtime downloads are forbidden. PPTX should use bundled PNG variants
when needed (pptxgenjs cannot inline SVG with `currentColor`) or skip the provider logo.

**Bundled slug list:**

| Provider key | Bundled asset stem | Notes |
|---|---|---|
| anthropic | `anthropic` | |
| openai | `openai` | |
| google | `google` | |
| cursor | `cursor` | |
| microsoft | `microsoft` | |
| xai | `x` | xAI uses X logo (corporate) |
| meta | `meta` | |
| deepseek | none | no upstream slug; render text-only header |
| nvidia | `nvidia` | Compute & Infrastructure |
| tesla | `tesla` | Real-world AI |
| bun | `bun` | |
| langchain | `langchain` | |
| vscode | `visualstudiocode` | Other / Microsoft cross-listed |
| huggingface | `huggingface` | |
| firecrawl | `firecrawl` | add when first encountered |

**Add providers through the maintained source map, not generated output.** Update
`PROVIDER_LOGOS` in `emit-slides-data.js`. Prefer the text-only fallback. If a logo is
necessary, a maintainer must select a versioned upstream asset, verify its license and
integrity, commit the reviewed SVG under `assets/`, and run the render validation suite.
`provider-logos.js` never downloads a missing asset. Add a provider in `PROVIDER_LOGOS`, not in
generated `slides-data.js`; review edits to `slides-data.js` rebuild with `node run.js --skip-emit`,
and the next emit overwrites them.

## Canonical slide order

Total typical: 35-50 slides. Order is fixed; sections may be empty (skip the slide entirely if bucket has 0 items, except "always-include" section).

| # | Type | Content | Always include? |
|---|---|---|---|
| 1 | `title` | `<org>` · AI Meeting #N · date · tagline · window footer (org/tagline from `brand.js`) | YES |
| 2 | `agenda` | 9-item meeting roadmap | YES |
| 3 | `section` | Welcome & Goals + Tips/Workflows/Show-and-Tell pills | YES |
| 4 | `levels` | AI Generative Levels 0-5 reference | YES |
| 5 | `open` | "Open share: anyone bring something to share?" | YES, always before news block |
| 6+ | `news` / `condensed` | Per-bucket HIGH → MED → LOW (see below) | per-bucket |
| ... | `news` (Legal cluster) | "Legal: `<case>`" (landmark AI-governance trials, copyright suits) | when window has legal news |
| ... | `news` (Compute) | NVIDIA / AMD / hyperscaler / datacenter | when window has compute news |
| ... | `news` (Real-world AI) | Tesla Robotaxi / Waymo / humanoid prod | when window has real-world news |
| ... | `news` / `condensed` (EXTRAS) | Robotics HIGH → MED → LOW | when extras enabled |
| N-5 | `patterns` | "Notable patterns this window" synthesis | YES when ≥3 cross-bucket themes |
| N-4 | `prompt` | "AI Tools & Techniques" prompt + note | YES |
| N-3 | `prompt` | "AI Tips & Tricks · Show and Tell" prompt + note | YES |
| N-2 | `prompt` | "AI Problems" prompt + note | YES |
| N-1 | `blank` | "AI Task Force Update" placeholder | YES |
| N | `qa` | Q & A · Feedback · Review · Open Floor | YES |

### Per-bucket slide ordering (within news block)

For each bucket with items: HIGH first, then MED condensed, then LOW condensed. Buckets in this fixed order:

1. Anthropic
2. OpenAI
3. **Legal cluster** (cross-provider, slotted here when industry-legal news is present)
4. Google
5. Cursor
6. xAI / Grok
7. Meta / Llama
8. DeepSeek
9. Microsoft
10. Other (dev tools: Bun / VS Code / LangChain / Devin / etc.)
11. Compute & Infrastructure
12. Real-world AI
13. EXTRAS: Robotics HIGH + MED + LOW
14. Patterns synthesis (when ≥3 themes)

### Split rules

- **HIGH news slides:** at most **5 bullets per slide**; overflow continues on numbered part slides for the same provider, and a bucket's HIGH items past 7 move to MED. `output/build/lib/emit-slides.js` holds the current limits and slide titles.
- **MED condensed:** **>7 items → 2-col layout** (`condensed-grid` CSS). 8-12 typical.
- **LOW condensed:** typically <5 items, single-col.

### Tier annotation

**Subtle eyebrow only.** No big "MED" / "LOW" badge in the slide corner.

- HIGH: eyebrow = `"AI LATEST NEWS"` (no suffix)
- MED: eyebrow = `"AI LATEST NEWS · medium signal"`
- LOW: eyebrow = `"AI LATEST NEWS · low signal"`

Eyebrow text is small uppercase periwinkle. The presenter sees the tier, and audience focus stays on content.

### URL rendering rule

Every bullet renders all its source URLs. Never drop URLs after the first. Source markdown's `" · "` separator splits multiple URLs; render each as a clickable line under the bullet body.

`validate.js` enforces this at gate time. Every URL in `slides-data.js` `bullets[].urls[]` must appear in DOM as `.news-url` anchor.

### Cross-provider clusters

| Slide | Provider key for logo | When include |
|---|---|---|
| **Legal: `<case>`** | `null` (no logo, cross-provider) | major industry-legal news in window: landmark AI-governance trials, copyright suits, state AGs, FTC/DOJ, EU AI Act enforcement |
| **Compute & Infrastructure** | `nvidia` (when dominant) or `null` | chip launches, hyperscaler GPU deals, datacenter capacity |
| **Real-world AI: autonomous vehicles** | `tesla` (when dominant) or `null` | robotaxi launches, fleet expansions, humanoid production cadence |
| **Patterns synthesis** | `null` | always when ≥3 cross-bucket themes detected |

### Apolitical filter

Drop politician deepfakes, partisan campaign AI memes, and partisan policy threads.
Industry-controversy items go to the **Legal cluster**. See
`reference/audience-defaults.md` "Apolitical filter" for the full heuristic.

## Meeting number

`output/build/emit-slides-data.js` sets the title slide number (`meta.meetingNumber`): `--meeting-n <N>` when passed, else the meeting number stored in `context/seen-items.json` (its code holds the exact read order and fallback), used unchanged; no build script writes `meeting_n`. Incrementing it after validate.js exits 0 is your step: `reference/build-pipeline.md` "Per-meeting emit logic" step 10.

`slides-data.js` is rewritten per run (briefing markdown → emit data file → run pipeline).

## In-tree build pipeline (canonical)

Full schema, commands, and dependency setup: see `reference/build-pipeline.md`. Quick summary:

```bash
cd output/build

# One-time setup, in-repo maintainer form; consumers run `/ai-briefing:setup apply install-build-deps`
npm ci                               # installs the committed dependency tree
npx playwright install chromium --only-shell

# Per-meeting build
# (1) Emit slides-data.js from briefing markdown
# (2) Run the pipeline:
node build-pptx.js                   # → ../meetings/ai-meeting-{N}.pptx
node build-html.js                   # → ../meetings/ai-meeting-{N}.html
node build-pdf.js                    # → ../meetings/ai-meeting-{N}.pdf
node validate.js                     # gate: all URLs render, 0 console errors
```

`validate.js` is the **must-pass gate**. It fails if any source URL in `slides-data.js` doesn't render in DOM, or if any console error fires.

## Fallback skill paths (when in-tree pipeline unavailable)

These paths are documented for completeness. The in-tree `output/build/*.js` pipeline is canonical and reproduces org branding deterministically. Use a fallback skill only when the in-tree pipeline cannot run (Node unavailable or build pipeline broken). All three are graceful fallbacks, not the critical path.

### PPTX fallback

Invoke `/document-skills:pptx` via the Skill tool (marketplace `anthropic-agent-skills`) for `--format slides` when in-tree `build-pptx.js` is unavailable. It does not auto-apply org brand, so you must pass theme tokens explicitly. Result deviates from the canonical look unless brand tokens are reproduced verbatim from `slides-data.js` `theme`.

### HTML fallback

Invoke `/frontend-design:frontend-design` via the Skill tool (marketplace `claude-plugins-official`) for `--format html` when in-tree `build-html.js` is unavailable, paired with a slide-layout skill for slide layout patterns when one is enabled. These do not include keyboard nav / `?print=1` flag / SVG provider logos out of the box. Reproduce those from `build-html.js`.

### PDF fallback paths

- **HTML → PDF:** the Playwright CLI's PDF command, run on the `?print=1` HTML with the Letter landscape, zero-margin, print-background settings `build-pdf.js` uses (replaces `build-pdf.js` if missing). Read the command's current name and flags from `npx playwright --help` before running it.
- **PPTX → PDF:** `soffice --headless --convert-to pdf <pptx>` (LibreOffice) or PowerPoint File→Export

### Skill stack reference (only relevant for fallback)

The fallback skills named above ship from other marketplaces and are not bundled with this
plugin. Confirm which are enabled in the current session before routing to one, and reproduce
the brand tokens from `slides-data.js` `theme` afterwards, because none of them apply the
profile brand.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `validate.js` reports missing URLs | Source slides-data.js `urls[]` array not rendering. Check escape + bullet template in `build-html.js` |
| Provider logo missing | Add a reviewed, pinned asset to `assets/` or use the text-only fallback |
| Slide overflow flagged by validate.js | HIGH slide has too many bullets. Split into multiple slides per "Split rules" |
| PPTX font fallback wrong | Use the supported system-font defaults or bundle an approved local font asset |
| LibreOffice `soffice` not found (fallback PDF path) | `winget install TheDocumentFoundation.LibreOffice` (Windows) |
| `/document-skills:pptx` not in slash menu (fallback) | `/reload-plugins`, then `/doctor` if still missing |
