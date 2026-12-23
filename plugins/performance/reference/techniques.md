# Performance techniques

This plugin's own practice for finding, proving, shipping, and protecting a performance win, in the
order the loop uses it. Each entry is a rule the plugin applies: when it applies, the counter it
yields, how it fails, and the skill step that uses it. Each entry then carries one context-glue
record naming when to read its upstream source live; the catalog keeps none of that source's text,
figures, or quotes. The rules a harness must meet before any number is reported live in
[harness-integrity.md](harness-integrity.md).

This file covers phases A through E (target selection, goals, lab rigs, proxy proof, and
diagnosis). Phases F through J (optimization patterns, protecting wins, shipping and field reads,
steering, and write-ups) live in
[techniques-optimize-and-ship.md](techniques-optimize-and-ship.md).

## Contents

- [A. Choose the target](#a-choose-the-target)
- [B. Define the goal and its boundary](#b-define-the-goal-and-its-boundary)
- [C. Lab measurement and rigs](#c-lab-measurement-and-rigs)
- [D. Prove the proxy](#d-prove-the-proxy)
- [E. Diagnose](#e-diagnose)

Companion file ([techniques-optimize-and-ship.md](techniques-optimize-and-ship.md)):

- [F. Optimization patterns (latency catalog)](techniques-optimize-and-ship.md#f-optimization-patterns-latency-catalog)
- [G. Protect the win](techniques-optimize-and-ship.md#g-protect-the-win)
- [H. Ship, roll out, read the field](techniques-optimize-and-ship.md#h-ship-roll-out-read-the-field)
- [I. Steer and orchestrate](techniques-optimize-and-ship.md#i-steer-and-orchestrate)
- [J. Write the result up](techniques-optimize-and-ship.md#j-write-the-result-up)

## A. Choose the target

**Instrument before ranking.** When no candidate has a number that can be re-run on demand, the
first recommendation is to add one; a candidate without a number cannot be optimized. When: any
time the candidate list is ranked on suspicion. Counter: whichever count the new instrument
produces. Fails when: the new number does not track what users feel (see
[D](#d-prove-the-proxy)). Used by: `/performance:target` Evidence tiers ("instrument this first").

- **Pointer**: when explaining why a new measurement outranks a guessed fix, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers measurement-led target selection.

**Add an instrument when the list goes flat.** When the current measurements stop producing
candidates, add a new measurement rather than re-ranking the same list. When: the ranked list has
gone flat or every candidate is E3 or E4. Counter: the new instrument's. Fails when: instruments
pile up with no owner and no correlation check. Used by: `/performance:target` Evidence tiers.

- **Pointer**: when you want worked cases of a new instrument surfacing candidates, fetch the post's [Scaling horizontally section][scale] live; no docs page covers instrument-driven candidate discovery.

**A complaint names a candidate, not a rank.** A report that the product feels slow puts an
operation on the candidate list; it never decides the order. When: a user or teammate names a slow
operation. Counter: none until instrumented. Fails when: the anecdote is ranked above a
measurement. Used by: `/performance:target` Inputs.

- **Pointer**: when you want the case of user reports opening a performance push, fetch the post's [opening section][post] live; no docs page covers complaint-led candidate intake.

**Journey-based scoping.** Pick the few user journeys that usage data shows carry most of the use,
and optimize those. Crossing journeys with platforms and products gives the **measurement matrix**,
the full list of measurements to baseline. Tie every candidate project to the journey it moves
(**project list tied to journeys**). When: the product surface is wide and effort must be pointed.
Counter: one per matrix cell. Fails when: journeys are chosen by intuition rather than from usage
data. Used by: `/performance:target` Inputs and Output.

- **Pointer**: when choosing journeys from usage data, fetch the post's [The brief section][brief] live; no docs page covers journey selection for a performance push.

**Audit telemetry before trusting it.** Before ranking from a telemetry store, check that its
events fire where expected and that its numbers agree with a direct measurement. When: a telemetry
store is the input. Counter: none; the output is a list of gaps. Fails when: a missing event reads
as zero cost. Used by: `/performance:target` Inputs (telemetry row).

- **Pointer**: when setting up a standing telemetry review, fetch the post's [The brief section][brief] live; no docs page covers telemetry audits before ranking.

**Estimates in the target unit.** Estimate each candidate's gain in the metric's own unit
(milliseconds, spawns). An estimate may set the goal's Realistic target only for a candidate whose
cost was measured: the measured cost minus the estimated gain of the planned change, summed when
several changes aim at this metric, labeled estimate at the goal's human gate. When: sizing a set
of candidates, or proposing a Realistic target. Counter: none. Fails when: it sets a target with no
measured cost, or the target loses its estimate label. Used by: `/performance:target` Evidence
tiers (E3); `/performance:goal` §3.

- **Pointer**: when deciding whether a target is specific and measurable enough to set, fetch [Define your success criteria][success] live; correlate with the post's [The brief section][brief].

**Subscriber census on a hot interaction.** Count the observers, hooks, and subscriptions that run
on a per-input path (a keystroke, a tool call). When: an interaction feels slow and does little
visible work. Counter: subscribers fired per interaction. Fails when: the census counts
registrations instead of executions. Used by: `/performance:target` E1; for process spawns,
[`scripts/spawn-census.sh`](../scripts/spawn-census.sh) already runs it.

- **Pointer**: when you want a worked census on a UI input path, fetch the post's [Scaling horizontally section][scale] live; no docs page covers per-interaction subscriber censuses.

**Raise the bar on hot paths.** A change to code that runs on every instance of a frequent
operation gets more tests, smaller diffs, and a flag. When: the target is startup, input handling,
or a per-event path. Counter: none. Fails when: a hot-path change ships with cold-path review. Used
by: `/performance:target` Output.

- **Pointer**: when deciding how much review a hot-path change needs, fetch the post's [Guardrails section][guard] live; no docs page covers hot-path review policy.

**Re-scan for candidates.** When early targets are met or the list has gone stale, re-run
`/performance:target` over the whole surface, including paths nothing measures yet, and ask for
candidates outside the current list. When: early targets were hit, or the list has gone stale.
Counter: none. Fails when: the re-scan re-ranks the same list without adding a measurement. Used
by: `/performance:target` (re-scan).

- **Pointer**: when wording a re-scan request, fetch the post's [The brief section][brief] live; no docs page covers candidate re-scans.

## B. Define the goal and its boundary

**Time-to-usable as the end event.** A user-facing duration starts at a user interaction and ends
when the user can act on the result (the input accepts typing), not when loading finishes. Client
and server work are separate numbers, so the client's share of a round trip is measured on its
own. Two durations compare only when their start and end events match (**comparable
boundaries**). When: writing the metric for any user-facing operation. Counter: none; this fixes
what the duration means. Fails when: two measurements with different start or end events are
compared. Used by: `/performance:goal` §1.

- **Pointer**: when choosing the start and end events for a journey, fetch the post's [The brief section][brief] live; no docs page covers journey measurement boundaries.

**Name the start state.** Cold start (nothing cached or running), fresh load (a new page load with
the process warm), and warm navigation (a move inside a loaded app) are different measurements. Say
which one. When: every goal. Counter: none. Fails when: a warm number is reported against a cold
baseline. Used by: `/performance:goal` §1.

- **Pointer**: when you want start states reported side by side, fetch the post's [opening section][post] live; no docs page covers start-state labeling for app journeys.

**Field percentile as the headline.** Report a named real-user percentile per journey. When: field
data exists. Counter: none. Fails when: a lab mean stands in for a field percentile. Used by:
`/performance:goal` Percentiles (the plugin keeps p50 and p95 as its house default).

- **Pointer**: when comparing this plugin's percentile default with a field headline, fetch the post's [opening section][post] live; no docs page covers per-journey field percentiles for app performance.

**Define the defect precisely.** Count only what the definition covers. For layout movement,
count every shift after first paint that the user did not ask for, including shifts during load,
and inspect shifts flagged as following recent input instead of dropping them unread. When: the
target is a defect rate, not a duration. Counter: occurrences under the definition. Fails when: the
definition is loose enough to count user-caused movement. Used by: `/performance:goal` §1.

- **Pointer**: when deciding which layout shifts count, fetch web.dev's [Expected versus unexpected layout shifts][cls] live; correlate with the post's [The loop, thread by thread section][loop].

**Measure the underlying signal.** Go below a composite score to the raw events it is built from.
When: a composite score is green while the symptom is visible. Counter: raw event count or
magnitude. Fails when: the raw events are summed back into the same composite. Used by:
`/performance:goal` §1 and Gotchas.

The browser's shift events miss some movement: a move made with a transform, movement inside a
cross-origin frame, an element that grows without moving its own start (only what it pushes is
reported), and a shift outside the viewport that the reader meets on scrolling. Only a screen
recording of the run shows those, so check one when the events are clean but movement is visible.

- **Pointer**: when a layout score is green but movement is visible, fetch the post's [The loop, thread by thread section][loop] live.

**Instrumentation parity.** Every surface compared in one ranking carries the same start and end
marks. When: one surface lacks the marks the others have. Counter: none. Fails when: surfaces are
ranked against each other with different marks. Used by: `/performance:goal` §1.

- **Pointer**: when one surface lacks the marks others have, fetch the post's [Steering section][steer] live; no docs page covers cross-surface timing marks.

**Baseline window.** New instrumentation yields a number only after data accumulates. Plan for the
window, and use a lab measurement meanwhile. When: the metric depends on field data that does not
exist yet. Counter: none. Fails when: a goal is set before the baseline exists. Used by:
`/performance:goal` §2.

- **Pointer**: when planning around a new event's first data, fetch the post's [Steering section][steer] live; no docs page covers baseline windows for new instrumentation.

**Price effects in frame budget.** State a visual effect's cost as a share of the frame budget
(1000 ms divided by the display's refresh rate). When: an animation or effect competes with
rendering. Counter: milliseconds per frame, or frames over budget. Fails when: the effect is judged
on appearance alone. Used by: `/performance:goal` §1; the human rules on the tradeoff (see
[F](techniques-optimize-and-ship.md#perceived-performance)).

- **Pointer**: when an effect's frame cost needs a human ruling, fetch the post's [Steering section][steer] live; no docs page covers effect-versus-budget rulings.

### Parallel units on one event

When several units run in parallel for one user-visible event (hooks on one Claude Code hook event,
parallel CI jobs surfaced as one wait, concurrent requests behind one barrier), the user waits for
the **slowest** unit, not the sum. Record:

- **Event metric:** wall-clock time for the whole event, not the sum of per-unit CPU.
- **Unit metric:** the unit under study plus its **marginal cost**: the excess over the next-slowest
  peer on that event. A Stop hook at 300 ms matters only when it is 300 ms above the next-slowest
  Stop hook, not when read in isolation.
- **Event-level target:** the realistic and ideal targets for the user-visible wait, held beside the
  unit-level targets.
- **Summed CPU or syscall totals:** optional secondary figures; never a substitute for the event
  wall-clock target.

On MSYS/Cygwin, when the counter is a process count, state which accounting the goal uses (Job
Object +2 per external command vs PATH-shim `spawns=`); see
[harness-integrity.md](harness-integrity.md#process-counting-on-msyscygwin-git-bash).

Claude Code hooks are one example of parallel units, not the definition. This plugin treats the
hooks matching one event as parallel units and reads the event's wall time from the event-level
duration Claude Code reports, never from a sum of per-hook times.

- **Pointer**: when checking whether matching hooks run in parallel, fetch the hooks reference [Hook handler fields][hooks] live; when you need the event-level duration attribute, fetch the monitoring page's [Hook execution complete event][hook-complete] live.

### Scaling arm when state grows with use

When the subject **reads state whose size grows with real use** (session transcripts, append-only
logs, unbounded histories, caches that accumulate entries, databases, queues), a single-size
measurement can pass while realistic use fails.

- Measure at **two or more sizes** spanning realistic use (for example 50 KB and 10 MB of the same
  transcript shape, not two sizes that exercise different code paths). Record each arm's size and
  result.
- **Done when** carries a stated bound: cost stays flat as size grows, or grows only within a named
  bound (for example "p50 does not grow faster than linear in the new bytes per Stop", or cost per
  new unit of content).
- When the bound is unknown, the scaling arms establish it and the goal is not locked until the
  human states one. Stop and say what is blocked; do not pick the bound for them.
- `/performance:target` should flag such candidates when ranking; if it did not, name the
  growing-state read in the goal anyway.

## C. Lab measurement and rigs

**A lab number for every iteration.** Build a lab measurement the agent can re-run alone, so an
iteration never waits for field data. **Unattended runs need a lab signal** most, since no one is
there to read the field for them. When: the field read takes longer than one iteration. Counter:
the lab benchmark's. Fails when: the lab number is never checked against the field (see
[H](techniques-optimize-and-ship.md#h-ship-roll-out-read-the-field)). Used by: `/performance:snapshot`.

- **Pointer**: when planning an unattended run's measurement, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers lab signals for unattended optimization.

**Reproduce with a benchmark.** Before any fix, have a benchmark that fails, or reads high, on the
unfixed code. When: always, before a fix. Counter: the benchmark's. Fails when: the benchmark
passes on the unfixed base. Used by: `/performance:target` and `/performance:snapshot` baseline.

- **Pointer**: when you want the reproduce step in a full optimization loop, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers a per-goal optimization loop.

**Instruction-count recipe.** For a CPU-bound hot path in one process, count instructions executed
under a CPU simulator and compare with a checked-in baseline. Durations need sample counts and
percentiles; a counter needs neither, only two agreeing runs on the unchanged subject before it is
trusted (harness-integrity rule 1). `ratchet.py add` and `propose-tighten` measure twice by
default, and `--runs` tunes it. When: the hot path is CPU-bound code in one process. Counter:
instructions executed. Fails when: the deterministic mode is assumed rather than checked, or
another event's total is read as the instruction count. Used by: `/performance:snapshot` step 2.
The simulator, and which of its events is the instruction count, come from the repository's own
conventions, with `/discovery:research` where they do not settle it, never from this plugin. When
neither resolves one, report the recipe as unresolved and skip it.

- **Pointer**: when you want the recipe in a full optimization loop, fetch the post's [Anything can be hill climbed section][climb] live.

**Deterministic counters by layer.** When instruction counts are unavailable (a browser, a
multi-process path), use the counter in this table that matches the subject's layer:

| Counter | Where it applies |
|---|---|
| Process spawns, syscalls, queries, round trips | Shell, service, and data paths (this plugin's default) |
| Instructions executed | Single-process, CPU-bound code under a simulator |
| Framework commits (renders) per interaction | UI frameworks with a commit phase |
| Function call counts | Runtimes with precise coverage |
| Layout and style recalculation counts | Browser rendering |
| DOM mutations | Browser pages |

This plugin ships no script for counters other than spawns. A counter of any kind is added with
`ratchet.py add` as a `.performance/ratchets.json` entry whose command prints `<field>=<number>`,
its goal text carrying the goal's Correlation clause. Reopen the question of a bundled counter when
a measured single-process CPU-bound Python or Node path appears; until then, run the
instruction-count recipe by hand.

When: instruction counts are unavailable for the subject. Counter: the row that matches the
subject's layer. Used by: `/performance:target` "Name the counter"; `/performance:snapshot` step 2;
`/performance:protect` §1. Fails when: a counter is climbed before it is shown to track the clock
([D](#d-prove-the-proxy)).

- **Pointer**: when choosing a browser counter, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers deterministic browser counters as a set.

**Attribute by region and phase.** Label each event with the UI area it affected and the load stage
it occurred in, so one aggregate splits into separate causes. When: one aggregate hides several
independent causes. Counter: events per region per phase. Fails when: region names drift from the
UI they label. Used by: `/performance:snapshot` step 2; `/performance:target` for naming the
symptom.

- **Pointer**: when mapping a layout shift to the elements that moved, fetch the post's [The loop, thread by thread section][loop] live.

**Force the bad ordering in a test.** For an intermittent race, write a test that delays one
dependency past the event it races (for example, data arriving after first paint), so the bad
ordering happens on every run. Then **a binary test is the benchmark**: for a defect that either
happens or does not, the benchmark fails on any occurrence. The proof is red N/N on the base and
green N/N on the change, with N chosen per check and recorded ([harness-integrity rule 3][hi3]).
When: the defect is intermittent. Counter: failing runs out of N. Fails when: the forced delay does
not match the real ordering. Used by: `/performance:snapshot` and `/performance:verify` §4.

- **Pointer**: when you want a worked forced-ordering test, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers forced-ordering performance tests.

**Count the defect in the recording.** When a screen recording is the only evidence, count from it:
elements that move, appear, or disappear between frames. When: the only evidence is a screen
recording. Counter: moved, appeared, and vanished elements. Fails when: frames are sampled too
sparsely to see a move. Used by: `/performance:target` Inputs.

- **Pointer**: when counting a defect from a recording, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers counting defects from recordings.

**Representative content in the corpus.** Benchmarks and differentials include realistic content:
non-ASCII punctuation, long inputs, large documents. When: building any benchmark corpus. Counter:
none. Fails when: an ASCII-only corpus misses a slow path real content triggers (see
[F](techniques-optimize-and-ship.md#make-the-hot-path-cheap)). Used by: `/performance:snapshot`; `/performance:verify` §2.

- **Pointer**: when you want a case of content triggering a slow path, fetch the post's [Scaling horizontally section][scale] live; no docs page covers content-dependent benchmark corpora.

**Report first pass and later passes separately.** Cold first execution and warm repeats are
separate numbers. When: the path compiles, caches, or allocates on first use. Counter: per-pass
duration or count. Fails when: an average hides a slow first pass. Used by: `/performance:snapshot`
Warmup.

- **Pointer**: when you want first and later passes reported apart, fetch the post's [Scaling horizontally section][scale] live; no docs page covers per-pass reporting.

**Name the lab's blind spot.** State what the harness cannot see, for example browser chrome a
headless run lacks, or hardware a container lacks. **Environment-specific conditions** (managed or
policy-configured environments) belong on the same list. When: every lab report. Counter: none.
Fails when: a lab pass is reported as covering the field. Used by: `/performance:verify` §2 (the
unexercised mode).

- **Pointer**: when you want a defect the lab could not see, fetch the post's [Guardrails section][guard] live; no docs page covers lab blind-spot reporting.

**Put the metric in the demo.** Show a live readout of the metric in the demonstration, such as a
frame-rate counter drawn in the page. When: showing a perceptual fix. Counter: the readout's. Fails
when: the readout itself costs frames. Used by: `/performance:snapshot`.

- **Pointer**: when building an in-page readout, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers in-demo metric readouts.

**Rig checks.** Before trusting a rig against a new target, run these in order:

| Check | What it asks | Fails when |
|---|---|---|
| **Question the rig's ceiling** | Does the rig cap the metric and hide headroom? A rig that ticks at a fixed rate cannot show smoothness above that rate. | A capped reading is reported as the product's limit |
| **Confirm rig capability first** | Can the harness measure the new target at all? Confirm it before re-running. | The re-run proceeds on an unconfirmed rig |
| **Deterministic stepping** | Advance time in controlled ticks so each unit (a frame) reads the same on every run. | Stepping changes the workload's scheduling |
| **Rig self-check** | N ticks in produce exactly N units out. | The check is skipped and dropped units read as speed |
| **Budget fit per unit** | Report how many units fit the budget, not an average. A count over budget is a counter. | The mean hides the slow units |

When: before trusting a rig against a new target. Counter: units the self-check dropped, and units
over budget. Fails when: a check is skipped; each row names its own failure. Used by:
`/performance:snapshot` steps 1-2; `/performance:goal` §2 is the floor-first analog.

- **Pointer**: when building a stepped browser rig, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers rig checks for stepped rendering.

### Verification records

**Call counts and timings in separate runs.** Take call counts with precise coverage on, and time
the path in a separate run with it off. When: call counts come from precise coverage. Counter:
function call counts. Fails when: a timing is taken with coverage on. Used by:
`/performance:snapshot` step 4 (two rigs).

- **Pointer**: when you need what enabling precise coverage changes, fetch `Profiler.startPreciseCoverage` in [`js_protocol.json`][cdp-js] live.

**Stepped frames through DevTools.** A browser rig that steps frames uses
`HeadlessExperimental.beginFrame` and records the domain's status as `browser_protocol.json` gives
it when the rig is built, so a later change to that status sends the rig back for a recheck. When: a
browser rig must step frames. Counter: frames over budget. Fails when: the domain changes and the
rig is not rechecked. Used by: `/performance:snapshot` step 2 (fixed-tick stepping).

- **Pointer**: when building the rig, fetch `HeadlessExperimental.beginFrame` in [`browser_protocol.json`][cdp-browser] live.

## D. Prove the proxy

**Discard flaky benchmarks.** Drop a benchmark whose result varies run to run on an unchanged
subject, and drop one whose count does not move with user latency; neither becomes a target. When:
before a benchmark becomes a target or a gate. Counter: run-to-run spread on an unchanged subject.
Fails when: a noisy benchmark is kept "for now" and later gates. Used by: `/performance:goal` §1
`Correlation:`.

- **Pointer**: when deciding whether to keep a benchmark, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers benchmark retirement rules.

**Require proof before a counter becomes a target.** Before a set of new counters becomes targets,
ask for evidence that lowering each one lowers wall-clock time, and retire the counters that cannot
show it. When: a set of new counters is about to become targets. Counter: none. Fails when: proof
is accepted from a single path. Used by: `/performance:goal` `Correlation:`.

- **Pointer**: when asking for that proof, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers counter-to-clock proof requests.

**Proxy validation experiment.** Lower the counter on real hot paths and measure whether
wall-clock time fell with it. **Validate on more than one path**: at least two independent hot
paths before generalizing (two is judgment). When: a counter is proposed as a proxy. Counter: the
proxy, plus a duration. Fails when: the paths share a cause, so two paths are one data point. Used
by: `/performance:goal` `Correlation:` evidence; `/performance:verify` §5 `Correlation:`.

- **Pointer**: when you want a worked proxy validation, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers counter-to-clock validation.

**Same benchmark, two rigs.** Take the count on the simulator rig and the duration on the normal
runtime after warmup, both from one benchmark and its inputs. When: the counting rig distorts timing
(simulators and coverage modes are slow). Counter: both. Fails when: the two rigs run different
inputs. Used by: `/performance:snapshot`; the recipe the `Correlation:` evidence cites.

- **Pointer**: when setting up the two rigs, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers paired count and timing rigs.

**Counts can understate the clock.** A count cut can give a larger time cut, or a smaller one.
Report both; never infer one from the other. When: every report that carries a counter. Counter:
both. Fails when: a count reduction is restated as a time reduction. Used by: `/performance:verify`
§5.

- **Pointer**: when you want a case where count and time fell by different amounts, fetch the post's [Anything can be hill climbed section][climb] live; no docs page covers count-versus-time divergence.

## E. Diagnose

Hand-off: a specific failure with no reproduction goes to `/debugging:debug`.

**Profile the counter.** Use the counting tool's own profile to see where the counted units go.
When: a counter is high and the cause is unknown. Counter: units per function. Fails when: the
profile of the simulated run is read as a time profile. Used by: `/performance:target` "Measure the
layers".

- **Pointer**: when reading a Cachegrind profile, fetch the Cachegrind manual's [Running cg_annotate][cg-annotate] live; correlate with the post's [Anything can be hill climbed section][climb].

**Work causes by name.** Name each cause concretely (the element and what it does wrong), not by
category. Then **fix in ranked batches**: fix the largest named causes together, re-measure, and
rank again. When: a defect has many causes. Counter: occurrences per named cause. Fails when: a
batch is fixed without re-measuring, so the ranking goes stale. Used by: `/performance:target`
Output.

- **Pointer**: when you want a worked cause list, fetch the post's [The loop, thread by thread section][loop] live; no docs page covers cause-by-name triage.

**Hidden work no metric sees.** Follow code paths past the event the headline metric ends on. Work
outside every metric's window, such as a reload nobody sees, still costs users. When: the headline
metric is green and cost is still suspected. Counter: occurrences of the hidden operation. Fails
when: tracing stops at the event the metric ends on. Used by: `/performance:target` "Measure the
layers".

- **Pointer**: when you want cases of work outside every metric, fetch the post's [Scaling horizontally section][scale] live; no docs page covers tracing past the headline event.

**Profile the idle state.** Profile idle sessions for background work. When: the product runs for
long periods between interactions. Counter: main-thread work per idle minute. Fails when: the
profile starts with an interaction. Used by: `/performance:target`.

- **Pointer**: when you want an idle-profile case, fetch the post's [Scaling horizontally section][scale] live; no docs page covers idle-session profiling for this purpose.

**Hitch sweep.** Sweep for CPU stalls across the product instead of profiling one path. When: no
single path is suspected. Counter: stalls over a threshold. Fails when: the threshold is set above
the stalls users feel. Used by: `/performance:target`.

- **Pointer**: when you want a sweep that found an input-dependent stall, fetch the post's [Scaling horizontally section][scale] live; no docs page covers product-wide stall sweeps.

**Step unit by unit.** Time each unit of the workload (frame, chunk, request) on its own to find the
slow ones. When: a long operation is slow somewhere in the middle. Counter: units over budget.
Fails when: units are averaged. Used by: `/performance:target`.

- **Pointer**: when you want a per-frame stepping case, fetch the post's [An 8-millisecond budget section][budget] live; no docs page covers per-unit stepping.

**Diagnosis ladder for a field report.** A report with a recording is a first-class input. Work it
in this order:

1. **Rule out your own change first.** Check your own instrument for the reporter's sessions before
   theorizing.
2. **Look up the reporter's own sessions.** Cross-reference the symptom with that user's field
   events.
3. **Arithmetic consistency check.** Predict the magnitude the proposed cause should produce and
   compare it with the observed value.
4. **Explain every qualifier.** Each qualifier in the report (where, how often, on which surface)
   must follow from the diagnosis.
5. **Intermittency as a race.** A defect seen only some of the time often comes from two events
   whose order varies between runs.
6. **Speedups expose latent defects.** Making something faster changes timing, which can expose a
   defect that was always there. Check whether the defect predates the change.

When: a field report arrives, recording or not. Counter: the reporter's own event values. Fails
when: a theory is accepted that leaves a qualifier
unexplained or misses the arithmetic. Used by: `/performance:target` Inputs; `/debugging:debug`.

- **Pointer**: when you want a field report worked through this ladder, fetch the post's [Guardrails section][guard] live; no docs page covers diagnosing a field report from a recording.

**Speculative loading as a cause class.** A page the browser prepares before the user navigates can
be laid out for a viewport different from the one it is shown in, then resized after first paint.
When: a layout defect appears only on some navigations. Counter: shifts on prerendered loads. Fails
when: the lab never prerenders, so the class is invisible. Used by: `/performance:target` "Measure
the layers".

- **Pointer**: when a layout defect appears only on some navigations, fetch the post's [Guardrails section][guard] live.

[post]: https://claude.dev/blog/how-we-made-claude-ai-faster/
[brief]: https://claude.dev/blog/how-we-made-claude-ai-faster/#the-brief
[climb]: https://claude.dev/blog/how-we-made-claude-ai-faster/#anything-can-be-hill-climbed
[loop]: https://claude.dev/blog/how-we-made-claude-ai-faster/#the-loop-thread-by-thread
[cls]: https://web.dev/articles/cls#expected-unexpected-layout-shifts
[scale]: https://claude.dev/blog/how-we-made-claude-ai-faster/#scaling-horizontally
[guard]: https://claude.dev/blog/how-we-made-claude-ai-faster/#guardrails
[steer]: https://claude.dev/blog/how-we-made-claude-ai-faster/#steering
[budget]: https://claude.dev/blog/how-we-made-claude-ai-faster/#an-8-millisecond-budget
[success]: https://platform.claude.com/docs/en/test-and-evaluate/define-success#define-your-success-criteria
[hooks]: https://code.claude.com/docs/en/hooks#hook-handler-fields
[hook-complete]: https://code.claude.com/docs/en/monitoring-usage#hook-execution-complete-event
[cg-annotate]: https://valgrind.org/docs/manual/cg-manual.html#cg-manual.running-cg_annotate
[cdp-js]: https://github.com/ChromeDevTools/devtools-protocol/blob/master/json/js_protocol.json
[cdp-browser]: https://github.com/ChromeDevTools/devtools-protocol/blob/master/json/browser_protocol.json
[hi3]: harness-integrity.md#3-a-discrimination-check-must-verify-its-own-patch-applied
