# Scroll and viewport

The project's design system, tokens and conventions override everything in this file. Fill each
`{{key}}` placeholder as [`values.md`](../../../reference/values.md) says. Other numbers in the
examples illustrate the technique.

Each `Baseline:` line links the live compat entry; never copy version numbers from it.

## Contents

- [Carousel on native scroll: `carousel-on-native-scroll`](#carousel-on-native-scroll-carousel-on-native-scroll)
- [Scroll area between a fixed header and footer: `scroll-area-between-a-fixed-header-and-footer`](#scroll-area-between-a-fixed-header-and-footer-scroll-area-between-a-fixed-header-and-footer)
- [Styles that apply only when a scroller overflows: `styles-that-apply-only-when-a-scroller-overflows`](#styles-that-apply-only-when-a-scroller-overflows-styles-that-apply-only-when-a-scroller-overflows)
- [Progress line that follows scroll: `progress-line-that-follows-scroll`](#progress-line-that-follows-scroll-progress-line-that-follows-scroll)
- [Anchor targets that clear a sticky header: `anchor-targets-that-clear-a-sticky-header`](#anchor-targets-that-clear-a-sticky-header-anchor-targets-that-clear-a-sticky-header)
- [No rubber-band bounce on desktop: `no-rubber-band-bounce-on-desktop`](#no-rubber-band-bounce-on-desktop-no-rubber-band-bounce-on-desktop)
- [Content clear of the notch: `content-clear-of-the-notch`](#content-clear-of-the-notch-content-clear-of-the-notch)
- [Full height that browser chrome cannot cover: `full-height-that-browser-chrome-cannot-cover`](#full-height-that-browser-chrome-cannot-cover-full-height-that-browser-chrome-cannot-cover)
- [Bottom bar that follows the keyboard: `bottom-bar-that-follows-the-keyboard`](#bottom-bar-that-follows-the-keyboard-bottom-bar-that-follows-the-keyboard)
- [Gesture surface that claims only its axis: `gesture-surface-that-claims-only-its-axis`](#gesture-surface-that-claims-only-its-axis-gesture-surface-that-claims-only-its-axis)
- [Nothing wider than the viewport: `nothing-wider-than-the-viewport`](#nothing-wider-than-the-viewport-nothing-wider-than-the-viewport)
- [Scrollbars styled only inside small scrollers: `scrollbars-styled-only-inside-small-scrollers`](#scrollbars-styled-only-inside-small-scrollers-scrollbars-styled-only-inside-small-scrollers)
- [Menu items that fade at the container edge: `menu-items-that-fade-at-the-container-edge`](#menu-items-that-fade-at-the-container-edge-menu-items-that-fade-at-the-container-edge)

## Carousel on native scroll: `carousel-on-native-scroll`

Why: the carousel is a real scroll container, so swipe, trackpad, keyboard and momentum work before
any script loads.

Baseline: [`scroll-snap-type`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/scroll-snap-type#browser_compatibility),
[`::scroll-button()`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/::scroll-button#browser_compatibility),
[`scrollend`](https://developer.mozilla.org/en-US/docs/Web/API/Element/scrollend_event#browser_compatibility).

Use it for any horizontal row of cards.

```css
.carousel {
  display: flex;
  gap: var(--space-s, {{spacing.s}});
  overflow-x: auto;
  scroll-snap-type: x mandatory;
  scroll-padding-inline: var(--gutter, {{spacing.m}});
  padding-inline: var(--gutter, {{spacing.m}});
  overscroll-behavior-x: contain;
  scrollbar-width: none;
}

.carousel > * {
  flex: none;
  scroll-snap-align: start;
}

@media (prefers-reduced-motion: no-preference) {
  .carousel { scroll-behavior: smooth; }
}
```

Arrow buttons are the one part that needs a script. `scrollBy()` can only scroll the carousel,
never the page.

```html
<button data-carousel-dir="-1" aria-label="Previous">←</button>
<button data-carousel-dir="1" aria-label="Next">→</button>
```

```js
const carousel = document.querySelector(".carousel");
const [prev, next] = document.querySelectorAll("[data-carousel-dir]");
const rtl = getComputedStyle(carousel).direction === "rtl";
const slides = [...carousel.children];

// How far a slide sits from its snapped position, measured now.
const offset = (slide) => {
  const box = carousel.getBoundingClientRect();
  const item = slide.getBoundingClientRect();
  const pad = parseFloat(getComputedStyle(carousel).scrollPaddingInlineStart) || 0;
  return rtl ? item.right - box.right + pad : item.left - box.left - pad;
};

const nearest = () => slides.reduce(
  (best, slide, i) => (Math.abs(offset(slide)) < Math.abs(offset(slides[best])) ? i : best), 0);

let index = nearest();

const step = (dir) => {
  index = Math.min(Math.max(index + dir, 0), slides.length - 1);
  carousel.scrollBy({ left: offset(slides[index]) });
};

const settled = () => { index = nearest(); };

const sync = () => {
  const max = carousel.scrollWidth - carousel.clientWidth;
  const scrolled = Math.abs(carousel.scrollLeft);
  prev.disabled = scrolled <= 1;
  next.disabled = scrolled >= max - 1;
};

if ("onscrollend" in window) {
  carousel.addEventListener("scrollend", settled);
} else {
  let timer;
  carousel.addEventListener("scroll", () => {
    clearTimeout(timer);
    timer = setTimeout(settled, 150);
  }, { passive: true });
}

prev.addEventListener("click", () => step(-1));
next.addEventListener("click", () => step(1));
carousel.addEventListener("scroll", sync, { passive: true });
sync();
```

Rules:

- Never move slides with `transform`, and never handle wheel or touch events yourself.
- Match `scroll-padding-inline` to `padding-inline` so a snapped card lines up with page content.
- Each press steps the pending `index`, never the live scroll offset: a new scroll aborts the one
  still running, so stepping from the offset loses presses. The index is read again from the page
  once scrolling settles, which also covers a swipe.
- Check by hand: press next three times quickly; the carousel moves three slides.
- CSS-drawn arrows and dots (`::scroll-button()`, `::scroll-marker`) can replace the script only
  where the target supports them; check their compat entries first.

## Scroll area between a fixed header and footer: `scroll-area-between-a-fixed-header-and-footer`

Why: the panel grows with its content up to a limit, then only the middle scrolls while header and
footer stay put.

Baseline: [`scrollbar-gutter`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/scrollbar-gutter#browser_compatibility),
[`overscroll-behavior`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/overscroll-behavior#browser_compatibility),
[`dvh`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/length#browser_compatibility).

Use it for the body of a modal, a chat list, a drawer or a sidebar.

```css
.panel {
  display: flex;
  flex-direction: column;
  max-block-size: {{layout.panel_max_height}};
}

.panel-body {
  flex: 1;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-gutter: stable;
}

.panel-wrap {
  flex: 1;
  min-block-size: 0;
  display: flex;
  flex-direction: column;
}
```

Rules:

- The panel needs a limit, `max-block-size` or a height. With no limit nothing overflows.
- `.panel-wrap` is only for an element between the panel and the body. Leave it out when the body
  is a direct child.
- A header or footer with a set height shrinks when the body overflows. Give it `flex: none`, or
  size it with padding.
- Keep `min-height: 0` out of the reset. On every element it lets each item of a fixed-height
  column shrink under its own text.
- The gutter takes the scrollbar's width on a short list as well. That is the price of no shift.

## Styles that apply only when a scroller overflows: `styles-that-apply-only-when-a-scroller-overflows`

Why: a scroll timeline only runs when there is something to scroll, so the edges fade only then,
replacing a `ResizeObserver` comparing `scrollWidth` with `clientWidth`.

Baseline: [`animation-timeline`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/animation-timeline#browser_compatibility),
[`mask-composite`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/mask-composite#browser_compatibility).

Use it on a row of items that may or may not fit, such as tabs, chips or a toolbar. A fade is allowed
only on these five terms:

- Never fade a scroller statically. The fade exists only while there is more to scroll.
- Clear each edge where no content remains: the start edge is sharp at the start, the end edge at
  the end.
- Never make the fade the only scroll cue. Keep a scrollbar, a partly visible next item or an
  arrow beside it. With the scrollbar hidden, that cue keeps 3:1 contrast against the colors next
  to it.
- Keep focus rings out of the fade. Mask only the two bands, never the whole box with one gradient,
  which cuts off the scroller's own focus outline. When the scroller snaps or holds focusable items,
  set `scroll-padding` to the fade length, so an item scrolled into view stops clear of the band.
- Use an edge shadow instead of a fade when the content has to stay legible up to the edge (a list
  to read, long text, a table, a form), or when fixed chrome bounds the scroller (a dialog's header
  and footer, a sticky table header). A fade there cuts off what the user is scrolling to read. A
  fade suits a row of items, a background that is not one solid color, and a scroller with no
  visible boundary. When neither side applies, a vertical scroller takes the shadow and a row takes
  the fade.

How to build the shadow, and the choice in more detail:

- **Pointer**: Chrome for Developers, "Scrollability affordance hints", "Choosing between a shadow
  and a fade",
  <https://developer.chrome.com/docs/modern-web-guidance/guides/ui-atoms/scrollability-affordance-hints>.
- **Pointer**: WCAG 2.2, Understanding Success Criterion 1.4.11 Non-text Contrast,
  <https://www.w3.org/WAI/WCAG22/Understanding/non-text-contrast.html>.

Register the two lengths and give the keyframes different ends, so only the side that still has
content fades:

```css
@property --fade-start {
  syntax: "<length>";
  inherits: false;
  initial-value: 0px;
}

@property --fade-end {
  syntax: "<length>";
  inherits: false;
  initial-value: 0px;
}

@keyframes edges {
  from { --fade-start: 0px; --fade-end: {{css.edge_fade.length}}; }
  {{css.edge_fade.stops_percent[0]}}%, {{css.edge_fade.stops_percent[1]}}% { --fade-start: {{css.edge_fade.length}}; --fade-end: {{css.edge_fade.length}}; }
  to { --fade-start: {{css.edge_fade.length}}; --fade-end: 0px; }
}

.scroller-edges {
  overflow-x: auto;
  scroll-padding-inline: {{css.edge_fade.length}};
  animation: edges linear;
  animation-timeline: scroll(self inline);
  mask:
    linear-gradient(oklch(0 0 none), oklch(0 0 none)) no-clip subtract,
    linear-gradient(to right, oklch(0 0 none), transparent) left / var(--fade-start) 100% no-repeat no-clip,
    linear-gradient(to left, oklch(0 0 none), transparent) right / var(--fade-end) 100% no-repeat no-clip;
}

.scroller-edges:dir(rtl) { mask-size: auto, var(--fade-end) 100%, var(--fade-start) 100%; }
```

Rules:

- Write `animation-timeline` after `animation`. The shorthand resets the timeline.
- Declare the default outside the keyframes, as the `initial-value` of each `@property` does here.
- Any value can go in the keyframes, keywords included, such as flipping a row to `row-reverse`
  when it overflows.
- Write no fallback. Without scroll timelines the row scrolls without the fade.
- The first mask layer keeps everything, and the other two take one band away from it. `no-clip` is
  what lets the scroller's own outline show past its border box.
- Mask positions and gradient directions have no logical keyword, so the bands stay physical, and the
  `:dir(rtl)` rule swaps their lengths.

## Progress line that follows scroll: `progress-line-that-follows-scroll`

Why: the browser ties the line to the scroll position itself, with no scroll listener and no
component state.

Baseline: [`animation-timeline`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/animation-timeline#browser_compatibility),
[`animation-range`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/animation-range#browser_compatibility).

Use it for a line that fills beside an article as it is read, or for a bar that shows how far down
the page the reader is.

```html
<div class="reading-progress" aria-hidden="true"></div>

<div class="article">
  <div class="article-line" aria-hidden="true"></div>
  <div>…</div>
</div>
```

```css
.article { display: flex; }

/* Decoration: finished by default */
.article-line {
  inline-size: {{css.border_px.strong}}px;
  background: currentColor;
  transform-origin: top;
}

/* Information: hidden by default */
.reading-progress {
  display: none;
  position: fixed;
  inset-block-start: 0;
  inset-inline: 0;
  block-size: {{css.border_px.strong}}px;
  background: currentColor;
  transform-origin: left;
}

.reading-progress:dir(rtl) { transform-origin: right; }

@keyframes fill-down {
  from { scale: 1 0; }
}

@keyframes fill-across {
  from { scale: 0 1; }
}

@supports (animation-timeline: view()) {
  @media (prefers-reduced-motion: no-preference) {
    .article-line {
      animation: fill-down linear both;
      animation-timeline: view();
      animation-range: entry-crossing;
    }

    .reading-progress {
      display: block;
      animation: fill-across linear both;
      animation-timeline: scroll(root);
    }
  }
}
```

Rules:

- `linear` keeps the line level with the scroll position. Any other curve makes it run ahead or
  trail.
- `entry-crossing` runs from the moment the line's start edge meets the bottom of the viewport until
  its end edge does, so the fill keeps pace with the content entering the screen.
- `both` holds the empty line before the range and the finished one after it.
- The two fallbacks differ on purpose. A decorative line without support is drawn in full. A progress
  indicator carries information, so it is never shown finished: it stays hidden, or a scroll listener
  writes one transform per frame, never component state (the `web-performance` concern, "Nothing
  re-renders per frame").

## Anchor targets that clear a sticky header: `anchor-targets-that-clear-a-sticky-header`

Why: scroll padding stops an in-page link target from landing under a fixed or sticky header.

Baseline: [`scroll-padding-block-start`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/scroll-padding-block-start#browser_compatibility),
[`scroll-margin-block-start`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/scroll-margin-block-start#browser_compatibility).

Use it on any page with in-page links and a fixed or sticky header.

```css
html { scroll-padding-block-start: var(--header-height, 4rem); }

@media (prefers-reduced-motion: no-preference) {
  html { scroll-behavior: smooth; }
}
```

The same offset can sit on the targets instead, where one page's header differs from the rest:

```css
[id] { scroll-margin-block-start: var(--header-height, 4rem); } /* the sticky header's height */
```

Rules:

- Keep the offset outside the motion query, so people who ask for reduced motion still get it.
- Tie the value to the header's height: share one custom property between the two. Read the height
  from the code, never guess it.

## No rubber-band bounce on desktop: `no-rubber-band-bounce-on-desktop`

Why: on a desktop trackpad the page overscroll stretches the whole page past its edge and drags
fixed UI along; turning it off keeps app-like pages still.

Baseline: [`overscroll-behavior`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/overscroll-behavior#browser_compatibility),
[`any-pointer`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/At-rules/@media/any-pointer#browser_compatibility).

Use it on app-like pages with fixed UI, such as a sidebar or a sticky header.

```css
html { overscroll-behavior-y: none; }

@media (any-pointer: coarse) {
  html { overscroll-behavior-y: auto; }
}
```

Rules:

- Set it on `html`. The viewport takes its overscroll behavior from the root element.
- Use the `-y` longhand. `overscroll-behavior-x: none` also turns off swipe to go back.
- Give inner scroll containers, such as a sheet, a chat list or a sidebar,
  `overscroll-behavior: contain`. They keep their own bounce and stop the page behind them moving.
  Never use a `touchmove` listener with `preventDefault()` for this. The one place such a listener
  belongs is a sheet being dragged: `gesture-surface-that-claims-only-its-axis`.
- The coarse-pointer reset is for a scrolling document, where pull-to-refresh is welcome on a
  phone. An app shell with its own scroll areas, a drawer the user drags down or a canvas keeps
  `none` at every pointer type, and leaves out the `@media (any-pointer: coarse)` block.

```css
/* App shell: no page bounce or pull-to-refresh on any device */
html, body { overscroll-behavior-y: none; }

.sheet-content {
  overflow-y: auto;
  overscroll-behavior: contain;
}
```

## Content clear of the notch: `content-clear-of-the-notch`

Why: safe-area insets keep fixed bars and sheets out from under a phone's notch and home
indicator.

Baseline: [`env()`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/env#browser_compatibility).

Use it on fixed headers, bottom bars, toasts and sheets in anything that should feel like an app on
a phone. Add `viewport-fit=cover` to the viewport meta tag, then pad those elements by the
insets.

```css
.app-header { padding-block-start: env(safe-area-inset-top, 0px); }

.bottom-bar { padding-block-end: env(safe-area-inset-bottom, 0px); }

.sheet { padding-block-end: calc({{spacing.s}} + env(safe-area-inset-bottom, 0px)); }

/* Landscape puts the notch on the side */
.sidebar { padding-inline-start: env(safe-area-inset-left, 0px); }
.sidebar:dir(rtl) { padding-inline-start: env(safe-area-inset-right, 0px); }

.form-scroll { padding-block-end: calc(var(--cta-height) + env(safe-area-inset-bottom, 0px)); }
```

Rules:

- Without `viewport-fit=cover` every inset is `0px` and the padding does nothing.
- Give `env()` a fallback of `0px` wherever it sits inside `calc()`.
- Normal page content needs none of this. The header's padding covers it.
- `.form-scroll` is the scroll container under a fixed bottom CTA: padding it by the CTA's height
  plus the inset lets the last field scroll clear of the CTA.
- The insets are physical: `safe-area-inset-left` stays on the left in right-to-left text, so the
  `:dir(rtl)` rule takes the right inset for the sidebar's start side.

## Full height that browser chrome cannot cover: `full-height-that-browser-chrome-cannot-cover`

Why: `100vh` is the tallest the viewport gets, so on a phone with the URL bar showing it overflows
and a bottom-pinned control sits under the bar.

Baseline: [`dvh`, `svh`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Values/length#browser_compatibility).

Use it on app shells, drawers, heroes and first screens.

```css
/* App shell, drawers, anything that should track the visible area as chrome shows/hides */
.app { height: 100dvh; }

/* Heroes and first screens: the smallest the viewport gets, so nothing is ever cut off */
.hero { min-height: 100svh; }
```

Rules:

- In Tailwind: `h-dvh`, `min-h-svh`; `h-screen` and `min-h-screen` are `100vh` and carry the bug.
  The class names are search tokens: confirm what each compiles to in the pointer below.
- Keep a `100vh` fallback line above only if the project's support matrix demands it.
- `dvh` on a marketing hero shifts the layout as the URL bar collapses mid-scroll; heroes take
  `svh`.

- **Pointer**: Tailwind CSS, `height` and `min-height`, "Quick reference",
  <https://tailwindcss.com/docs/height#quick-reference> and
  <https://tailwindcss.com/docs/min-height#quick-reference>
- **As of**: 2026-10-29
- **Recheck trigger**: Tailwind renames these classes or changes the unit one compiles to.

## Bottom bar that follows the keyboard: `bottom-bar-that-follows-the-keyboard`

Why: where the browser ignores `interactive-widget`, the keyboard covers whatever is pinned to the
bottom.

Baseline: [`interactive-widget`](https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Elements/meta/name/viewport#browser_compatibility),
[`VisualViewport`](https://developer.mozilla.org/en-US/docs/Web/API/VisualViewport#browser_compatibility).

Use it on a fixed composer, form footer or bottom sheet with an input, while the browser target
includes a browser that ignores the tag.

```css
.composer {
  position: fixed;
  inset-inline: 0;
  inset-block-end: var(--keyboard-inset, 0px);
}
```

```js
function followKeyboard(element) {
  const viewport = window.visualViewport;
  if (!viewport) return () => {};
  const update = () => {
    if (viewport.scale > 1) return; // pinch zoom shrinks the visual viewport too
    const covered = Math.max(0, window.innerHeight - viewport.height - viewport.offsetTop);
    element.style.setProperty("--keyboard-inset", `${covered}px`);
  };
  viewport.addEventListener("resize", update);
  viewport.addEventListener("scroll", update);
  update();
  return () => {
    viewport.removeEventListener("resize", update);
    viewport.removeEventListener("scroll", update);
  };
}
```

Rules:

- Keep the meta tag. Where it works the difference is zero and the script moves nothing.
- Skip the update while the page is pinch-zoomed, or zoom reads as a keyboard.
- Call the returned function when the sheet or composer closes.
- Put no transition on the offset: it would trail the keyboard.
- Cap a sheet's height at `calc(100dvh - var(--keyboard-inset, 0px))`, so its top stays on screen.
- Check it on a phone (the `touch` concern, "7. Verify on hardware").

## Gesture surface that claims only its axis: `gesture-surface-that-claims-only-its-axis`

Why: `touch-action` tells the browser which pans it keeps, so a swipe on a carousel or a drag on a
sheet no longer also scrolls the page.

Baseline: [`touch-action`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/touch-action#browser_compatibility).

Use it on any element with a hand-built gesture: a carousel driven by script, a drag-to-dismiss
sheet, a slider, a canvas.

```css
.carousel {
  touch-action: pan-y; /* the carousel handles horizontal; the browser keeps vertical */
}
.drag-surface {
  touch-action: none;  /* a custom gesture (a slider, a canvas, a sheet with nothing inside it that scrolls) owns every axis */
}
.vertical-sheet-handle {
  touch-action: pan-x; /* the sheet handles vertical drags; horizontal stays with the browser */
}
```

A bottom sheet whose content scrolls switches at the scroll edge:

```css
.sheet-content {
  overflow-y: auto;
  touch-action: pan-x pan-y; /* scrolled away from the top: the browser scrolls */
}
.sheet-content[data-at-top] {
  touch-action: pan-x pan-down; /* at the top: the sheet takes the downward pull, the browser still scrolls the content */
}
```

Rules:

- The value names what the browser may still do, not what the element handles.
- `none` only on an element that handles every direction itself, or the user cannot scroll past
  it.
- An element that needs both axes (a map, a canvas) takes `none` only once a tap activates it,
  unless `touch.both_axes_activation` is `always-active`: the touch concern's rule "Elements that
  need both axes tap to activate".
- A bottom sheet whose content scrolls never takes `none` on the scroller or on anything inside it.
  At the scroll edge it claims only the dismiss direction, as above. Set the attribute when the
  scroll position reaches or leaves the edge: a change made during a gesture has no effect on that
  gesture.
- `pan-down` names the scroll direction, so the finger moves up. Where the browser target includes a
  browser without it
  ([`touch-action`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/touch-action#browser_compatibility)),
  add a non-passive `touchmove` listener that calls `preventDefault()` only while the sheet is being
  dragged, and remove it when the sheet closes. This is the one exception to the rule against that
  listener in `no-rubber-band-bounce-on-desktop`.
- A carousel on native scroll needs none of this: `carousel-on-native-scroll`.

## Nothing wider than the viewport: `nothing-wider-than-the-viewport`

Why: one element wider than the viewport makes the whole page pan sideways on a phone.

Baseline: [`overflow-wrap`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/overflow-wrap#browser_compatibility).

Use it on cards with user text, `<pre>` blocks, tables and anything with a fixed width.

```css
.card-text { overflow-wrap: break-word; }
.table-wrap, pre { overflow-x: auto; }
```

Rules:

- Fix the element that overflows. `overflow-x: hidden` on `body` hides the symptom and breaks
  `position: sticky`.
- `the-reset` sets `overflow-wrap: break-word` on `:root`; a component that resets it needs it
  back.
- Use `100%`, not `100vw`, for full-width elements: `100vw` includes the vertical scrollbar and
  overflows by its width.
- Give a wide table a scrolling wrapper rather than shrinking its text.

## Scrollbars styled only inside small scrollers: `scrollbars-styled-only-inside-small-scrollers`

Why: the page's own scrollbar is the one people know; a styled one inside a small element, such as
a code block, matches it to the surface without replacing the page's.

Baseline: [`::-webkit-scrollbar`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Selectors/::-webkit-scrollbar#browser_compatibility),
[`scrollbar-color`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/scrollbar-color#browser_compatibility).

Never replace or hide the page scrollbar: no bare `::-webkit-scrollbar`, and no
`::-webkit-scrollbar`, `scrollbar-width` or `scrollbar-color` on `html` or `body`. Customize scrollbars only inside small elements like code blocks:
`spacing.xs` wide, a black thumb at `color.overlay_alpha`, `radius.s` radius.

Write that thumb as `oklch(0 0 none / {{color.overlay_alpha}})`: colors here are `oklch()` with
`none` as the hue of a gray, never a hardcoded `rgba()` (`oklch-color`, `foundations.md`).

```css
.code-block::-webkit-scrollbar {
  width: {{spacing.xs}};
  height: {{spacing.xs}};
}
.code-block::-webkit-scrollbar-thumb {
  background: oklch(0 0 none / {{color.overlay_alpha}});
  border-radius: {{radius.s}};
}
```

Rules:

- `scrollbar-width` and `scrollbar-color` are the standard properties; check the target's compat
  rows before writing them beside or in place of the prefixed rules.
- In a dark theme the thumb takes the light form, `oklch(1 0 none / {{color.overlay_alpha}})`.

## Menu items that fade at the container edge: `menu-items-that-fade-at-the-container-edge`

Why: when items animate past their container's edge and `overflow: hidden` would break the
animation, a mask fades them out at the edge instead of clipping the whole container.

Baseline: [`mask-image`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/mask-image#browser_compatibility).

Use it on a menu, tab panel or carousel whose items slide in and out while something else inside
must stay unclipped.

```css
.menu-viewport {
  mask-image: linear-gradient(
    to right,
    transparent,
    oklch(0 0 none) var(--edge, {{spacing.s}}),
    oklch(0 0 none) calc(100% - var(--edge, {{spacing.s}})),
    transparent
  );
}
```

Rules:

- Keep the fade band inside the container's padding, so items at rest are never faded.
- Put the mask on the layer the items move in, not on the panel, so the panel's own shadow and
  border stay sharp.
- Gradient directions have no logical keyword: for right-to-left text, repeat the `mask-image` with
  `to left` in a `:dir(rtl)` rule.
