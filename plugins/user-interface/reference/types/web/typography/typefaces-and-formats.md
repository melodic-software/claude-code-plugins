# Typefaces and formats

Which family to reach for, which file to serve, and why two fonts set at identical sizes rarely
look identical. The rules these explain are in `../typography.md`; the project's own fonts and
conventions win.

## File formats

Serve `woff2` on the web, full stop. Add `woff` only when a project must reach a browser the
pointer below shows without `woff2` support. A `ttf` or `otf` file served from a `public/fonts`
directory is a bug to fix, not a preference to respect: convert it to `woff2`, so every visitor
downloads the format built for the web rather than a desktop file.

- **Pointer**: when deciding whether a project needs a fallback format, fetch MDN, `@font-face`
  `src`, "Browser compatibility",
  <https://developer.mozilla.org/en-US/docs/Web/CSS/@font-face/src#browser_compatibility> live.

## Load only what is used

These are the defaults for a project with no font-loading strategy of its own; where it has one,
that strategy wins and both lines below give way to it.

Load only the font weights you actually use. Shipping 8 weight/style combinations when 3 are used
adds page weight and delays render for nothing. Also subset custom fonts to the characters,
alphabets, and languages actually used: nothing else ships.

**Audit: Suggestion.** Font files or weights loaded that nothing on the page uses, in a project with
no loading strategy that keeps them.

## The five broad families

Category communicates before any individual font does:

- **Sans-serif**: uniform, unadorned strokes that hold up at small sizes. The default for product
  interfaces; think Helvetica, Roboto, or Public Sans.
- **Serif**: small finishing strokes give each line a rail for the eye to run along. At home in
  essays, editorial pages, anything read at length.
- **Monospace**: one fixed advance width for every glyph, so vertical columns align. Code, diffs,
  tabular IDs.
- **Display**: drawn to be seen big: posters, heroes, mastheads. Often too spindly or too quirky for
  paragraph duty.
- **Script**: imitates handwriting. Use it for rare decorative moments, never for body text or interface labels.

CSS's generic keywords cover these loosely; `cursive` maps to script faces and `fantasy` to
decorative ones.

## Optical cuts: Text vs Display

A family whose name contains "Display" is not automatically a display face: many families ship
multiple optical cuts of the same design. Freight, for instance, comes as Freight Text, Freight
Display and Freight Big: the Text cut has sturdier strokes and a looser fit that survive paragraph
sizes, while Big carries hairline contrast that only resolves at poster scale. Match the cut to the
size you're actually setting, not to the vibe of its name.

## How many, and how to pair

- One face is a fine answer. Two covers nearly every product. Past three, hierarchy dissolves into
  noise. Marketing pages get more latitude than application UI.
- Weights and sizes obey the same economy: each exists to mark hierarchy, and stacking too many of
  them erases the very distinctions they were meant to draw.
- Pair across categories, not within them. A serif for display over a sans for text reads as a
  considered split between showing and reading. Two nearly interchangeable grotesques read as an
  oversight.
- Light typeface weights are size-dependent: illegible at 11px, elegant at 32px. Don't use light
  weights small.

**Audit: Suggestion.** A light weight on small text.

## Scope: a fix is not a redesign

No typography fix requires a new typeface. Smoothing, wrap modes, tabular figures, underline
tuning: all of it operates inside whatever family the project already uses. Only swap or add a face
when the task explicitly asks for one, and never pull in a commercial font to tick a review box.

When a face change *is* the task, there are two options:

```css
/* Native feel: hand rendering to the operating system */
body {
  font-family: system-ui, sans-serif;
}

/* Licensed brand face, backed by fallbacks with similar proportions */
body {
  font-family: "Graphik", "Helvetica Neue", Arial, sans-serif;
}
```

A branded face is a business decision as much as a visual one; whatever is chosen, the stack behind
it must degrade gracefully.

## Why equal sizes look unequal

`font-size` sets the height of the em box, not of any visible letter. Within that box, every design
makes its own choices: the **x-height** (how tall a lowercase x stands), the **cap height** (how
tall the capitals stand), where the **baseline** sits, and how far **ascenders** reach above the
x-height and **descenders** hang below the baseline. A face with a generous x-height fills more of
its box and simply reads bigger than a small-x-height face at the same declared size, which is why
swapping families often means re-tuning sizes, and why fallback fonts can jolt the layout when they
render first.

Always declare a fallback font stack designed to match the webfont's x-height and weight: an
unstyled fallback causes layout shift on load. The shift itself is the `layout-stability` concern.

**Match the fallback's metrics.** Where the swap moves text, give the fallback its own `@font-face`
over a local font, with `size-adjust`, `ascent-override`, `descent-override` and `line-gap-override`
generated from the real web font by a font-metrics tool or the framework's font loader. Never type
them by hand. Some engines ignore the three overrides; there, `size-adjust` with a set unitless
`line-height` still holds the height of the text.

- **Pointer**: Chrome for Developers, "Improved font fallbacks",
  <https://developer.chrome.com/blog/font-fallbacks>; support: MDN, `@font-face`,
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@font-face#browser_compatibility>

**Audit: Important.** A webfont with no fallback stack, or a fallback whose x-height and weight do
not match it.
