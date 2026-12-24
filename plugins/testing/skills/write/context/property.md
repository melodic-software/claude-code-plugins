# Write Property Tests

A property test states something that must hold for every valid input and lets a generator search
for an input that breaks it. Use it alongside example tests, not instead of them: the TDD cadence
in [write.md](write.md) still applies, and each property is one slice.

This guidance covers every target, a running UI included, where generated user actions are a
generated call sequence on a stateful thing. A fuzz test follows it too: it is a property whose only
rule is that the code does not crash, so state a stronger rule wherever one holds, and where none
does, write examples instead, as the next section says.

## Three layers of property and stateful verification

Separate property and stateful verification into three layers by speed, determinism, and oracle:

1. **Layer 1: Code-level property and stateful model tests.** Exercise pure transforms, parsers,
   serializers, domain invariants, collections, and stateful classes with generated inputs or
   method-call sequences, deterministic seeds, and shrinking via the project's property library.
   Runs in milliseconds per change in the regular unit or module suite.
2. **Layer 2: Deterministic UI/TUI state-machine property tests.** Drive the running web or terminal
   UI with a non-agent automated runner that emits generated user actions and interaction
   interleavings against temporal and state-machine invariants (for example: no uncaught error,
   preserved state across navigation, focus, or terminal resize). Runs fast and reproducibly with
   zero model calls in the loop.
3. **Layer 3: Release-level LLM semantic exploration.** Run agent-driven exploratory sessions
   against a built release candidate or target journey (via `/testing:run-e2e` or the project's
   own exploratory harness) to catch semantic user-experience and cross-feature regressions that
   deterministic invariants cannot express. Reserve this layer for release candidates or targeted
   smoke checks, never as a per-PR substitute for Layer 1 or Layer 2 exhaustive input and state-space
   coverage.

Keep Layers 1 and 2 deterministic and non-agent so edge cases run fast and counterexamples shrink
reliably. Always resolve each layer's concrete library or runner from the consuming repository
rather than choosing one tool for all projects.

## When a property beats examples

Reach for a property when the input space is large and a rule over it is easier to state than a
list of cases:

- **Parsers and serializers**: any valid input parses without error; a formatted value parses back
  to the same value.
- **Pure transforms**: sorting, normalizing, filtering, pricing rules, encoders, where an output
  relation holds for all inputs.
- **Collections and stateful classes**: a class whose methods mutate it (`push`/`pop`,
  `add`/`remove`, `open`/`close`). Its bugs depend on call order, which no single-call example
  reaches; a stateful property runs generated call sequences.

Keep example tests for the cases a reader needs to see spelled out (the documented edge cases, the
bug that was reported), and for logic with few inputs, where a property adds nothing a table of
cases does not.

Check first for two rules the patterns below do not name:

- **A conserved quantity.** Something the operation must neither create nor lose: the shares of a
  split bill add up to the bill, a partition holds every input element once, a transfer leaves the
  total of all balances where it was.
- **An output that is cheap to verify.** The result is hard to compute but easy to check: a
  schedule has no overlapping slots, pages never exceed the page size and their lengths add up to
  the item count, a top-k result holds k items none smaller than an item it dropped.

If no rule of any kind holds, write examples instead: a property that only checks the call did not
raise tells little more than one example.

## State the property before reading the code

Write each property from stated intent (the spec, the acceptance criteria, the issue, the
docstring, the type, the way callers use the code) before reading the implementation. A property
read off the implementation restates it, the defect `testing:test-value` §1 forbids for expected
values, and passes when the code is wrong. LLM-written properties are often
unsound (the property does not actually hold) or superficial (a wrong implementation also
satisfies it). That was measured on LLM property generators over Python libraries and benchmark
functions, and the transfer to an agent writing properties for its own code is inferred.

## Patterns

Two patterns have independent backing across several publishers; prefer them:

- **Oracle or model-based.** Compare the code against a reference implementation or a simpler
  model: an optimized function against a slow obvious one, a stateful class against a plain list or
  dict driven by the same generated operations. Keep the model simple. A model that reimplements
  the logic under test agrees with the code even when the code is wrong.
- **Metamorphic.** Relate outputs for related inputs when no single output is known:
  `search(q)` results contain `search(q + " extra")` results for a narrowing filter, `sin(pi - x)`
  equals `sin(x)`, adding an unrelated record does not change a total.

Two more are common but have thinner independent backing (MEDIUM in the research), so use them as
one check among others, not as the only oracle:

- **Round trip**: `decode(encode(x)) == x`. Passes when both directions share a mistake, so pair it
  with a known encoded fixture, as the per-cycle checklist in [write.md](write.md) says.
- **Algebraic invariants**: idempotence (`f(f(x)) == f(x)`), commutativity, an output size bound
  (`len(filter(xs)) <= len(xs)`).

Whatever the pattern, the assertion must be able to fail when the code is wrong. An expectation
built with the code's own arithmetic, such as `split(total, n) == [total / n] * n`, makes the same
rounding mistake the code makes and agrees with it. Check the bill split by its sum, its share
count, and a one-cent bound on the spread between shares instead. `/testing:test-value` owns the
rule that an expected value needs a source outside the code under test.
Name that skill in a reply that rejects a property for breaking the rule.

## Generators

Leave generators unconstrained unless the code's contract requires a constraint: an unbounded list
strategy, not one capped at 100 items "to be safe"; every constraint is a region the search never
visits. Generate only inputs the code can legitimately receive (sound), and as many of those as is
practical (complete); a sound, mostly complete generator beats an elaborate one.

- **Build valid inputs directly; do not filter them after drawing.** When one field constrains
  another (every line of an invoice in one currency), draw the shared value first and feed it to
  the dependent generator. Discarded draws exercise nothing, and the run still counts them, so the
  reported number of cases overstates what was tested.
- **Assemble large generators from small ones**, so each constraint lives in one place and is
  reused.
- **Scale the case count to where the test runs**: few cases while editing, many in CI. When the
  code is slow on purpose and the library fails a case for exceeding its time limit, raise that
  limit, so the outcome does not depend on the machine.

## A failing property

1. **Triage first.** A new property's failure is either a real bug or a wrong property (an input
   the code is documented never to receive, a rule that was misread). Re-read the stated intent
   before changing code or the property. Never weaken the property just to make it pass.
2. **Pin the shrunk counterexample.** Once a bug is confirmed, check the minimal failing input in
   as an explicit example on the property, so the regression runs on every run before
   generation. A seed, a path or the tool's example database is a replay handle for reproducing
   the failure now, not the durable regression (not checked for every property library, so treat
   this as guidance).
3. **Then fix**, and keep the explicit example after the fix.

## Show the property can fail

A property that has never failed is unproven. Before relying on one, run
`/mutation-testing:audit --exercised <test-path>` (when the `mutation-testing` plugin is enabled)
and confirm the property kills mutants in the code it covers, or add a known-bad input the property
must reject as an expected-fail example. A property that
kills no mutant and trips on no bad input is a weak oracle; tighten it or replace it with
examples.

## What the audit exempts

`/testing:audit`'s `rule-recomputed-derived` flags expected values derived from the call's own
arguments. A property derives its expectation from generated input on purpose, so each language
adapter under the audit skill's `adapters/` directory lists the markers that identify a property
(`property_markers`), and the audit skips that rule for a test whose body or decorator or
attribute stack holds one. The skip covers only that test, so:

- no automated check catches a property whose oracle repeats the algorithm; the author and the
  reviewer hold it to the rule under Patterns;
- an example test in the same file as a property is still checked.

## The property library

In every language, use the property library the project already has, found by the steps in
[`reference/ecosystem-resolution.md`](../../../reference/ecosystem-resolution.md), and read that
library's own docs for how it declares a property, builds one input from another, fixes an example
input and sets the run size. If none resolves, add none on your own: that file's last steps say
what to do instead. Cover the rule with example tests meanwhile.

The adapters' `property_markers` lists name the markers the audit knows; a property library no
adapter lists gets its markers through the `extend` key in `docs/conventions/testing.yaml`
(`extend.<adapter>.property_markers`).

Basis: the agent-self-check research slice (2026-10-06). Agentic property testing found real bugs
in mature Python libraries (one workshop paper, NeurIPS 2025), alongside the unsound-property rate
above. Recheck trigger: a measurement of agents writing properties for their own code under
development.
