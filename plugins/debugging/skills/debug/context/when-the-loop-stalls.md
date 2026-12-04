# debug: when the loop stalls

## Intermittent failures

Here the goal is a failure rate you can measure, not a failure on every run. Track the rate as a
number (failed runs out of total) and raise it until roughly every other run fails; at a rate near
one run in a hundred, the difference between two changes disappears into chance. Three levers raise
it, used in any combination:

| Lever | What to change |
|---|---|
| Timing | insert sleeps between the steps you suspect of racing, or shrink the gap between them |
| Pressure | load the machine (CPU, disk, network) while the loop runs |
| Volume | fire the trigger 100 times or more per loop run, and run several copies in parallel |

## When no loop can be built

This is a full stop: no Phase 2 and no guessing at causes. Report instead, in four parts:

1. **Tried.** Each loop kind from the SKILL.md "Picking a loop" table you attempted, and what blocked it.
2. **Blocker.** What is missing: the environment, the data, or a way to observe the failure.
3. **Request.** Ask the user for whichever of these would remove the blocker: permission to add
   short-lived production instrumentation, a redacted capture (a screen recording with timestamps,
   a core dump, a log dump, a HAR file), or access to an environment where the failure occurs.
4. **Lessons.** The lessons about driving the app, as Phase 6 "Leave a record" gives them.

When the artifact in hand is a CPU profile, heap snapshot or performance trace and nothing reproduces, hand it to `/debugging:analyze-profile`. It reads the recording down to a file:line cause without a loop; bring that cause back here for the fix and its regression test.

## When to escalate

**Second failed fix.** Take a raised database write timeout and an added insert retry that both still fail the Phase 1 loop. Both rest on the claim that the database is timing out, so the loop's next job is to check that claim (does any write actually time out?) instead of trying a third fix. Whenever a second fix fails, reduce what the fixes share to one checkable claim like that one and test it the same way; when the symptom is uneven across actors, run the Phase 3 tally before that test. This check is advisory; Phase 1 stays the only hard gate.

If after 3 hypothesis-test cycles no candidate is panning out:

- The hypothesis ranking was probably wrong. Go back to Phase 3, re-survey the repo, look for what was missed
- The loop may not be tight enough. Go back to Phase 1 and hold the loop to the exit check again
- The bug may need redesign rather than a patch. Re-scope it with `/planning:interview` (if enabled) (it hands off to `/planning:plan` (if enabled)), or your environment's own planning capability otherwise
- Do not push through a fifth or sixth attempt. That is how technical debt compounds and "fixes" break unrelated code
