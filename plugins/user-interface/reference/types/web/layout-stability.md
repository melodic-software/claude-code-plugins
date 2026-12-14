# Layout stability

Read this when a web screen loads data, images, fonts or late UI, shows numbers that change, swaps a
label, changes state on hover or selection, restores saved state, or renders text a user or a CMS
wrote: anything that can move the page after the reader has started reading it. The project's own
components, tokens and conventions win over every rule here; suggest a change to them, never
override them.

Fix a shift once, at its cause: in the shared component, layout or style every page inherits, not
with a patch on the page where it was seen. Hiding the content until it settles, fading it in or
delaying its render is never a fix: it moves the jump out of sight or later and leaves the reader
looking at blank space. Reserve the final box instead.

The CSS that implements these rules is in `/user-interface:write-css`: its `text-and-media.md`
recipes, named by id beside the rule that uses them.

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it, and what that finding looks like.

Other concerns own their lines, one home each: which loading, empty or error state a view shows is
the `states` concern, and so is sizing an empty state like the filled one; matching a fallback
font's x-height and weight is the `typography` concern, and so are proportional figures in a static
number column and the variable weight axis; switching themes is the `theming` concern; safe-area
padding is the `touch` concern; stacking order and inert decorative layers are the `web-layout`
concern; image outlines are the `shape-and-depth` concern.

Contents: 1 a worked example, 2 reserve the space, 3 numbers and labels that change, 4 weight and
borders that stay put, 5 persisted state on first paint, 6 late UI, 7 long content.

## 1. A worked example

A recording pill shows a running timer, and the request is:

> the numbers in the recording timer keep jumping around, fix it

The vague prompt gets `font-family: ui-monospace, monospace;`. The precise one, "use tabular-nums
on the recording timer", gets `font-variant-numeric: tabular-nums;`.

The monospace face holds the width too, but it sets the timer in a different face from the label
beside it. Equal-width digits keep the timer in the interface's own font. Section 3 holds the rule.

## 2. Reserve the space before the content arrives

Skeleton loaders, image placeholders, and dynamic content areas get hardcoded dimensions (or
`aspect-ratio`) matching the loaded state. Images always declare their dimensions so the page
doesn't reflow as they arrive. Videos declare theirs the same way. The attributes don't fix the
rendered size. They give the browser the ratio so it reserves the box before the bytes arrive.

Skeletons occupy the same box the loaded content will. Whether a view shows a skeleton or a spinner
is the `states` concern.

```css
.row-skeleton { height: 48px; }   /* the loaded row's height, not a guess */
```

A skeleton for a line of text takes the line's full height, its `line-height`, not its font size:
a 16px bar standing in for 16px text set on a 24px line leaves 8px per line to jump when the text
lands.

A new filter, sort or page keeps the last results on screen until the new ones arrive, rather than
clearing the list to a loading state and growing it back. How the view marks those results as
updating is the `states` concern.

A form's error line works the same way: it is reserved before the error shows, so the page doesn't
jump when it appears (the `forms` concern renders it). Recipe for media whose file you do not
control: `image-box-that-holds-any-upload`.

Hunt for: `<img>`, `<video>` and `<iframe>` with no `width` and `height` or `aspect-ratio`; a value
fetched after mount rendered into the flow with nothing in its place until it lands; skeletons with
a different height or row count than the loaded content, or text bars as tall as the font size
rather than the line; a list or table that empties on every filter, sort or page change;
`next/image` with `fill` inside a parent that has no size; embeds and ad slots.

What a shift moves decides its grade, here and in sections 3 and 6. A shift that moves a control on
screen that a person can press is Blocking, because a click already on its way lands on something
else. Any other shift costs the reader their place, and is Important.

**Audit: Blocking.** A dynamic number or async value with no reserved space or tabular numbers that
arrives after first paint and moves a control on screen that a person can press.

**Audit: Blocking.** Media with no reserved box that lands after first paint and moves a control on
screen that a person can press: an image, video, `<iframe>`, embed or ad slot with no dimensions or
`aspect-ratio`, or a `next/image` with `fill` in a parent that has no size.

**Audit: Important.** The same number, value or media where it moves nothing a person can press, a
skeleton or placeholder whose box differs from the loaded content, or a list that empties and
regrows on every filter, sort or page change.

Preload the font files the first viewport's text uses, and no others, so that text doesn't reflow
when they land:

```jsx
import { preload } from 'react-dom';

preload('/fonts/inter-var.woff2', {
  as: 'font',
  type: 'font/woff2',
  crossOrigin: 'anonymous',
});
// Plain HTML equivalent:
// <link rel="preload" href="/fonts/inter-var.woff2" as="font" type="font/woff2" crossorigin />
```

This is the default for a project with no font-loading strategy of its own; where it has one, that
strategy wins (the `typography` concern leaves font loading to the project). Keep `crossorigin` on
every font preload, a same-origin file included; the pointer says why.

- **Pointer**: React, `preload`, Parameters,
  <https://react.dev/reference/react-dom/preload#parameters>, and MDN, `rel=preload`, "CORS-enabled
  fetches",
  <https://developer.mozilla.org/en-US/docs/Web/HTML/Reference/Attributes/rel/preload#cors-enabled_fetches>

**Audit: Important.** An above-the-fold webfont with no preload whose arrival reflows visible text,
in a project with no font-loading strategy of its own.

## 3. Numbers and labels that change don't shift the layout

Counters, prices, timers: any dynamic number gets `font-variant-numeric: tabular-nums` so digits
occupy equal width and don't jiggle as they update.

Proportional digits have different widths, so a ticking counter or a price that updates jitters
everything beside it. A button whose label changes from "Save" to "Saving…" changes width and shoves
its neighbors.

```css
.counter, .price, td.numeric { font-variant-numeric: tabular-nums; }
```

Tailwind: `tabular-nums`. Recipe: `tabular-numbers`.

In data tables, right-aligned tabular numbers do the work zebra striping was compensating for. Fix
alignment before adding stripes.

A label that swaps after hydration, such as a marketing call to action that reads "Get Started"
until the client knows the visitor is signed in, needs the same fixed or minimum width. So does a
submit button that changes its label while its request runs (the `forms` concern owns the pending
state itself).

Text that arrives late and whose width nobody knows, such as a user's or a team's name, goes last on
a start-aligned line and stays on one line, truncated, so its arrival moves nothing else. In a
centered, end-aligned or space-between row its growth still moves what sits beside it. By default a
fixed-size stand-in, such as an avatar or an icon, can hold the place until the text lands.

A number whose digits roll or animate can also keep its neighbors still by reserving the slot for the
widest value. Its width, how the digits move, the one accessible name the whole value needs and the
Blocking grade for exposing its digit columns are `../../animation/behaviors.md` `number-change`.

Hunt for: counters, timers, prices, percentages, table number columns, and pagination without
`tabular-nums`; buttons with swapping labels and no fixed or minimum width.

A number that updates in place while on screen (a timer, a counter, a live price) with proportional
digits takes section 2's grade: Blocking when its jitter moves a control a person can press,
Important when it does not.

**Audit: Important.** A button or call to action whose label changes with no fixed or minimum width,
or percentages and pagination that change between views with proportional digits.

## 4. Interaction never changes an element's size

No font-weight change on hover/active/selected: swapping weight reflows the text by a pixel. Use
color, background, or a non-reflowing indicator instead.

```css
/* Bad */
.tab:hover { font-weight: 600; }

/* Good */
.tab { font-weight: 500; }
.tab[aria-selected="true"] { color: var(--gray-12); }
```

Define weights as variables (`--font-weight-normal: 400; --font-weight-medium: 500;
--font-weight-semibold: 600; --font-weight-bold: 700;`) so they're adjustable globally.

The one exception is a variable font whose glyphs keep their width at every weight; when it applies
is the `typography` concern's rule. How a hover transitions, how far a press scales and when
`will-change` helps are the `motion` concern; the focus ring's color is the `color` concern, and
keeping the focus ring visible is the `accessibility` concern; a `::selection` tint is the
`typography` concern.

A border that appears only on hover, focus or selection adds its width the same way. Give the
element the border in every state, transparent until a state colors it:

```css
.tab { border-bottom: 2px solid transparent; }
.tab[aria-selected="true"] { border-bottom-color: var(--gray-12); }
```

Hunt for: `font-weight` inside `:hover`, `.active`, `.selected`, `[aria-selected]`,
`[data-state="active"]`; `hover:font-medium`, `data-[state=active]:font-semibold`. The last two are
Tailwind class names to search for. Also a `border` or `border-width` set only in one of those
states.

**Audit: Important.** Font weight that changes on hover or when active: the text reflows by a pixel.
The same holds for a selected or current state (`.active`, `.selected`, `[aria-selected]`,
`[data-state="active"]` on a tab, a nav item or a list row), outside the variable-font exception
above. It is Important, not Blocking: a one-pixel reflow does not break the interaction or the
accessibility floor.

**Audit: Important.** A border added only on hover, focus or selection, so the element grows and
pushes its neighbors.

## 5. Persisted state is correct on first paint

The theme that flashes light before going dark, the sidebar that renders open and then snaps shut,
the tab that resets and then jumps to the saved one. Each is a value read in `useEffect` *after* the
first paint.

Interactive components must render their real state on first paint: persist state to
`localStorage`/`sessionStorage`, hydrate correctly under SSR, and set initial state before render,
never default-then-correct.

Fix by where the state lives:

- **Theme**: a blocking inline script in `<head>` that sets the class or `data-theme` before paint.
  The finding is a hand-rolled toggle: one with no such script, which sets the theme only after
  first paint. A theme library is not the finding when its own docs say it handles this (the
  `next-themes` pointer below). A script you write is a static string with no value interpolated into it: it accepts only the theme names the
  app defines (such as `light`, `dark`, `system`), falls back to the default for anything else, and
  applies the result with `classList` or `setAttribute`, never by writing markup. Under a
  Content-Security-Policy, allow that one script by a nonce or a hash, never `'unsafe-inline'`, so
  the policy still blocks every inline script the app did not write.
- **Server-rendered layout state** (sidebar open, density): store it in a cookie and read it on the
  server, so the HTML arrives correct. Parse the cookie to one of the values the app defines, fall
  back to the default otherwise, and never write its raw value into the markup.
- **Client-only state**: `useState(() => readStoredValue())` with a lazy initializer, and render
  nothing size-dependent until it's known.

Hunt for: `useEffect` that reads `localStorage` and then calls a state setter for theme, sidebar,
layout, tab, or density; `dark:` classes applied by a client-only hook; `useState(false)` followed by
an effect that corrects it.

- **Pointer**: when the project sets its theme with `next-themes`, fetch next-themes, README, "The
  Flash", <https://github.com/pacocoursey/next-themes#the-flash> live.

- **Pointer**: when allowing the theme script under a Content-Security-Policy, fetch MDN,
  `Content-Security-Policy: script-src`, "Unsafe inline script",
  <https://developer.mozilla.org/en-US/docs/Web/HTTP/Reference/Headers/Content-Security-Policy/script-src#unsafe_inline_script>
  live.

**Audit: Important.** Persisted theme, sidebar, layout, tab or density state that renders a default
on first paint and corrects itself after.

## 6. Late UI doesn't push content

Anything that mounts after load and takes up space in the flow moves the page under the user: a
cookie banner, an announcement bar, an "install the app" prompt, a verify-your-email strip.

Hunt for: banners rendered conditionally at the top of the layout after a client-side check; a list
that prepends items while the reader is scrolled into it, with no scroll adjustment.

Fix: overlay it (`position: fixed`, with safe-area padding), or reserve its space from the first
paint by deciding on the server whether it shows. The safe-area padding is the `touch` concern's.

Items inserted above the reader move the page the same way: older messages loaded at the top of a
thread, or new entries added above a feed the reader has scrolled into. Keep what they were reading
where it was. Where the browser's scroll anchoring does not hold it in a browser the project
targets, measure the height added above and scroll by that much before the next paint.

When the server pushes items in, prefer a control that says how many are waiting ("Show 3 new") to
inserting them at or above the reader's position, wherever the reader is. At the very top of a
scroller the browser never picks an anchor, so an arrival pushes down what the reader sees unless it
is held back or that measured scroll makes up for it. Further down, anchoring or the measured scroll
holds the place, and the control still lets the reader decide when the content changes. A view that
follows the live edge, such as a chat, a log or a ticker, keeps appending as items arrive. Items the
reader asked for, such as older messages, keep the measured scroll.

- **Pointer**: WCAG 2.2, technique G76, letting the user control when content updates,
  <https://www.w3.org/WAI/WCAG22/Techniques/general/G76>, and CSS Scroll Anchoring, "Anchor Node
  Selection", <https://drafts.csswg.org/css-scroll-anchoring/#anchor-node-selection>

**Audit: Blocking.** A banner, bar or prompt that mounts after load in the flow, or items inserted
above the reader, pushing a control on screen that a person can press.

**Audit: Important.** The same where it moves only what the person was reading.

## 7. Long content is handled

The dev data had names like "Test Project". Real data has a 90-character project name, an email with
no break opportunity, and a user whose name is in German.

Hunt for: cards, table cells, sidebar items, breadcrumbs, and avatars-with-names that render
user-generated strings with no `truncate`, `line-clamp`, `min-width: 0`, or `overflow-wrap`.

```css
.cell-text {
  display: -webkit-box;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  overflow: hidden;
}
.card-text { overflow-wrap: break-word; }
```

A flex child needs `min-width: 0` before `text-overflow: ellipsis` does anything. Recipe:
`long-text-that-wraps-truncates-or-clamps`. Its fixed-size neighbor needs `flex-shrink: 0`, or a
long name squeezes an avatar into an oval.

That truncation needs a way to read the rest (a `title`, a tooltip, an expand control) is the
`typography` concern's rule.

**Audit: Important.** A card, table cell, sidebar item, breadcrumb or name beside an avatar that
renders user-generated text with no wrap, truncation or clamp, so a long value breaks the layout;
or a long URL, token or unbroken word anywhere that can overflow its container. A hero headline
that overflows the viewport is the `marketing-pages` concern's.
