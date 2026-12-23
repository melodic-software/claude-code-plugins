# Interaction

The project's design system, tokens and conventions override everything in this file. A
configurable value in an example is a `{{key}}` placeholder; fill each as
[`values.md`](../../../reference/values.md) says.

Each `Baseline:` line links the live compat entry; never copy version numbers from it.

Contents: `one-focus-ring-with-focus-visible`, `hover-styles-only-where-hover-exists`,
`press-feedback`, `hold-to-confirm`, `hit-area-larger-than-the-visual`, `card-with-a-distinct-link`,
`has-for-parent-and-page-state`, `form-feedback-with-user-invalid`,
`textarea-that-grows-with-its-content`.

## One focus ring with `:focus-visible`: `one-focus-ring-with-focus-visible`

Why: keyboard users get a visible ring and mouse users do not, with one rule and no
`outline: none`.

Baseline: [`:focus-visible`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/:focus-visible#browser_compatibility).

Use it as the focus style for every interactive element. Never write `outline: none`.

```css
:focus-visible {
  outline: max(2px, {{css.focus_ring.width}}) solid var(--focus-ring, currentColor);
  outline-offset: {{css.focus_ring.offset_px}}px;
}
```

Rules:

- The ring is never thinner than 2px, the perimeter thickness WCAG 2.2 success criterion 2.4.13
  Focus Appearance (AAA) names
  (<https://www.w3.org/WAI/WCAG22/Understanding/focus-appearance.html#success-criterion>). The
  `max()` keeps that floor whatever `css.focus_ring.width` resolves to; report a resolved width
  below it with this source.
- The ring's color is the `--focus-ring` token; the contrast it must keep in both themes is the
  `color` concern's rule. Use the project's focus token where it has one.
- Without the token the ring falls back to `currentColor`, which can fail contrast on a filled
  button. Use the button's background color there.
- A component that draws its ring with `box-shadow` keeps `outline-color: transparent`, never
  `outline: none`, so forced-colors mode can repaint it.

## Hover styles only where hover exists: `hover-styles-only-where-hover-exists`

Why: a tap on a touch screen otherwise leaves the hover state stuck.

Baseline: [`hover` media feature](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/hover#browser_compatibility),
[`pointer`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/pointer#browser_compatibility).

Use it on every `:hover` rule.

```css
@media (hover: hover) and (pointer: fine) {
  .button:hover { background: var(--primary-hover); }
}
```

Rules:

- A framework's hover variant may wrap itself in `(hover: hover)` only. Check its compiled output;
  write the full query by hand wherever it is missing.
- In Tailwind, read what the installed version's `hover:` variant compiles to in the pointer below.
  A variant gated on hover alone covers half of the query: override it once with the project's
  custom-variant mechanism so it adds `(pointer: fine)`. An older config may carry a flag for this;
  `hoverOnlyWhenSupported` is the search token, confirmed against the installed version.
- Every `:hover` rule lives behind this query, so a tap never leaves a control stuck in its hover
  state. Moving the rules there at the token or config level fixes every instance at once.
- Touch users still need feedback on press. Give it with `:active`, which works for every input.

- **Pointer**: Tailwind CSS, upgrade guide, "Hover styles on mobile" (what the `hover` variant
  compiles to, and the custom-variant override),
  <https://tailwindcss.com/docs/upgrade-guide#hover-styles-on-mobile>

## Press feedback: `press-feedback`

Why: a pressed control that visibly reacts confirms the press, on every input type.

Baseline: [`:active`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/:active#browser_compatibility),
widely available.

Use it on pressable controls. Which controls take the scale and which skip it are the `motion`
concern's (`press`); this recipe is how to write it.

```css
.button:not(:disabled, [aria-disabled="true"]):active { transform: scale({{animation.scale.press}}); }

@media (prefers-reduced-motion: no-preference) {
  .button { transition: transform {{animation.duration_ms.press}}ms var(--ease-out, ease-out); }
}
```

Rules:

- `the-reset` (`foundations.md`) removes the tap highlight; without this a tap gives no feedback.
- When feedback needs a script, listen for `pointerdown`, not `click`.
- `:active` can match a disabled button, so exclude it; `:disabled` also matches a button inside a
  disabled fieldset.

## Hold to confirm: `hold-to-confirm`

Why: a fill that sweeps across the control shows how long is left to hold, with no layout and no
script per frame.

Baseline: [`clip-path`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/clip-path#browser_compatibility).

Use it on a destructive control that is held, not clicked. What the control does, its keyboard path
included, is the `motion` concern's `hold-to-confirm`; this recipe draws the fill.

```html
<button class="hold" type="button">
  Delete project
  <span class="hold-fill" aria-hidden="true">Delete project</span>
</button>
```

```css
.hold { position: relative; }

.hold-fill {
  position: absolute;
  inset: 0;
  display: grid;
  place-items: center;
  background: var(--danger);
  color: var(--on-danger);
  clip-path: inset(0 100% 0 0);
  transition: clip-path {{animation.duration_ms.small}}ms var(--ease-out, ease-out);
}

.hold:dir(rtl) .hold-fill { clip-path: inset(0 0 0 100%); }

.hold[data-holding] .hold-fill {
  clip-path: inset(0);
  transition: clip-path {{animation.duration_ms.hold}}ms linear;
}
```

Rules:

- The base rule carries the release, so letting go early retracts the fill on the short transition.
- The script sets `data-holding` when the press starts and clears it when the press ends or leaves
  the control.
- The fill is only a picture of the hold. The action comes from a script timer plus a release inside
  the control, never from `click` or `transitionend`.
- Under reduced motion the fill may change; the timer does not.
- The linter's `duration` finding on the fill goes to Suppressed: the hold is progress, not a UI
  transition.

## Hit area larger than the visual: `hit-area-larger-than-the-visual`

Why: a pseudo-element grows the target to the touch floor without changing what the user sees.

Baseline: [`inset`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/inset#browser_compatibility).

Use it on icon buttons, close buttons and any target that looks smaller than the touch floor. The
code below uses its 44px; the floors and their sources are the `touch` concern's "2. Targets".

```css
.icon-button { position: relative; }

.icon-button::after {
  content: "";
  position: absolute;
  inset: min(0px, (100% - 44px) / 2);
}
```

Or with sizing directly, where the control may grow:

```css
.small-button {
  min-width: 44px;
  min-height: 44px;
  display: flex;
  align-items: center;
  justify-content: center;
}
```

Rules:

- `overflow: hidden` or `clip` on the button cuts the area off.
- It does not work on `<input>`, which has no pseudo-elements. Wrap it in a `<label>`.
- In Tailwind, a fixed negative inset does the same for a known size: `relative before:absolute
  before:-inset-2.5` takes a 24px button to 44px.
- Two extended areas must never overlap; the sizes and the overlap rule are the `touch` concern's.

## Card with a distinct link: `card-with-a-distinct-link`

Why: Don't wrap an entire card in one `<a>`: it kills text selection and screen readers announce
the whole card as a single link. Give the card a distinct CTA link.

Baseline: [`inset`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/inset#browser_compatibility),
for the tile carve-out; the card itself is plain HTML.

Use it for cards and list rows that lead somewhere and hold text a person may read or copy.

```html
<article class="card">
  <h3>Quarterly report</h3>
  <p>Revenue grew in every region.</p>
  <a class="card-cta" href="/reports/q3">Read the Q3 report</a>
  <button type="button">Save</button>
</article>
```

Rules:

- The link text names its destination on its own, so it still makes sense in a screen reader's
  list of links.
- Put hover styles on the link, inside the query from `hover-styles-only-where-hover-exists`.

Our carve-out, not part of the rule above: a tile no one selects text in (an image tile, a
navigation tile with a one-line label, no other control inside) may take one link stretched over
the tile, because nothing is lost to the overlay.

```css
.tile { position: relative; }

.tile-link::after {
  content: "";
  position: absolute;
  inset: 0;
}
```

- No element between the tile and the link may be positioned; the overlay would size itself to
  that element.
- A tile with a second control or any text worth copying is a card: use the distinct link.

## `:has()` for parent and page state: `has-for-parent-and-page-state`

Why: the parent styles itself from what it contains, replacing a script that toggles a class on
it.

Baseline: [`:has()`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/:has#browser_compatibility).

Use it wherever a script adds a class to a parent because of its contents or a child's state.

```css
article:has(img) { grid-column: span 2; }
h2:has(+ p) { margin-block-end: 0; }
form:has(:focus-visible) { background: var(--surface-raised); }

html { scrollbar-gutter: stable; }
html:has(dialog:modal) { overflow: hidden; }
```

Rules:

- `:modal` matches `showModal()` only, so a non-modal dialog does not lock the page.
- Where the project uses a dialog primitive that locks scroll itself, keep its lock: an `overflow`
  lock alone has a history of failing for touch scrolling (the `touch` concern).
- Keep `scrollbar-gutter: stable` with the scroll lock, or the page shifts sideways when the
  scrollbar disappears. `the-reset` (`foundations.md`) sets it.
- A lock that pads the body to replace the scrollbar, with no stable gutter, gives every fixed or
  sticky element at that edge the same padding. Without it the page stays still and the header jumps.
- Overlay scrollbars take no space, so they hide this shift. Check it with classic scrollbars
  showing.
- `:has()` cannot be nested inside `:has()`.

## Form feedback with `:user-invalid`: `form-feedback-with-user-invalid`

Why: the browser waits until the user has interacted before flagging a field, replacing blur
listeners and a "touched" class.

Baseline: [`:user-invalid`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/:user-invalid#browser_compatibility).

Use it for inline form validation.

```css
input:user-invalid { border-color: var(--danger); }
input:user-valid { border-color: var(--success); }
```

```html
<input type="password" required minlength="8">
```

Rules:

- Color alone is not enough feedback. Pair it with text or an icon.
- The server still validates.

## Textarea that grows with its content: `textarea-that-grows-with-its-content`

Why: `field-sizing: content` sizes the textarea to its text, with no auto-grow script and no
hidden mirror element.

Baseline: [`field-sizing`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/field-sizing#browser_compatibility).

Use it for any multi-line input, such as a chat composer or a comment box.

```css
textarea {
  field-sizing: content;
  min-block-size: 3lh;
  max-block-size: 12lh;
  resize: none;
}
```

The height snaps to each new line. To animate it, wrap the textarea and let a `ResizeObserver`
copy its height onto the wrapper, which transitions.

```html
<div class="field"><textarea></textarea></div>
```

```css
.field {
  box-sizing: content-box;
  overflow: clip;
}

@media (prefers-reduced-motion: no-preference) {
  .field { transition: height {{animation.duration_ms.medium}}ms var(--ease-out, ease-out); }
}
```

```js
const textarea = document.querySelector(".field textarea");

new ResizeObserver(([entry]) => {
  textarea.parentElement.style.height = `${entry.borderBoxSize[0].blockSize}px`;
}).observe(textarea);
```

Rules:

- Bound it with a minimum and maximum size. A fixed height brings the fixed size back. Past the
  maximum the textarea scrolls.
- Put the border and background on the wrapper and leave the textarea bare: the box the user sees
  must be the one that animates.
- Keep the wrapper `content-box`. The observer writes the textarea's full height, and a
  `border-box` wrapper would subtract its own border.
- Write no fallback. Without `field-sizing` the textarea stays fixed and scrolls.
