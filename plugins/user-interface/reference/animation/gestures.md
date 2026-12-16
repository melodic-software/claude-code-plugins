# Gestures and springs

How touch, drag and spring motion should feel, so an interface responds like a physical object:
it reacts at once, follows the hand, carries momentum, resists at edges, and can be grabbed and
reversed at any moment. The rules are platform-neutral; how a stack exposes pointer events,
springs and velocity is a lookup in its own current documentation, and an example here is an
illustration to adapt, never a template. The project's motion system overrides everything in this
file. A rule that ends in **Audit:** gives the severity `/user-interface:audit` uses for a finding
against it.

Source for the spring values and formulas: Apple, "Designing Fluid Interfaces" (WWDC 2018) and its
sample code, <https://developer.apple.com/videos/play/wwdc2018/803/>. As of 2026-10-11; recheck
when the session page or its sample code changes, or a project adopts a platform spring API with
its own documented defaults.

Contents: `respond-at-once`, `direct-manipulation`, `linked-progress`, `interruptible`,
`spring-parameters`, `velocity-handoff`, `momentum-projection`, `rubber-banding`, `drag-details`,
`gesture-intent`, `multimodal-feedback`.

## Respond at once: `respond-at-once`

- Feedback starts on press-down, not on release.
- Remove every delay on the input path that is not essential: debounces, artificial timers, waits
  for a transition to finish, a platform tap delay. This is the feedback the hand sees; debouncing
  a search request sent to a server is the `web-performance` concern.
- In a gesture or scroll handler, make the visible change in that same callback, before any timer,
  network call or hop to another thread. Start the slow work only after it: a change that waits misses
  the frame the hand was expecting.
- During a drag or drawer gesture, the interface updates continuously with the pointer the whole
  way through, never only when the gesture ends. A slider's value updating live during drag is the
  `states` concern.

## Direct manipulation: `direct-manipulation`

- A dragged element stays glued to the pointer and keeps the offset from where it was grabbed;
  snapping its center to the pointer breaks the illusion.
- While tracking, position maps straight from the pointer: no spring and no transition. Either one
  makes the element trail the hand; physics starts at release.
- A click on a slider's track may glide the handle to the clicked point on `out`, within
  `animation.duration_ms.small`; the value commits in the same input event. Dragging the handle still
  tracks 1:1, the arrow, Page, Home and End keys never animate, and under reduced motion the handle
  jumps.
- Keep a short history of recent positions and times, not just the current point: release needs a
  velocity.

## Linked progress: `linked-progress`

Drive every visual tied to a gesture (an overlay's opacity, the page scaling behind a sheet) from
the gesture's one progress value, never as its own animation. The linked visual then matches the
gesture on every frame, mid-drag and through a reversal; separate animations drift apart the moment
the gesture is interrupted.

Limit the progress that drives linked visuals to 0 through 1. Rubber-banding and overscroll push it past
its ends, and only some properties, opacity among them, stop there on their own: a scale keeps going.

## Interruptible: `interruptible`

Transitions for reversible state and keyframes for one-shots are `catalog.md`
`interruption-and-exit`; this section adds what a gesture needs.

**Interruptibility is the killer feature:** when a gesture reverses mid-flight, a spring carries the
current velocity into the new animation. A CSS keyframe animation restarts from zero and looks
broken. If the interaction is gesture-driven, that alone justifies a spring.

- Never lock out input during a transition. A closing sheet the user grabs again follows the
  pointer instead of finishing its close first.
- Start any new motion from the element's current on-screen value, never from its logical target;
  starting from the target causes a visible jump.
- Animate the two axes of a 2D motion as independent springs; one spring on the combined distance
  falls out of sync when the axes move at different speeds.

## Spring parameters: `spring-parameters`

Springs have no fixed duration: they simulate physics, which makes them feel alive and lets them
preserve velocity when interrupted.

**When to use a spring instead of a curve:**

- Drag interactions with momentum (sheets, swipe-to-dismiss, sliders)
- Gestures the user can interrupt mid-motion
- Elements meant to feel physical/alive (Dynamic Island-style morphs)
- Playful, organic interfaces
- A prominent change of position, size or shape in a key component. Color and opacity stay on a plain
  transition, or on a spring that does not overshoot.

**Configuration: prefer a duration and a bounce** where the project's spring library takes both,
over mass, stiffness and damping: they are far easier to reason about, and the physics form is
rarely needed.

**Bounce rules:** default to `animation.spring.bounce.default` in product UI. Add bounce only for
playful, physical interactions (drag-to-dismiss release, a toy-like toggle), starting small (0.1 is
an example), never above `animation.spring.bounce.playful_max`. Default spring: duration
`animation.spring.duration_s.default`, bounce `animation.spring.bounce.default`.

Whatever form the library takes, think in two parameters:

- **Damping ratio** controls overshoot: 1.0 settles with no bounce; below 1.0 overshoots and
  oscillates, more as it drops.
- **Response** is roughly how quickly the value reaches its target, in seconds. It is not a
  duration: the settle time emerges from the parameters.

**Tuning.** Start from no overshoot. When a spring feels loose or wobbles, raise the damping first,
toward a ratio of 1.0 and not past it: beyond 1.0 there is no overshoot left to remove, and the
spring only settles more slowly. At a fixed damping, more mass or more stiffness lowers the ratio
and brings the overshoot back:

```text
dampingRatio = damping / (2 * sqrt(stiffness * mass))
```

Change one parameter at a time, in large steps and then small ones, and record the motion again
after each change (`catalog.md`, "Feel check").

| Interaction | Damping | Response (`animation.spring.response_s`) |
|---|---|---|
| Default interface motion | 1.0 | `animation.spring.response_s` range |
| After a flick, throw or drag release | about 0.8 | `animation.spring.response_s` range |
| Moving or repositioning an element | 1.0 | high end of `animation.spring.response_s` |
| Rotation | 0.8 | high end of `animation.spring.response_s` |
| Drawer or sheet released from a drag | 0.8 | low end of `animation.spring.response_s` |
| Drawer or sheet opened by a control | 1.0 | low end of `animation.spring.response_s` |
| Returning to rest after the pointer leaves (`behaviors.md` `pointer-follow-reset`) | above 1.0 | none: slower than the spring that follows the pointer |

- Overshoot on something the user flicked feels right; overshoot on a menu that simply opened feels
  wrong.
- The return to rest is the one case past a ratio of 1.0, because there the slow settle is the point.
- A sheet that springs back open with a damping below 1.0 passes the screen edge it rests on. Clamp the
  overshoot there, or extend the surface past the edge, so the page never shows through the gap. A sheet
  thrown off screen needs neither: its overshoot is out of sight.
- Libraries parameterize springs differently (damping and response, bounce and duration, or mass,
  stiffness and damping). Look up how the project's library maps to these two parameters before
  writing values.

## Velocity hand-off: `velocity-handoff`

When a gesture ends, the motion continues at the pointer's exact release velocity, so the motion does
not jump when dragging gives way to animating. Pass the release velocity as the spring's initial velocity.
Some spring APIs take it relative to the remaining distance; look up which form the project's API
expects.

Illustration (pseudocode, adapt to the stack):

```text
relativeVelocity = releaseVelocity / (target - current)
```

## Momentum projection: `momentum-projection`

Do not snap to the boundary nearest the release point. Project where the momentum would carry the
element, then snap to the target nearest that projected point; this is what makes a flick throw.
Projection to the nearest target is the only decider. For a plain two-state dismissal, the
distance-or-velocity test in `behaviors.md` `drag-to-dismiss` is its simpler form.

- Project only for an element that has snap targets or is being thrown. An element the user simply
  moves stops where the finger lifts.
- A strong flick may skip snap points. Where every resting height shows content the user must see, or
  the person asks for it, a flick advances one point at most.

Illustration (pseudocode, adapt to the stack; the deceleration rate is
`animation.gesture.deceleration_rate` for a normal scroll feel, and lower than
`animation.gesture.deceleration_rate` for a snappier one, such as 0.99):

```text
project(velocityPxPerSecond, rate) = (velocityPxPerSecond / 1000) * rate / (1 - rate)
target = nearestSnapPoint(current + project(releaseVelocity, rate))
springTo(target, initialVelocity = releaseVelocity)
```

## Rubber-banding: `rubber-banding`

At an edge, resist progressively instead of stopping hard: the further past the boundary, the less
the element follows. A hard stop reads as frozen; rising resistance reads as responsive with
nothing more there.

Illustration (pseudocode, adapt to the stack; the constant is
`animation.gesture.rubberband_constant`):

```text
rubberband(overshoot, dimension, c) = (overshoot * dimension * c) / (dimension + c * |overshoot|)
```

## Drag details: `drag-details`

- **Pointer capture** once the drag starts, so tracking continues when the pointer leaves the
  element.
- **Multi-touch protection**: ignore extra touch points after the drag begins, or switching fingers
  makes the element jump.
- **No drag from a selection or a second button**: while text is already selected, press-and-move
  adjusts the selection and starts no swipe or drag, and a secondary button press never starts one. A
  swipe surface cannot also offer drag-to-select from a cold start, so a value people copy gets a copy
  control or long-press selection.
- **Dismiss on a flick**, whatever the distance. Which direction counts, and how fast, is
  `behaviors.md` `drag-to-dismiss`.
- **Set the moving value on the element itself.** Driving it through an inherited value on a parent
  makes every child recompute each frame (`performance.md`).
- **Settle with a spring**, so an interrupted drag keeps its velocity.
- **Dragging is never the only way.** Whatever a drag does (dismiss a sheet or toast, resize a sheet,
  reorder a list, move a slider) also works with a plain tap or click, such as a close button, move up
  and down buttons, or a click on the track. A swipe or another path does not count as that
  alternative. Two exceptions: the drag itself is the point, as in freehand drawing, or the browser
  supplies it, as in native scrolling.

**Audit: Blocking.** An action that only a drag can do, outside those two exceptions.

- **Pointer**: WCAG 2.2, Understanding Success Criterion 2.5.7 Dragging Movements,
  <https://www.w3.org/WAI/WCAG22/Understanding/dragging-movements.html>.
- **As of**: 2026-12-14.
- **Recheck trigger**: a new WCAG version renumbers or rewords 2.5.7.

## Gesture intent: `gesture-intent`

- **Tap**: highlight on touch-down, commit on touch-up, with `animation.gesture.slop_px` of slack
  around the target, and cancel when the pointer is dragged away. Dragging back onto the target before
  release arms it again; a native button already does both. With a mouse, whether the click cancels is
  the platform's own behavior.
- **Drag or swipe**: require a small movement before committing to a direction, then track 1:1:
  `animation.gesture.slop_px` by touch or pen, `animation.gesture.slop_px_fine` with a mouse.
- **A scroller inside a sheet**: momentum left over from a scroll never moves the sheet. A fresh
  touch that starts with the content at its scroll edge may drag the sheet at once. Whether a scroll
  already under way can turn into a drag within the same touch follows the platform.
- **Inner controls keep their own gestures**: one that handles its own drag or selection (a slider, a
  text field, a nested scroller) never starts the surface's drag, and a press on a button stays a press
  until the movement passes the slop. A pull becomes the surface's drag only when every scrollable
  ancestor sits at its edge in that direction; once it has started it stays a drag until release. When
  the content that fills a sheet owns its gestures (a map, a horizontal list, a canvas), the handle is
  the drag area. A map or canvas on a page is `../types/touch-web.md` "Elements that need both axes
  tap to activate".
- Recognize every plausible gesture in parallel from the first movement and drop the losers once
  intent is clear. Avoid recognizers that report only a final swipe; they discard the continuous
  tracking feedback needs.
- Pay the delay of double-tap detection only where a double tap exists.
- Intermediate frames point toward the outcome: motion that grows toward the pointer tells the user
  where it is going.

## Multimodal feedback: `multimodal-feedback`

When motion is paired with sound or haptics:

- **Causality**: fire on the event that caused it (the toggle flipping, the item snapping home).
  Feedback tied to a threshold fires once when the gesture crosses it and once when it crosses back,
  never again while it stays past.
- **Harmony**: the visual, sound and haptic land on the same frame.
- **Kind**: pick the platform's named pattern by what it means (a value step, a snap, success, failure),
  never a raw intensity, and match its weight to the weight of the visual.
- **Utility**: reserve sound and haptics for meaningful moments (success, error, commit, snap);
  too much trains people to ignore all of it. Fire once per event, never on every frame and never on
  motion the user did not cause. Continuous input such as scrolling gets at most the platform's lightest
  tick for each discrete step, or none.
- **Never alone**: sound and haptics add to visible feedback that carries the full meaning by itself,
  and the interface works fully with both off. Many people turn them off, or have no hardware for them.
  On the web, a vibration call that reports success does not prove anything was felt.
