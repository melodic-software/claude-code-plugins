# Motion concern

The procedure for the `motion` row of `reference/concerns.json`. The audit's generic steps run
first; this file adds what only motion needs.

## Scope and config

- The resolved `animation:` config sets the role durations and curves the concern judges against;
  the project's own motion tokens beat it.
- Film, video, sprite and pixel-art animation are out of scope.
- List every animation in scope with its element, `path:line`, driver and properties. Add its
  frequency tier, marked as an estimate, and what else runs while it plays. Ask the user when the
  tier decides a finding; with no one to answer, report the estimate and what it rests on. Name the
  stack of each from its files; when you do not know how that stack animates, look it up as
  the "Look up what you do not know" step of `/user-interface:write-animation` does before judging
  it.

## CSS pre-pass

For CSS-styled files in scope, invoke `/user-interface:write-css review` with the Skill tool on
those paths. Its `duration` check flags only a transition over the configured `large`, so judge
every duration yourself under "Role durations" below, the ones it flagged and the ones it missed.
Keep the rest of its motion findings (`ease-in`, `transition-all`, `motion`) as findings of this
concern; an `ease-in` finding's fix is the one catalog.md "Easing" gives (the configured `in` curve on
a permanent exit, else an ease-out curve), not the linter's message. Keep a
`hover` finding only when it is about the animation (hover motion, catalog.md "Pointer gating"); an
ungated `:hover` rule itself is the `touch` concern's finding.

## Review

Judge each animation against [catalog.md](../../../reference/animation/catalog.md) (gate, purpose,
properties, physicality, easing, duration, interruption, reduced motion, pointer gating),
[behaviors.md](../../../reference/animation/behaviors.md) for a known component, and
[gestures.md](../../../reference/animation/gestures.md) for drag and springs.

- **Role durations.** A duration is judged by its role, the one catalog.md "Duration" and behaviors.md
  give its component (`medium` when unclear). A hold-to-confirm fill has no role and is not a duration
  finding.
- **Size.** A resize is a finding unless it is one of the two size exceptions in catalog.md
  "Properties", done by a method listed there. performance.md "Swap down a tier" grades the rest by how
  often they happen.
- **An exit.** When an exit jumps, plays after the enter or holds its slot, check the key, then how
  the presence mechanism treats the leaving element (behaviors.md `view-swap`).
- **A value that misbehaves.** Look for two drivers on one property. An animation beats normal
  declarations, inline style included; `!important` beats an animation; a transition beats both, but
  never starts on a property a running animation holds. **Pointer**: MDN, Introduction to the CSS
  cascade, "Cascading order",
  <https://developer.mozilla.org/en-US/docs/Web/CSS/Guides/Cascade/Introduction#cascading_order>.
- **One animation with a symptom.** [symptoms.md](../../../reference/animation/symptoms.md) maps what
  the user sees to its likely cause and rule. Fixing it, from a reproduction to one named cause, is
  "Fix an existing animation" in `/user-interface:write-animation`.
- **A captured frame.** When a frame-state export is pasted, or a finding turns on frames (an
  interruption, a page-load entrance), read or capture it as [frame-capture.md](frame-capture.md)
  says; a capture runs only after the user's yes to the command it names.

## Severity

Place an untagged motion finding on the audit ladder this way:

- **Blocking**: input locked during a transition.
- **Important**: a trigger-anchored element growing from its center.
- **Suggestion**: a weak curve, missing stagger.

A finding a spoke tag covers keeps that tag. In catalog.md: motion on a keyboard action or one
used more than `animation.skip_frequency` times a day ("Should it animate"), a one-axis scale that
visibly stretches corners, shadow, border or children ("Properties"), scale from zero
("Physicality"), a duration over its role, an exit's length and a marketing transition over
`animation.duration_ms.ceiling` ("Duration"), a keyframe animation that restarts on a toggle or a
rapid trigger, a view transition or a changed key that does the same, a transition declared only
in a state selector, and state, focus or data decided by an animation's end ("Interruption and
exit"), movement with no reduced-motion handling ("Reduced motion"), near-identical curves or durations and unexplained bounce in a tree-scope audit
("Personality"), and every ease-in finding, an exit that is not a permanent one included ("Easing";
its **permanent exit** paragraph, before the numbered list, says which exits are). In performance.md: an animated layout property, and a property that only repaints
when it changes on every frame of a drag, a scroll or a loop ("Swap down a tier", which exempts a
short color or shadow change on hover, press or selection). In behaviors.md: a press scale below its
lower limit ("Button press"), split text or rolling digits a screen reader meets one by one ("Text
reveal", "Number that changes"), and a library-driven entrance on server-rendered markup ("First
paint").

## Sub-modes

- **`cleanup`**: the concern's passes in a configured order. Read the resolved
  `animation.cleanup_order` from the detect step's `config.values`, and name the layer it came
  from in `config.provenance`. Run one pass per value, in list order; a value listed twice runs
  once, at its first position. `review` is the concern run with no sub-mode (the CSS pre-pass and
  "Review" above); `removal`, `opportunities` and `performance` are the sub-modes below. The
  `performance` pass takes the animations the earlier passes of this run named and did not mark
  Delete (Keep, Reduce and the ones `review` flagged), and asks which animation to diagnose only when
  none remain. Any other pass whose scope holds nothing to judge says so. Report each pass as its own
  subsection of the motion concern's section, in run order, under the concern's one verdict. A later
  pass does not report again on an animation an earlier pass marked Delete. With `--fix`, offer each
  pass's numbered diffs, and apply the named ones, before the next pass runs, so that a later pass
  judges the edited code.
- **`opportunities`**: where animation would help, and where it must not go. It builds nothing, with
  `--fix` too: an accepted suggestion goes to `/user-interface:write-animation`.
  - Rank the suggestions by payoff. Give each its element, purpose, frequency tier, role, curve,
    properties, origin (where it scales or moves from a point) and reduced-motion form.
  - For a whole-app scope list at most `animation.opportunities_max`, and fewer for a single view.
    Name what was left out in one line. Zero suggestions is a valid result.
  - Judge the suggestions together with the motion already there (catalog.md "Name the purpose").
  - Look at these places, and report each as suggested or cleared: a control that does not respond
    to a press (behaviors.md `press`); a destructive action with neither confirmation nor undo
    (`hold-to-confirm`, always with a keyboard path that needs no held key); content that replaces
    other content with nothing to bridge it (`view-swap`); a section that snaps open (`accordion`);
    an item added to or removed from a list (`list-insert`, `group-exit`); an overlay with no tie to
    its trigger (`popover`); a group that enters all at once (`group-entrance`); a drag with no
    momentum (gestures.md "Momentum projection"); a rare moment shown flat.
  - Then list the places that must stay still, with the reason.
- **`performance`**: why an animation drops frames. Name the cause from
  [performance.md](../../../reference/animation/performance.md)'s diagnosis order before any
  proposed change. A jump when the animation is reversed or toggled fast is an interruption defect,
  judged under catalog.md "Interruption and exit", not a frame drop. For any other symptom, start
  from symptoms.md.
- **`interruptions`**: whether each animation survives being broken into. It drives the running app,
  so [frame-capture.md](frame-capture.md) "Capturing it here" sets its terms: name the exact command
  and run it only after the user's yes, on an app that command launched, with seeded or test data;
  with no one present to answer, do not run it: still do step 1 and report each surface with what
  the code predicts, marked not tested, and list the live run as not run. That yes is why `animation.cleanup_order` does not
  accept it: run it on its own.
  1. From code, list every surface in scope that opens, closes, moves or switches.
  2. Interrupt each one partway: close it while it opens, open it while it closes, pick a third tab
     before the second settles, press Escape mid-animation and check that focus returns to the
     control that opened it.
  3. Send browser-level input from the driver, never an event dispatched from page script. Escape is
     a real key press. A mid-animation click goes to the element's coordinates through the driver's
     mouse, so hit testing applies and the driver does not wait for the element to stop moving.
     **Pointer**: Playwright, "Actionability", <https://playwright.dev/docs/actionability#stable>.
  4. Run each one at full speed and at `animation.inspect_playback_rate`, with reduced motion off and
     on.
  5. Report, per surface, what was tried and whether it held, and name the surfaces not reached.
     Judge what broke against catalog.md "Interruption and exit". Under `--fix`, run the same
     interruption again after the change.
- **`removal`**: which existing animations should go. The burden of proof reverses: "it's already
  there" and "it looks nice" are not defenses. Walk every animation through catalog.md "Should it
  animate" and "Name the purpose", and record the rule that decided it. Then judge the kept ones
  together, a page or flow at a time. Look first at in-app route
  changes, rows that move on hover, charts that redraw, numbers that count up, and table rows that
  animate in on load (catalog.md "Page load"). A route change passes the frequency gate before any
  page role applies. Each verdict is one of:
  - **Delete**: it fails the gate.
  - **Reduce**: it has a purpose but is too much for its frequency or role. Reduce means a smaller
    version of the same motion, at the role and curve the resolved config gives: a hover lift
    becomes a color or opacity change, a frequent slide or scale entrance, or a route change, becomes
    a quick fade, a loop on a persistent element runs once, and an over-long stagger drops to
    `animation.stagger_ms.interval` or becomes one group fade. When that stops carrying the purpose,
    delete it instead.
  - **Keep**: it passes, or a comment or design doc explains why it exists. A rare, first-time
    moment is kept. Motion that prevents a jarring change is kept: deleting it trades a slow
    interface for a disorienting one.

  Report the Keep list too, with the purpose that saved each one. List a kept animation that is
  badly built as a normal finding of this concern. Without that list a reader can't tell a judgment
  from deleting every transition.

  Each Delete and Reduce names the removal hazards below it was checked against, and the cleanup
  it leaves. With `--fix`, a Delete removes the animation, a Reduce replaces it with its smaller
  version and sets only the role and curve that version takes, and a Keep is not edited. No verdict
  adds motion to anything that had none. Removing a dependency is proposed, never done.

### Removal hazards

Removal is not find-and-replace. Check each before deleting:

- **Hidden start state.** A keyframe that holds its start, a library's initial state or a reveal
  class can leave the element at `opacity: 0`. Delete the start state with the animation, or the
  element stays invisible.
- **Code that waits for the animation.** An animation-end or transition-end listener, a timer sized
  to a duration, or a library's exit callback. Delete the wait, or the UI keeps pausing for motion
  that no longer exists.
- **Exit that delays unmount.** A wrapper that holds a component until its exit finishes. Move what
  ran after the exit to where the component closes.
- **Layout animation hiding a jump.** Removing it exposes a layout shift. Keep the animation,
  give the shift it hides as the reason for the Keep, and name `layout-stability` beside the verdict
  as a concern worth a later pass.
- **Focus timed after motion.** Focus moved in an animation callback must move at once.
- **Tests and selectors** that wait for an animation class or duration need the same removal.

### Removal cleanup

Delete what a removal orphaned: keyframes, utilities and tokens with no references, a library's
animated element wrappers with no motion props left, empty exit wrappers, unused variants and
imports. Then search for each removed name to confirm nothing still references it.

## Gotchas

- The bundled CSS linter's own duration limits ignore the config; write-css review mode checks the
  configured `large` instead, which is why the pre-pass goes through it and not the linter directly.
- "Smooth on my machine" is not evidence. A performance finding not reproduced on a device says
  needs a device recording.
- A layer-promotion hint is the last fix, never the first; name the cause.
