# Animation catalog

## Contents

- [Should it animate: `should-it-animate`](#should-it-animate-should-it-animate)
- [Name the purpose: `name-the-purpose`](#name-the-purpose-name-the-purpose)
- [Cheapest tool: `cheapest-tool`](#cheapest-tool-cheapest-tool)
- [Properties: `properties`](#properties-properties)
- [Physicality: `physicality`](#physicality-physicality)
- [Easing: `easing`](#easing-easing)
- [Duration: `duration`](#duration-duration)
- [Worked example, two dropdowns: `dropdown-example`](#worked-example-two-dropdowns-dropdown-example)
- [Springs: `springs`](#springs-springs)
- [Interruption and exit: `interruption-and-exit`](#interruption-and-exit-interruption-and-exit)
- [Page load: `page-load`](#page-load-page-load)
- [Stagger: `stagger`](#stagger-stagger)
- [Choreography: `choreography`](#choreography-choreography)
- [Reduced motion: `reduced-motion`](#reduced-motion-reduced-motion)
- [Pointer gating: `pointer-gating`](#pointer-gating-pointer-gating)
- [Personality: `personality`](#personality-personality)
- [Feel check: `feel-check`](#feel-check-feel-check)
- [Never ship: `never-ship`](#never-ship-never-ship)

The rules for whether a piece of interface should move and, if it should, with which ingredients.
The project's design system, motion tokens and conventions override everything in this file, and
the values in the resolved `animation:` config fill only what the project leaves undefined.
That config is `config.values.animation` in the output of `scripts/detect.mjs --config`; when
detect cannot run, it is the `animation:` block of `reference/defaults.yaml`.

Animation in a product interface is feedback, not decoration. The best UI animations go unnoticed:
they make the interface feel quick, continuous from one state to the next, and physical, then they
stay out of the way. Default to less: a fast, well-eased 200ms transition beats an elaborate 500ms sequence every time. When in
doubt, don't animate. When you do animate, be exact. Easing and duration are decisions, not
defaults you inherit from a snippet.

The rules name what the eye and hand experience, not an API. For how the project's stack expresses
a rule, look up the stack's own current documentation. An example anywhere in this folder is
labeled an illustration of one stack, to adapt to whatever the project uses, never a template to
copy; a `{{key}}` placeholder in one is filled as [`../values.md`](../values.md) says. CSS
authoring itself belongs to `/user-interface:write-css` and the names for effects to
`/user-interface:glossary`. Per-component specs are in `behaviors.md`, touch and drag in
`gestures.md`, animated SVG in [`svg.md`](svg.md), frame cost in `performance.md`, all in this
folder.

Already covered in `../types/web.md` ("Motion and interaction") and not restated here: continuing
from the current value when the target changes, expanding to content height, appearance changes
that never move the layout box, and layout changes that keep each element's identity.

A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding against
it, and what that finding looks like. Product UI and marketing pages have different bars: apply the
tags to product routes strictly; marketing routes get more room on duration. Each finding is graded
once: layout-property animation, `transition: all`, blur and `will-change` in `performance.md`,
reduced motion in `reduced-motion` below.

Other concerns own the neighbors, one home each: scroll-triggered reveals, scroll hijacking,
parallax, auto-advancing carousels and an intro animation that plays once per session are the
`marketing-pages` concern; a wait over `states.wait_indicator_ms` that needs an indicator is the
`states` concern; a
theme switch that animates every color is the `theming` concern; looping animation, video and
polling that keep running off-screen, and state updates that re-render a component every frame,
are the `web-performance` concern; hover styles gated to a precise pointer and enlarged hit areas
are the `touch` concern; animated blobs behind a hero are the `generic-defaults` concern; focus,
names and the rest of the accessibility floor are the `accessibility` concern.

## Should it animate: `should-it-animate`

Decide this first; sometimes the right result is no animation at all, and that is a success. Ask
how often the user will trigger it:

- **More than `animation.skip_frequency` times a day** (command menu, keyboard navigation, tab
  switching in a power tool) → **No animation.** Speed beats smoothness.
- **Keyboard-initiated action** (arrow-key list navigation, shortcuts, focus movement) → **Never
  animate.** Keyboard users are moving fast; animation makes the UI feel disconnected from their
  input.
- **Tens of times a day** (hover effects, list navigation) → near-imperceptible motion, or nothing.
- **Occasional interaction** (opening a modal, a drawer) → Standard animation, within its own role
  in `duration`.
- **Rare or first-time moment** (onboarding, empty state, success celebration) → Can be more
  elaborate.
- **Marketing page vs. product**: marketing pages may use longer, showier motion (how far is
  `personality`); product UI must stay fast and purposeful.

A frequently seen animation costs the user its full duration on every repeat.

- Data the user is reading or acting on does not move for style. A decorative pointer-tracking
  effect belongs on a marketing page, not on a chart someone is working from.
- When the user asks for different data, the change from the old values to the new ones may animate,
  to prevent a jarring change: a mark that stands for the same data item moves to its new value, and
  a new or removed item enters or leaves instead. This is allowed, never required, and covers the
  change itself, not a trend played back as an animation. A sort or a filter is such a change.
  Replaying values on a page load, or on a refresh that changed nothing, is decoration: remove it.
  Basis: [Heer and
  Robertson](https://doi.org/10.1109/TVCG.2007.70539). What stays on screen until the new data
  arrives is [layout stability, section
  2](../types/web/layout-stability.md#2-reserve-the-space-before-the-content-arrives).
- When the request fails this gate, say so and offer the non-motion alternative: an instant state
  change or a static affordance.
- Removing an animation changes something the user may have chosen, so ask before deleting one
  that isn't plainly a mistake. Cutting a command palette's 300ms entrance to 0 is a fix; removing
  a success celebration is a decision.

**Audit: Blocking.** An animation that delays input on a keyboard-initiated action or one used more
than `animation.skip_frequency` times a day: an enter animation on the command palette, animated
highlight movement on arrow-key navigation, a transition on tab switches in a tool used all day,
anything animated in response to a keyboard shortcut.

**Audit: Important.** The same animation when it does not delay input.

## Name the purpose: `name-the-purpose`

Animate when it adds information: spatial continuity (where did this come from?), state feedback
(did my click register?), or connection between cause and effect. If the animation answers no
question, cut it.

Name the purpose in one of these words before choosing anything else. If none fits, do not build
it.

- **Feedback**: confirms the interface heard the user.
- **Spatial consistency**: shows where something came from or went. When a large object relocates
  and its path tells the user nothing, consider fading it out, moving it, then fading it in. Moving
  it instead is not a finding.
- **State indication**: makes a state change legible.
- **Preventing a jarring change**: bridges content that would otherwise jump.
- **Explanation**: shows how something works (marketing, onboarding, and editorial or documentation
  diagrams only). Take what it shows from the text it explains: read the text and settle the idea,
  such as many inputs narrowing to few, before choosing a technique.
- **Delight**: allowed only at the rare tier of the frequency list. An easter egg is a hidden reward
  the user triggers by exploring: it never blocks or delays the task, can be dismissed, and follows
  `reduced-motion` below.

Every animation answers "why does this move?": feedback, spatial continuity, state change, or
preventing a jarring jump. "Looks cool" on a frequently-seen element is a block.

Judge the whole page or flow, not only each animation. Several that each pass the gate still compete
for attention when they play in one view: keep the few that tell the user the most, and let the rest
change without moving.

`fade-in-up` on scroll for every block, staggered children everywhere, `hover:scale-105` on cards,
pulsing blobs: motion applied by default instead of by decision. The scroll entrances are graded by
the `marketing-pages` concern and the blobs by the `generic-defaults` concern; a hover scale on a
card that isn't clickable is graded in `pointer-gating` below, and staggered children in `stagger`.

**Audit: Blocking.** An animation on an element the user sees often whose only purpose is that it
looks cool: none of the purposes above applies.

## Cheapest tool: `cheapest-tool`

Before writing any animation code, check what the project already uses: plain CSS
transitions/keyframes, a utility-class system's transition classes, an animation or spring library
in its manifests, or WAAPI. Write animations in that system. Never add an animation library for
something CSS transitions can do, and never hand-roll spring physics when a spring library, or an
animation library with springs, is already installed. One exception to the project's library: an
entrance that plays as server-rendered or static markup first appears runs as a declarative CSS
animation or transition (`behaviors.md` `first-paint`).

Walk down the ladder and stop at the first rung that does the job. The rungs are kinds of tool; the
project's stack names its own.

1. A declarative transition between two states the code already switches (a class, an attribute,
   a state flag).
2. A declarative entry style, so an element animates in when it first appears without script.
3. A declarative keyframe animation, for predetermined motion that must stay smooth while the page
   is busy.
4. The platform's script animation API, for programmatic control without a new dependency. That
   includes a layout change played as a transform: measure, apply the change, measure again, and
   animate the difference away (the `layout-change-that-animates` recipe in
   `/user-interface:write-css`).
5. An animation library already in the project, for springs, layout animation, exit animation of
   removed elements, or gesture-driven values. An overlay's exit needs no library when the component
   primitive keeps the element mounted while a CSS exit plays; which CSS exit it waits for
   (keyframes only, or transitions too) is a lookup.

- Do not add a dependency for a fade. When a library is needed and none is installed, ask before
  adding one. The ask states what rungs 1 to 4 cannot do, the library's current size (looked up
  live), and whether the project is size-sensitive; on a size-sensitive project, recommend staying
  on rungs 1 to 4. A library added anyway comes in through its smallest entry point and loads its
  features lazily. Weight is judged by [the component-library
  criteria](../component-libraries.md#criteria-for-a-new-choice), and lazy loading is [web
  performance, section 8](../types/web/performance.md#8-heavy-rarely-seen-ui-is-split-out).
- Choose the animation library by the capability the motion needs, then by those same criteria (its
  license's field of use included), then by where it runs (`performance.md` `where-it-runs`).
  Propose one, as [Report the choice](../component-libraries.md#report-the-choice) says.
- When the task needs a component (a toast, a drawer, a command menu, a dropdown, a number whose
  digits animate), not just its motion, pick a component library first: `../component-libraries.md`.
  Hand-rolled components miss focus management and keyboard behavior.
- An element that follows an existing path uses the platform's motion-path feature (CSS
  `offset-path` with `offset-distance`, or SVG path animation), not hand-computed translate
  keyframes. `offset-distance` takes a percentage of the path's length, so a gesture's one progress
  value (`gestures.md` `linked-progress`) maps onto it with no layout. Writing it from script each
  frame is still main-thread style work. Prefer the CSS form where the project swaps motion through
  a reduced-motion query: SVG's declarative animation ignores that query and needs its own guard.
  Browser support: [MDN,
  `offset-path`](https://developer.mozilla.org/en-US/docs/Web/CSS/Reference/Properties/offset-path#browser_compatibility).

**Audit: Important.** A new dependency for a simple fade, or an animation library added where the
project's existing stack does the job.

## Properties: `properties`

- **Animate only `transform` and `opacity`.** They can run on the compositor and skip
  layout/paint. Never animate `width`, `height`, `margin`, `padding`, `top/left`, or box-shadow
  spread directly: animate `transform: scale/translate` and cross-fade instead. They change how an element is
  drawn, not where it sits, so nothing is re-measured. Anything else needs a reason;
  `performance.md` holds the cost tiers, the blur limit and the finding for a layout property.
- **A one-axis scale stretches what it scales**: the children, the corner radius, the shadow and the
  border. This covers one element morphing into another of a different shape. Use one of these
  instead:
  - a clip inset with a round radius, animated in place of the scale (a clip set on the scaled
    element stretches with it);
  - the radius counter-scaled per axis, in step with the scale on every frame, which repaints every
    frame;
  - the children counter-scaled, which fixes the children but not the radius, shadow or border;
  - a layout-animation library, which corrects radius and shadow only under the conditions its own
    docs name (look them up for the project's library), and never a border;
  - the size itself, where one of the two exceptions below allows it.
- **A thumbnail that opens into a larger image** is one translate-plus-scale transform:
  `behaviors.md` `image-zoom`.
- **Two exceptions may animate a size**, where a transform would distort the content:
  - *A container animating to its content height*: an accordion, a field that grows with its text, a
    view-swap container. Three methods are accepted, and all three cost layout on every frame: grid
    rows (`../types/web.md`, "Expand to content height"), CSS `interpolate-size`, and a measured
    pixel height. A content swap needs the measured height, because `auto` to `auto` never animates.
    To measure, read an inner wrapper that carries the padding, never the box whose height is
    written; keep the height automatic until the first real measurement; clip the overflow. Never
    animate to an unmeasured height by any other route, nor to a fixed number, which clips the
    content once the user enlarges the text. Controls under the swapped content move with the resize
    on the same transition, or sit outside the clipped container.
  - *An element out of flow whose children do not re-flow* (positioned at their own size and
    clipped): a tab or segmented indicator, or a menu viewport resizing to its content's measured
    size. Nothing around it re-flows, but it still runs on the main thread and can hitch under heavy
    work.

  A resize done one of these ways is not a finding; any other is graded by how often it happens
  (`performance.md` `swap-down-a-tier`).
- **A clip** (an inset rectangle that eats in from each side) is a strong reveal tool: reveal on
  scroll, a hold-to-confirm fill, a tab highlight, a comparison slider (`behaviors.md`
  `comparison-slider`).
- **A translate in percent** moves by the element's own size, so an element of unknown height can
  slide fully out of view. Prefer it over a fixed pixel distance for an element that leaves the view
  completely; panels that replace each other in one container are `behaviors.md` `view-swap`.
- **A percent translate clears a clip only when the element sits flush at the clip edge.** Inside a
  clipping container, which clips at its padding edge, travel the element's own size, plus its gap
  to the clip edge on the exit side (its margin, the container's padding, or half the leftover space
  for a centered child), plus how far its shadow or outline reaches past its border edge. Write the
  distance as a `calc()` from the same custom properties that set the gap, never a magic percentage
  such as 110% or -150%.
- **A settled element rests at `none`**, never at an identity value or on a held fill: the reason and
  the pattern are `behaviors.md` `section-entrance`.
- **A card that turns over to show a second face** is the `card-that-flips` recipe in
  `/user-interface:write-css`.
- **Animated SVG** is drawn under one fixed `viewBox`, with its animation values in `viewBox` units:
  [`svg.md`](svg.md).

**Audit: Important.** A one-axis scale that visibly stretches corners, shadow, border or children.

## Physicality: `physicality`

- **Never enter from `scale(0)`.** Elements should always have a visible shape: start at
  `animation.scale.enter` (or `animation.scale.enter_small` for small elements) with `opacity: 0`,
  and settle to full scale and opacity. A start near `animation.scale.enter` keeps a shape, and so
  does one as low as 0.9; nothing in the physical world appears from nothing.
- The start scale sets how noticeable the entrance is, and nearer 1 is subtler: small or frequent
  elements start at `animation.scale.enter_small`, the rest at `animation.scale.enter`.
- An element scaling up from nothing reads as a glitch; real objects always have a visible shape.
  The same goes for a toast that travels the full viewport height to arrive. Travel distances stay
  small (`animation.travel_px.medium` to `animation.travel_px.large`) unless the element really is
  coming from off-screen, like a drawer.
- **Make scaling origin-aware.** Anchored surfaces (popovers, dropdowns, tooltips, menus) scale
  from their trigger, not from center, because a shared origin creates continuity: set
  `transform-origin` to the trigger side. A modal centered in the viewport, the usual case, stays
  centered (`behaviors.md` `modal`). The popover recipe in `/user-interface:write-css` shows the
  CSS, and `behaviors.md` `popover` the behavior.
  - Content aligned to an edge that scales in or out sets `transform-origin` at that edge, because
    the default origin is the center. Name the physical side (left or right), since the property
    takes no logical keywords, and flip it under right-to-left the way
    `/user-interface:write-css`'s motion recipes do.
  - An SVG part does not turn or scale about its own center by default. Hunt for one that swings
    away from its place; the fix is the section on rotating or scaling an SVG part about its own
    center in `/user-interface:write-css`.
- **Paired elements share timing.** Modal + overlay, drawer + backdrop, tooltip + arrow: if they
  move as a unit, give them identical duration and easing. Mismatched timing reads as broken. A
  modal at 300ms over a backdrop at 150ms reads as two unrelated things happening near each other.
- **Press feedback** (the scale, its limits, and which controls skip it) is `behaviors.md` `press`.
- **Enter and exit along the same path.** A panel that slides in from one edge leaves through that
  edge.

**Audit: Important.** An entrance from `scale(0)`, `scale: 0` or `initial={{ scale: 0 }}`, or a
small element arriving from `translateY(100vh)` or `translateY(100%)`. A piece of split text rising
inside the line that clips it (`behaviors.md` `text-reveal`) is not one. A toast, drawer or sheet
that enters from the screen edge it is anchored to by its own height (`translateY(100%)`) is not one
either: a percent resolves against the element's own box.

**Audit: Important.** An overlay and its content (a dialog and its backdrop, a drawer and its
backdrop) with different durations or easing.

## Easing: `easing`

The curves are the `out`, `in`, `in_out` and `drawer` entries of the resolved `animation.easing`,
each four cubic Bezier control points; map them to the stack's own easing form. Below, `ease-out`
means the `out` curve, an accelerate curve means `in`, and `ease-in-out` means `in_out`. A drawer or
sheet takes `drawer`; anything else takes `out`.

A **permanent exit** removes the element for good: it unmounts, or the user dismisses it (a dialog
answered or closed, a toast dismissed, an item deleted). The test is whether the control that
opened the element can close it again while it is open (a menu button, a popover trigger, a drawer
toggle, an accordion header): if it can, the element is toggled, not removed, and it leaves on the
curve it entered with, even when the framework unmounts it on close.

1. **Element entering or exiting the screen** (modal, dropdown, toast, tooltip) → `ease-out`. The
   fast start reads as instant response to the user's action. A permanent exit is the exception in
   item 5.
2. **Motion that begins and ends on screen** takes its curve from its cause:
   - It directly answers the user's own action (a tapped view swap, an expanding panel, a tab
     indicator sliding to the tapped tab) → `ease-out`.
   - The user did not cause it (a layout shift, a data-driven reorder) → `ease-in-out`. Natural
     accelerate-then-brake motion.
   - It rotates in place (a chevron, a dial) → `ease-in-out`, whatever the cause.
3. **Color or shadow change** (on hover, or when something becomes selected, checked or active) →
   `ease` (or a soft ease-out), `animation.duration_ms.hover`.
   - The keyboard focus indicator takes no transition: it appears at once.
   - Rows the pointer sweeps across (a menu, a command list, a sidebar, a dense table) change
     highlight instantly, unless the project's library sets a row transition. A design system's own
     row fade under the 100 ms floor in `duration` is not a finding.
4. **Constant-speed motion only** (marquee, spinner, progress-as-time) → `linear`.
5. **`ease-in` alone → almost never.** The slow start delays feedback and feels sluggish. A
   permanent exit (a modal closing, a toast dismissed) accelerates away on an accelerate curve from
   the ease-in family; a panel that leaves but stays nearby, such as a drawer, exits on the standard
   curve it entered with.

- **Never ease-in on entrances or on-screen motion.** `ease-in` starts slow, which delays the
  movement at the exact moment the user is watching for a response to their click. A dropdown with
  `ease-in` feels slower than the same dropdown with `ease-out` at the same duration. A permanent
  exit is the one exception: it accelerates away on a custom accelerate curve (`in`), never the bare
  `ease-in` keyword, and stays short, because a slow-starting exit can still read as lag. An
  explicit request for an exit that accelerates away is honored with `in`, and the reply warns
  that its slow start can read as lag.
- A project that wants its permanent exits to ease out points `animation.easing.in` at the `out`
  values. That also changes what an explicit request for an accelerating exit gets.

Built-in CSS keywords (`ease-out`, `ease-in-out`) are usually too weak to feel intentional. Use
custom curves: a good default for enters is the `out` curve; use the project's easing tokens when
they exist. Stronger curves feel snappier and more designed; start around cubic/quart and adjust by
eye. When an animation is reported as flat, try a stronger curve from the same family before
changing the duration or adding effects. The library is the resolved `animation.easing_library`:
under `out` (enters, toggled exits, and on-screen motion that directly answers the user's action)
and under `in_out` (the rest of item 2), the curves `quad`, `cubic`, `quart`, `quint`, `expo` and
`circ`.

Ease-out works for enters because its fast start delivers immediate visual feedback: the element
"jumps" toward its destination, then settles. Ease-in inverts that and back-loads the movement,
which is why the same duration feels slower and sluggish.

`linear` is only for constant-rate motion: marquees, tickers, and time visualization (a
hold-to-delete progress ring should be linear because it *is* time). The Web Animations API runs on
`linear` when no easing is given, so name the curve there.

Need a curve that is neither configured nor in the library? Take one from an established easing
collection rather than inventing control points, and name it as a default. The library holds no
accelerate family; for another exit curve, read [Material's easing
section](https://m3.material.io/styles/motion/easing-and-duration/applying-easing-and-duration)
live.

When a fast element looks static on ease-out and a spring's bounce would clash with nearby text, a
cubic Bezier whose last y control value sits above 1 overshoots without a spring. Choose that value
by the pixels it overshoots over the actual travel, checked by sampling the curve, since a value
barely above 1 overshoots by under a pixel.

A keyframe animation's timing function runs once in each interval between stops, so a decelerating
curve slows into every stop, and a curve on the last stop does nothing. For one continuous movement
use two stops, a transition, curves set on purpose per stop, or the Web Animations API with the
easing on the effect.

**Audit: Important.** `ease-in` (not `ease-in-out`) on an entrance or on-screen motion, in a
`transition`, an `animation`, a library's `ease` prop or a utility class.

**Audit: Important.** `ease-in` or an accelerate curve on an exit that is not permanent: a menu,
drawer or popover that its trigger can close while it is open leaves on the curve it entered with.

**Audit: Suggestion.** On a deliberate animation where a custom curve belongs:

- a built-in keyword curve, `linear` included when the motion is not constant-rate;
- no curve at all, which gets the mechanism's own default (CSS `ease`, the Web Animations API
  `linear`, a utility framework's own);
- the bare `ease-in` keyword on a permanent exit instead of an accelerate curve.

**Audit: Suggestion.** One animation-level curve on a keyframe animation with more than two stops
that is meant as one movement.

**Audit: Suggestion.** An exit that both fades and moves, where the element is still clearly visible
when the movement ends. Read the opacity at that moment, and fix the fade's curve before its length.

Not findings: a hover, color or shadow change on `ease` (item 3), constant-rate motion on `linear`
(item 4), and the gentler curves `personality` allows.

## Duration: `duration`

The limits are the roles in the resolved `animation.duration_ms`. Each is the longest the role
allows, not a target.

| Role | Covers |
|---|---|
| `press` | press feedback |
| `small` | tooltips, small popovers |
| `hover` | hover feedback, and color or shadow changes when something becomes selected, checked or active |
| `medium` | dropdowns, menus, selects, and any other UI transition |
| `large` | modals, dialogs, toasts |
| `drawer` | drawers, sheets |
| `page` | page-level and full-screen transitions |

Two keys in the same map are not roles. `hold` is the hold-to-confirm timer (`behaviors.md`
`hold-to-confirm`): the fill lasts as long as the user has to hold, and letting go ends it, so no
role or ceiling applies to it. `ceiling` caps the motion that may run past every role (below).

- **UI animations stay within their own role**: for one element that is at most
  `animation.duration_ms.large`, or `animation.duration_ms.drawer` for a drawer or sheet. If it
  feels slow, it is slow: cut duration before anything else. Past its role the user is waiting for
  the interface to finish performing before they can act. A project that sets a role longer or
  shorter is held to its own value. Page and full-screen transitions take `page`.
- **Exits run faster than enters**, at most `animation.duration_ms.exit_factor` of the entrance. The
  user has already decided to leave; don't make them wait. This governs an element that leaves on
  its own: the two sides of a view swap's crossfade share one duration (`behaviors.md` `view-swap`).
- **Bigger elements and longer travel get more time**; a full-screen sheet or a very steep curve can
  justify more than a tooltip. A 500ms fade on a dropdown can't. Duration and easing move together:
  settle the curve first, then tune the duration, because the right duration depends on the curve.
- Hover transitions: `animation.duration_ms.hover` feels native; 400ms feels laggy.
- Small, frequent interface motion sits near the short end of its role; a shorter dropdown feels
  more responsive than a longer one. Movement rarely goes below about 100 ms, the low end of what
  people perceive as motion; color and opacity feedback may run shorter. Motion that still feels
  slow at the short end of its role is removed, not trimmed further.
- Explanatory and marketing motion may run longer than any role, but a single transition stays
  within `animation.duration_ms.ceiling`, and one longer than `animation.duration_ms.page` takes a
  steep curve. Exempt from the ceiling: a multi-step explanatory sequence, a loop, the settle of a
  spring or of a bounce or elastic effect, and the hold-to-confirm fill.
- Perceived speed matters as much as real speed: a snappy 180ms dropdown makes the whole app feel
  faster. A spinner that feels slow even though load time is fixed: speed it up when it turns
  slower than about one rotation every two to four seconds, because perceived speed counts even
  when the measured time is unchanged. Do not push it toward several rotations a second: on a wait
  of unknown length a moderate speed felt shorter than a very fast one. Pointer: see
  [Ding and Kyung, "Optimizing Animation Speed"](https://doi.org/10.1093/jcr/ucaf037) and
  [Söderström, Bååth and Mejtoft](https://doi.org/10.1145/3232078.3232092).

Source of the 100 ms floor:

- **Pointer**: Nielsen Norman Group, "Executing UX Animations: Duration and Motion Characteristics",
  <https://www.nngroup.com/articles/animation-duration/>
- **As of**: 2026-12-13
- **Recheck trigger**: the article changes the duration it gives as the low end of perceivable
  motion.

**Audit: Important.** A duration over its resolved role with no stated reason, on product UI (at
the defaults, `duration-500`, `duration: 0.5` or `0.6s` on a dropdown or a modal), or a
`transition` with a long `delay`. A hold-to-confirm fill is not one.

**Audit: Suggestion.** An exit longer than `animation.duration_ms.exit_factor` of its entrance, or
louder than it (a full-height slide where a small nudge would do). One side of a view swap's
crossfade is not one.

**Audit: Suggestion.** On a marketing route, a single transition over
`animation.duration_ms.ceiling` that the ceiling's exemptions do not cover.

## Worked example, two dropdowns: `dropdown-example`

Two menus open from the same button. The bad one opens in 0.4s with `ease-in`, scales up from
`scale(0)`, and grows from its own center. The good one opens in 0.2s on a strong ease-out curve,
from `scale(0.95)`, out of the trigger.

The good one feels better for three reasons. `ease-out` is fast at the beginning, so it feels
snappy. `scale(0.95)` keeps a visible shape, where `scale(0)` makes the menu appear out of nothing.
And `200ms` is enough for a dropdown the user opens occasionally, with no reason to slow the user down.

## Springs: `springs`

Use a **spring** instead of a curve when motion is gesture-driven or interruptible (drag-to-dismiss,
sheets, anything that follows a finger). Springs preserve velocity when interrupted; CSS keyframes
restart from zero. The default spring and when to add bounce are `gestures.md`
`spring-parameters`, which also maps springs to two parameters for any library.

Reach for a spring instead of a fixed duration when the motion follows a drag with momentum, an
element should feel alive, the user can interrupt or reverse a gesture, or a decorative value
follows the pointer. A spring has no fixed duration; it settles from its parameters and keeps its
velocity when retargeted. Parameters, velocity hand-off and drag details are in `gestures.md`.

A decoration that follows the pointer fades in when the pointer enters and out when it leaves, on
`animation.duration_ms.small`, or `animation.duration_ms.hover` for one that shows only on hover.
Where it should not show on touch, gate it as `pointer-gating` says.

CSS has no real spring. `linear()` with many points can copy a spring's curve, but it runs for an
authored duration; as a transition it retargets from the current value when interrupted and carries
no velocity into the next change. Keep it to motion that plays through uninterrupted: gesture-driven
or interruptible motion takes a real spring (`gestures.md` `interruptible`). The stand-in curve
stays `animation.easing.spring_stand_in`; the `linear()` recipe is `spring-curve-from-linear-stops`
in `/user-interface:write-css`.

## Interruption and exit: `interruption-and-exit`

- **Interactive state gets CSS transitions; one-shots get keyframes.** Transitions retarget
  smoothly when the user reverses mid-animation (open → close while still opening); keyframes
  restart and look broken. Reserve `@keyframes` for enter sequences and loaders that always run to
  completion.
- **Retarget, do not restart.** Anything the user can trigger twice in a second (a toggle, a toast
  being added) uses motion that continues from its current value; a keyframe animation that
  restarts from its first frame is wrong there. A drawer closed while it's still opening jumps to
  fully open and then plays the close. A toast stack that re-runs its entrance whenever a sibling
  is added flickers. Transitions and springs retarget from wherever the element currently is.
- **The input decides the state, not the animation.** State, focus and data change when the user
  acts. An animation-end callback or a timer sized to a duration never sets them: every new input
  cancels what is still pending, and an unmount that waits for an exit checks first that the element
  is still meant to be closed.
- **A view transition does not retarget.** Starting another skips the running one to its end state,
  and while it runs its scope ignores input: the whole page for a document-scoped transition, only
  the element for an element-scoped one, whose support is read from [its compat
  entry](https://developer.mozilla.org/en-US/docs/Web/API/Element/startViewTransition#browser_compatibility).
- Put on the human list: "open and close each drawer, menu, and accordion as fast as you can, watch
  for jumps, and check that it settles in the state of the last press".
- **Asymmetric timing where the user is deciding.** A deliberate phase (holding to confirm a
  destructive action) is slow and linear, because it is progress; the system's response on release
  is fast.
- Exit-and-enter should be asymmetric: an exit is departure, not an entrance played in reverse. It
  takes the entrance's path, runs shorter (`duration`) and is quieter; its distance and curve are
  `behaviors.md` `exit`.
- **Exits exist.** An element that animates in and then vanishes instantly severs the spatial
  context the entrance built. In a component framework the cause is usually conditional rendering
  with no presence wrapper: the node unmounts before any exit can play.
- **A closing overlay lets go of the pointer.** Its backdrop takes `pointer-events: none` as soon as
  it starts to close, so a press on the page under it works while the backdrop is still fading. The
  closing panel lets go too, unless the user can grab it back mid-close (`gestures.md`
  `interruptible`). The press that closes the overlay is spent on closing it and never also activates
  what lies beneath. This covers hand-rolled and library overlays; the native dialog recipe in
  `/user-interface:write-css` needs no change.
- **Masking a crossfade that will not settle.** When two overlapping states stay visible however
  the easing and duration are tuned, a small blur during the transition blends them into one
  perceived change. Keep it small: blur cost grows with radius and area (`performance.md`).

A transition interpolates from wherever the element currently is toward its newest target:
interrupt it and it retargets from the live position, taking only as long as the remaining distance
needs. A keyframe animation plays a fixed timeline from frame one; interrupt it and it snaps back to
the start and replays.

Illustration (CSS):

```css
/* Interruptible: hitting close mid-open reverses from the current position */
.side-panel { transform: translateX(100%); transition: transform 240ms var(--ease-out, ease-out); }
.side-panel[data-open] { transform: none; }

/* Not interruptible: closing mid-open replays or jumps */
.side-panel[data-open] { animation: panel-in 240ms var(--ease-out, ease-out) forwards; }
```

Hunt for: an in-progress flag that returns early, a trigger disabled while something moves, and an
end handler or a duration-sized timer that sets state or moves focus.

**Audit: Important.** Motion that restarts or locks where it should retarget. Rapidly-triggered or
gesture motion is interruptible: transitions or springs that retarget, not `@keyframes` restarting
from zero. Any of:

- `@keyframes` or `animation:` on anything with an open and closed toggle (drawers, accordions,
  toggles, tabs, toasts);
- a view transition driving a toggle, tab or open/close control inside its scope, except the
  whole-page theme crossfade that the `theming` concern's section 10 allows;
- a key or identity that changes on the toggle, so the element remounts and replays its entrance
  even on a transition or a spring. Keep it mounted and change its state (`../types/web.md`, "Layout
  changes keep each element's identity"); one key per view in `behaviors.md` `view-swap` is correct;
- gesture-driven motion (drag-to-dismiss, sheets) on a fixed-duration tween instead of a spring.

Not a finding: enter and exit keyframes keyed to the open state, when the component library's
presence waits only on CSS animations (look it up for the project's library). Where it waits for a
transition too, prefer the transition.

**Audit: Important.** State, focus or data that changes in an animation-end callback or in a timer
sized to a duration, or an exit's end handler that unmounts without checking the current state. A
control that ignores input while it moves is Blocking.

**Audit: Important.** An entrance with no exit: a conditionally rendered element with an exit
defined but nothing that keeps it mounted while the exit plays (an animation library's exit with no
presence wrapper of the kind that library needs, so the exit is silently dead), or CSS enter
keyframes with `display: none` on close.

**Audit: Suggestion.** A transition declared only in a hover, open or pressed selector, so the way
back snaps. Declare it on the base rule; the state selector may still set its own timing (the
`motion-tokens` rules in `/user-interface:write-css`).

## Page load: `page-load`

**Don't animate initial page load state.** Anything that's simply sitting in its resting position
when the page appears has no reason to play an entrance: save the motion for state changes the user
causes afterward. A tab indicator that slides into place on first render, an icon that plays its
swap animation on mount, a sidebar that animates open on every navigation. Nothing the user didn't
cause should move when the page appears. A genuinely first-run entrance, like a staggered hero,
keeps its entrance; how to suppress the rest in a stack, and what an entrance on server-rendered or
static markup runs on, is in `behaviors.md` `first-paint`. The other exception is a small ambient
decoration on the terms of [marketing pages, section
2](../types/web/marketing-pages.md#2-motion-follows-the-visitor).

**Audit: Important.** An element present at first paint that plays an entrance on mount: a toggle,
tab or icon swap that animates in on load, or a shared-layout indicator that animates from `0,0`.

## Stagger: `stagger`

Stagger the entrance of a group the user sees occasionally. Eight items entering at once read as a
flash; staggered at `animation.stagger_ms.interval` they read as arrival. A 150ms stagger across
twelve items makes the user wait two seconds for a list. Cap the total: the last item starts no more
than `animation.stagger_ms.max_total` after the first. Clamp the stagger index at `max_total`
divided by `interval`, so every later item starts with the last staggered one. When the project sets
no stagger of its own, write `animation.stagger_ms.interval`. Stagger is decoration: it never blocks
interaction while it plays, and a list the user scrolls past all day does not stagger.

How a stagger fits with the other elements moving on the same event is `choreography` below. The CSS
is the `stagger-delay-from-child-position` recipe in `/user-interface:write-css`.

**Audit: Suggestion.** A list or grid stagger interval over `animation.stagger_ms.interval_max` (or
over the project's own stagger); a last item that starts later than
`animation.stagger_ms.max_total` after the first; a group entering all at once where a short stagger
belongs. The larger offsets of a section entrance (behaviors.md `section-entrance`) and the word
offsets of a text reveal (`text-reveal`) are not this finding.

## Choreography: `choreography`

Applies once two or more elements move on the same event. The work is mostly subtraction: drop
moving parts, then run what is left in parallel unless the order means something.

1. **Give every moving element a role** before choosing any timing. The lead is the one thing the
   user must notice: it moves first, furthest and longest. Support follows with smaller, shorter
   motion. Decoration (badges, accents, dividers) only fades, or stays put. Everything else is
   static, including a container whose content animates. Two candidates for lead is a hierarchy
   problem in the design; say so instead of solving it with timing.
2. **A container enters once.** A panel that slides in brings its content with it; its children
   do not also stagger in.
3. **Pick a relationship for each pair of moving parts:**
   - *Together* (the default): parts of one object or one moment start at once, and so does any
     pair whose order carries no meaning. An element leaving a group stops taking up space when it
     starts leaving, so the neighbors slide into its slot during the exit (behaviors.md
     `group-exit`); a view swapped inside one container crossfades the same way (behaviors.md
     `view-swap`).
   - *Overlap* (a stagger, `stagger` above): order means something (reading order, cause and
     effect) and showing both at once would not look broken.
   - *Sequence*: showing both at once would look broken, such as two dense views in a container
     resizing on both axes (behaviors.md `view-swap`), one element visibly passing through another,
     or a drawing whose second stroke is the effect of the first. Parallel movements that cross or
     crowd each other read as noise. Start the second part slightly before the first ends
     so the handoff reads as one gesture. An item that drops into a container is the worked case:
     behaviors.md `drop-into-container`.
   - *Carry*: when a child's own path cannot be controlled (a shared-layout transition), move its
     parent and the child travels with it, as the dropped item does with its container.
4. **Stagger by importance, not by index alone.** Order follows importance (usually, but not always,
   the DOM order; a heading and its first paragraph can share one beat). Vary distance and duration
   by role, not only the start time: a group whose items all travel the same distance on the same
   curve reads as mechanical. The interval stays within `stagger` above; easing the delays so they
   shrink toward the end of the group reads more natural than equal gaps. Direction follows reading
   order, or radiates from the point the user acted on.
5. **One timing family per component.** The container and its inner parts share a duration role and
   an easing family, set once (one shared token or config); inner content may take a lighter curve
   of the same family.
6. **Hook each secondary effect to a point in the lead's motion** (when it starts, lands or
   settles), on the event that causes it, rather than to a delay picked by eye. Accents land with
   the lead's arrival. When several accents share that moment, the most important lands first and
   the rest follow close behind. When the same action repeats with its setup already in place, it skips the
   buildup and plays at once. When it repeats with the sequence already at its end state, the press
   feedback acknowledges it (behaviors.md `press`) and resets when the interaction ends.
7. **Fit the timing to how much changed.** A container resizing by a large amount needs its
   full duration and a small resize much less, within the same role. A small element can carry
   more spring bounce than a large one, because overshoot is a fixed share of the distance moved;
   both stay within `animation.spring.bounce.playful_max`. With only a few states, tune each
   transition by hand rather than deriving one formula.
8. **Direction and exit.** Forward moves content one way and back the other; switching between
   sibling menus slides in from the side where the newly chosen trigger sits. A group leaves all at
   once, with no reverse stagger, along the path it entered by (`exit` in behaviors.md).
9. **Interruption.** A re-trigger mid-sequence stops every animation still running before starting
   the next, and gives every moving part a target in the new state, its rest pose when the state
   does not move it; never stack them. Anything that resumes afterwards (an idle loop) waits until
   every reset animation has finished. Input is never held until a buildup finishes (`stagger`
   above). Rapid switching must never leave two views mounted.
10. **Attention loops.** An idle hint that invites interaction holds off for several seconds at
    first, repeats rarely, stops during interaction, and restarts once the reset completes. When a
    loop has to stop by itself or offer a pause control is behaviors.md `looping`; under reduced
    motion it follows `reduced-motion` below.
11. **Reduced motion collapses the choreography**: no delays, no movement, the group appears
    together with at most an opacity change. When the sequence itself explains something, cut
    from one frame to the next with no motion in between.

Before writing code, write the timeline: each moving element, ordered by when it starts, with its
role, start, duration, motion and relationship, then the elements deliberately left still and why. Pick
the lightest tool that expresses the relationships (`cheapest-tool`); an imperative timeline API is
for several elements coordinated across several events, never for a plain stagger. How the stack
expresses each relationship is a run-time lookup in the stack's current documentation.

Morph only between two states of one object, where an element that persists through both, such as
the container, connects them. Never morph between unrelated elements.

**Audit: Suggestion.** A container that animates its own entrance while its children also stagger
in; a staggered group whose lead, support and decoration all share one distance and curve; a group
exit that staggers in reverse; a sequence that waits for one part to finish where the parts could
run together; two or more elements that make lead-sized moves on one event and cross or crowd each
other (parts of one object moving together are not this finding). An icon swap that plays a short exit first, within the limit behaviors.md `icon-swap`
gives, is accepted.

## Reduced motion: `reduced-motion`

The floor is `../principles.md` ("Motion is optional"): under a reduced-motion setting, remove
movement (sliding, scaling, resizing by an animated height or width, layout animation that moves
neighbors, parallax, springs, overshoot, animated blur) and keep only short opacity or color changes
that help the reader follow a state change. `prefers-reduced-motion` is honored: keep
opacity/color, drop movement; disable decorative-only motion entirely. Without the check,
movement-heavy UI triggers vestibular symptoms for some users.

Motion can make people sick. `prefers-reduced-motion: reduce` means **remove the movement, keep the
meaning**: a modal that scales in becomes one that fades in; a sidebar that slides becomes one that
fades; a multi-step form that slides crossfades instead. Never zero out feedback entirely.

- **Respect `prefers-reduced-motion`: always.** Every animation you add gets a reduced-motion path.
  Ship the reduced variant with the animation, never as a follow-up.
- Build the state change first and add movement only when the user has not asked to reduce
  motion, instead of stripping it afterwards. If the project's animations run through shared
  keyframes or duration tokens, make the swap there. The CSS is the `reduced-motion-swap` recipe in
  `/user-interface:write-css`.
- **Pointer tracking stays**, because the user is producing that movement. On release, drop momentum
  and bounce and add no position settle; a short opacity or color change carries the outcome.
- The blanket `* { animation: none !important; transition: none !important; }` is a finding, not a
  fix. It removes the fades that tell the user something happened.
- **Autoplaying video**: don't autoplay under `reduce`; show controls. For video, a reduced-motion
  path means offering a play button instead of autoplaying.
- **Animated GIF/AVIF**: `<picture>` with a `media="(prefers-reduced-motion: no-preference)"` source
  and a static `<img>` fallback.
- **Looping animation**: pause it on a representative frame, not frame 0: `animation-play-state:
  paused; animation-delay: -0.4s`.
- **Smooth scrolling** is opt-in under `no-preference`, not opt-out under `reduce`; the CSS is the
  anchor-target recipe in `/user-interface:write-css`.
- Avoid large moving backgrounds, slow looping oscillations and abrupt brightness jumps even without
  the setting. Apple's guidance for its immersive platform warns against movement that repeats at
  around 0.2 Hz, about one cycle every five seconds. That is that platform's figure, not a floor for
  the web. The one exception is ambient motion on a small element of an illustration, on the
  terms of [marketing pages, section
  2](../types/web/marketing-pages.md#2-motion-follows-the-visitor); never a background, a full-bleed
  layer or a large area.
- A flicker or blink also has a hard limit that holds with motion allowed:
  [accessibility, section
  18](../types/web/accessibility.md#18-nothing-flashes-fast-enough-to-cause-a-seizure).
- SVG's declarative animation ignores this query and needs its own guard (`cheapest-tool`).
- How the stack reads the setting (a media query, a platform accessibility API, a library hook) is
  a lookup for the stack's own docs. In script, read it with
  `window.matchMedia("(prefers-reduced-motion: reduce)")` at start, subscribe to its `change` event,
  and unsubscribe on teardown. Guard an animation that plays at first paint in CSS instead, because
  script can run after it has started.
- Where an animation library has an app-wide reduced-motion setting, set it explicitly to follow the
  OS setting rather than leave it at the library's default, which its own documentation states.
  Check what that setting turns off, and guard any size animation it leaves running.

Source of the 0.2 Hz figure:

- **Pointer**: Apple Human Interface Guidelines, "Motion", the visionOS section,
  <https://developer.apple.com/design/human-interface-guidelines/motion>
- **As of**: 2026-12-13
- **Recheck trigger**: the page drops or changes the frequency.

Verify with the browser's rendering tools, emulating `prefers-reduced-motion: reduce`. The common
failure is a "reduced" variant that still moves because one transform lives in a shared class.

**Audit: Blocking.** Large movement (a slide, a scale-in of a panel, parallax, a full-screen
transition, an autoplaying video or animated image) with no `prefers-reduced-motion` handling or
library equivalent anywhere in the file or the tokens.

**Audit: Important.** Smaller movement with no reduced-motion handling; a reduced variant that still
moves; reduced motion done with the blanket rule that removes every fade; an infinite loop or
`scroll-behavior: smooth` that ignores the setting.

## Pointer gating: `pointer-gating`

Hover motion runs only where a precise pointer can hover: touch screens fire a hover on tap and
leave it stuck. **Gate hover animations to real hover devices.** Touch devices fire hover on tap.
Wrap hover motion in `@media (hover: hover) and (pointer: fine)`. Press feedback needs no gate,
because a press is real on touch. Touch and small-screen behavior, and the finding for an ungated
hover, are the `touch` concern (`../types/touch-web.md`).

A utility framework's hover variant may gate only half of that query: read what the project's
version compiles to, in that framework's own documentation, and add the `pointer: fine` half where
it is missing.

Hover motion doesn't make the target run away. An element that translates or scales on hover moves
its own hit area. At the edge, the cursor falls off, hover ends, the element returns, hover starts
again: a flicker loop. Keep the hovered element still and animate a child, so the hit area never
moves. A hover scale on something that isn't clickable is a false affordance; remove it. Hover
scale stays at or under `animation.scale.hover_max`.

**Audit: Important.** `:hover { transform: translateY(…) }` or a hover `scale` above
`animation.scale.hover_max` applied to the hovered element itself, or a hover scale on an element
that isn't clickable.

## Personality: `personality`

Match motion to the component's character: a playful product can be bouncier; a professional
dashboard is crisp and fast. The balance of opacity against height in a list where items enter and
leave has no formula: adjust until it feels right, then check again later.

**Motion character is a brand decision**: the tempo, whether motion overshoots or settles, and how
much it bounces. Make it once, at the system or theme level, from the project's brand direction. When
neither the request nor the repository gives one, stop and ask what the product should feel like
before you settle any of the three, even when you are asked to decide them; put your recommended
answer beside the question.

On marketing and brand surfaces, and in rare key moments, motion may go past the duration roles
(`duration` sets the ceiling). In product UI its character chooses only within the roles. One
published way to split the two: [Carbon, Motion
overview](https://www.carbondesignsystem.com/building-blocks/foundations/motion/overview).

**Gentler curves**, a taste default. Two entrances may leave the strong `out` curve, and neither is
the keyword-curve finding in `easing`:

- a notification toast, on `ease`, within `large`;
- a large panel, or one replayed several times while its content moves, on `ease` or
  `animation.easing_library.out.quad`.

**Audit: Suggestion.** In a tree-scope audit, near-identical curves or durations that serve one
role: merge them into one token. Durations that differ because the elements differ in size are not
this finding.

**Audit: Suggestion.** In a tree-scope audit, a bounce above `animation.spring.bounce.default` with
no playful or physical reason (`gestures.md` `spring-parameters`). A moment at the rare tier is
exempt.

## Feel check: `feel-check`

An agent can build the animation you ask for, but it cannot tell you whether the result feels good.
Motion correctness can't be proven from code, so that judgment stays with a person.

When the result depends on feel that code cannot settle (a crossfade, a spring's bounce, an
entering list), say so and name the check instead of guessing a value:

- Play it at two to five times its duration, or step through it frame by frame in the platform's
  animation inspector, to see whether coordinated properties stay in sync, the element scales from
  the right point and the easing ends cleanly. Animation feels off and you can't say why: screen-record it and scrub frame by frame;
  details invisible at full speed show up. Scrubbing is also how to find the one thing that feels
  off in an animation someone else built. To hand that frame to an agent, capture its state with
  `/app-control:drive capture --kind animation` (if enabled).
- **Matching a reference.** Watch it at full speed, then at `animation.inspect_playback_rate`. List
  the animated properties, the curve or spring and its bounce, the duration, the entrance against
  the exit, how content tracks its container, and which elements move differently; write that as the
  timeline `choreography` describes, and name the target feel. Record the reference as the fixed
  baseline, capture each build the same way, and compare both at full speed and at
  `animation.inspect_playback_rate`. How to capture is the frame-capture reference of
  `/user-interface:audit`, or `/app-control:drive capture --kind animation` (if enabled).
- **Judging a difference between two versions.** Show both at full size in the same surroundings and
  flip between them in place with an instant swap, playing motion one version at a time. For a
  detail a few pixels wide, zoom in on it first. The switcher `/prototype:explore-directions` (if
  enabled) builds does this.
- Judge motion on a release or production build, on a mid-range phone. A development build drops
  frames the shipped one does not.
- Put on the human list: "open each animated surface on a mid-range phone and watch the first
  frame", and "in the browser's animation panel, slow playback to `animation.inspect_playback_rate`
  and watch each enter and exit
  for a jump at the start or the end". Report these as checks to run, never as verified.
- The browser's playback control slows declarative motion. Motion a script times from its own clock
  or timers can keep full speed: slow that with a page clock installed before the page's scripts run,
  or step it with a capture.
- Test gestures on a real device, not an emulator or a laptop trackpad.
- Put on the human list: "look at each new animation again on a later day, and remove the ones
  that grow annoying through daily use". Details that go unnoticed are the goal; users should
  finish their task, not admire the transition.

## Never ship: `never-ship`

| Never | Instead |
|---|---|
| Animating every property at once | Name the exact properties |
| An entrance from scale zero | Scale near `animation.scale.enter` with zero opacity |
| Ease-in on an entrance or on-screen motion | `out`, or `in_out` for on-screen motion the user did not cause; `in` for a permanent exit |
| Motion on a keyboard shortcut or an action used more than `animation.skip_frequency` times a day | No animation |
| A duration over its role with no stated reason | Within the role in `animation.duration_ms` |
| A trigger-anchored popover growing from its center | Origin at the trigger (modals exempt) |
| A restarting keyframe on something triggered rapidly | Motion that retargets from the current value |
| Animating layout properties (width, height, margins, offsets) | Transform and opacity, or one of the two size exceptions in `properties` |
| Ungated hover motion | Gate it to precise pointers |
| No reduced-motion variant | Movement removed, short opacity or color change kept |
| Everything entering at once | A short stagger |

When reviewing existing animation code, check in order: (1) should this animate at all (frequency)?
(2) transform/opacity only? (3) easing matches the enter/move/hover rule? (4) duration within its
own role, with a faster exit? (5) interruptible? (6) origin-aware? (7) reduced-motion path exists?
When several fixes would each work, prefer deleting the motion, then reducing it, then tuning it.
Report findings as a Before/After markdown table.
