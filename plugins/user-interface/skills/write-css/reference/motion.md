# Motion

The project's design system, tokens and conventions override everything in this file. A
configurable value in an example is a `{{key}}` placeholder; fill each as
[`values.md`](../../../reference/values.md) says.

Each `Baseline:` line links the live compat entry; never copy version numbers from it.

The motion rules these recipes serve (which curve, how long, reduced motion, hover motion) are the
`motion` concern of `/user-interface:design`; the recipes are the CSS for them. For an animation that
drops frames, and before writing `will-change`, read "Swap down a tier" and "Layer promotion" in
[`performance.md`](../../../reference/animation/performance.md). Toggle `will-change` from script
around the change; a value that creates a stacking context creates it up front, before anything
moves.

## Contents

- [Opt-in motion: `opt-in-motion`](#opt-in-motion-opt-in-motion)
- [Reduced-motion swap: `reduced-motion-swap`](#reduced-motion-swap-reduced-motion-swap)
- [Motion tokens: `motion-tokens`](#motion-tokens-motion-tokens)
- [Transition a custom property with `@property`: `transition-a-custom-property-with-property`](#transition-a-custom-property-with-property-transition-a-custom-property-with-property)
- [Shadow change that fades and does not repaint: `shadow-change-that-fades-and-does-not-repaint`](#shadow-change-that-fades-and-does-not-repaint-shadow-change-that-fades-and-does-not-repaint)
- [Hover that keeps its hit area: `hover-that-keeps-its-hit-area`](#hover-that-keeps-its-hit-area-hover-that-keeps-its-hit-area)
- [Cross-document view transitions: `cross-document-view-transitions`](#cross-document-view-transitions-cross-document-view-transitions)
- [Theme switch that crossfades the page: `theme-switch-that-crossfades-the-page`](#theme-switch-that-crossfades-the-page-theme-switch-that-crossfades-the-page)
- [Layout change that animates: `layout-change-that-animates`](#layout-change-that-animates-layout-change-that-animates)
- [Indicator that slides to the active item: `indicator-that-slides-to-the-active-item`](#indicator-that-slides-to-the-active-item-indicator-that-slides-to-the-active-item)
- [Stagger delay from child position: `stagger-delay-from-child-position`](#stagger-delay-from-child-position-stagger-delay-from-child-position)
- [Text that rises out of its line: `text-that-rises-out-of-its-line`](#text-that-rises-out-of-its-line-text-that-rises-out-of-its-line)
- [Spring curve from `linear()` stops: `spring-curve-from-linear-stops`](#spring-curve-from-linear-stops-spring-curve-from-linear-stops)
- [Card that flips: `card-that-flips`](#card-that-flips-card-that-flips)
- [Rotate or scale an SVG part about its own center: `rotate-or-scale-an-svg-part-about-its-own-center`](#rotate-or-scale-an-svg-part-about-its-own-center-rotate-or-scale-an-svg-part-about-its-own-center)
- [Line that draws itself: `line-that-draws-itself`](#line-that-draws-itself-line-that-draws-itself)

## Opt-in motion: `opt-in-motion`

Why: movement is added only for people who have not asked to reduce motion, instead of stripped
afterwards.

Baseline: [`prefers-reduced-motion`](https://developer.mozilla.org/en-US/docs/Web/CSS/@media/prefers-reduced-motion#browser_compatibility).

Use it for every transition or animation that moves or scales something.

```css
@media (hover: hover) and (pointer: fine) {
  .button:hover .icon { transform: translateX({{animation.travel_px.small}}px); }
}

@media (prefers-reduced-motion: no-preference) {
  .button .icon { transition: transform {{animation.duration_ms.hover}}ms var(--ease-out, ease-out); }
}
```

Rules:

- Build the state change first and add the motion inside the query. Do not strip motion afterwards
  with a global rule that sets every duration to `0.01ms`.
- Fades of opacity and color are not motion and can stay outside the query.
- An animation at first paint is guarded here, in CSS, even when a script drives the rest. How a script
  reads the same setting is the `motion` concern's `reduced-motion` rule.

## Reduced-motion swap: `reduced-motion-swap`

Why: movement swaps to opacity; feedback stays.

Baseline: [`prefers-reduced-motion`](https://developer.mozilla.org/en-US/docs/Web/CSS/@media/prefers-reduced-motion#browser_compatibility).

Use it when motion already exists in shared keyframes, classes or duration tokens and was not
built opt-in: make the swap there, at the token or config level, which fixes every instance at
once (the `motion` concern's `reduced-motion` rule).

```css
/* Existing shared rules, written before reduced motion was handled */
.modal  { transition: opacity {{animation.duration_ms.large}}ms var(--ease-out, ease-out), scale {{animation.duration_ms.large}}ms var(--ease-out, ease-out); }
.drawer { transition: opacity {{animation.duration_ms.drawer}}ms var(--ease-drawer, ease-out), transform {{animation.duration_ms.drawer}}ms var(--ease-drawer, ease-out); }

@media (prefers-reduced-motion: reduce) {
  .modal  { transition-property: opacity; } /* was opacity, scale */
  .drawer { transition-property: opacity; } /* was opacity, transform */
}
```

Rules:

- Never the blanket `* { animation: none !important; transition: none !important; }`. It removes
  the fades that tell the user something happened.
- Swap a movement for a fade; never set `animation: none` or `transition: none` on feedback the
  user needs to see.
- A utility framework's motion variants (`motion-safe:` and `motion-reduce:` in Tailwind) do the
  same query per class.
- Check with the browser's rendering tools emulating `prefers-reduced-motion: reduce`: a reduced
  variant still moves when one transform lives in a shared class.

## Motion tokens: `motion-tokens`

Why: easing curves defined once and a duration per role make every transition feel like one
system.

Baseline: [`cubic-bezier()`](https://developer.mozilla.org/en-US/docs/Web/CSS/easing-function#browser_compatibility),
widely available.

Use them in every transition and animation. The values come from the resolved config, never from
this file: `config.values.animation.easing` holds each curve as four control points, written as the
arguments of `cubic-bezier()`, and `config.values.animation.duration_ms` holds the longest duration
for each role. The project's own easing and duration tokens beat both.

```css
:root {
  --ease-out: cubic-bezier({{animation.easing.out}});
  --ease-in: cubic-bezier({{animation.easing.in}});
  --ease-in-out: cubic-bezier({{animation.easing.in_out}});
  --ease-drawer: cubic-bezier({{animation.easing.drawer}});
  --duration-medium: {{animation.duration_ms.medium}}ms;
}

.dropdown { transition: opacity var(--duration-medium) var(--ease-out); }
```

Rules:

- Never use `ease-in` on an entrance or on-screen motion. It starts slow and reads as lag. A
  permanent exit (dismissed or removed for good, not toggled closed by its own trigger, as the
  `motion` concern's "Easing" defines it: a modal closing, a toast dismissed) is the exception: it
  accelerates away on `--ease-in`, the configured accelerate curve, never the bare `ease-in`
  keyword, and stays short. An explicit request for an exit that accelerates away gets `--ease-in`
  too, with a warning that its slow start can read as lag.
- `out` is for anything entering or leaving and for on-screen motion that answers the user's own
  action, `in` for a permanent exit, `in_out` for on-screen motion the user did not cause and for a
  part that rotates in place, and `drawer` for a drawer or sheet on the way in and out.
- Keep each transition within its role: `press` for press feedback, `hover` for hover feedback and
  any other color or shadow change (selected, checked, active), `small` for tooltips and small
  popovers, `medium` for dropdowns, menus and any other UI transition, `large` for modals, dialogs
  and toasts, `drawer` for drawers and sheets, `page` for page-level and full-screen transitions.
  The keyboard focus indicator takes no transition: it appears at once.
  Small, frequent UI sits near the short end of its role, and an exit runs at most
  `animation.duration_ms.exit_factor` of its entrance.
- Name the properties in a transition. Never write `transition: all`.
- Declare the transition on the base rule, so the return animates too. A state selector may override
  the timing for its own direction, such as a slow hold on the pressed state over a fast release on
  the base rule. A transition declared only in `:hover`, `:active` or an open-state selector is gone
  when the state ends, and the element snaps back.
- Write a delay as `transition-delay`, under the project's own conventions and lint config. Beside a
  `transition` shorthand, put the `transition-delay` longhand after it, never before: the shorthand
  resets the delay.
- Prefer the separate `translate`, `rotate` and `scale` properties, which apply in one fixed order
  however they are written. Inside one `transform` list, put the translate before the scale, or the
  move is scaled too.
- Other techniques write `var(--ease-out, ease-out)`, so their snippets work before these tokens
  exist.
- Whether something should animate at all is a design question, not a CSS one; add no motion
  beyond what the task calls for. `/user-interface:write-animation` owns that question.

## Transition a custom property with `@property`: `transition-a-custom-property-with-property`

Why: a registered property interpolates, so one state change drives several values together and a
number fed in by a script eases in CSS.

Baseline: [`@property`](https://developer.mozilla.org/en-US/docs/Web/CSS/@property#browser_compatibility).

Use it when one state change should drive several values, or a script feeds a number such as
pointer position or progress into CSS.

```css
@property --progress {
  syntax: "<number>";
  inherits: true;
  initial-value: 0;
}

.card:focus-within { --progress: 1; }

@media (hover: hover) and (pointer: fine) {
  .card:hover { --progress: 1; }
}

.card .icon {
  display: inline-block;
  rotate: calc(var(--progress) * 90deg);
}

.card .bar {
  transform-origin: left;
  scale: calc(0.25 + var(--progress) * 0.75) 1;
}

.card .bar:dir(rtl) { transform-origin: right; }

.card .more { opacity: var(--progress); }

@media (prefers-reduced-motion: no-preference) {
  .card { transition: --progress {{animation.duration_ms.medium}}ms var(--ease-out, ease-out); }
}
```

Rules:

- `initial-value` is required for every syntax except `"*"`.
- `rotate`, `scale` and `translate` do nothing on an inline element. Give it `display: inline-block`
  or another box type first.
- A registration is global. Register each name once and keep names specific.
- A script only writes the variable, as in `el.style.setProperty("--x", "40%")`. Easing and
  duration stay in CSS.
- Other useful types: `<length-percentage>` for a gradient position, `<angle>` for a conic
  gradient.

## Shadow change that fades and does not repaint: `shadow-change-that-fades-and-does-not-repaint`

Why: fading the opacity of two pre-drawn shadows is composited, where animating `box-shadow`
repaints every frame.

Baseline: [`opacity`](https://developer.mozilla.org/en-US/docs/Web/CSS/opacity#browser_compatibility),
widely available.

Use it on cards that lift on hover, most of all in a grid of many cards or with a large blur.

```css
.card {
  position: relative;
  isolation: isolate;
}

.card::before,
.card::after {
  content: "";
  position: absolute;
  inset: 0;
  z-index: -1;
  border-radius: inherit;
  pointer-events: none;
}

.card::before { box-shadow: var(--shadow-rest); }

.card::after {
  box-shadow: var(--shadow-lifted);
  opacity: 0;
}

@media (hover: hover) and (pointer: fine) {
  .card:hover::before { opacity: 0; }
  .card:hover::after { opacity: 1; }
}

@media (prefers-reduced-motion: no-preference) {
  .card::before,
  .card::after { transition: opacity {{animation.duration_ms.hover}}ms var(--ease-out, ease-out); }
}
```

Rules:

- The card needs its own background. The pseudo-elements have none.
- It uses both pseudo-elements, so do not combine it on one element with another technique that
  draws on `::before` or `::after`, such as `hit-area-larger-than-the-visual` (`interaction.md`) or
  a link stretched over the card.
- For a single small element, transition `box-shadow` directly; the saving is small per card.

## Hover that keeps its hit area: `hover-that-keeps-its-hit-area`

Why: an element that moves on hover moves its own hit area, so at the edge the cursor falls off,
hover ends, the element returns and hover starts again: a flicker loop.

Baseline: [`transform`](https://developer.mozilla.org/en-US/docs/Web/CSS/transform#browser_compatibility),
widely available.

Use it on any card or button that lifts, slides or scales on hover.

```html
<a class="card" href="/projects/atlas"><div class="card-inner">…</div></a>
```

```css
.card { display: block; }

@media (hover: hover) and (pointer: fine) {
  .card:hover .card-inner { transform: translateY(-{{animation.travel_px.small}}px); } /* parent hover area never moves */
}

@media (prefers-reduced-motion: no-preference) {
  .card-inner { transition: transform {{animation.duration_ms.hover}}ms var(--ease-out, ease-out); }
}
```

Rules:

- Keep the hovered element still and animate a child, so the hit area never moves.
- The card is a link or a button: motion on hover promises a click. How far a hover may lift or
  scale is the `motion` concern's (`pointer-gating`).

## Cross-document view transitions: `cross-document-view-transitions`

Why: two lines crossfade between pages of a multi-page site, replacing a client-side router or a
page-transition script.

Baseline: [`@view-transition`](https://developer.mozilla.org/en-US/docs/Web/CSS/@view-transition#browser_compatibility).

```css
@view-transition { navigation: auto; }
```

Rules:

- Both pages must include the rule.
- View transitions, across pages or inside one, are for navigation and one-way changes, not a control
  the user can reverse: a running one is skipped, never retargeted (the `motion` concern,
  "Interruption and exit"). The one exception is `theme-switch-that-crossfades-the-page`.
- The default crossfade adds no movement and needs no reduced-motion guard. Put added slides inside
  `@media (prefers-reduced-motion: no-preference)`.
- Where unsupported, the browser navigates as normal; write no fallback.

## Theme switch that crossfades the page: `theme-switch-that-crossfades-the-page`

Why: the browser fades between two pictures of the whole page, so every color changes together
instead of each element at its own speed.

Baseline: [`startViewTransition()`](https://developer.mozilla.org/en-US/docs/Web/API/Document/startViewTransition#browser_compatibility).

Use it only when someone asks for an animated theme switch. The default is instant, and no color
ever transitions on its own (the `theming` concern's theme-switch rule).

```js
function switchTheme(theme) {
  const swap = () => setTheme(theme); /* the project's instant switch, transitions suppressed */
  if (document.startViewTransition) document.startViewTransition(swap);
  else swap();
}
```

```css
::view-transition-old(root),
::view-transition-new(root) { animation-duration: {{animation.duration_ms.page}}ms; }
```

Rules:

- Keep per-color transitions suppressed inside the swap. The new page is live while it fades in, so a
  color transition still running shows through it.
- Keep the callback synchronous. The page is frozen until it returns, and a press in that time
  reaches the document, not the control under the pointer.
- Reduced motion keeps this plain crossfade, because nothing moves. A shaped reveal, such as a circle
  growing from the toggle, goes inside `@media (prefers-reduced-motion: no-preference)`.
- A second press mid-fade skips to the finished theme and starts again from there.
- Without support the switch is instant; write no other fallback.

## Layout change that animates: `layout-change-that-animates`

Why: a new order, column or `justify-content` value has no in-between, so the element jumps; both
forms below move it from its old box to its new one with a transform.

Baseline: [`startViewTransition()`](https://developer.mozilla.org/en-US/docs/Web/API/Document/startViewTransition#browser_compatibility),
[`animate()`](https://developer.mozilla.org/en-US/docs/Web/API/Element/animate#browser_compatibility).

Use it for a reordered list, a card that changes column, or a row that becomes a column.

For a one-off change, a same-document view transition:

```js
function moveOnce(change) {
  const reduce = matchMedia("(prefers-reduced-motion: reduce)").matches;
  if (reduce || !document.startViewTransition) change();
  else document.startViewTransition(change);
}
```

```css
.card { view-transition-name: var(--card-name); } /* a name no other rendered element has */

::view-transition-group(*) {
  animation-duration: {{animation.duration_ms.medium}}ms;
  animation-timing-function: var(--ease-out, ease-out);
}
```

For a change the user can trigger again mid-flight, or where view transitions are unsupported, FLIP:
measure, change, measure, then animate the difference away.

```js
function flip(element, change) {
  const first = element.getBoundingClientRect(); /* where it is drawn now, even mid-flight */
  for (const running of element.getAnimations()) {
    if (running.id === "flip") running.cancel();
  }
  change();
  if (matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const last = element.getBoundingClientRect();
  element.animate(
    { transform: [`translate(${first.x - last.x}px, ${first.y - last.y}px)`, "none"] },
    {
      id: "flip",
      duration: {{animation.duration_ms.medium}},
      easing: "cubic-bezier({{animation.easing.out}})",
    },
  );
}
```

Rules:

- Two rendered elements with the same `view-transition-name` skip the whole transition. Build the
  name from the item's own id.
- Read the first box before cancelling the running animation, or a reversal starts from the wrong
  place.
- `justify-content` and `flex-direction` switch in one step, and each item then travels in a straight
  line, so a row that becomes a column passes through a diagonal.
- `flip` only moves the element. For a box that also changes size, a scale stretches its corners,
  shadow and text: pick a fix from "Properties" in
  [`catalog.md`](../../../reference/animation/catalog.md).
- Under reduced motion the change is instant, as both functions do.

## Indicator that slides to the active item: `indicator-that-slides-to-the-active-item`

Why: anchor positioning places the bar under the active item, replacing a script that measures it
and writes a `transform` and a width.

Baseline: [`anchor-name`](https://developer.mozilla.org/en-US/docs/Web/CSS/anchor-name#browser_compatibility),
[`anchor-scope`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/anchor-scope#browser_compatibility).

Use it for the underline on a tab row or the bar beside a side nav.

```html
<nav class="tabs">
  <ul>
    <li><a href="/overview" aria-current="page">Overview</a></li>
    <li><a href="/pricing">Pricing and billing</a></li>
    <li><a href="/docs">Docs</a></li>
  </ul>
</nav>
```

```css
.tabs { anchor-scope: --active; }

.tabs ul {
  position: relative;
  display: flex;
}

.tabs [aria-current="page"] { anchor-name: --active; }

.tabs ul::after {
  content: "";
  position: absolute;
  position-anchor: --active;
  inset-block-end: 0;
  inset-inline-start: anchor(start);
  inline-size: anchor-size(inline);
  block-size: {{css.border_px.strong}}px;
  background: currentColor;
}

@media (prefers-reduced-motion: no-preference) {
  .tabs ul::after {
    transition:
      inset-inline-start {{animation.duration_ms.medium}}ms var(--ease-out, ease-out),
      inline-size {{animation.duration_ms.medium}}ms var(--ease-out, ease-out);
  }
}
```

Rules:

- Keep `anchor-scope` on the component root. Without it an anchor name is global, and two navs on
  one page both follow the last active item.
- The list needs `position: relative`, so the bar is positioned against the box holding the items.
- For a vertical list swap the axes: `inset-block-start: anchor(start)` and
  `block-size: anchor-size(block)`, and transition those two.
- Animating an offset and a size is allowed here only because the bar is out of flow and no child
  re-flows ("Properties" in [`catalog.md`](../../../reference/animation/catalog.md)).
- Give the active item a second cue such as color. A heavier weight works only where the item's
  width does not change with it (the `layout-stability` concern, "Interaction never changes an
  element's size", names the two cases).
- Without anchor positioning the `anchor()` declarations drop and the bar has no width. Whether an
  engine slides the bar or only places it is read from the compat entries this section links.

## Stagger delay from child position: `stagger-delay-from-child-position`

Why: CSS counts the children, so the markup or a script no longer numbers them.

Baseline: [`sibling-index()`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/sibling-index#browser_compatibility).

Use it for a group entrance. When to stagger, and what the interval and the cap are for, is the
`motion` concern's "Stagger".

```html
<ul class="list">
  <li style="--n: 0">…</li>
  <li style="--n: 1">…</li>
</ul>
```

```css
@keyframes item-in {
  from { opacity: 0; translate: 0 {{animation.travel_px.small}}px; }
}

@media (prefers-reduced-motion: no-preference) {
  .list > * {
    animation: item-in {{animation.duration_ms.medium}}ms var(--ease-out, ease-out) backwards;
    animation-delay: min(var(--n, 0) * {{animation.stagger_ms.interval}}ms, {{animation.stagger_ms.max_total}}ms);
  }

  @supports (animation-delay: calc(1ms * sibling-index())) {
    .list > * {
      animation-delay: min((sibling-index() - 1) * {{animation.stagger_ms.interval}}ms, {{animation.stagger_ms.max_total}}ms);
    }
  }
}
```

Rules:

- `sibling-index()` counts from 1. Subtract 1, or the first item waits too.
- The inline `--n` is the fallback. When every browser in the target has `sibling-index()`, drop
  `--n` and the `@supports` wrapper.
- Write `animation-delay` after `animation`. The shorthand resets it.
- `backwards` holds the first frame during the delay. The resting state stays in the base styles, so
  nothing is held once the entrance ends.

## Text that rises out of its line: `text-that-rises-out-of-its-line`

Why: each word starts below its own line and the line clips it, so the text seems to come up out of
the baseline.

Baseline: [`overflow: clip`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/overflow#browser_compatibility).

Use it for a hero headline the visitor meets once. Where to split the text, its accessible name, the
hidden pieces and the spacing check are the `motion` concern's `text-reveal` behavior.

```html
<h1 aria-label="Ship it faster">
  <span class="line" aria-hidden="true">
    <span style="--n: 0">Ship</span> <span style="--n: 1">it</span> <span style="--n: 2">faster</span>
  </span>
</h1>
```

```css
.line { display: block; overflow: clip; }
.line > span { display: inline-block; }

@keyframes rise-out-of-line {
  from { translate: 0 100%; }
}

@media (prefers-reduced-motion: no-preference) {
  .line > span {
    animation: rise-out-of-line {{animation.duration_ms.page}}ms cubic-bezier({{animation.easing_library.out.expo}}) backwards;
    animation-delay: calc(var(--n, 0) * {{animation.stagger_ms.word}}ms);
  }
}
```

Rules:

- `translate` does nothing on an inline element, so each piece is `inline-block`.
- Keep the real spaces between the pieces in the markup.
- With tight leading the clip cuts descenders. Pad the bottom of the line, and add the same amount to
  the distance each piece travels.
- Use one `.line` per line of text. When a headline wraps inside one, the first row's words rise
  through the second row.

## Spring curve from `linear()` stops: `spring-curve-from-linear-stops`

Why: `linear()` with many stops copies the shape of a spring, overshoot included, into one easing
value with no library.

Baseline: [`linear()`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/easing-function/linear#browser_compatibility).

Use it when someone asks for a spring feel on motion that plays through. Otherwise
`animation.easing.spring_stand_in` is the default, and when only a real spring will do is the `motion`
concern's "Springs".

```css
:root {
  /* Sampled from a spring with bounce 0.2 and duration 0.5s; the time is how long it takes to settle */
  --spring: linear(
    0, 0.071, 0.227, 0.405, 0.572, 0.712, 0.819, 0.897, 0.95, 0.983, 1.002,
    1.012, 1.015, 1.015, 1.013, 1.01, 1.007, 1.005, 1.003, 1.002, 1
  );
  --spring-duration: 674ms;
}

@media (prefers-reduced-motion: no-preference) {
  .badge { transition: scale var(--spring-duration) var(--spring); }
}
```

Rules:

- Compute the stops from the project's own spring numbers with a script or a generator; never type
  them by eye. The example's numbers are one sample.
- The stops and the duration belong together. Change one and generate both again.
- Add a `cubic-bezier()` fallback only when the resolved browser target predates `linear()`, read
  from its compat entry above: `cubic-bezier({{animation.easing.spring_stand_in}})` in the base rule
  and the `linear()` value inside `@supports`.

## Card that flips: `card-that-flips`

Why: the card turns over in depth to show a second face, so both faces read as one object.

Baseline: [`transform-style`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/transform-style#browser_compatibility),
[`backface-visibility`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/backface-visibility#browser_compatibility).

Use it as decoration at the rare tier of the `motion` concern's "Should it animate", never on a
control someone works with all day. Under reduced motion the faces fade instead of turning.

```html
<div class="flip">
  <div class="flip-card">
    <div class="face face-front">…</div>
    <div class="face face-back" inert>…</div>
  </div>
</div>
```

```css
.flip-card { display: grid; }

.face {
  grid-area: 1 / 1;
  transition: opacity {{animation.duration_ms.medium}}ms var(--ease-out, ease-out);
}

.face-back,
.is-flipped .face-front { opacity: 0; }

.is-flipped .face-back { opacity: 1; }

@media (prefers-reduced-motion: no-preference) {
  .flip { perspective: 500px; } /* an example for a card-sized element */

  .flip-card {
    transform-style: preserve-3d;
    transition: rotate {{animation.duration_ms.large}}ms var(--ease-in-out, ease-in-out);
  }

  .flip-card.is-flipped { rotate: y 180deg; }

  .flip .flip-card .face {
    opacity: 1;
    backface-visibility: hidden;
    transition: none;
  }

  .face-back { rotate: y 180deg; }
}
```

Rules:

- A tilt needs only `perspective` on the parent. `preserve-3d` and hidden back faces are for a card
  with two sides.
- Opacity below 1, `clip-path`, `filter` or a hidden `overflow` on `.flip-card` flattens it, and the
  back never shows. Put them on a face or on `.flip`.
- Move `inert` to the hidden face on every flip. A face turned away still takes focus.
- A smaller `perspective` distance gives a stronger effect, and the distance should scale with the
  element's size.
- Only for an object that should read as solid, such as a coin: push the faces apart with
  `translateZ()` of plus and minus half the thickness, and add an edge strip turned 90 degrees on Y,
  as wide as the gap, inside the same `preserve-3d` parent. Two flat faces alone paint nothing when
  seen edge-on.

## Rotate or scale an SVG part about its own center: `rotate-or-scale-an-svg-part-about-its-own-center`

Why: a part inside an SVG turns around the top-left corner of the `viewBox` until told otherwise, so
a gear swings across the drawing instead of spinning in place.

Baseline: [`transform-box`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/transform-box#browser_compatibility).

Use it for any rotate or scale on a shape or group inside an inline `svg`. How to author the drawing
itself is [`svg.md`](../../../reference/animation/svg.md).

```css
/* Its own box: each part turns in place */
.gear {
  transform-box: fill-box;
  transform-origin: center;
}

/* One shared pivot, in viewBox units */
.hand {
  transform-box: view-box;
  transform-origin: 12px 12px;
}

.is-open .gear { rotate: 90deg; }

@media (prefers-reduced-motion: no-preference) {
  .gear { transition: rotate {{animation.duration_ms.medium}}ms var(--ease-in-out, ease-in-out); }
}
```

Rules:

- The default is `view-box` with an origin of `0 0`. `fill-box` is the part's own geometry, without
  its stroke.
- Under `fill-box`, set each axis from where the pivot sits on that axis of the part's box: `0%` for
  the left or top end, `100%` for the right or bottom end, `50%` across the part's thickness. A line
  with no thickness ignores its thin axis, so a horizontal and a vertical clock hand that pivot at
  their start can share `0% 100%`; a diagonal line or a thick part needs both set for its own shape.
  Parts share one rule only when their percentages agree on every axis where they have extent.
- A transform on a parent group gives all its children one shared origin. A part that must scale from
  its own center animates on its own.
- Check the computed `transform-origin` and `transform-box` in the browser: an animation library may
  replace them.
- An inline `svg` clips content that scales or overshoots past its box. Set `overflow: visible` on
  the `svg` or pad the `viewBox`; an HTML ancestor that clips still clips.
- A filter region is a hard clip. When a group's filter has a fixed region
  (`filterUnits="userSpaceOnUse"`), a child that moves inside it is cut off at that region: widen the
  region to cover the child's whole travel, or, when the whole group moves, transform the filtered
  element or a wrapper above it.
- Two animations on one transform property replace each other. To layer independent moves, use nested
  groups, the separate `translate`, `rotate` and `scale` properties (`motion-tokens`), or additive
  composition (`animation-composition`).

## Line that draws itself: `line-that-draws-itself`

Why: one dash as long as the path slides into view, so a stroke looks drawn by hand with no script
measuring it.

Baseline: [`stroke-dashoffset`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/stroke-dashoffset#browser_compatibility).

Use it on any stroked shape: `circle`, `ellipse`, `line`, `path`, `polygon`, `polyline` or `rect`.

```html
<svg class="sketch" viewBox="0 0 48 24">
  <path pathLength="100" d="M4 12h24" />
  <path class="second" pathLength="100" d="M22 6l6 6-6 6" />
</svg>
```

```css
.sketch path { fill: none; stroke: currentColor; }

@keyframes draw {
  from { stroke-dasharray: 100 110; stroke-dashoffset: 101; }
  to { stroke-dasharray: 100 110; stroke-dashoffset: 0; }
}

@media (prefers-reduced-motion: no-preference) {
  .sketch path { animation: draw {{animation.duration_ms.page}}ms var(--ease-in-out, ease-in-out) backwards; }
  .sketch .second { animation-delay: calc({{animation.duration_ms.page}}ms * 0.8); } /* before the first stroke ends */
}
```

Rules:

- One [`pathLength`](https://developer.mozilla.org/en-US/docs/Web/SVG/Reference/Attribute/pathLength)
  on every shape lets shapes of different real lengths share one rule: the dash, gap and offset are
  all read against it.
- To hide a line, the dash is the path length and the offset goes past it, strictly past with round
  or square caps: at an offset equal to the length a zero-length dash is left at the start, and the
  caps paint it as a dot. Make the gap at least the offset; with a shorter gap the next dash enters
  at the far end.
- The visible share is the length minus the offset, so an offset of 50 shows half. The sign of the
  offset sets the direction: a negative one draws from the far end.
- Keep the finished drawing as the base style and animate from the hidden offset inside the opt-in
  query, so reduced motion shows the finished drawing. A stroke that starts after a delay holds its
  hidden start with `backwards`.
