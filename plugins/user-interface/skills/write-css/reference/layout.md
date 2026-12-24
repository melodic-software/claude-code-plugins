# Layout

The project's design system, tokens and conventions override everything in this file. Fill each
`{{key}}` placeholder as [`values.md`](../../../reference/values.md) says. Other numbers in the
examples illustrate the technique.

The layout rules these recipes implement, with audit severities, are in
[the web layout spoke](../../../reference/types/web/layout.md).

Each `Baseline:` line links the live compat entry; never copy version numbers from it.

Contents: `content-grid-with-breakouts`, `intrinsic-grid`, `subgrid-rows-shared-across-cards`,
`sidebar-that-wraps-on-its-own`, `container-queries-with-container-units`,
`stack-layers-with-grid`, `table-with-fixed-columns`, `safe-alignment`,
`vertical-centering-with-align-content`, `overflow-clip-over-hidden`.

## Content grid with breakouts: `content-grid-with-breakouts`

Why: one grid on the section replaces the `section > .container` wrapper pair, and any child can
be content width, wider, or edge to edge.

Baseline: [`grid-template-columns`](https://developer.mozilla.org/en-US/docs/Web/CSS/grid-template-columns#browser_compatibility),
[`min()`](https://developer.mozilla.org/en-US/docs/Web/CSS/min#browser_compatibility).

Use it as the container of every page, whether or not anything on it goes wider than the content.
A centered `max-width` wrapper is the sign: `.container`, `.wrapper` or Tailwind's `mx-auto max-w-*`.
The grid costs no more than the wrapper pair it replaces. Put it on `main` for flowing content, or
on each section. A band, a figure or a block that an editor later wants wider then takes one class,
with no negative margin and no new wrapper.

```css
.content-grid {
  --gutter: var(--space-m, {{spacing.m}});
  --content: {{layout.content_width}};
  --breakout: max({{layout.breakout_width}}, var(--content) + var(--gutter) * 2);

  display: grid;
  grid-template-columns:
    [full-width-start] minmax(var(--gutter), 1fr)
    [breakout-start] minmax(0, calc((var(--breakout) - var(--content)) / 2))
    [content-start] min(100% - var(--gutter) * 2, var(--content)) [content-end]
    minmax(0, calc((var(--breakout) - var(--content)) / 2)) [breakout-end]
    minmax(var(--gutter), 1fr) [full-width-end];
}

:is(.content-grid, .full-width) > * { grid-column: content; }
:is(.content-grid, .full-width) > .breakout { grid-column: breakout; }
:is(.content-grid, .full-width) > .full-width {
  grid-column: full-width;
  display: grid;
  grid-template-columns: inherit;
}
```

Rules:

- Every child must be placed. An unplaced child lands in the gutter track.
- Every direct child is a grid item. Wrap a run of inline elements in one element.
- Change a width by overriding `--content`, not by writing a new column template.
- Keep the `max()` on `--breakout`. The two widths can be in different units, so at some root sizes
  the breakout width is no wider than the content; the floor keeps each breakout track at least a
  gutter wide.
- In a pass over existing CSS, replace each centered `max-width` wrapper with the grid, and keep
  the wrapper's width as `--content` on its section.
- Where the authoring system has no child selectors, each child sets its own `grid-column` to
  `content`, `breakout` or `full-width`; the column template goes wherever the project defines
  reusable styles.

## Intrinsic grid: `intrinsic-grid`

Why: the grid fits as many columns as the width allows, replacing a column count per breakpoint.

Baseline: [`repeat()`](https://developer.mozilla.org/en-US/docs/Web/CSS/repeat#browser_compatibility).

Use it for any set of equal cards or tiles.

```css
.grid {
  display: grid;
  gap: var(--space-s, {{spacing.s}});
  grid-template-columns: repeat(auto-fit, minmax(min(100%, {{layout.grid_track_min_width}}), 1fr));
}
```

Rules:

- `auto-fit` stretches a short row to fill the width. Use `auto-fill` when the item count changes,
  such as a filtered list, so cards keep their size.

## Subgrid rows shared across cards: `subgrid-rows-shared-across-cards`

Why: card parts (title, body, footer) line up across a row whatever the length of their content.

Baseline: [`subgrid`](https://developer.mozilla.org/en-US/docs/Web/CSS/grid-template-rows#browser_compatibility).

```css
.cards {
  display: grid;
  gap: {{spacing.m}};
  grid-template-columns: repeat(auto-fit, minmax(min(100%, {{layout.grid_track_min_width}}), 1fr));
}

.card {
  display: grid;
  grid-row: span 3;
  grid-template-rows: subgrid;
  row-gap: {{spacing.xs}};
}
```

Rules:

- The span must equal the number of parts in the card. Without `grid-row: span N` every part piles
  into one row.
- Set `row-gap` on the card, or it inherits the parent's gap between its parts.

## Sidebar that wraps on its own: `sidebar-that-wraps-on-its-own`

Why: the pair stacks when the main side would drop below a share of the container, with no media
query.

Baseline: [`gap` in flex layout](https://developer.mozilla.org/en-US/docs/Web/CSS/gap#browser_compatibility).

Use it for any pair where one side has an ideal width and the other takes the rest: a media
object, an input with a button, a page with an aside.

```css
.with-sidebar {
  display: flex;
  flex-wrap: wrap;
  gap: {{spacing.s}};
}

.sidebar {
  flex-basis: {{layout.sidebar_width[0]}};
  flex-grow: 1;
}

.main {
  flex-basis: 0;
  flex-grow: 999;
  min-inline-size: {{layout.sidebar_width[1]}};
}
```

Rules:

- The wrap point is a share of the container, not a length. Change `min-inline-size` to move it.
- Drop the sidebar's `flex-basis` for a sidebar sized by its content.
- For a sticky sidebar, add `align-self: start` beside `position: sticky` and its inset. A
  stretched sidebar has no room to stick.
- A bare `img` or `video` as one side stretches to the row height and distorts. Set
  `align-items: start` on the container.
- When both sides start with text, use `align-items: first baseline`; a media or sticky side keeps
  `start`.

## Container queries with container units: `container-queries-with-container-units`

Why: the component responds to the slot it is given, where a media query only knows the viewport.

Baseline: [`@container`](https://developer.mozilla.org/en-US/docs/Web/CSS/@container#browser_compatibility).

Use it for any component that appears in slots of different widths.

```css
.slot { container-type: inline-size; }

.card h2 { font-size: clamp(1.25rem, 1rem + 2cqi, 2rem); }

@container (width > 30rem) {
  .card {
    display: grid;
    grid-template-columns: 12rem 1fr;
  }
}
```

Rules:

- The container must be an ancestor. An element cannot query itself.
- A container cannot take its width from its content. Never put `container-type` on a
  shrink-to-fit element, or it collapses to zero.
- With no container ancestor the query never matches. Making `header`, `main` and `footer`
  containers in the base stylesheet covers most components.
- A container cannot also be a subgrid; `subgrid-rows-shared-across-cards` and this technique need
  separate elements.
- Container units differ from queries: with no container above, `cqi` measures the viewport, so
  one `cqi` token serves the page and every slot.
- Never register a fluid `cqi` token with `@property`. A registered length computes once on
  `:root`, where there is no container, and every slot gets the viewport's value.

## Stack layers with grid: `stack-layers-with-grid`

Why: layers share one grid cell and size the container together, replacing `position: absolute`
with its offsets, sizes and transforms.

Baseline: [`grid-area`](https://developer.mozilla.org/en-US/docs/Web/CSS/grid-area#browser_compatibility),
[`place-self`](https://developer.mozilla.org/en-US/docs/Web/CSS/place-self#browser_compatibility).

Use it whenever things sit on top of each other: text over an image, a badge on a card, two icons
that swap.

```css
.stack { display: grid; }
.stack > * { grid-area: 1 / 1; }

.stack > .title { place-self: center; }
.stack > .badge { place-self: start end; }
```

For a label that swaps, such as "Save" and "Saving…", put every label in one grid cell. The widest
sets the width in every language, so nothing beside the button moves:

```css
.swap-label { display: inline-grid; }
.swap-label > * { grid-area: 1 / 1; }
.swap-label > [data-inactive] { visibility: hidden; }
```

For a pending spinner over a label that stays the same, keep the label in the flow and make it
transparent:

```css
.button { display: inline-grid; }
.button > * { grid-area: 1 / 1; }
.button[data-pending] > .button-label { opacity: 0; }
.button > .spinner { place-self: center; }
```

Rules:

- A layer later in the DOM paints on top. Use `z-index` only to change that order.
- Keep `position: absolute` for a layer that must not affect the container's size.
- Hide an inactive label with `visibility: hidden`, so it leaves the accessible name too. Fade out
  the only label with `opacity: 0`, which keeps the name.

## Table with fixed columns: `table-with-fixed-columns`

Why: the columns keep their widths when the rows change, where an automatic layout resizes all of
them to fit the longest value on screen.

Baseline: [`table-layout`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/table-layout#browser_compatibility).

Use it for a data table whose rows load, sort, filter or page.

```html
<table class="data">
  <colgroup><col style="inline-size: 40%"><col><col style="inline-size: 8rem"></colgroup>
</table>
```

```css
.data {
  table-layout: fixed;
  inline-size: 100%;
}
```

Rules:

- Set a width on the table. Without one the fixed layout has no effect.
- Columns with no width share what is left equally.
- A value longer than its column now needs a wrap or a truncation
  (`long-text-that-wraps-truncates-or-clamps`, `text-and-media.md`).

## Safe alignment: `safe-alignment`

Why: `safe` falls back to start alignment when content overflows, so nothing is pushed off the
unreachable edge.

Baseline: [`justify-content`](https://developer.mozilla.org/en-US/docs/Web/CSS/justify-content#browser_compatibility).

Use it wherever content is centered or end-aligned in a container that can become too small: a
tab row, a toolbar, a vertically centered modal.

```css
.tabs {
  display: flex;
  overflow-x: auto;
  justify-content: safe center;
}
```

Rules:

- It works on every `align-*`, `justify-*` and `place-*` property.
- Auto margins on the item center it the same way and are safe wherever flexbox works:
  `push-one-item-away-with-an-auto-margin` (`spacing-and-shape.md`).

## Vertical centering with `align-content`: `vertical-centering-with-align-content`

Why: `align-content` works on a block container, so its content centers without a wrapper and its
children keep normal flow.

Baseline: [`align-content`](https://developer.mozilla.org/en-US/docs/Web/CSS/align-content#browser_compatibility).

Use it for a hero, an empty state or a panel whose content sits in the middle of a minimum height.

```css
.empty-state {
  min-block-size: 60svh;
  align-content: center;
}
```

Rules:

- It needs block size to spare; without `min-block-size` nothing moves.
- It makes the block a block formatting context, so child margins no longer collapse through it.

## `overflow: clip` over `hidden`: `overflow-clip-over-hidden`

Why: `clip` cuts overflow without making a scroll container, so `position: sticky` inside keeps
working and nothing can scroll by accident.

Baseline: [`overflow`](https://developer.mozilla.org/en-US/docs/Web/CSS/overflow#browser_compatibility).

Use it whenever you want to cut off overflow and do not need scrolling.

```css
.hero { overflow-x: clip; }
```

Rules:

- Put it on the element that overflows, not on `html` or `body`.
- Keep `hidden` or `auto` for elements a script scrolls; `clip` blocks that too.
- Keep `hidden` or `auto` on an element with `resize`; with `clip` no resize handle is drawn.
