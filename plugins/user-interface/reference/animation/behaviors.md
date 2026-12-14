# Animation behaviors

What each common component's motion does, stated as behavior, not code. The project's design
system and motion tokens override everything here, and the roles and curves named below resolve
from the `animation:` config (`catalog.md`, "Easing" and "Duration"). Build each spec in the
project's own stack after looking up how that stack does it; CSS authoring belongs to
`/user-interface:write-css`. A component the project does not have yet comes from a component
library first (`../component-libraries.md`).

All values assume the defaults from `catalog.md`: `ease-out` to enter or leave and `in` for a
permanent exit (`catalog.md`, "Easing"), exits within `exit_factor` of their entrance,
transform/opacity only, and a `prefers-reduced-motion` path for everything. `exit_factor` governs an
element leaving on its own; the two sides of a crossfade in one container share one duration
(`view-swap`). Write each spec in the project's own stack, filling each `{{key}}` placeholder as
[`../values.md`](../values.md) says. The CSS illustrations show the behavior; in another stack keep
the behavior and look up the stack's own form. A rule that ends in **Audit:** gives the severity
`/user-interface:audit` uses for a finding against it.

## Contents

- [Button press: `press`](#button-press-press)
- [Dropdown, popover, menu, select: `popover`](#dropdown-popover-menu-select-popover)
- [Navigation menu with one shared panel: `navigation-menu`](#navigation-menu-with-one-shared-panel-navigation-menu)
- [Tooltip: `tooltip`](#tooltip-tooltip)
- [Modal and dialog: `modal`](#modal-and-dialog-modal)
- [Expand to detail: `expand-to-detail`](#expand-to-detail-expand-to-detail)
- [Drawer and sheet: `drawer`](#drawer-and-sheet-drawer)
- [Toast: `toast`](#toast-toast)
- [Collapsed stack: `collapsed-stack`](#collapsed-stack-collapsed-stack)
- [Accordion and collapse: `accordion`](#accordion-and-collapse-accordion)
- [Group entrance: `group-entrance`](#group-entrance-group-entrance)
- [Section entrance, split then stagger: `section-entrance`](#section-entrance-split-then-stagger-section-entrance)
- [Text reveal: `text-reveal`](#text-reveal-text-reveal)
- [Exit: `exit`](#exit-exit)
- [Contextual icon swap: `icon-swap`](#contextual-icon-swap-icon-swap)
- [Text morph: `text-morph`](#text-morph-text-morph)
- [Number that changes: `number-change`](#number-that-changes-number-change)
- [First paint: `first-paint`](#first-paint-first-paint)
- [Group exit: `group-exit`](#group-exit-group-exit)
- [Inserted row: `list-insert`](#inserted-row-list-insert)
- [View swap in one container: `view-swap`](#view-swap-in-one-container-view-swap)
- [Container transform: `container-transform`](#container-transform-container-transform)
- [Image zoom: `image-zoom`](#image-zoom-image-zoom)
- [Comparison slider: `comparison-slider`](#comparison-slider-comparison-slider)
- [Path morph: `path-morph`](#path-morph-path-morph)
- [Drop into a container: `drop-into-container`](#drop-into-a-container-drop-into-container)
- [Looping animation: `looping`](#looping-animation-looping)
- [Hold to confirm: `hold-to-confirm`](#hold-to-confirm-hold-to-confirm)
- [Shake: `shake`](#shake-shake)
- [Tab indicator: `tab-indicator`](#tab-indicator-tab-indicator)
- [Pointer-follow reset: `pointer-follow-reset`](#pointer-follow-reset-pointer-follow-reset)
- [Scroll reveal: `scroll-reveal`](#scroll-reveal-scroll-reveal)
- [Scroll-driven progress: `scroll-driven-animation`](#scroll-driven-progress-scroll-driven-animation)
- [Drag to dismiss: `drag-to-dismiss`](#drag-to-dismiss-drag-to-dismiss)
- [Crossfade mask: `crossfade-mask`](#crossfade-mask-crossfade-mask)

## Button press: `press`

- Any pressable element scales down slightly on press (`animation.scale.press`) and back on release.
  It is there to acknowledge the press.
- Role `press`, curve `out`. Feedback starts on press-down, never on release.
- Children scale with it, which is what reads as physical.
- No hover gate: a press is real on touch.
- `animation.scale.press` on `:active`, animated over `animation.duration_ms.press` with an ease-out
  CSS transition so a release mid-press glides back instead of snapping. Below
  `animation.scale.press_min` it starts to look cartoonish. The CSS is the press recipe in
  `/user-interface:write-css`; values are written as [`../values.md`](../values.md) says.
- A press too faint to feel fails too. No number marks that end, so it is a check for a person
  (`catalog.md`, "Feel check"), never an audit finding.
- Not every button needs it: dense or high-frequency UI can skip it. Bake an opt-out into your
  Button component, e.g. a `still` prop.
- What may be skipped is the scale, not the pressed state: a button that skips it still shows
  `:active` some other way, such as a color shift, and a button with no `:active` state at all is
  the `forms` concern's finding.
- A disabled control gets no press scale, whether it is disabled natively, by `aria-disabled`, or by a
  disabled fieldset around it.

**Audit: Suggestion.** A press scale below `animation.scale.press_min`. The project's value stands;
the finding names the key and its resolved value.

## Dropdown, popover, menu, select: `popover`

- Opens from opacity zero and a scale near `animation.scale.enter` to full; closes the reverse way.
- Fade + scale from `animation.scale.enter` over `animation.duration_ms.medium`, ease-out,
  **origin-aware**: scale from the trigger, not the
  center.
- Origin at the trigger, so the panel looks like it came out of what was clicked. A dropdown that
  grows from its own center looks detached from the button that opened it. Anchored surfaces scale
  from the trigger side. Viewport-centered modals with no anchored trigger are the exception and
  stay centered.
- Many headless component libraries expose the trigger position as a CSS variable for this; look
  it up for the project's library. The library may also expose the content's measured size, the
  state or attributes its presence waits on to unmount, and the direction a switch between sibling
  panels came from; look those up too. The CSS is the popover recipe in `/user-interface:write-css`.
- Role `medium` (`small` for a small popover), curve `out`.
- A small directional nudge (in from `animation.travel_px.small` above when opening downward) adds
  polish.
  Keyboard navigation *inside* the menu gets no animation: highlight moves instantly.

Worked example, one share menu and two prompts. "the share menu feels janky, make it smoother"
leaves the agent to guess, and it guesses `transform-origin: center; transition: all 400ms
ease-in-out;`: the menu grows out of its own center, detached from the button, over a slow,
symmetric 400ms. "make the share menu origin-aware so it scales in from the trigger, ease-out,
150ms" names the fix, and the agent writes `transform-origin: top left; transition: transform 150ms
var(--ease-out);`: the menu's top-left corner stays pinned under the button and the menu reaches
almost full size within about 65ms on the `out` curve. A fixed origin is right here because no
component library exposes the trigger side; mirror it for right-to-left.

**Audit: Important.** A popover, dropdown, tooltip or context menu with a scale animation and no
`transform-origin` toward its trigger.

## Navigation menu with one shared panel: `navigation-menu`

- One panel stays open while the user moves between sibling triggers, and resizes to the new content
  as a menu viewport does (`catalog.md`, "Properties"). It never closes and reopens between
  siblings.
- An indicator follows the active trigger.
- The content swap takes its direction from the state the component library exposes. Which side the
  new content enters from is `catalog.md` "Choreography", item 8.
- Opening from closed, and closing, are the `popover` behavior.

## Tooltip: `tooltip`

- The popover behavior, faster: role `small`, a scale closer to full (`animation.scale.enter_small`).
  Fast and subtle: fade + scale from `animation.scale.enter_small` over `animation.duration_ms.small`,
  ease-out, origin-aware.
- The critical detail is the **instant-group behavior**: the first tooltip gets a hover delay and
  animation; while one is open, sibling tooltips appear instantly with no delay and no animation.
- A tooltip delay (`animation.delay_ms.tooltip`) stops tooltips firing on incidental mouse travel.
  Track a shared "warm" flag; clear it `animation.delay_ms.group_warm` after the last tooltip closes.
- A hover that starts a larger animation, anything past a plain color or shadow change, fires only
  once the pointer has dwelled for `animation.delay_ms.hover_intent` (a taste default), and leaving
  sooner cancels it. Plain hover styles respond at once, and touch, click and keyboard focus take no
  dwell. A hover that reveals content keeps its own delay instead: the one above for a tooltip, and
  for a menu or other hidden content the range in [Nielsen Norman Group, "Timing Guidelines for
  Exposing Hidden Content"](https://www.nngroup.com/articles/timing-exposing-content/).
- Most primitives have this built in, through a provider mounted once around the tooltips; the
  finding is a provider that's missing or mounted per tooltip instead of once. How the project's
  library names it (a skip-delay setting, an instant state or attribute) is a lookup.

- **Pointer**: Radix Primitives, "Tooltip", API reference `Provider` (`skipDelayDuration`) and
  `Content` (the `data-state` values, among them `instant-open`),
  <https://www.radix-ui.com/primitives/docs/components/tooltip#provider>; Base UI, "Popover", API
  reference `Popup` (`data-instant`), <https://base-ui.com/react/components/popover#popup>.
- **As of**: 2026-10-29.
- **Recheck trigger**: either library renames its delay-skip setting or its instant-open state.

**Audit: Suggestion.** Sequential tooltips that each wait for the delay: a tooltip provider that's
missing or mounted per tooltip instead of once. Or the opposite: a first tooltip that opens on hover
with no delay, well under `animation.delay_ms.tooltip`.

## Modal and dialog: `modal`

- Opens from opacity zero and a scale near `animation.scale.enter`; stays centered (no trigger origin).
- Enter: fade + slight scale-up from `animation.scale.enter`, within `animation.duration_ms.large`,
  ease-out. Exit: the same fade and scale,
  faster (at most `exit_factor` of the entrance), on `in` as a permanent exit. Overlay fades with **identical duration and easing**:
  they move as one unit.
- Role `large` at most, curve `out`, though most modals feel right well short of the limit.
  Closing a modal is a permanent exit, so it accelerates away on `in` (`catalog.md`, "Easing").
- The backdrop fades on the same timing, so both read as one surface. It stops taking the pointer once
  closing starts (`catalog.md`, "Interruption and exit"). The CSS is the dialog recipe in
  `/user-interface:write-css`.
- Avoid: sliding modals in from off-screen, scaling from 0, bounce on a dialog (a dialog is
  already an interruption, and bounce makes it more intrusive).

## Expand to detail: `expand-to-detail`

A card, row or thumbnail opens into its own detail view: the parts both states share travel to their
new places. The movement is the `layout-change-that-animates` recipe in `/user-interface:write-css`;
what a scale stretches on the way, and how to correct it, is `catalog.md` "Properties".

- An open state that overlays the page follows the modal focus rules
  (`../types/web/accessibility.md` section 4). One that expands in place follows the disclosure
  pattern: the trigger carries the expanded state.
- A control that exists only in the open state is inert while closed, never `aria-hidden`, which
  leaves it focusable.
- Each live element carries one transition identity, and no two mounted elements share one. An
  element that travels as a shared element takes no exit of its own.
- Content with no partner in the other state fades in, and on the way back exits near-instantly, so
  it never hangs over the shrinking surface.
- Bystanders fade out quickly, or hold or recede for the whole transition. They are never cut.
- Check by feel for text that jumps and edges that seam (`catalog.md`, "Feel check").

## Drawer and sheet: `drawer`

- Slides in from its edge by its own full size (a percent translate) with a translate transition,
  which stays interruptible because users close drawers mid-open, and leaves through the same
  edge, faster. The backdrop fades with the same timing and lets go of the pointer as `modal` says. A
  drawer with a gap around it travels further than its own size (`catalog.md`, "Properties").
- Role `drawer`, curve `drawer`, on the way in and on the way out: a drawer leaves but stays nearby.
  A small floating drawer that does not span the screen takes `small` or `medium` instead.
- The open drawer rests at `transform: none`, for the reason in `section-entrance`.
- Dragging it turns it into a gesture: `drag-to-dismiss` and `gestures.md`. If the drawer is
  draggable (mobile sheet), use a spring so release velocity carries into the animation.
- Give a sheet with several resting heights named ones: a share of the screen when the sheet should
  scale with the device, a fixed size when named content must always show. Which one a release settles
  on is `gestures.md` `momentum-projection`.
- A sheet people can resize shows a grabber that also changes its height on tap and from the keyboard,
  so resizing never needs a drag (`gestures.md` `drag-details`).
- A sheet with several resting heights dims and blocks the page at every height by default. When it is
  meant to sit beside the page, pick the height up to which the page stays visible and usable, and dim
  and block only above it. Up to that height it is not modal, so it neither traps focus nor makes the
  page inert.

Illustration (CSS):

```css
.drawer {
  transform: translateX(100%);
  transition: transform {{animation.duration_ms.drawer}}ms cubic-bezier({{animation.easing.drawer}});
}
.drawer[data-open] { transform: none; }
```

## Toast: `toast`

- Enters with translate + fade from its screen edge (at the bottom edge, up from
  `animation.travel_px.large` below), within `animation.duration_ms.large`, ease-out. Exit: fade +
  small translate toward the edge, faster. A dismissed toast is a permanent exit, so it leaves on
  `in`. Entering by its own height from the edge it is anchored to is an accepted alternative.
- A swipe may dismiss it in the directions its position and the platform allow; a corner toast may take
  its edge and its side. A committed swipe carries it out along the swipe from where the finger let go,
  keeping its velocity (`gestures.md` `velocity-handoff`), never back to a fixed path. The fade toward
  the edge above is for a timeout or a close button.
- Motion that retargets from the current value, never a restarting keyframe, because toasts arrive
  in bursts.
- When stacking, move existing toasts with `transform` (never re-layout), same easing, and use a
  spring if toasts are swipeable-to-dismiss.
- Toasts stay on `large` and may take a gentler curve than other interface motion, as may a large or
  replayed panel (`catalog.md`, "Personality").
- How toasts stack is the project's choice: one at a time, spread into a list, or collapsed behind
  the front one (`collapsed-stack`). Every mode shows at most `states.toast_visible_max`, and a
  queued toast plays its entrance when its turn comes. The queue, how long each toast stays and one
  result per operation are `../types/web/states.md` section 9.

## Collapsed stack: `collapsed-stack`

Toasts or cards piled behind the front one, which is index 0.

- Each item sits back by its index times `animation.collapsed_stack.step_px` and is smaller by its
  index times `animation.collapsed_stack.scale_step`. Use a percent step only when the items are
  equal in height or clamped to the front item's.
- Write the translate before the scale, or use the separate transform properties: a translate
  written after a scale is scaled too, so the steps shrink.
- Keyboard focus never lands on a covered item. Either the stack expands when focus enters it, or
  the covered items stay out of the focus order.
- A toast stack also spreads on hover and on tap; a project may keep it spread. Spread, each toast sits
  back by the measured heights of the toasts in front of it plus one gap per position, never by its
  index times one height.
- The gaps between spread toasts belong to the stack: fill them with a hit region, so crossing one ends
  neither the spread nor the hover pause.
- A toast stack shows as many items as `toast` says. How many cards a card stack shows is the
  project's choice.
- Sheets and dialogs never stack this way. How many show at once is `../component-libraries.md` for
  the web and `../types/app.md` for apps.

## Accordion and collapse: `accordion`

- Expands to its content height the way `../types/web.md` ("Expand to content height") says.
- Keep it short (`small` to `medium`): it costs layout on every frame, so a long duration is
  expensive as well as slow.
- Expose the open or closed state on the trigger, and make closed content unreachable.
- The indicator changes visibly between the two states, turning over the same duration as the height.
  Which way it points follows the project's or platform's convention. Write a sideways cue in
  inline-start and inline-end terms, so it mirrors in right-to-left text.

## Group entrance: `group-entrance`

- Items of a list or grid the user sees occasionally fade and rise a few pixels into place, at the
  stagger interval (`catalog.md`, "Stagger").
- Never on a list the user scrolls past all day, and never blocking interaction while it plays.
- In a virtualized list, rows mount and unmount as the user scrolls, so a row entrance replays each time
  the row comes back into view. Animate only the rows the data adds (`list-insert`) or reorders, never a
  row that mounts because of scrolling.

## Section entrance, split then stagger: `section-entrance`

For page/section entrances, never move one monolithic wrapper. Carve the content into meaningful
pieces (heading, supporting copy, call to action) and offset each by `animation.stagger_ms.section`.
The heading travels further and runs longer than what supports it, and the gaps shrink toward the end
(`catalog.md`, "Choreography").
The softest layered enter pairs a fade with a short upward travel (`animation.travel_px.medium`)
while a light blur of `animation.blur_px.soften` melts away. Hero headlines can go finer-grained:
per-word offsets of `animation.stagger_ms.word`.

This offset is for a few large pieces of one section; a list's items take the shorter stagger
interval in `catalog.md`. On a marketing page, an entrance that replays on every visit is the
`marketing-pages` concern.

**Nothing is held once the entrance ends.** Write the resting state as the element's own styles and
only the hidden state as a `from` keyframe, with a `backwards` fill to cover the delay. A settled
piece then computes `none` for `transform`, `translate`, `scale` and `filter`. A `forwards` fill on
any of those, or an identity value left in place of `none` (`translate: 0 0`, `scale: 1`,
`translateX(0)`), keeps the element a containing block: a `position: fixed` menu, dialog or toast
inside it is then placed against the section instead of the viewport.

Illustration (CSS; `.lead` is the heading. Set `--at` per child in the markup, for example 0, 1 and
1.75, so each gap is shorter than the last):

```css
.entrance > * {
  animation: rise-in {{animation.duration_ms.medium}}ms cubic-bezier({{animation.easing.out}}) backwards;
  animation-delay: calc(var(--at, 0) * {{animation.stagger_ms.section}}ms);
}
.entrance > .lead {
  --rise: {{animation.travel_px.large}}px;
  animation-duration: {{animation.duration_ms.large}}ms;
}
@keyframes rise-in {
  from {
    opacity: 0;
    translate: 0 var(--rise, {{animation.travel_px.medium}}px);
    filter: blur({{animation.blur_px.soften}}px);
  }
}
```

**Audit: Important.** An element that can hold a `position: fixed` menu, dialog or toast and rests on a
`forwards` fill or an identity transform instead of `none`, with that fixed element not moved to the
document root.

- **Pointer**: MDN, "Layout and the containing block", "Identifying the containing block",
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Guides/Display/Containing_block>.
- **As of**: 2026-12-14.
- **Recheck trigger**: the page changes which properties form a containing block.

## Text reveal: `text-reveal`

The words or letters of a headline rise out of a line that clips them. The CSS is the
`text-that-rises-out-of-its-line` recipe in `/user-interface:write-css`.

- Split the line into inline-block pieces inside a wrapper that clips its overflow. Each piece rises
  from `translateY(100%)` and rests the way `section-entrance` says, with the same `backwards` fill.
- Each piece's delay is its index times `animation.stagger_ms.word`, on
  `animation.easing_library.out.expo`.
- Split by word where kerning matters, because letters in separate elements lose their kerning.
  Compare the spacing with the unsplit line afterward.
- Keep one accessible name on the element that owns the text: the heading itself, or a visually
  hidden copy of the text when it contains links or sits in an element that cannot carry a name, such
  as a `span`, a `div` or a `p`. Never put `aria-label` on one of those. Hide the pieces from
  assistive technology.
- Under reduced motion the text is shown at once.
- A hero reveal is marketing motion, which may run longer than any role (`catalog.md`, "Duration").

**Audit: Blocking.** Split text whose letters or words are exposed to assistive technology one by
one.

## Exit: `exit`

An exit deserves less emphasis than an enter, because by the time something leaves, attention has
already moved elsewhere.

- Nudge a fixed few pixels (`animation.travel_px.medium` or so), never the element's own height. The
  direction follows the path it entered by, so the sign depends on the edge (`catalog.md`,
  "Physicality").
- A hint of direction tells the eye where the thing went; a pure fade loses that.
- Run it shorter: at most `animation.duration_ms.exit_factor` of its own entrance.
- A permanent exit accelerates away on `in`; a toggled one leaves on the curve it entered with
  (`catalog.md`, "Easing").
- It may add a light blur of `animation.blur_px.soften` alongside the fade, never required and
  dropped under reduced motion.
- Don't cut straight to `display: none`: instant disappearance severs spatial context.

Reserve a full off-screen slide (`translateX(-100%)`) for moments where the destination itself is the
information: a swiped-away list card, a closing drawer.

The same holds on the way in. Reserve a full slide-in for content that comes from a place: the edge
it lives at (a drawer, a toast), its trigger, or the previous step. Content with no such place fades
in where it rests, at most with a small scale or a nudge of a few pixels (`group-entrance`,
`section-entrance`).

## Contextual icon swap: `icon-swap`

Icons that change with state (play → pause, like → liked, copy → check) deserve a real cross-fade,
not a visibility toggle. The recipe is a deep scale-down, a fade, a slight blur, and a
bounce-free spring.

- `scale`: from `animation.scale.swap_start` to full size: a deep scale-down reads as a swap; a
  timid one (0.8, 0.9) reads as a glitch
- `opacity`: fades `0` → `1` alongside the scale
- `filter`: a blur of `animation.blur_px.swap` sharpening to none
- spring: duration `animation.spring.duration_s.small`, bounce `animation.spring.bounce.default`:
  icons aren't toys

With an animation library that unmounts the leaving icon, its presence mechanism plays the exit;
look up how the project's library does it. Take the leaving icon out of layout there, or it pushes
the entering one aside while both are mounted. Without one: render **both icons at once**, layering
one absolutely over the other, and swap classes to cross-fade: nothing ever unmounts, so the reverse
direction animates just as well. A firm ease-out such as `animation.easing.spring_stand_in` over
`animation.spring.duration_s.small` stands in for the spring. The icon left in normal flow
determines the component's size.

The two icons cross-fade at once by default. Playing the old icon's exit before the new one enters
is accepted when that exit is short: at most `animation.duration_ms.exit_factor` of
`animation.spring.duration_s.small`.

Good candidates: actions revealed on hover, state toggles, icons inside contextual toolbars, loading
→ success indicators. Poor candidates: permanent navigation icons, purely decorative marks, anything
always on screen, text labels (a label whose change matters is `text-morph`).

## Text morph: `text-morph`

A label animates character by character when its text changes.

- Only a label whose change matters, and that the user sees change now and then. One that changes
  many times a day swaps at once (`catalog.md`, "Should it animate").
- The whole label stays the accessible name of the element that owns it: name a button with its full
  label, and treat text outside a control the way `text-reveal` says. The characters are hidden from
  assistive technology.
- Spaces keep their width. A space alone in an inline-block collapses to zero, so preserve its white
  space.
- It never morphs on first paint (`first-paint`).
- Under reduced motion the whole label crossfades (`catalog.md`, "Reduced motion").

## Number that changes: `number-change`

- Animate only a number the user is watching change. A fast-ticking or constantly refreshed value
  swaps at once.
- Prefer a maintained component to a hand-built one (`../component-libraries.md`).
- For rolling digits, key each digit by its place counted from the right plus its value: the units
  stay the units when the number gains a digit, and a changed digit counts as one leaving and one
  entering. The two overlap, with the leaving digit out of layout. By default the digits roll in the
  direction of the change; that is guidance, not a rule.
- The width never animates. Neighboring text moves by transform, or the slot is reserved for the
  widest value (`../types/web/layout-stability.md` section 3).
- Opacity and a travel from `animation.travel_px` only, with no blur.
- A count that runs up animates the numeric value and derives the rounded, formatted text from it in
  the animation's own value pipeline (`performance.md`, "Per-frame renders"). Each text write still
  costs a layout, so a running count stays in a supporting role.
- A countdown animates its digits only when each tick's transition ends before the next tick, and
  only when the ticks come no faster than `animation.countdown.tick_ms`. Faster values swap at once.
  It takes the `timer` role, with the formatted value as its text. One that starts by itself beside
  other content needs the control `looping` describes.
- The whole value has one accessible name, equal to the final formatted value and carried the way
  `text-reveal` says, and the digit columns are hidden from assistive technology.
- Under reduced motion, and while it is off-screen, the value swaps at once.

**Audit: Blocking.** Digit columns exposed to assistive technology, or a rolling number with no
single accessible name that holds its whole value.

## First paint: `first-paint`

If a component is showing its resting state when the page first paints, it must not play an
entrance: reserve enter animations for state changes the user causes afterward (`catalog.md`, "Page
load"). An animation library usually has a setting that skips the entrance on first render; look it
up for the project's library, and use it for icon swaps, toggles, tabs, and segmented controls.

Exception: components whose whole point is a first-run entrance (staggered hero, loading state)
keep it, because skipping it removes the point of the component. After applying the setting,
hard-refresh the page and confirm nothing that should animate went static.

An entrance that plays as server-rendered or static markup first appears runs as a declarative CSS
animation or transition. An animation library writes its starting state into that markup, so the
content stays hidden until the script runs. If the library stays, skip its first-render entrance.

**Audit: Important.** An entrance driven by an animation library on server-rendered or static markup,
which keeps the content hidden until the script runs.

## Group exit: `group-exit`

When an exiting element sits in a group (list items, toasts, tags), let siblings slide into place
while the exit plays, instead of waiting for it. An animation library may do this through a mode of
its presence mechanism; look it up for the project's library. Without one, pin the leaving element
at its current offset with absolute positioning inside a positioned parent before its exit starts,
so it no longer holds its slot; the siblings then reflow or animate into the gap (`catalog.md`,
"Choreography").

## Inserted row: `list-insert`

- The new row fades in on role `small`, curve `out`.
- The rows below slide from their old position to their new one by transform, all together, with no
  stagger: the `layout-change-that-animates` recipe in `/user-interface:write-css`, or the stack's
  own layout animation.
- The row does not open by animating its height. The severity when one does is `performance.md`
  "Swap down a tier".
- Content after the list's container is outside the animation, so it moves to its new place at once.
- Under reduced motion the row appears at once and nothing slides.
- Rows inserted above what the reader is looking at are `../types/web/layout-stability.md` section 6.

## View swap in one container: `view-swap`

Steps of a flow, tabs of a panel, or states of one morphing surface replace each other inside the
same container (`catalog.md`, "Choreography").

- The outgoing view fades out as the incoming one fades in (a crossfade), not one after the
  other. Both sides run one shared duration. The container's resize and the swapped content belong
  to one object: one duration role and one easing family, with the content on a lighter curve of
  that family keeping the change readable.
- A swap the user caused, such as a tapped tab or step, takes `out` (`catalog.md`, "Easing").
- The container resizes on the swap's own timing, to the new content's measured height
  (`catalog.md`, "Properties").
- The content fade lengthens with the resize distance, clamped within the role: a tiny
  resize with a full-length fade reads as a flicker.
- Two dense views in a container resizing on both axes nearly sequence instead: the old view fades
  out in a short slice at the start of the resize, well under its role
  (`animation.duration_ms.exit_factor` does not set it), and the new one starts just before the old is
  gone and fades in while the container still grows. The alternative is a duplicate of the leaving view
  on top, fading out on its own path:
  - The duplicate scales evenly to fit the container's width or height and is clipped, never
    stretched on one axis. It is the one exception to text never scaling with its box
    (`../types/web.md`, "Motion and interaction").
  - While it is mounted, its layer takes no pointer input and is inert, so clicks, Tab and screen
    readers reach only the live view (`../types/web/layout.md` section 7,
    `../types/web/accessibility.md` section 5).
- Direction follows the step: in a flow, forward and back slide opposite ways. Peers have no direction:
  top-level destinations (a tab bar, a bottom navigation) and tabs with no swipe change at once or
  crossfade, and panels the user can swipe between may slide with the swipe. The tab indicator may
  still slide (`tab-indicator`). A leaving view reads its direction when its exit starts, so the newest
  direction has to reach it; how a stack passes it is a run-time lookup.
- Sibling panels of unequal width slide one fixed distance, which the project picks, so both move at
  one speed. A percent of each panel's own width gives two speeds.
- Small containers or near-identical views take a crossfade with a few pixels of shift, or with a
  slight scale from `animation.scale.enter_small`, instead of a full slide; both views still fade at
  once, as above.
- A change of state, such as a form that becomes its success message, may move vertically: both
  states travel the same way along one axis, and the incoming one may travel further.
- Content swapped inside a morphing surface may take a light blur of `animation.blur_px.soften`,
  dropped under reduced motion. What a blur costs on a large area is `performance.md` "Blur".
- Under reduced motion the resize snaps and only the crossfade remains.
- Each view carries a stable, unique key, which is how the stack detects a departure. When an exit
  never plays, jumps, plays after the enter or holds its slot, check the key before anything else.
  Then check how the presence mechanism treats the leaving view (kept in layout, waited on, or taken
  out of layout) and, when it is taken out, that its parent is positioned.

## Container transform: `container-transform`

One surface grows out of its trigger's box and becomes the panel or page it opens.

- It stays one identity throughout, and every way of dismissing it reverses the same movement into
  the same box.
- The old and new contents crossfade inside the container, which clips them (`view-swap`).
- What the scale stretches, and how to correct it, is `catalog.md` "Properties". Focus, and controls
  that exist only in the open state, are `expand-to-detail`.
- To animate a field's hint as part of the change, draw a stand-in at the placeholder's spot, shown
  only while the field matches `:placeholder-shown`. How the field keeps its own placeholder and its
  name is `../types/web/forms.md` section 2.

## Image zoom: `image-zoom`

An image opens from its place on the page into a larger view of itself.

- Measure its box in both places, then animate one transform, a translate plus a scale, between
  them. It leaves along the same path.
- Counter-scale what sits inside it, such as a caption or a control.
- The corner radius scales with the transform. Counter-scale it too, or animate it separately when
  the larger view needs a different one (`catalog.md`, "Properties").
- Under reduced motion the larger view fades in.

Where the technique is described:

- **Pointer**: Chrome for Developers, "Building performant expand & collapse animations",
  <https://developer.chrome.com/blog/performant-expand-and-collapse>; Android Developers, "Start an
  activity using an animation", `changeImageTransform`,
  <https://developer.android.com/develop/ui/views/animations/transitions/start-activity>.
- **As of**: 2026-12-13.
- **Recheck trigger**: either page replaces the transform technique it describes.

## Comparison slider: `comparison-slider`

Two images or views in one box, and a handle that shows more of one and less of the other.

- Both layers fill the same box. One position value clips the top layer. When each layer is masked
  instead, both clips come from that one value, on opposite sides.
- No transition while dragging: the clip follows the handle 1:1 (`gestures.md`, `direct-manipulation`).
- Drive it with a native range input laid over the box, with a label that says what it compares and a
  visible focus style. That one control gives the keyboard, a click on the track and the drag, so
  dragging is never the only way (`gestures.md`, `drag-details`).

## Path morph: `path-morph`

- One vector shape morphs smoothly into another only when their path commands match in number, type
  and order ([SVG 2, "Paths", section 9.3.2](https://www.w3.org/TR/SVG2/paths.html)). Otherwise it
  jumps.
- When they don't match, crossfade the two shapes, or resample both paths with a shape interpolator.
- A matching pair can be tweened numerically from script on the `d` attribute where the CSS `d`
  property is unsupported. Check support at run time.
- Under reduced motion the two shapes crossfade.

## Drop into a container: `drop-into-container`

An item lands inside a bin, a tray or a folder instead of on top of it.

- Build three layers, painted in this order: the container's back, the item, the container's front.
- The front layer shows through a zero-duration change timed to the moment the item has to pass
  behind it. It takes `pointer-events: none`, so it never blocks what is behind it.
- The item shrinks by whatever makes it fit, worked out from its size and the container's, so nothing
  shows outside the container's outline.
- The order of the parts is `catalog.md` "Choreography" (*Sequence* and *Carry*).

## Looping animation: `looping`

A loop (a spinner, a shimmer, a marquee) is constant motion, so it runs `linear`
(`catalog.md`, "Easing"), and under reduced motion it pauses on a representative frame
(`catalog.md`, "Reduced motion"). Pausing a loop when it is off-screen or in a background tab is
the `web-performance` concern.

- **Seamless.** The last frame matches the first (a full turn, a duplicated marquee track), or the
  motion alternates direction. Otherwise the loop jumps on every cycle.
- **A cycle is not a duration role.** A status spinner keeps the speed rule in `catalog.md`
  "Duration". A large or oscillating loop stays restricted however slow it runs (`catalog.md`,
  "Reduced motion").
- **Ambient motion** on one small decorative element inside an illustration is the exception: it
  eases back and forth instead of running `linear`, and is removed under reduced motion instead of
  paused. Where it is allowed, and how far and how slowly it moves
  (`animation.ambient.amplitude_px`, `animation.ambient.period_ms`), is
  `../types/web/marketing-pages.md` section 2.
- **It stops, or the user can stop it.** A loop that starts without an intentional activation (on
  load, on scrolling into view, on hover or on focus) beside other content stops within five seconds
  of starting, or offers a visible control that pauses, stops or hides it.
  - One that a hover started also stops when the hover ends.
  - A pause that holds only while the loop is hovered or focused is not that control, and neither is
    a still frame shown under reduced motion.
  - A loader shown while nothing else is usable is exempt.

The source of the five-second rule:

- **Pointer**: WCAG 2.2, Understanding Success Criterion 2.2.2 Pause, Stop, Hide,
  <https://www.w3.org/WAI/WCAG22/Understanding/pause-stop-hide.html>.
- **As of**: 2026-12-13.
- **Recheck trigger**: a new WCAG version renumbers or rewords 2.2.2.

## Hold to confirm: `hold-to-confirm`

- For a destructive action where a single click is too easy.
- While held, a fill sweeps across the control linearly over `animation.duration_ms.hold` (it is a
  progress indicator, so it does not ease). The fill lasts as long as the hold, which the user can
  end at any moment, so the duration ceilings do not apply.
- The action fires on a release inside the control after the whole hold has elapsed. An earlier
  release, or one outside the control, cancels it, and the fill retracts over
  `animation.duration_ms.small` with `out`. The control also takes press feedback.
- A timer separate from the visual fill decides that the hold is complete, never a click or the end
  of the transition, so reduced motion can change the fill without shortening the hold.
- Activating the control from the keyboard or assistive technology opens the confirmation step in
  `../types/web/forms.md` section 12. A completed hold counts as that confirmation.

## Shake: `shake`

- For rejected input: the field or control jolts sideways and settles.
- Horizontal translate only, within `animation.travel_px.small`: alternating keyframes that shrink
  to rest, played once.
- A second rejection restarts the shake and never stacks on the first (`catalog.md`, "Choreography",
  item 9).
- It never carries the rejection alone. The text, icon and color of
  `../types/web/accessibility.md` section 6 always come with it. Under reduced motion those stay and
  only the shake is dropped.

## Tab indicator: `tab-indicator`

- The active highlight slides to the selected tab with `out`, role `medium`: it answers the user's
  own tap.
- When the active tab also changes text and background color, timing separate color transitions
  never quite lands. Instead, render an active-styled copy of the tab row and clip it to the
  selected tab, animating the clip: text and background change together because they are one
  element being revealed. The copy is inert and takes no pointer input, like the duplicate in
  `view-swap`.

## Pointer-follow reset: `pointer-follow-reset`

What an element that follows the pointer does once the pointer has gone.

- It returns to rest `animation.delay_ms.idle_reset` after the pointer leaves (a taste default).
  Coming back sooner cancels the return.
- It never resets a value the user set.
- Build it on the pointer's enter and leave events. They also fire when a finger lifts, so touch
  needs no branch of its own.
- The return runs on the return-to-rest spring (`gestures.md`, "Spring parameters"). A decoration
  that follows the pointer also fades in and out (`catalog.md`, "Springs").
- Under reduced motion it returns at once.

## Scroll reveal: `scroll-reveal`

Marketing and editorial surfaces only, never functional interface a user visits daily. Whether such a
page gets one at all is decided by `animation.scroll_reveal` and `../types/web/marketing-pages.md`
section 2; this section is how to build it.

- Content is uncovered (a clip or a fade-and-rise) once, when it first enters the viewport, using
  the platform's visibility observer. Re-animating on every scroll past fights the reader.
- Content in the first viewport takes the page-load entrance (`catalog.md`, "Page load"), never a
  scroll reveal.
- The trigger line may sit a little inside the viewport, as long as a short element, or the last one
  on the page, still reveals. Content stays visible when the script never runs.
- For a clip reveal, observe an unclipped wrapper, because a fully clipped element may never count as
  visible, and reserve the image's box (`../types/web/layout-stability.md` section 2). It is an
  entrance, so it takes `out`.

## Scroll-driven progress: `scroll-driven-animation`

A line, a fill or a drawing whose progress is the scroll position. The CSS is the
`progress-line-that-follows-scroll` recipe in `/user-interface:write-css`.

- One progress value maps 1:1 to a clip or a scale, and stays out of component state
  (`../types/web/performance.md` section 9).
- Inside its range it runs back as the reader scrolls back. Past the range it holds its finished
  state.
- Check at run time whether the platform can tie an animation to scroll. Where it cannot, decorative
  motion falls back to its finished, static state. A progress indicator carries information, so it
  is never shown finished: hide it, or drive it from a scroll listener that writes one transform per
  frame.

## Drag to dismiss: `drag-to-dismiss`

- The element follows the pointer 1:1 from where it was grabbed.
- It dismisses when dragged past `animation.gesture.distance_threshold` in a direction it can leave by
  (a fraction of its travel, 0 to 1) or released fast enough in that direction, so a flick is enough.
  How speed is measured depends on the element:
  - A small element, such as a toast: the average over the swipe in that direction
    (`swipeAmount / timeTaken`), compared with `animation.gesture.velocity_threshold`.
  - A drawer or sheet: the release velocity in the dismiss direction, compared with
    `animation.gesture.velocity_threshold_large`.
- An edge-attached surface (a sheet, a drawer, a side panel) leaves only toward the edge it entered
  from. A fast release the other way springs back, and a drag that way past its fully open position
  meets edge resistance (`gestures.md` `rubber-banding`).
- Which directions a toast may leave by is `toast`. A committed release continues along the swipe with
  its release velocity.
- Otherwise it springs back fast with the release velocity; a slow return feels out of sync
  with the user's gesture.
- Pointer capture, multi-touch protection, resistance past the edge, and which touches inside the
  element may start the drag: `gestures.md` `drag-details`, `rubber-banding` and `gesture-intent`.

## Crossfade mask: `crossfade-mask`

- When two states visibly overlap during a crossfade and tuning easing and duration does not fix
  it, add a small blur and a slight opacity dip during the transition so the eye reads one change.
  Add a subtle blur of `animation.blur_px.soften` during the transition to bridge the states, kept
  well under `animation.blur_max_px`.
- Keep the blur small; its cost grows with radius and area (`performance.md`).
