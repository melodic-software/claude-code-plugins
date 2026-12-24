# Performance techniques: optimize, protect, and ship

Companion to [techniques.md](techniques.md), continuing this plugin's practice for finding,
proving, shipping, and protecting a performance win in loop-phase order. Each entry states when it
applies, the counter it yields, how it fails, the skill step that uses it, and one context-glue
record naming when to read its upstream source live. The rules a harness must meet before any
number is reported live in [harness-integrity.md](harness-integrity.md). Phases A through E
(target selection, goals, lab rigs, proxy proof, and diagnosis) live in [techniques.md](techniques.md).

## Contents

- [F. Optimization patterns (latency catalog)](#f-optimization-patterns-latency-catalog)
- [G. Protect the win](#g-protect-the-win)
- [H. Ship, roll out, read the field](#h-ship-roll-out-read-the-field)
- [I. Steer and orchestrate](#i-steer-and-orchestrate)
- [J. Write the result up](#j-write-the-result-up)

## F. Optimization patterns (latency catalog)

Used by: `/performance:target` (candidate mechanisms) and `/implementation:implement`. Each pattern
still needs a measured baseline; the catalog names mechanisms, not wins.

### Match the evidence to a change

When the profile or trace already in hand matches a row's first column, try that row's change.
When it matches none, capture more evidence before changing code: working down the table without a
match spends attempts on changes that no measurement pointed at.

| The profile shows | Change to try | Counter | Catalog rows |
|---|---|---|---|
| A network call whose p99 sits far above its median, traced to one backend replica | Hedge: when one replica has not replied after a short delay, send the request to a second, take whichever answers first and cancel the other | p99 latency of the call; extra requests sent | none yet |
| A single task holding the thread for a whole frame, or cost that grows with input length | Split the work into chunks | Longest single task | Progressive reveal; Cut re-renders |
| Work that must happen but lands while input is blocked | Move it ahead of the interaction, after it, or onto another thread | Main-thread blocking during the interaction | Move growing work off the main thread; Static interactive shell; Intent-driven prefetch |
| A fixed cost per call multiplied by a high call count, for example a hook process spawned for every tool call | Batch many items into one call | Calls per user action | none yet |
| The same lookup, parse or render run again on input that has not changed | Cache or memoize the first result | Repeats per operation | Deduplicate repeated lookups; Memoize finished work; Precompiled code cache; Keep expensive components mounted |
| A costly match run on inputs that mostly fail it, or a linear scan answering a keyed question | Put a cheap prefilter or an index in front | Items examined per answer | Cheap prefilter before an expensive match; Normalize before the hot loop |
| Output produced before anyone opens it, like a panel that starts closed | Build it lazily, on first use | Work before first use | none yet |
| A path that dominates the profile and looks necessary | Remove it, after reading its callers first (below) | Executions of that path | Duplicate persistence on the main thread |

**Before deleting a hot path, list who reads its output.** Cost is all a profile ranks; whether
anything consumes the result is a question only that list of readers answers, and it is the only
evidence that the path can go, so the removal row applies once the list is empty. Paths that have
turned out removable this way: a write that repeats the previous one unchanged (the catalog row in
the table), a hook registered for an event no plugin emits any more, and a startup cache rebuild
that no command reads.

**Score a moved task on main-thread blocking during the interaction.** Shifting work ahead of the
interaction, after it or onto another thread leaves its size unchanged, so a process total that
stays flat or rises does not count against the change.

### Perceived performance

| Pattern | Idea | When | Counter | Fails when |
|---|---|---|---|---|
| **Static interactive shell** | Serve a static, usable version of the main input in the first HTML response, so input works while the framework starts | Time to usable is dominated by framework startup | Time to first accepted input | The shell and the real UI disagree (see [G](#g-protect-the-win)) |
| **Placeholder handoff** | The real UI renders over the static copy, and the switch must move nothing | Any static shell | Pixels moved at handoff | Any pixel differs between the two renders |
| **Preserve input across the handoff** | Text typed before the switch is kept, in the order typed | Any shell that accepts input | Lost or reordered keys | Input is dropped at the switch |
| **Progressive reveal** | Show a large structure in parts (a row or cell at a time) so no single update blocks | A large block blocks the first paint of its region | Main-thread blocking per update | Incremental fill causes layout movement |
| **Delay the skeleton** | Show a loading indicator only after a delay, so fast loads never show it | Most loads are fast | Skeleton flashes per load | The delay is longer than users tolerate; the delay is a per-surface human ruling |
| **Perceived-performance tradeoffs** | Whether to fill a structure in parts or all at once, and whether a visual effect is worth its share of the frame budget, are the human's rulings | A change alters what users see while loading | None; a before/after ruling | The agent decides a taste call alone |

- **Pointer**: when you want the case behind a row, fetch the post's [Guardrails section][guard] (static shell and handoff), [Steering section][steer] (fill, delay, and effect rulings), or [An 8-millisecond budget section][budget] (progressive reveal) live; no docs page covers these cases.

### Avoid repeated work

| Pattern | Idea | When | Counter | Fails when |
|---|---|---|---|---|
| **Keep expensive components mounted** | Keep a costly component mounted across navigations instead of remounting it | The same component remounts on every navigation | Mounts per navigation | Stale state leaks between views |
| **Cut re-renders** | Render only the parts whose inputs changed; an incremental renderer updates the changed region and leaves finished output alone | Updates re-render unchanged regions | Renders or commits per interaction | Memo keys are wrong and updates are lost |
| **Memoize finished work** | Cache the processed form of content that will not change, so each update costs only the new part | Streaming or growing content | Work per chunk against content length | Finished parts are later mutated |
| **Deduplicate repeated lookups** | Look a key up once per operation and reuse the result | A profile shows the same lookup repeated | Lookups per operation | The cached result goes stale |
| **Duplicate persistence on the main thread** | Skip a write whose content matches the previous one, then move the remaining writes off the main thread | Background persistence runs on the main thread | Writes per minute | Deduplication drops a real change |
| **Precompiled code cache** | Ship compiled startup code so each launch skips compiling it | Startup parses and compiles the same code every time | Compile time at launch | The cache is stale after an update and silently falls back |

- **Pointer**: when you want the case behind a row, fetch the post's [The brief section][brief] (mounted components, code cache), [Anything can be hill climbed section][climb] (repeated lookups), [Scaling horizontally section][scale] (duplicate persistence), or [An 8-millisecond budget section][budget] (re-renders, finished work) live; no docs page covers these cases.

### Anticipate

| Pattern | Idea | When | Counter | Fails when |
|---|---|---|---|---|
| **Intent-driven prefetch** | Prefetch on an intent signal such as hover, before the click | Navigation targets are predictable | Time from click to render | Prefetches waste bandwidth or load on the server |

- **Pointer**: when you want the prefetch case, fetch the post's [The brief section][brief] live; no docs page covers this case.

### Make the hot path cheap

| Pattern | Idea | When | Counter | Fails when |
|---|---|---|---|---|
| **Cheap prefilter before an expensive match** | Reject inputs that cannot match with a constant-time test before running an expensive regex or parse | Most inputs cannot match | Instructions per input | The prefilter rejects a valid match |
| **Input-dependent slow path** | Some content switches the runtime to a slower representation | Performance varies with content, not size | Time per input class | The corpus lacks the triggering content |
| **Normalize before the hot loop** | Convert input to the fast representation once, before the expensive step | An input-dependent slow path is found | Time per input class | Conversion costs more than it saves |
| **Polymorphic lookup cost** | Dynamic property or dictionary lookups whose shapes vary are a hot-path cost signal (engine-specific) | A profile shows lookup overhead | Instructions per lookup | Engine-specific tuning is applied across engines |
| **Per-keystroke work is a smell** | Work that re-runs on every input event is a first-class candidate | Typing feels slow | Work per keystroke | Debouncing hides the cost instead of removing it |
| **Global selector cost** | A costly style rule that matches broadly slows every DOM change; style recalculation counts find it | DOM changes are slow everywhere | Style recalculations and their time | The rule is removed without checking what it styled |

- **Pointer**: when you want the case behind a row, fetch the post's [Anything can be hill climbed section][climb] (prefilter, lookups) or [Scaling horizontally section][scale] (input-dependent slow path, keystroke work, global selector) live; no docs page covers these cases.

### Move work

| Pattern | Idea | When | Counter | Fails when |
|---|---|---|---|---|
| **Move growing work off the main thread** | Put incremental parsing of growing content in a worker | Parsing competes with rendering | Main-thread blocking time | Message passing costs more than the work |

- **Pointer**: when you want the worker case, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers this case.

## G. Protect the win

Used by: `/performance:protect` and `/performance:verify` Next.

**One benchmark, two uses.** A proven benchmark is both the number the lab work lowers and the
ceiling CI enforces. When: a benchmark proves correlated. Counter: the benchmark's. Fails when: it
gates before it is proven ([D](techniques.md#d-prove-the-proxy)). Used by: `/performance:protect` §1.

- **Pointer**: when deciding whether a benchmark should also gate, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers benchmarks as CI gates for this purpose.

**Ratchet mechanics.** CI fails when the count rises above the checked-in ceiling. When the count
falls, the ceiling is lowered in the same PR that lowered it; a scheduled job that proposes a lower
ceiling as a draft PR is only for a counter that can fall without a PR, and a human merges it.
**Ratchets hold the result** after the push ends. Only counts gate; durations are reported beside
them and never gate. When: a counter-backed goal is MET, unless the change shipped behind a flag
(see Ratchet or revert in [H](#h-ship-roll-out-read-the-field)). Counter: the ratcheted count.
Fails when: the ceiling is lowered automatically past a noisy dip, or a duration is ratcheted.
Used by: `/performance:protect` §3 and §4.

- **Pointer**: when you want a ratchet inside a full optimization loop, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers ratchets.

**Protect a proven win.** Other changes erode a win unless a check holds it, so protection is added
when the win merges. When: the win is merged. Counter: the protected metric over time. Fails when:
protection is deferred until the win is already gone. Used by: `/performance:verify` Next, which
sends a counter MET to `/performance:protect`.

- **Pointer**: when deciding when to protect a win, fetch the post's [Guardrails section][guard] live; no docs page covers win protection.

**Guardrails scale with brittleness.** The more ways an optimization can break without anyone
noticing, the more guardrails it gets. For a duplicated render (a static shell):

| Guardrail | What it checks |
|---|---|
| **Generate the copy from the source** | The static copy is built from the real component, and a test fails when the two differ |
| **Equivalence across configurations** | A test compares the static and real renders at a range of viewport sizes, within a stated pixel tolerance |
| **Input-through-handoff test** | A test enters text during the switch and fails when a character is lost or out of order |
| High-precision field reporting | See [H](#h-ship-roll-out-read-the-field) |

When: an optimization keeps a copy or a fast path that can drift from its source. Counter: none;
each guardrail is a test that passes or fails. Fails when: a brittle optimization ships with the
same checks as a safe one. Used by: `/performance:protect` §5, which names what each case must keep
true and hands the choice of mechanism to `/corrections:codify`.

- **Pointer**: when choosing guardrails for a duplicated render, fetch the post's [Guardrails section][guard] live; no docs page covers guardrails for a static shell.

**Ship instruments with fixes.** A fix that introduces a new mechanism lands with the telemetry or
guardrail that watches it. When: every fix that introduces a new mechanism. Counter: none. Fails
when: instruments are promised for later. Used by: `/performance:protect` §5, which proposes
guardrails beside the ratchet; no skill step ships telemetry.

- **Pointer**: when you want instruments shipped beside fixes at scale, fetch the post's [Scaling horizontally section][scale] live; no docs page covers this practice.

**Scheduled jobs find opportunities.** Run a proven rig on a schedule after its push ends: the
scheduled run catches regressions and surfaces new candidates. When: a rig proved useful. Counter:
the rig's. Fails when: nobody reads the job's output. Used by: no skill step; the project schedules
the rig (`/performance:protect` §4 schedules only ceiling tightening).

- **Pointer**: when turning a rig into a scheduled job, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers scheduled performance rigs.

**Tests before optimizations.** Write the unit test before the optimization. **Fix at your layer,
test the trigger**: when the cause is outside your code, fix within the layer you control and add a
test that simulates the external trigger. When: every optimization. Counter: none. Fails when: the
test is written after the change and passes on both. Used by: `/implementation:implement` (TDD).

- **Pointer**: when you want an external-trigger test case, fetch the post's [Guardrails section][guard] live; no docs page covers this case.

**Codify wins as skills and guardrails.** Turn what was learned into skills and checks so new code
starts fast by default. When: the same fix recurs. Counter: none. Fails when: the lesson stays in a
thread. Used by: no skill step; the human steering the push.

- **Pointer**: when you want the effect of codified wins on new code, fetch the post's [Scaling horizontally section][scale] live; no docs page covers this practice.

**Safety mechanisms before pace.** Have review, tests, and flags in place before the work speeds
up. When: before a push. Counter: none. Fails when: guardrails are added after the first incident.
Used by: `/performance:goal` §4 "What counts as done".

- **Pointer**: when deciding which safety mechanisms a push needs first, fetch the post's [Guardrails section][guard] live; no docs page covers pre-push safety mechanisms.

## H. Ship, roll out, read the field

Used by: `/performance:verify` Next and the project's own release process. This plugin measures; it
does not deploy.

**Small PRs per win.** Split a win into PRs each small enough to review and each carrying one risk;
one workstream produces **many small PRs**, not one large one. When: any win larger than one
reviewable change. Counter: none. Fails when: a risky piece hides in a large diff. Used by:
`/implementation:implement`.

- **Pointer**: when you want PR sizing inside the loop, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers PR sizing for performance work.

**Flags for user-visible changes.** Gate any change a user could see behind a flag. Flags are
temporary: one place tracks every open flag's rollout and removal (**a thread for flag
lifecycle**), and each flag is removed once it is safe, with the removal rate tracked. Each flag is
one of two kinds, with its own removal condition:

| Kind | Purpose | Retire when |
|---|---|---|
| Kill switch | Turn the change off if it breaks | The change has run clean in the field |
| Ramp | Expose the change gradually | Exposure reaches everyone |

When: a change a user could see. Counter: open flags, and flags retired per week. Fails when: flags
accumulate with no owner. Used by: no skill step; the project's release process.

- **Pointer**: when setting up flag tracking, fetch the post's [Guardrails section][guard] live; no docs page covers flag lifecycle for performance work.

**Staged rollout.** Expose a high-risk change in stages: internal users, then a fraction of users,
then all. **Dogfooding catches what metrics miss**: internal users report defects no metric sees.
In this marketplace the stages are main, dogfooded on the operator's hosts, then consumers, who get
the change through a version bump when they update; whether that update is automatic is the
marketplace's auto-update setting, whose default is read live at
[Which marketplaces and plugins auto-update](https://code.claude.com/docs/en/plugins/loading#which-marketplaces-and-plugins-auto-update). When: every
high-risk change. Counter: defects reported per stage. Fails when: a stage is skipped under time
pressure. Used by: no skill step; the project's release process, in this marketplace the operator.

- **Pointer**: when a consumer reports a regression that the operator's hosts would have caught had the release waited, fetch [Run release channels][channels] live; correlate with the post's [Guardrails section][guard].

**Deploy regression watch as a standing duty.** Check each deploy's headline metrics for
regressions, whatever the deploy contained, and keep the dashboards that show them current. When:
continuously. Counter: the headline metrics per deploy. Fails when: only optimization changes are
watched. Used by: no skill step; the project's release process.

- **Pointer**: when writing a standing deploy-watch duty, fetch the post's [The brief section][brief] live; no docs page covers deploy regression duty for an agent.

**Read the field after shipping.** Confirm the lab result in field data. **Segment field reads**:
one read per platform, build, and environment, compared across **dated field windows** (two fixed
date ranges), not one aggregate. When: after every shipped win. Counter: the field percentile per segment. Fails
when: an aggregate hides a regression on one platform. Used by: no skill step; the project's release
process.

- **Pointer**: when you want the field read inside the loop, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers a per-goal field read.

**Field read for Claude Code hook behavior.** For Claude Code's own hook latency the field read is
`/harness-ops:observability latency`, taken before and after the release and compared. Its limits:
one open-ended window per call (`--days` or `--since`, with no end date), so the before read is
taken at release; grouping by lane and hook event only; fires compacted to the cold tier are
excluded. For any other subject, the field source is the telemetry the project's own instructions
name. When: a change to Claude Code hook behavior shipped behind a flag. Counter: none; the read
reports per-event p50 and p95 durations before and after. Fails when: the before read is taken
after the release, so both reads cover the change. Used by: no skill step; the operator shipping
the hook change.

- **Pointer**: when you need the attributes the latency read uses, fetch the monitoring page's [Hook execution complete event][hook-complete] live.

**Ship telemetry to size prevalence.** Deploy the new event first, then read how often the defect
happens in the field. When: a defect's frequency is unknown. Counter: share of sessions affected.
Fails when: the fix ships in the same change as the event, so there is no baseline. Used by: no
skill step; the project's release process.

- **Pointer**: when sizing a defect's prevalence, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers prevalence telemetry for this purpose.

**High-precision field reporting.** Report the guarded quantity in the field at full precision
(below one pixel for movement), and open a workstream on any value above zero. When: a guardrail
protects a brittle optimization. Counter: the quantity at full precision. Fails when: rounding
hides the first small regression. Used by: no skill step; the project's release process.

- **Pointer**: when choosing field precision for a guardrail, fetch the post's [Guardrails section][guard] live; no docs page covers this practice.

**Ratchet or revert.** If the field read shows the gain, ratchet the benchmark; if it does not, turn
the flag off and return to the change. When: a change shipped behind a flag, after the field read.
Counter: the benchmark's. Fails when: a win that did not show in the field is ratcheted anyway.
Used by: `/performance:verify` Next.

- **Pointer**: when deciding between ratchet and revert, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers ratchets.

## I. Steer and orchestrate

Running many workstreams at once is the subject of the orchestration chapter of
`/playbooks:fable-5` (if enabled). Used by: the
human steering a push; no performance skill step points here. What stays here:

**Standing role brief.** A standing brief lists the surfaces owned, the duties as verbs, and an
**explicit autonomy statement**: the autonomy the work aims for and the autonomy allowed today.
Template:

```text
Surfaces you own: <surfaces>. Duties: <verb>, <verb>, <verb>. Propose <what>; report to <who>.
Autonomy target: <target>. Allowed today: <current limit>.
```

When: starting any multi-session push. Counter: none. Fails when: the autonomy limit is left
implicit. Used by:
the merge lane prompt in
[`prompts/loops/merge-lane.md`](https://github.com/melodic-software/claude-code-plugins/blob/main/prompts/loops/merge-lane.md), whose limit
lives in [`plugins/autonomy/reference/guardrails.md`](https://github.com/melodic-software/claude-code-plugins/blob/main/plugins/autonomy/reference/guardrails.md).

- **Pointer**: when writing a standing brief, fetch the post's [The brief section][brief] live; no docs page covers standing performance briefs.

**Time-boxed push.** Bound the effort in time so ambition and scope are set against a deadline.
When: a push with many candidates. Counter: none. Fails when: the box is extended instead of the
scope cut. Used by: no skill step; the human steering the push.

- **Pointer**: when sizing a time-boxed push, fetch the post's [The brief section][brief] live; no docs page covers this practice.

**Leave unplanned capacity.** Plan a push with capacity left for workstreams the agent proposes
once measurement starts, with no fixed share. When: planning a push. Counter: none. Fails when: the
plan is fully allocated before measurement starts. Used by: no skill step; the human steering the
push.

- **Pointer**: when planning a push's capacity, fetch the post's [The brief section][brief] live; no docs page covers this practice.

**Options menu, human picks.** The agent lays out the measurement options and asks which to start
with. When: several counters are possible. Counter: none. Fails when: the agent starts all of them
unasked. Used by: no skill step; the human steering the push.

- **Pointer**: when you want an options menu in practice, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers this practice.

**One human owner per workstream.** Each workstream has one named person who makes its rulings.
When: more than one workstream runs. Counter: none. Fails when: rulings stall with no owner. Used
by: no skill step; the human steering the push.

- **Pointer**: when assigning workstream owners, fetch the post's [Steering section][steer] live; no docs page covers human ownership of performance workstreams.

**Widen scope only behind guardrails.** Ask the agent for larger changes only when the guardrails
in [G](#g-protect-the-win) are in place. When the agent holds back a change because merging or
deploying is slow, **remove the latency excuse**: the human commits to merging and deploying it
promptly. Inside one goal, `/performance:climb` keeps attempting after the target is met until the
goal's `min_attempts` is reached. Past that goal, a met target does not close a workstream that
still has measured candidates; the human, not an automated nudge, starts the next goal, within the
human's own `/goal` or `/loop` condition.
When: guardrails from [G](#g-protect-the-win) are in place. Counter: none. Fails when: wider scope
is pushed without them. Used by: no skill step; the human steering the push.

- **Pointer**: when deciding whether to push for wider changes, fetch the post's [Steering section][steer] live; no docs page covers steering an agent's ambition on performance work.

**Sidequests can pay off.** Let a side investigation run when it shows signal; it may become a main
win. When: a side finding has a measurement. Counter: the side finding's own. Fails when: sidequests
run with no number. Used by: no skill step; the human steering the push.

- **Pointer**: when you want a sidequest that became a main win, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers this practice.

**Fix upstream.** When the cause is in a dependency, contribute the fix upstream as well as working
around it locally. When: a profile ends in a dependency. Counter: none. Fails when: the local
workaround outlives the upstream fix. Used by: no skill step; the human steering the push.

- **Pointer**: when a profile ends in a dependency, fetch the post's [What's next section][next] live; no docs page covers upstream fixes from a performance push.

**Performance review for other teams.** Once the practice has a standing owner, review other
teams' performance-sensitive changes before they merge. When: the practice has a standing owner.
Counter: none. Fails when: review happens only after regressions. Used by: no skill step; the
practice's standing owner.

- **Pointer**: when offering performance review to other teams, fetch the post's [Scaling horizontally section][scale] live; no docs page covers this practice.

**Standing practice.** Keep reading the rigs and ratchets after a push ends; the practice continues
without a push. When: after the push ends. Counter: the rigs' and ratchets' own. Fails when: the
rigs and ratchets stop being read. Used by: no skill step; the practice's standing owner.

- **Pointer**: when deciding what continues after a push, fetch the post's [What's next section][next] live; no docs page covers this practice.

## J. Write the result up

Used by: `/performance:verify` §5 Report.

**Side-by-side recording as proof.** A before/after recording shows a perceptible fix, and a change
users can see goes to its human owner with before/after media for a ruling. When: the change is
visible. Counter: counts taken from the recording (see [C](techniques.md#c-lab-measurement-and-rigs)). Fails
when: a perceptible change is reported only as a number. Used by: the
`/source-control:pull-request` create step's Verification drafting, which lists before/after
captures for a change to rendered output for the person to attach.

- **Pointer**: when deciding which changes need a human ruling with media, fetch the post's [Steering section][steer] live; no docs page covers before/after media for performance rulings.

**Blocking, CPU, and smoothness together.** Report total main-thread blocking, CPU share, and
sustained frame rate together. When: a rendering or streaming change. Counter: frames over budget.
Fails when: one of the three improves at the others' expense unreported. Used by: no skill step; the
author of the change's report.

- **Pointer**: when you want the three reported together, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers this reporting set.

**Report slow hardware and worst case.** Report results on slower hardware and the worst stall next
to the typical number. When: every rendering or startup result. Counter: none; the worst stall is a
duration. Fails when: only the fast
machine's median is reported. Used by: `/performance:verify` `Not covered:`.

- **Pointer**: when you want slow-hardware and worst-case results reported, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers this reporting practice.

**Per-row results, not only the aggregate.** Report each platform and product row alongside the
aggregate, and combine speedup ratios with a **geometric mean**, not an arithmetic mean. Sources
disagree: [Eeckhout](https://doi.org/10.1109/LCA.2024.3361925) argues for the harmonic mean, so
always show the rows. When: a report covers several measurements. Counter: none. Fails when: one
large row dominates an arithmetic mean. Used by: `/performance:verify` §5 (the geometric-mean rule).

- **Pointer**: when you want a per-row table with a geometric-mean aggregate, fetch the post's [opening section][post] live; no docs page covers this reporting practice.

**Human-cost framing.** Multiply the per-operation saving by frequency to state aggregate user time
saved, and label it an estimate. When: communicating impact. Counter: none. Fails when: the
estimate is presented as a measurement. Used by: no skill step; the author of the impact statement.

- **Pointer**: when you want an aggregate user-time estimate in practice, fetch the post's [opening section][post] live; no docs page covers this framing.

**State remaining gaps.** List what the result does not cover yet: other percentiles, other
journeys, extreme inputs. When: every report. Counter: none. Fails when: the list is omitted, or
reads `none` while something went unexercised. Used by: `/performance:verify` §5 `Not covered:`.

- **Pointer**: when you want remaining gaps stated in practice, fetch the post's [What's next section][next] live; no docs page covers this reporting practice.

[post]: https://claude.dev/blog/how-we-made-claude-ai-faster/
[brief]: https://claude.dev/blog/how-we-made-claude-ai-faster/#the-brief
[climb]: https://claude.dev/blog/how-we-made-claude-ai-faster/#anything-can-be-hill-climbed
[loop]: https://claude.dev/blog/how-we-made-claude-ai-faster/#the-loop-thread-by-thread
[scale]: https://claude.dev/blog/how-we-made-claude-ai-faster/#scaling-horizontally
[guard]: https://claude.dev/blog/how-we-made-claude-ai-faster/#guardrails
[steer]: https://claude.dev/blog/how-we-made-claude-ai-faster/#steering
[budget]: https://claude.dev/blog/how-we-made-claude-ai-faster/#an-8-millisecond-budget
[next]: https://claude.dev/blog/how-we-made-claude-ai-faster/#whats-next
[hook-complete]: https://code.claude.com/docs/en/monitoring-usage#hook-execution-complete-event
[channels]: https://code.claude.com/docs/en/plugins/host-marketplace#run-release-channels
