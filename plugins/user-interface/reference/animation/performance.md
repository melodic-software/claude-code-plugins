# Animation performance

Scope: the web rendering pipeline only. A native or cross-platform stack has its own threads and
render loop; look up its current performance documentation instead of applying this file.

This file answers whether each frame finishes in time, not whether the motion looks right (that
is `catalog.md`). The project's own performance budget and tooling override it. Rendering engines
change what they can accelerate between versions, so this file names the stable rules and points
at the engines' documentation for the rest:

- Pipeline and which properties trigger which step: web.dev, "Rendering performance",
  <https://web.dev/articles/rendering-performance>, and "How to create high-performance CSS
  animations", <https://web.dev/articles/animations-guide>.
- What runs on the compositor beyond transform and opacity: Chrome for Developers, "Hardware
  accelerated animations", <https://developer.chrome.com/blog/hardware-accelerated-animations>,
  and the equivalent notes of each engine the project targets.

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it. A component that re-renders every frame because of a state update in a scroll, drag or frame
handler is graded by the `web-performance` concern; a theme switch that animates every color by the
`theming` concern; looping animation, video and polling that keep running off-screen by the
`web-performance` concern; a one-axis scale that stretches what it scales by `catalog.md`
"Properties".

Contents: `frame-budget`, `cost-tiers`, `swap-down-a-tier`, `transition-all`, `where-it-runs`,
`per-frame-renders`, `inherited-values`, `blur`, `layer-promotion`, `diagnose`, `report`.

## Frame budget: `frame-budget`

At 60 frames a second each frame has about 16.7 ms (1000 / 60); at 120 it has about 8.3 ms. Design
against the smaller number: high refresh rates are common on phones and laptops. Two things decide
whether a frame fits: how much work the animated property costs, and whether other work on the
main thread can block it.

- Never conclude "it is smooth" from a fast development machine. The bar is a mid-range phone.
- A 60 Hz monitor can hide a frame that misses the 8.3 ms budget of a 120 Hz phone, so check on a
  high-refresh screen.
- A browser can update a page below the display's refresh rate even on a high-refresh screen, so
  judge smoothness in each target browser on the target device; a native app on the same screen is
  not the reference.

**Pointer**: when the browser target includes Safari on a high-refresh Apple display, read WebKit's
`PreferPageRenderingUpdatesNear60FPSEnabled` preference live, in
[`UnifiedWebPreferences.yaml`](https://github.com/WebKit/WebKit/blob/main/Source/WTF/Scripts/Preferences/UnifiedWebPreferences.yaml).

## Cost tiers: `cost-tiers`

To show a change, the browser runs up to three steps: layout (size and position of every element),
paint (draw into layers), composite (put the layers on screen). A property enters at one of them:

| Tier | Typical properties | Cost |
|---|---|---|
| Composite only | transform, opacity | cheapest; nothing is re-measured or redrawn |
| Paint and composite | shadows, corner radius, color | a redraw every frame |
| Layout, paint and composite | width, height, padding, margin, offsets, border width | most expensive; one growing element can move everything around it |

Animating `width`, `height`, `margin`, `padding`, `top`, `left`, or `border-width` triggers layout +
paint + composite on every frame. `box-shadow`, `border-radius`, and `color` skip layout but repaint
every frame. `transform` and `opacity` composite only; `filter` and `clip-path` can, depending on
the engine. Whether a given engine and version composites `filter` and `clip-path` is in its own
documentation (the pointers above); treat any property beyond transform and opacity as unverified until checked against the
project's browser target.

- Layout properties also move the wrong things: animating a sidebar's margin pushes the content
  beside it on every frame; a translate does not.
- A layout animation on a small, isolated element may not drop frames here and still drop them on a
  slower device. A translate in its place has no visual cost. A scale does: it stretches the
  children, the corner radius and the shadow, so it is not automatically the choice with no downside
  (`catalog.md` "Properties").

## Swap down a tier: `swap-down-a-tier`

| Instead of | Animate |
|---|---|
| width, height or padding to grow or shrink | an even scale, or a clip; a one-axis scale only on a plain shape with no text, icon or rounded corner, such as a progress bar |
| offsets or margins to move | a translate (percent is relative to the element's own size) |
| a display or visibility swap | opacity |
| an animated box shadow | a drop-shadow filter, or the opacity of a pre-drawn shadow layer |
| an animated radius on a large `filter: blur()` | the opacity of a layer blurred at a fixed radius |
| `border-radius` | `clip-path: inset(0 round 12px)` |

The shadow is the one people miss: an animated shadow looks harmless but repaints the element on
every frame.

Animating `height` to expand a panel triggers layout every frame; animate a clip instead, or use one
of the two size exceptions in `catalog.md` "Properties": a container animating to its content
height, and an element out of flow whose children do not re-flow. A resize done one of those ways
is not a finding. It still runs layout on the main thread and can hitch while the page is busy. Any
other resize is graded by how often it happens:

- A sidebar that opens forty times a session and animates `width` is Blocking. It has no exception
  while it stays in flow: move it out of flow and translate it, or clip its inset.
- A rarely opened settings accordion animating `height` to a fixed number is Important.
- A rare one-off resize to a size that was measured first, such as a row that opens its own space
  when it is added, is a Suggestion. The better form slides the rows by transform (`behaviors.md`
  `list-insert` and `group-exit`).
- A header that shrinks on scroll is a fixed-size box whose contents move by translate and are
  clipped. Its height never animates on scroll, and the scroll value reaches the style without a
  render per frame (`../types/web/performance.md` section 9). That its place in the flow stays
  constant is `../types/web/layout-stability.md` section 6.

**Audit: Blocking.** A layout property (`width`, `height`, `margin`, `padding`, `top`, `left`,
`border-width`) animated in `transition:`, `@keyframes` or a library's `animate` on a frequent
interaction, such as a sidebar that animates `width` every time it opens, outside the two size
exceptions.

**Audit: Important.** The same on an interaction the user rarely triggers, such as a settings
accordion animating `height` outside the two size exceptions.

**Audit: Suggestion.** The same on a rare, one-off layout change that animates to a measured size,
such as one inserted row.

**Audit: Suggestion.** `box-shadow`, or another property that only repaints, changing on every frame
of a drag or scroll, or animating in a loop; use the table above. A short color or shadow change on
hover, press or selection, at the duration `catalog.md` "Easing" gives it, is not a finding, and
neither is a single lift when a drag starts.

## No `transition: all`: `transition-all`

**Transition only what changes: never `transition: all`.** With `transition: all` (or a utility
class that compiles to a broad property list in disguise), every style change
becomes a candidate animation: the browser must track the entire style object, properties you never
meant to tween (padding, shadow, colors) start tweening whenever they change, and the engine loses
the optimizations a narrow, known property list allows. `transition: all 0.3s` causes bugs: it
silently animates width, height, and color, triggering layout recalculation, and a theme switch
then animates every color at a different timing. List the properties:
`transition: opacity 0.3s, transform 0.3s`.

Illustration (CSS):

```css
/* Do: name each property that actually animates */
.menu-trigger {
  transition-property: translate, opacity;
  transition-duration: 120ms;
  transition-timing-function: ease-out;
}

/* Don't: a shorthand that watches everything */
.menu-trigger {
  transition: all 120ms ease-out;
}
```

In a utility-class system, read in its own documentation which properties each transition class
covers in the project's version, and use one whose list names only the properties that move, or the
system's arbitrary-value form where none does.

**Audit: Important.** `transition: all`, or a utility class that compiles to it or to a broad
property list in disguise.

## Where it runs: `where-it-runs`

- Script always runs on the main thread. Motion driven frame by frame from script competes with
  everything else the page is doing; when the main thread is busy, the frame is late.
- Declarative transitions and keyframes, and the platform's script animation API, can run off the
  main thread for compositor-friendly properties. Acceleration is something the browser may grant,
  not a guarantee; which properties are animated is what the code controls.
- CSS transitions/animations can run off the main thread for compositor-friendly properties:
  smoother under load. Use for simple,
  predetermined state changes. A JS engine's frame loop runs on `requestAnimationFrame`: required
  for dynamic values, springs, and gesture-driven motion. Pick the simplest tool that
  supports the interaction; don't pay for a JS animation loop to fade a tooltip.
- Anything that animates while the page is busy (route transitions, tab switches during
  navigation, animations that fire alongside data loading or hydration) must not depend on
  `requestAnimationFrame`. Move it to a declarative animation or the platform animation API: for
  predetermined motion during navigation, move it to a CSS transition or animation.
- Animation libraries differ in which path they take, and the path changes between versions. Look
  up the project's library's performance documentation before relying on it under load: whether
  its shorthand values (`x`, `y`, `scale`) run on the main thread or are hardware accelerated like
  a full `transform` string is that page's to say.
- Keep percent-based translates for elements of unknown size even where an engine declines to
  accelerate them: correctness beats a best-effort optimization.

**Audit: Important.** Motion that plays while the page is busy and is driven frame by frame from
script: a navigation element (an active tab indicator, a page transition) animated by a library on
the main thread, or an animation started in the same tick as a fetch or a route change.

## Per-frame renders: `per-frame-renders`

A hand-rolled animation that updates component state every frame makes a component framework
re-render every frame, and the render alone can exceed the budget. State updates per frame are a
re-render storm. Never drive per-frame animation through component state: a re-render per frame
drops frames. Animate outside the render cycle: a reference to the element and direct style writes
from a `requestAnimationFrame` loop, WAAPI, or a library's animation loop. A library's own
animated-value mechanism counts as its loop. Look for state updates inside frame callbacks and
pointer, scroll or drag handlers.

## Inherited values: `inherited-values`

An animation that sets a custom property on a parent, read by a transform below it, makes every
descendant recompute style each frame: it uses transform and still drops frames, and gets worse as
content grows. An animated CSS variable on a parent recalculates styles for every descendant on
every frame. A drag that gets slower as the list grows is this. Set the transform on the moving
element directly. Suspect this whenever a transform animation degrades as a list gets longer.

**Audit: Important.** `style.setProperty("--…")`, or a framework's inline style binding of a custom
property, updated per frame on a container whose children read the variable in `transform`.

## Blur: `blur`

Animated blur gets expensive fast: its cost grows with the radius and the blurred area, explodes
past `animation.blur_max_px`, and is higher in some engines than others. `animation.blur_px.soften`
is enough to mask a crossfade; keep blurs that small and off frequently-animating elements, and
measure a large or full-screen blur on the slowest target device before shipping it. No engine
documents a radius limit, so `animation.blur_max_px` is a default a project may move.

Fade a large blur; never animate its radius. Keep the radius fixed on the blurred layer and animate
that layer's opacity. This gains nothing for `backdrop-filter`. Fade the element that carries
`backdrop-filter` itself, never an ancestor: an ancestor below full opacity cuts the blur off from
the page behind it until the fade ends. The small blurs of `animation.blur_px` in `behaviors.md` are
not large and may still animate.

- **Pointer**: which ancestors cut a backdrop filter off, Filter Effects Level 2, "Backdrop Root
  Triggers", <https://www.w3.org/TR/filter-effects-2/#BackdropRootTriggers>

A translucent control or navigation bar over scrolling content may keep its `backdrop-filter` when it
meets every condition in [shape and depth, section
6](../types/web/shape-and-depth.md#6-translucent-controls-and-navigation).

**Audit: Important.** `blur(` over `animation.blur_max_px` on an animated element;
`backdrop-filter: blur()` on a full-viewport overlay, or on a sticky header over a long scrolling
page that does not meet those conditions; decorative glows on a large blur utility such as
`blur-3xl`.

## Layer promotion: `layer-promotion`

A hint that an element will change can promote it to its own layer up front, which avoids a
one-pixel shift when the engine hands the animation over mid-flight.

By default the browser waits until motion actually begins before lifting an element onto a
dedicated compositor layer, and that just-in-time layer creation occasionally eats the opening
frame: a tiny hitch right as movement starts. `will-change` requests the layer up front so the
element is already composited when the animation fires. The hint only matters for properties the
compositor owns; declaring it for layout-bound properties is a no-op.

```css
/* Sensible: the panel slides, so promote its transform ahead of time */
.slide-panel { will-change: transform; }

/* Sensible: a slide paired with a fade */
.slide-panel { will-change: transform, opacity; }

/* Wrong: `all` defeats the point of the hint */
.slide-panel { will-change: all; }

/* Useless: these run through layout and paint regardless */
.slide-panel { will-change: height, color; }
```

| Rendering path | Properties | Does `will-change` pay off? |
| --- | --- | --- |
| Compositor | `opacity`, `transform`; `filter` (blur, brightness) and `clip-path` where the engine composites them | Yes: pre-promotion smooths the first frame |
| Paint | `color`, `background`, `border` | No |
| Layout | `width`, `height`, `top`/`left`, `margin` | No |

- Add it last, only after seeing the shift or measuring dropped frames. Browsers already promote
  elements animating transform or opacity, and every promoted layer costs GPU memory. Browsers have
  gotten good at managing layers themselves, so treat this as a targeted fix: reach for it after
  you've observed a first-frame hiccup (some engines more often than others), never by
  default. A page peppered with `will-change` pays real cost for stutters it never had.
- Put it on the element that animates, never on every element or on large containers. Add it only
  to an element that visibly hitches on its first frame, only for compositor properties
  (`transform`, `opacity`, `filter`, `clip-path`), and keep that layer small.
- It earns its place on an expensive paint, such as a large filtered element; keep that layer
  small.

**Audit: Suggestion.** `will-change` on more than a handful of selectors, on `*`, as `will-change:
all`, or naming layout properties (`height`, `color`), where it's a no-op.

## Diagnose: `diagnose`

Name the cause before changing code. Work down this list, ordered by how often each is the cause:

1. Which properties animate? Expand any animate-everything transition and any library shorthand
   into the real properties. Layout properties first, then shadows and radius.
2. Does the drop coincide with a busy page (navigation, fetching, hydration, a long task)?
3. Does a component re-render every frame?
4. Does script read layout (`offsetHeight`, `getBoundingClientRect()`) after it writes styles in the
   same frame? Each such read forces a layout at once. Where the browser reports long animation
   frames, each script's forced style-and-layout time names the culprit.
5. Does it get worse as content grows (an inherited value, too many elements animating at once)?
6. Is a custom property animated at all, directly or through a library?
7. Is a large or wide blur animated?
8. Still shifting at start or end? Only now add the layer-promotion hint. Elements can shift ~1px
   at the start/end of transform animations due to the CPU↔GPU rendering handoff.

Confirm with a recording, not by feel: the browser's performance panel for dropped frames and long
tasks, its animation panel to slow declarative motion down, and a real mid-range phone over remote
debugging. Desktop CPU throttling models a slow CPU, not a weak GPU or a small memory budget. Motion
a script drives each frame is captured with a controlled page clock instead: `/playwright:playwright`
animation capture.

- **Pointer**: Chrome DevTools, "Inspect animations", Overview (which animations the panel lists),
  <https://developer.chrome.com/docs/devtools/css/animations#overview>
- **Pointer**: when reading a script's forced layout time, MDN, "PerformanceScriptTiming:
  forcedStyleAndLayoutDuration" (experimental, so detect support first),
  <https://developer.mozilla.org/en-US/docs/Web/API/PerformanceScriptTiming/forcedStyleAndLayoutDuration>

## Report: `report`

For each finding, give the element and `path:line`, the cause from the list above, the change, and
whether it was **verified from code** or **needs a device recording**. Order findings by cost:
layout before paint, a busy main thread before an idle one.
