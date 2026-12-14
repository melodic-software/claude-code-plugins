# Write Motion Tests

Use this route for a test of an animation or transition: how long it runs, where it ends, and what
it does for a person who asked for less motion. The TDD cadence in [write.md](write.md) still
applies, and each invariant below is one slice. A motion test fixes its scenario and asserts a rule
that survives any redesign of the animation; [property.md](property.md) is the route for generated
inputs.

## Assert invariants, never frames

A recorded frame sequence, a frame-value baseline or a snapshot of an easing curve is a change
detector: it fails on every legitimate retune of the curve or the duration and proves no behavior
(`testing:test-value`). The standing guard is five invariants:

| Invariant | The test asserts |
|---|---|
| Rest state | Once the animation has finished, the element holds its resting value and no animation is still running on it |
| No jump | The value continues from where it was when the animation starts, and the last value is the resting value: it never snaps at either end |
| Duration within budget | The measured run time is at or under the budget for the animation's role |
| Exit no longer than entrance | An exit runs no longer than its entrance, and no longer than the exit factor times it when the budget sets one |
| Reduced motion removes movement | With the platform's reduced-motion setting on, nothing travels, scales or rotates, and the end state is reached with no traversal; a change of opacity or color may remain |

The table covers a finite animation the interface runs by itself. Outside it:

- **A loop** has no rest state and no duration budget.
- **A spring** has no fixed duration: take its settle limit from the project, not from a duration role.
- **Explanatory or marketing motion** may run longer than a role allows: use the limit the project sets for it.
- **An exit that removes the element** rests when the element is gone: assert that.
- **A deliberately instant change** has no jump to find and no entrance to compare an exit with.
- **Movement the user is directly producing**, or that is essential to the meaning, may stay with
  reduced motion on.

Pointers: [WCAG 2.3.3, Animation from Interactions](https://www.w3.org/WAI/WCAG22/Understanding/animation-from-interactions.html#success-criterion)
for interaction-triggered motion that can be turned off; [Material Design, dynamic durations](https://m1.material.io/motion/duration-easing.html#duration-easing-dynamic-durations)
for exits that may run shorter than entrances.

## Where the budget comes from

The budget is the project's own: a number copied from the animation under test restates the code,
and `testing:test-value` §1 rules that out. Take the budget and any exit
factor from the project's motion tokens or design notes. Where it has none, the `user-interface`
plugin's config (if enabled) gives them: the resolved `animation.duration_ms.<role>` value for the
role the animation plays, and `animation.duration_ms.exit_factor`; that plugin's README says where
its config resolves. With neither, ask; an unattended run states the figure it assumed in the summary.

## Measure the animation, not the wall clock

Read the animation's own timeline where the platform exposes one (its target, timing and end
values); otherwise sample the animated property over time, and allow a sampled duration one
sampling interval of error. Wait on its completion signal or advance a fake clock, per the clock and
no-sleep rules in [write.md](write.md#determinism-controls). The tool that exposes the timeline, and
the switch for the reduced-motion setting, come from this
repository's UI test tooling and its current docs at run time.

For reduced motion on an animation that moves something, run the same scenario with the setting
on and off and assert the difference: with it off the movement is present, with it on it is absent.
A run with it on passes vacuously when the animation never moved.

## Frame-value baselines

A committed frame-value baseline is never a standing gate. It is allowed only as a temporary pin,
which [characterization.md](characterization.md#characterization-recipe) governs; once the change
lands, rewrite it as one of the invariants above or delete it.
