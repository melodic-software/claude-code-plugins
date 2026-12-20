# Changelog for the detector-findings convention

Notable changes to the detector-findings contract (SemVer). Changing a producer-owned field's rule,
the coexistence obligations, or an enforceability verdict is a major bump; additive guidance or a new
adopter row is a minor bump; docs-only clarification is a patch.

## [3.13.1] - 2026-12-15

**Patch, docs-only.** The `code-tidying:remove-comments` adopter row counts four rules, not three:
it names `rule-glossary-candidate` and says no case pins that rule's remedy, so its remedy count is
3 of 4. No tier, producer-owned field's rule or enforceability verdict moves.

## [3.13.0] - 2026-12-14

**Minor, additive.** New adopter row `ai-slop/audit/rule-title-case`: a title-case heading,
SUGGESTION, not auto-applicable. The `rule-negative-parallelism` row names its "not just X, it's Y"
selection. No existing tier, producer-owned field's rule or enforceability verdict moves.

## [3.12.4] - 2026-12-13

**Patch, docs-only.** The `mutation-testing:audit` row and the mapping-determinism paragraph say its
survivor classification is a model judgment, since that skill now offers a fresh-context subagent
for the judgment rather than requiring one. No producer-owned field's rule, coexistence obligation
or enforceability verdict moves.

## [3.12.3] - 2026-12-13

**Patch, docs-only.** The coercive-emphasis and blanket-tool-default rows quote the current
Prompting best practices "Tool usage" wording and point at `/harness-config:audit-instructions`
check I28 for its scope. No tier, producer-owned field's rule or enforceability verdict moves.

## [3.12.2] - 2026-12-08

**Patch, docs-only.** The severity crosswalk states that a producer's rows carry different tiers
only where its rules make different claims, and names the row whose tier depends on where the
finding sits. The producer-owned remediation section names the two adopters that persist without
reading a bundled copy of this contract. The remedy-assertion and emitter-code paragraphs match
what ships, and the `ai-slop:audit` row cites `skills/audit/reference/rewrite-guide.md`. No
producer-owned field's rule, coexistence obligation or enforceability verdict moves.

## [3.12.1] - 2026-12-02

**Patch, docs-only.** The three `harness-config/audit-instructions` rows that linked the skill's
private `criteria.md` now name `/harness-config:audit-instructions` checks I31, I32 and I33. No
row, producer-owned field's rule or enforceability verdict moves.

## [3.12.0] - 2026-11-25

**Minor, additive.** New adopter row `code-tidying/remove-comments/rule-glossary-candidate`: a domain
term an ADR-candidate comment uses that the consumer's glossary lacks, SUGGESTION, not
auto-applicable. No existing row, producer-owned field's rule or enforceability verdict moves.

## [3.11.0] - 2026-11-19

**Minor, additive.** Each detector plugin now reads its own bundled copy of this contract, so "Where
the file goes" states what a producer needs without the `review` plugin: the findings directory and
branch slug, the self-ignore guard, the file name and no-overwrite rule, and what the consumer
admits (`type:`, `branch:`, the `## Findings` header, cell escaping, repo-relative paths). The
consumer's statement stays in `review`'s `change-set.md` and `findings-file-shape.md`, and this
contract must agree with it. Adopter wording now says a producer reads its bundled copy rather than
fetching the contract. Two crosswalk-adjacent sentences are reworded with no change in meaning. No
producer-owned field's rule, coexistence obligation, or enforceability verdict moves.

## [3.10.0] - 2026-11-17

**Minor, additive.** "A candidate that is not a finding" lets a producer write the evidence for
each declined candidate, such as a demonstration, in a `## Declined candidates` section after
`## Surfaces`, one line per candidate. The fix action does not parse it, and the per-rule count in
`## Surfaces` is unchanged. `mutation-testing:audit` writes each demonstrated equivalent mutant
there. No producer-owned field's rule, coexistence obligation, or enforceability verdict moves.

## [3.9.1] - 2026-11-14

**Patch, docs-only.** The shared-emitter decision's trigger and the
`check-cross-plugin-source-drift.sh` pointer use the glossary term "recheck trigger". No
producer-owned field's rule, coexistence obligation, or enforceability verdict moves.

## [3.9.0] - 2026-11-13

**Minor, additive.** Three crosswalk rows and one Adopters row admit `code-tidying:remove-comments`,
which writes its report's closing lists to the findings directory in every remove mode:
`code-tidying/remove-comments/rule-open-root-cause` (a workaround comment, removed or kept, or a
correctness suppression kept, IMPORTANT through the degradation limb),
`code-tidying/remove-comments/rule-reshape-flag` and
`code-tidying/remove-comments/rule-lint-proposal` (both SUGGESTION). `Confidence` is omitted on
all three, none is auto-applicable, and each declares its remediation can lie outside `Location`'s
file. Their remedies are pinned 3 of 3 positive, each in one scope, with no negative assertion.
The counts that cite the Adopters table now count seven rows, two of them meeting the remedy bar
in full; the old count of one was already wrong before this release. No producer-owned field's
rule, coexistence obligation, or enforceability verdict moves.

## [3.8.1] - 2026-10-11

**Patch, docs-only.** The `testing:audit` adopter row, and the two counts that cite it, count
remedies pinned 8 of 13:
`rule-throw-only-oracle`'s remedy now carries its negative assertion, that it is not the
`rule-weak-oracle` remedy, so all eight report-only rules are pinned positive and negative in each
scope they fire in. No producer-owned field's rule, coexistence obligation, or enforceability
verdict moves.

## [3.8.0] - 2026-10-10

**Minor, additive.** Two crosswalk rows and one Adopters row admit `code-metrics:audit-suppressions`
and its `--findings` mode: `code-metrics/audit-suppressions/rule-no-reason` (a suppression with no
reason on its line) and `code-metrics/audit-suppressions/rule-no-rule-id` (a reason but no rule id,
where the tool can name one), both IMPORTANT through the degradation limb, `Confidence` high, not
auto-applicable. Every decline needs evidence on the line and is counted in `## Surfaces`. Both
rules postdate 3.0.0, so their remedies are pinned in full. No producer-owned field's rule,
coexistence obligation, or enforceability verdict moves.

## [3.7.0] - 2026-10-04

**Minor, additive.** One crosswalk row admits `testing:audit`'s new report-only rule:
`testing/audit/rule-throw-only-oracle`, SUGGESTION, `Confidence` omitted, not auto-applicable. It
fires when every assertion of a C# test checks only that a value the test built with `new` exists
or has its type, so only a throwing constructor fails the test; it is argued on the same walk as
`testing/audit/rule-weak-oracle`. The `testing:audit` adopter row counts it: remedies pinned 7 of
13, with this rule's remedy pinned positive only and owed its negative assertion. No
producer-owned field's rule, coexistence obligation, or enforceability verdict moves.

## [3.6.2] - 2026-10-01

**Patch, docs-only.** The `attribution/audit/rule-stamp-expired` and
`attribution/audit/rule-restated-upstream-fact` crosswalk rows and the
`harness-config/audit-instructions/rule-trigger-less-stamp` row describe the stamped record by its
current shape (pointer, as-of date, observable recheck trigger beside the decision) instead of the
claim, basis, as-of and trigger shape. No producer-owned field's rule, tier, coexistence obligation or enforceability verdict moves.

## [3.6.1] - 2026-10-01

**Patch, docs-only.** The rationale of `mutation-testing/audit/rule-survivor-productive` and
`mutation-testing/audit/rule-survivor-unclassified` covers the audit's new exercised scope, where the
mutated node is outside the change because the change is the tests. Both rows reach IMPORTANT there
through the degradation limb, with the trigger "the first regression that changes the result for an
input the changed tests do not use, in a function they exercise, ships green". Rule ids, tiers, and
every consumer's reading of them are unchanged.

## [3.6.0] - 2026-09-30

**Minor, additive.** One crosswalk row admits the `testing` plugin's task-end test judge:
`testing/judge/rule-restated-expectation`, SUGGESTION, `Confidence` omitted, not auto-applicable.
It is argued on the same walk as `testing/audit/rule-recomputed-derived`, and like
`attribution/audit/rule-restated-upstream-fact` it admits a model judgment through a declared
outcome: a FLAG reaches the relay only when its quoted lines are in the test file or another file
of its repository and its proposed diff applies to the test file alone; every other verdict stays
on the human report and is counted in `## Surfaces`. No producer-owned field's rule, coexistence obligation, or enforceability verdict
moves.

## [3.5.0] - 2026-09-29

**Minor, additive.** One crosswalk row admits `attribution:audit`'s restated-fact lane:
`attribution/audit/rule-restated-upstream-fact`, IMPORTANT, `Confidence` omitted, not
auto-applicable and never reached by that skill's `fix` or `sweep`. It is the first row whose
relay eligibility is a **declared outcome** rather than an evidence tier: a unanimous STANDS under
the restated-fact rubric that the refutation pass could not refute. Split panels, refuted findings,
and findings declaring no such outcome stay on the human report and are counted in `## Surfaces`.
The `rule-verbatim-copy` row now says its "never reach the relay" sentence is about copy-class
verdicts. No producer-owned field's rule, coexistence obligation, or enforceability verdict moves.

## [3.4.1] - 2026-09-29

**Patch.** Docs-only clarification: rule 2 now says that, at equal tier and agreement count, an
omitted-`Confidence` detector row ranks below a reviewer's `low` row in a merged report, and that this
is a deliberate result of the rule.
No producer's output and no rule changes.

## [3.4.0] - 2026-09-29

**Minor.** `testing/audit/rule-recomputed-derived` moves from IMPORTANT to SUGGESTION. A derived
expectation can fail (an `add` that subtracts fails `expect(add(a, b)).toBe(a + b)`), so it is not a
can't-fail test; its weakness is that it repeats the algorithm, so a mistake the test and the code
share passes green and no specified value is checked. The row now argues SUGGESTION's catch-all, as
the weak-oracle row does. A tier change on an existing row is a minor bump under this file's rule.

## [3.3.0] - 2026-09-29

**Minor.** Three `claude-config:audit-instructions` lane-fed rows now follow that plugin's
`reference/criteria.md`, and the 3.1.3 entry's output claim is corrected. This is a minor bump
rather than a patch because the I32 row gains a second tier: a tier change on one arm of an
existing row is a judgment under this file's rule, and a patch would understate it. No
producer-owned field's rule, coexistence obligation, or enforceability verdict moves, so it is not
major.

- **`rule-migration-relative-phrasing` (I31) and `rule-spoke-self-description` (I33)** named their
  surfaces as a `context/`, `reference/`, or `references/` spoke. Each row now points at
  `criteria.md`'s `### I31` or `### I33` for the surfaces, which reach further than that list, and
  its `reason=outside-rule-surfaces` decline refers to the same surfaces.
- **`rule-route-to-absent-skill` (I32)** mapped every emitted row to CRITICAL. `criteria.md`'s
  `### I32` has two arms: the marketplace arm (a `Location` under `plugins/`) stays CRITICAL, and
  the user and project arm is IMPORTANT. The row argues the second from the reason `### I32` gives
  for that arm's `warning` severity, that one session's skill listing is not every session's, and
  cites `criteria.md` as the authority for the tier. The producer's adopter row states the same
  split.
- **Correction to 3.1.3.** That entry says no producer's output changes. Each producer's own output
  is unchanged, but `review:fanout` now ranks a row with an omitted `Confidence` after a reviewer's
  `low`, so a merged report holding both orders them differently than it did before 3.1.3. The
  3.1.3 entry is left as released.

## [3.2.0] - 2026-09-28

**Minor, additive.** Four crosswalk rows admit `claude-config:audit-instructions`'s lane-selected
rules: `rule-trigger-less-stamp` (I30, IMPORTANT), `rule-migration-relative-phrasing` (I31,
IMPORTANT, off-site to the owning `CHANGELOG.md` for any history kept), `rule-route-to-absent-skill`
(I32, CRITICAL on the none-at-all limb), and `rule-spoke-self-description` (I33, SUGGESTION,
off-site to the hub's index row). Each states its withholding boundaries as evidence that must be
present, so an unresolved lane judgment falls toward emitting, and none is auto-applicable. The
producer's adopter row records the second intake path, the omitted `Confidence` on lane-fed rows,
and the `finding_id` each row now carries, and limits its downgrade-not-deletion sentence to the I28
rows, since I33's remedy is a deletion. No producer-owned field's rule changes.

## [3.1.3] - 2026-09-27

**Patch, docs-only.** `review`'s `severity.md` now ranks confidence `high` > `medium` > `low` >
`unscored`, so an omitted `Confidence` ranks last rather than above `low`. Rule 2's rationale said
emitting `low` ranks a finding below saying nothing; that is no longer true, and the rationale now
rests on what a detector can grade: a scan that fired is `high`, and it has no partial-verification
scale for `medium` or `low`. The rule itself, `high` or omitted and never `low`, does not move, and
no producer's output changes.

## [3.1.2] - 2026-09-27

**Patch, docs-only.** The `provenance` plugin is renamed `attribution`, so its three crosswalk rows
now carry the `attribution/audit/` plugin segment: `rule-verbatim-copy`, `rule-stamp-expired`, and
`rule-trigger-less-stamp`, and the verbatim-copy row's remediation names `/attribution:audit fix`.
The rule-id form `<plugin>/<skill>/rule-<slug>` is unchanged and only this producer's plugin
segment follows its rename. No producer-owned field's rule, coexistence obligation, tier, or
enforceability verdict moves.

## [3.1.1] - 2026-09-19

**Patch, docs-only.** The `claude-config:audit-instructions` row described its Case 9b evidence as
applying *each* `Action` at its own `Location`. The test applies one of the two, the
coercive-emphasis remedy, by hand, and its `frontmatter is untouched` assertion reads the same
unmodified fixture twice and so cannot fail. The row now says which remedy is pinned to an outcome
and which is pinned at the wording level only. The **2 of 2 ratio is unchanged** and was never at
issue: it rests on Case 9's four positive and two negative `Action` assertions, which were verified
against the test and hold. No producer-owned field's rule, coexistence obligation, or enforceability
verdict moves.

## [3.1.0] - 2026-09-13

**Minor under this contract's own rule.** An existing producer's rule set gains two rows; no
producer-owned field's rule moves, no coexistence obligation changes, and no enforceability verdict
changes.

- **`testing/audit` gains its two Playwright runner-config rows**, the first rules in the crosswalk
  that read a runner's configuration rather than a source file under test. Both **IMPORTANT**, so
  the map stays flat across this producer's emitting set:
  - `rule-flaky-passes-suite`: retries configured (a literal above zero or an expression) with
    `failOnFlakyTests` absent or literal `false`, argued from the degradation limb on a present
    configuration state: the retries are set now, and the trigger is one event, the first regression
    that fails and then passes on a retry and ships under a green run.
  - `rule-only-not-forbidden`: `forbidOnly` absent or literal `false`, argued from the same limb,
    the scaffold ships the guard, so its absence is a present removal, and the trigger is the first
    commit carrying a `test.only` that reaches a run.
  `Confidence` is omitted on both, per the high-or-omitted rule, because defect-hood is contested
  rather than uncertain in the pattern: a team may accept flaky tolerance or trust review to catch a
  committed `.only`. `Auto-applicable: No` on both, since each Action proposes a config line the
  team chooses.
- **Both rows enumerate every withholding boundary with the evidence that must be PRESENT** for it
  to select: a depth-1 spread, a second `defineConfig` argument, the key read below depth 1, the
  guard read as `true` or an expression, a complete read of an anchored object carrying no counted
  `retries` or none but literal `0`s, and the `cant-fail-ok:` annotation. Nothing is withheld on
  absence alone. A config whose object literal cannot be anchored is not a decline at all but a
  coverage boundary, counted in `## Surfaces` as enumerated and not examined, the same statement
  the test-file denominator makes about a file of another ecosystem.
- **The `testing:audit` Adopters row is rewritten** where it said the rule set has no withholding
  verdict and that only `rule-mock-only-oracle` omits `Confidence`; its test-body rules still carry
  no withholding verdict, and the config rules' boundaries are enumerated there with the same
  present-evidence statement.
- **That row's remedy-assertion count moves from 0 of 3 to 0 of 5, and the two added rows are owed
  in full rather than grandfathered.** 3.0.0's clause reaches only remedies shipped before it, so
  these two are held to the bar on the day they land and do not meet it: the suite's one `Action`
  assertion on a config rule matches the `1.52` version floor inside the flaky remedy, which is the
  token-level match 3.0.0 names as passing on the defect the bar exists for, and no negative
  assertion holds either remedy out of a scope it would not work in. The shortfall is recorded in
  the row rather than dissolved, and it is one assertion per rule per scope, not a redesign.

## [3.0.0] - 2026-09-13

**Major under this contract's own rule, on 2.0.0's shape.** A producer-owned obligation is added,
and an existing producer that ignores it stops conforming: a rule emitting a remedy no assertion
pins to the scope it fires in is non-conforming under 3.0.0 and was conforming under 2.9.0. **All
five tabled adopter rows therefore move, and four of them record a shortfall**, which the preceding
sentence entails rather than contradicts: the new obligation reaches producers already tabled, so
every row now states how far its remedies are pinned and a grandfather clause says what such a row
still asserts. No coexistence obligation changes, and no existing enforceability verdict changes.

**Still major with the grandfather clause in it, not minor.** The clause suspends the retrofit, not
the obligation: a producer that edits a remedy after 3.0.0 without pinning it is non-conforming
where 2.9.0 would have held it conforming. What defines the bump is the redefinition of
conformance, which this version makes, and a transitional reading of it does not undo.

- **New section, "The remedy is pinned by an assertion, in every scope it fires in"
  ([#4149](https://github.com/melodic-software/claude-code-plugins/issues/4149) Q2).** Every remedy
  a rule emits carries at least one assertion pinning it for the scope it fires in. The section
  argues the bar rather than stating it: a detector's detection is a value a fixture can compare, so
  it gets compared, often exhaustively, while what the fired row tells an author to do leaves the
  same run as prose nothing reads back. That is named as the default a fixture-built suite falls
  into rather than as a law, because `claude-config:audit-instructions` already pins both halves of
  both its remedies and did so before this bar existed. A remedy can therefore be wrong on the day
  it is written and can drift into being wrong afterwards, with a green suite either way. This contract is where that
  costs an edit rather than a dismissed row, and the premise is not that any consumer route is
  automatic, which this document bounds carefully elsewhere: `Yes` buys a MAY, a producer-owned row
  is routed only when its surface is available, and a cleanup-class row reaches a route that reads
  no `Auto-applicable` cell at all and applies the row from the file. What none of those routes
  contains is a step that reads a remedy for correctness.
- **Scope is the bar, and the wording is not.** An assertion that a remedy is present, or carries an
  expected token, passes on the defect the bar exists for. The originating case
  ([#4134](https://github.com/melodic-software/claude-code-plugins/pull/4134)) is a remedy naming a
  substitution token that resolves in one scope, offered in scopes where the same token is inert, so
  following it traded a working rule for a broken one, which is the failure the check existed to
  report re-emitted as advice. The defect and the first fix for it were both present, well formed,
  and correct somewhere; only the scope each was offered in separates them from a correct remedy.
- **A negative assertion carries the same weight as a positive one**, that the remedy is NOT offered
  where it would not work. An all-positive assertion set is satisfied by a remedy offered
  everywhere, and the withheld half was the wrong half in both the bug and its first fix.
- **The obligation binds an outcome, not a harness**, on the reading the crosswalk's fall-through
  criterion already states of itself: any assertion form the producer runs satisfies it, a test
  case, an eval case, or a golden file. **The freedom is over the form and is not a claim that a
  form is in place**: two of the five tabled adopters run no assertion reaching a remedy at all, a
  third pins only an `Action` cell's shape, and a fourth pins two of its fifteen. It is **per rule
  and per scope, never per
  finding**, which is "Auto-applicability is settled per rule, at contract time" applied rather than
  restated.
- **One Enforceability row, with the split stated rather than blurred.** **Detect-then-judge when
  built**, on the same line the `Tier` row draws: where a producer's emit sites and assertion set
  both carry the scope, the pairing is a set difference over two enumerable id-and-scope sets, while
  whether the pinned remedy is the RIGHT one for that scope is the half the originating bug got
  wrong twice and is not a machine question. **Unbuilt**, and deliberately not claimed
  otherwise; it is also not buildable in the conformance gate's shape, because a producer's
  assertions live in its own tree rather than in what it emits.
- **Two recheck triggers added, event-named like their siblings, and the first has not fired.** A
  producer labeling the scope on both sides, then a producer declaring where its assertion set
  lives. Every tabled producer keys its emit sites on a rule id alone and matches remedies by
  substring where it matches them, so no side carries a scope and the pairing check is not writable
  against any producer yet; claiming it was writable "per producer today" would have asserted of the
  fleet what no row in it supports. Scope labeling makes the check writable against one producer's
  layout; a declared assertion location is what lets one gate reach every producer.
- **A third trigger closes the grandfather clause:** a grandfathered producer's next change to a
  rule's remedy set, adding a rule or editing an emitted remedy's wording or scope. The clause ends
  for the fleet when the last row's annotation goes.
- **Every Adopters row now states how far its remedies are pinned, and a grandfather clause says
  what such a row asserts.** Leaving the rows untouched would have been this document's own named
  defect one level up: a row asserting conformance a reader cannot rely on. Untabling the four would
  have been worse, deleting every other true claim those rows make to report one false one. So the
  Status cells narrow instead, per row and with the count each falls short by:
  `mutation-testing:audit` pins no remedy (its eval fixes the off-site `Action` shape, not a remedy
  per scope), `testing:audit` 0 of 3, `ai-slop:audit` 2 of 15 with the auto-applicable
  `rule-utm-params` unpinned, `docs-hygiene:audit-noise` 0 of 1, and
  `claude-config:audit-instructions` 2 of 2 positive and negative, the one row meeting the bar
  today. The clause reaches only remedies shipped before 3.0.0; every rule added after it and every
  edit to an emitted remedy's wording or scope is held in full.
- **`claude-config:audit-permission-grants` is recorded as a non-adopter, not tabled.** The
  Adopters section already carries a prose absence for `review:fanout`, and this is the second one,
  sited there because a row asserts conformance today and this producer does not conform. **The line
  is the absence of any persist path, not report-and-stop**, since four tabled adopters also report
  and stop on a bare invocation and are producers by the opt-in behind it; this skill has no flag,
  no mode, and no writer, so no run of it reaches the decision to persist where the Boundary places
  this contract's start, and nothing in this contract reaches it, the new bar included. That
  is #4149's structural finding: its remedies were never held to any bar of this contract's, not
  because a bar excused them but because it is not a producer under it. The adoption question is
  open and unanswered here; the trigger is that skill gaining a persist path.

## [2.9.0] - 2026-08-28

**Minor under this contract's own rule.** A new producer's rows are added; no producer-owned
field's rule moves, no coexistence obligation changes, and no enforceability verdict changes.

- **`provenance/audit` joins the crosswalk (#3458)**, the sixth producer's rule set and the first
  whose findings are about externally-owned facts a tracked file restates. Three rows, all
  **IMPORTANT**, so the map stays flat across this producer's emitting set:
  - `rule-verbatim-copy` flags a fingerprint-confirmed matched span, argued on **both** IMPORTANT
    limbs rather than one: the stated-rule limb (the org standard `documentation-and-citations.md`
    prefers citing and fetching at read time over storing a snapshot) and the degradation limb
    with a named trigger (the upstream page's next change strands the copy).
  - `rule-stamp-expired` flags a four-part record past its configured window, argued from the
    degradation limb: the currency ceiling has lapsed and the next reader acts on an assertion
    nobody has re-derived.
  - `rule-trigger-less-stamp` flags a dated stamp stating no recheck trigger, argued from the
    stated-rule limb against upstream-drift required part 4. Repo-override only, and the row says
    why the portable default stays off so the selection decision is not read as tier argument.
  `Auto-applicable: No` on all three: each repair is a judgment the relay surfaces rather than
  applies.
- **The judgment verdicts deliberately have no rows.** `source-fetched-similar`, `llm-suspected`,
  and split rubric outcomes never reach the relay, so they sit in the Boundary's "findings that
  never reach a relay" case rather than in the tier vocabulary. The fail-safe direction holds
  structurally instead of by carve-out: the three deterministic rules carry no withholding
  verdict, and every model uncertainty falls toward a report-only human surface, never toward
  silence.
- **No adopter row yet.** The producer's rows are registered so the relay can look a rule id up a
  tier, but the table asserts conformance today, and this plugin's fix mode ships report-only per
  class until the golden set carries a class past minimum n. The row lands when it does.

## [2.8.1] - 2026-08-28

**Patch under this contract's own rule.** Docs-only clarification. No producer-owned field's rule
moves, no coexistence obligation changes, and no enforceability verdict changes.

- **"Where the file goes" cited `review:fanout` by a path into its private tree.** The paragraph
  named the binding, correctly, and then wrote
  `[`SKILL.md`](../../../plugins/review/skills/fanout/SKILL.md)` for the skill body that points at
  it. That link resolves only inside the marketplace checkout, and every current adopter fetches
  this contract over `raw.githubusercontent.com` at run time, so a producer reading the contract the
  way the contract tells it to could not follow it.
  ADR 0018
  makes the plugin the encapsulation boundary for citation: name the public invocation, never a path
  into another plugin's private tree. The sentence now reads "which `/review:fanout` names under
  'Shared inputs'", keeping the section name so a reader in this checkout still lands in the right
  place, on the same form [`loop-lane` 9.0.1](../loop-lane/CHANGELOG.md) used. The section's
  deliberate `plugins/review/reference/topic-docs.md` citation is untouched and stays: that file
  sits outside every skill directory, the section argues explicitly for naming it by repo path, and
  the argument it gives is unaffected.
- **The `docs-hygiene:audit-noise` adopter row stops path-citing the producer's shape library.** It
  named `plugins/docs-hygiene/skills/audit-noise/scripts/lib/noise-shapes.sh`, which is a reach into
  a private `scripts/lib/` directory the entry-surface carve-out does not cover, from a contract
  other repositories read. The row now says "its shape library" and "the scanner", the terms the rest
  of the row already uses, so the conformance evidence is unchanged and survives the next rename of
  that file. Same correction the `claude-config:audit-instructions` row took in 2.7.1, for the same
  reason one step further out. Both found by the whole-repo extract-ssot sweep's encapsulation floor.

## [2.8.0] - 2026-08-28

**Minor under this contract's own rule.** A conforming producer gains its adopter row; no
producer-owned field's rule moves, no coexistence obligation changes, and no
enforceability verdict changes.

- **`docs-hygiene/audit-noise` gains its Adopters row.** The producer has carried crosswalk
  rows since 2.5.0 and conforms today, but the Adopters table never gained the row. A table
  whose own rule is that a row asserts present-tense conformance under-reported a conforming
  producer, which is the reverse of the failure the tabled-only-once-it-actually-does rule
  guards against: a reader consulting the table alone could not tell that a fifth producer
  reaches the relay. The row states what the producer does today, and adds no obligation.
- **The reachability paragraph stops saying "both".** "A habit both current adopters already
  have" and "both adopters that persist do exactly that" were written when there were two.
  There are five, and every one of them fetches this contract at run time and refuses to write
  when it is unreachable, so the claim now reads "every current adopter" and "every adopter
  that persists". The claim itself is unchanged and is still evidence about the producer's
  session rather than the consumer's.
- **The emitter section's heading stops carrying a count.** "Three emitters, one statement of
  each mechanic" was written at three and read as a standing claim; there are six counting
  `review:fanout`, and the section's own body had already been corrected away from "both" and
  "the third". A heading that names a number decays on every adopter, and this table's whole
  point is that adopters keep arriving, so the heading is now "Many emitters, one statement of
  each mechanic". The anchor moves with it; the only three references are inside this file and
  all three were updated. No obligation changes.
- **The `audit-noise` adopter row claimed a mechanical selection the producer does not have.** It
  said "selection is a mechanical per-sentence scan with no withholding verdict", which is true of
  the scanner and false of the skill: a model judgment lane sits between the scan and the writer and
  may dismiss a candidate on the grounds `SKILL.md` enumerates. Its sibling row for
  `claude-config:audit-instructions` states its model-lane carve-outs; this one did not. The row now
  scopes the mechanical claim to the scanner and names the lane, and its crosswalk row states the
  three decline classes this contract's "No evidence, no decline" rule requires a declining rule to
  state there: `frontmatter`, `quoted-trigger-phrase`, and `judgment-lane-dismissal`. It also
  named three of the scanner's four withholding boundaries; the fourth, the clause naming an
  alternative, requires its evidence present like the other three, so the direction was right and
  the enumeration short. Found by an adversarial verifier reading the scripts, not the row.
- **`rule-negation-hard-guardrail`'s `Auto-applicable` cell led with `n/a`.** This contract states
  four permitted lead forms and `n/a` is not one; its three sibling non-emitting rows all use
  `Not applicable, no row`. Corrected, argument unchanged.
- **Two counts inside the new adopter row were wrong on the day it was written.** The row said
  its detector "marks six shapes" with "the other five" declined.
  `plugins/docs-hygiene/skills/audit-noise/scripts/lib/noise-shapes.sh` marks
  eight shapes and `detect.sh` drives a ninth, `negation`, over an accumulated paragraph, so
  eight are declined with `reason=no-severity-crosswalk-row`, not five. It also opened "the third
  producer to join the crosswalk", copied from 2.5.0, which says the same. This file cannot have
  it both ways: 2.2.0 tables `ai-slop:audit` as the third adopter, and 2.8.0 above counts
  `docs-hygiene/audit-noise` as the fifth producer to reach the relay. 2.5.0 is shipped and is
  left as written; the new row's ordinal is dropped rather than renumbered, because an ordinal in
  a table that grows is the same decaying claim as the section heading, and this pair is what that
  decay looks like two versions later.

## [2.7.1] - 2026-08-28

**Patch under this contract's own rule.** Docs-only clarification. No producer-owned field's rule
moves, no coexistence obligation changes, and no enforceability verdict changes.

- **The `claude-config:audit-instructions` adopter row stops pinning a line number.** It cited the
  producer's structural fence as `plugins/skill-quality/scripts/check-skill.sh:414`. That line is a
  comment inside the rationale block, not the check; the guard itself sits ~5 lines earlier, and the
  pin had already rotted. The row now names the trigger-phrase drop check instead, which survives
  the next edit to that script.

## [2.7.0] - 2026-08-27

**Minor under this contract's own rule.** One new row on an existing adopter; no
producer-owned field's rule moves, no coexistence obligation changes, and no
enforceability verdict changes.

- **`ai-slop/audit` gains `rule-model-era-phrases`**, the script rule for the
  catalog's new "Model-era additions (repo-owned)" section: distinctive
  2025-2026 model stock constructions, per occurrence, with the roster
  config-extended via `phrase_add`/`phrase_remove` (fragments validated at read
  time; invalid or empty fragments are skipped with a stderr note so the rule
  can neither flood nor silently zero out). Argued **SUGGESTION**: the same
  register-preference walk as `rule-filler-phrases`. Unlike the chat-residue
  row, these constructions assert nothing false of the committed document.
  `Auto-applicable: No` (the deleted punchline sometimes carries the claim).

## [2.6.0] - 2026-08-23

**Minor under this contract's own rule.** Two new rows on an existing adopter; no
producer-owned field's rule moves, no coexistence obligation changes, and no
enforceability verdict changes.

- **`claude-config/audit-instructions` gains I29 (#3186)**, the D4 restatement
  shape. Two rows, both **IMPORTANT**, argued from `severity.md`'s
  degradation-with-a-named-trigger limb (the next session that pays the listing
  `description` *and* the body copy for the same fact):
  - `rule-description-restatement`: an H2 section wholly recoverable from the
    file's own `description`.
  - `rule-sibling-restatement`: an H2 section wholly recoverable from a sibling
    H2 section. Footer headings are sources, never findings.
  Both are body-scoped: the remediation is a cut of the body restatement, never
  an edit to `description`, `when_to_use`, or a quoted trigger phrase.
  `Auto-applicable: No`.

## [2.5.1] - 2026-08-23

**Patch.** Docs-only clarification of one adopter row's selection text. No producer-owned field's
rule moves, no coexistence obligation changes, and no enforceability verdict changes.

- **`rule-negation-without-positive` now describes paragraph-scoped accumulation (#3195).** The
  row had inherited 0.21.1's "the line must close its own sentence" gate, which withheld every
  hard-wrapped prohibition. The detector now accumulates a soft-wrapped sentence before classifying
  it; the crosswalk row states that, and that a finding is attributed to the first physical line of
  the triggering sentence. The other eight shapes stay line-scoped.

## [2.5.0] - 2026-08-23

**Minor under this contract's own rule.** A new adopter's rows are added; no producer-owned field's
rule moves, no coexistence obligation changes, and no enforceability verdict changes.

- **`docs-hygiene/audit-noise` joins the crosswalk (#3123)**, the third producer and the second to
  reach the relay from a read-only audit skill. Two rows:
  - `rule-negation-without-positive`: **IMPORTANT**, argued from `severity.md`'s **stated-rule**
    limb rather than the degradation limb both `audit-instructions` rows walk. The fleet's own
    `docs-hygiene:write-for-agents` "Prompt the positive" is the stated rule a bare prohibition
    violates, so the argument does not have to reach for a nameable degradation trigger.
    `Auto-applicable: No`. The repair is contained to `Location`, but recovering the positive
    target is a rewrite judgment.
  - `rule-negation-hard-guardrail`: **non-emitting**, and its row states which ground it uses, as
    the admission test requires: the **Boundary**'s "findings that never reach a relay", never a
    tier test. The claim is that the candidate is not a defect at all: the write-side rule itself
    preserves a negation "when the positive form genuinely loses the constraint". A tier test can
    only ever return a tier.
- **The adopter is a worked instance of admission test 2 checked on EVERY withholding boundary.**
  This producer has three (paired positive, hard guardrail, worked example) and each requires its
  evidence PRESENT on the sentence, so absence of that evidence selects the emitting rule. That is
  the failure 2.4.0's own pilot recorded, a criterion satisfied on the boundary easiest to argue
  while the second stayed open. It is met here by construction rather than by re-argument.
- **It is also the first adopter whose fall-through placement is forced by having two output
  surfaces.** The carve-out sits in the shared scanner, before either the human report or the
  findings file is composed, so one candidate carries one disposition on both. The contract binds
  the outcome and not a structure, and this is a second shape that satisfies it. The pilot placed
  its bar at classification for the same reason, from a different starting point.

## [2.4.1] - 2026-08-21

Two clarifications to prose this contract already had. **Patch under its own rule**: no
producer-owned field's rule moves, no coexistence obligation changes, no enforceability verdict
changes, no adopter row is added, and nothing a producer emits or a consumer parses is different.
Both passages are corrected to say what the consumer already does.

- **"Auto-applicability is settled per rule, at contract time" stated its criterion unqualified.**
  The opening sentence read as a fence over every finding: "a fix is auto-applied only when it is
  contained to its `Location`, high-confidence, and not a call for architectural judgment". Yet
  the section directly above it, and the Declared-dispositions table, both turn on the fact that
  `fix-pass-mode.md` "Step 4" states that fence under its **correctness-class** heading and a
  cleanup-class row never passes through it. Read literally the sentence contradicted its own
  neighbors. It is now scoped to the correctness class, with the consequence this contract owns
  (settle it once per rule, in the crosswalk) marked as the class-independent half. **This wording
  predates the 2.4.0 release**: it entered with the crosswalk in #2737 on 2026-08-15, and 2.4.0 only
  put a second passage beside it that made the tension legible.
- **The `Auto-applicable: No` bullet described the cleanup route as `/simplify`-only.** It said the
  route "hands that class wholesale to `/simplify`". Step 4 has two branches: `/simplify` when it
  is available in the session, otherwise the cleanup findings applied directly, one file at a time.
  The bullet named one. Its conclusion is unaffected and was never at risk: a `No` cell cannot
  restrain the route under *either* branch, which is why the bullet was written. The correction
  states both branches and why the cell reaches neither: on the first no consumer reads it, and on
  the second the reader is the cleanup route, whose fence is the file rather than auto-applicability.

The same `/simplify`-only description appears in 2.4.0's own entry below and in
`plugins/review/CHANGELOG.md`. Those are published entries recording what was written at the time
and are deliberately left as they stand; this note is the correction's home.

## [2.4.0] - 2026-08-21

A producer can now name the skill that owns its findings' remediation (#3033). New section, "When
the remediation is owned by the producer's own skill": a rule whose repair is contained to
`Location` but safe only under discipline the producer owns leads its crosswalk `Auto-applicable`
cell with ``No, remediated by `<invocation>` `` (a code span; a consumer strips the delimiters before matching). The consumer resolves that declaration through the
qualified rule id every conforming row already leads its `Finding` cell with, and routes those rows
to that surface instead of the cleanup route's `/simplify`.

Minor under this contract's own rule: the disposition is **opt-in and additive**. No existing
obligation changes, no producer-owned field's rule moves, nothing about what a producer emits
changes, and a row that declares nothing behaves exactly as it did.

**The declaration is per RULE and lives only in the crosswalk**, which is this contract's own
settle-once rule applied rather than restated. "Auto-applicability is settled per rule, at contract
time" already says a rule's remediation shape does not vary run to run, and who owns the repair is
exactly such a fact. Requiring every emitted row to carry a copy would be the per-finding
restatement that section forbids, and would make conformance a property of a producer's emitter
rather than of its rule set. A producer MAY additionally lead an `Action` cell with
``Remediate with `<invocation>` `` (same code-span convention), which **corroborates** the crosswalk
declaration and never substitutes for it: the crosswalk row is NECESSARY, and a rule with no
crosswalk declaration is not producer-owned however its `Action` reads. Where both are present and
name different invocations the crosswalk wins and the row is the defect.

**That asymmetry is a trust boundary rather than a preference**, and the section says so in terms a
later reader cannot relax by accident. The crosswalk lives in the consuming repo's own docs, outside
the artifact being consumed; the `Action` cell is inside it. Nothing authenticates the writer of a
findings file, this contract's own opening premise, and this is the disposition that hands rows to
a skill the consumer does not then re-fence, so an `Action`-alone route would let any component that
can write a conforming file name any already-installed skill and hand it arbitrary rows, bounded by
neither `Location` nor the consumer's own step. Availability is not authentication. An unreachable
crosswalk is therefore the no-declaration case, never a fallback to the `Action` cell.

The section opens by ruling out the two cheaper answers, because both were checked first and the
reasoning is what makes the third disposition defensible rather than accreted:

- **Off-site does not reach it.** Its producer obligation binds a remediation "outside `Location`'s
  file" and both of the consumer's limbs are site limbs, so a rule whose repair is *at* `Location`
  would have to assert something false to reach the disposition, and would then be routed to
  surface-only, which is the wrong destination when the producer ships a surface that can apply the
  fix.
- **`Auto-applicable: No` does not reach it either.** `fix-pass-mode.md` Step 4's
  surface-instead-of-applying fence sits under its correctness-class heading; a prose-style row
  classifies as cleanup by content and the cleanup route hands the class wholesale to `/simplify`,
  which reads no findings file. A cell no consumer reads on that path cannot restrain it.

**No column was added**, for the three reasons the off-site remediation-target column was rejected
plus one that is new: `scripts/check-detector-findings-crosswalk.sh` locates the crosswalk by its
exact five-column header and fails any row splitting into a different field count. The leading-token
device is this contract's own precedent. It is how the rule id rides in `Finding` without a column.

Also here: `Auto-applicable`'s cell grammar is stated (four leading forms, argument after);
producer-owned joins cross-file and architectural judgment as a third shape that is never
auto-applicable *by the consumer*; the fourteen non-`rule-utm-params` `ai-slop:audit` rows carry the
new lead; two Enforceability rows are added, one deterministic (the leading form is a literal-prefix
read of a cell the crosswalk gate already parses) and one reasoning-only (nothing outside the
session can see which skill the fixer invoked, so the declaration is checkable and the honoring is
not). All three adopter rows now state their disposition explicitly: `ai-slop:audit` declares an
owner, `mutation-testing:audit` is off-site and decided first, `testing:audit` declares none because
no skill owns choosing an oracle.

The consumer half lands in `review` 0.26.0.

## [2.3.0] - 2026-08-19

Three `ai-slop:audit` rows join the crosswalk (`rule-chatbot-artifacts`, `rule-filler-phrases`,
`rule-stacked-hedging`), from the plugin's integration of Cursor's `unslop` pattern set (ai-slop
0.2.0). Minor under this contract's own rule: additive crosswalk rows, no obligation changed.
`rule-chatbot-artifacts` argues IMPORTANT on the same degradation walk as the
knowledge-cutoff-disclaimer row (chat-turn residue asserts a conversational exchange false of the
committed document); the other two argue SUGGESTION. The adopter row's tier-spread counts update
to twelve SUGGESTION and three IMPORTANT.

## [2.2.0] - 2026-08-17

Third adopter tabled (`ai-slop:audit`), with its twelve rules admitted to the crosswalk. Minor
under this contract's own rule: a new adopter row and additive crosswalk rows, no obligation
changed. One additive clarification rides along: the flat-map paragraph now says explicitly that
a tier spread sourced from the RULES (each row arguing which claim its rule makes) is admitted.
What stays forbidden is a spread sourced from a finding's prose. `ai-slop:audit` is the first
producer to use it (ten SUGGESTION style rules, two IMPORTANT generation-residue rules) and the
first whose persist is default-on for repo-examining runs rather than opt-in.

## [2.1.0] - 2026-08-15

Second adopter tabled, with its rules admitted to the crosswalk (#2684). Minor under this
contract's own rule: a new adopter row and additive crosswalk rows, no obligation changed.

- **Three `testing:audit` rows join the severity crosswalk**: `rule-zero-assertion`,
  `rule-recomputed-expectation`, and `rule-mock-only-oracle`, each arguing IMPORTANT through
  `severity.md`'s first-match walk (CRITICAL fails every limb because a can't-fail test is evidence
  about the suite's oracle, never a source defect; IMPORTANT's degradation-with-a-named-trigger limb
  matches, the trigger being a regression that ships under a green run). All three are contained to
  `Location` yet none is auto-applicable: the repair encodes the intended oracle, which is judgment
  Step 4 surfaces. The set is the crosswalk's first **fully mechanical** selection. No withholding
  verdict exists, so the fail-safe criterion is met by construction, and the one uncertainty
  (deliberate interaction-style tests) resolves toward emitting with `Confidence` omitted rather
  than toward silence. Its decline evidence is stated in the rows: an in-file
  `cant-fail-ok: <reason>` annotation, counted in `## Surfaces`.
- **`testing:audit` tabled as the second adopter**, added by the change that makes it true. The
  flat-map sentence under the crosswalk is rescoped from "the two emitting rules" to per-producer
  flatness, which its argument already meant.

## [2.0.2] - 2026-08-15

Docs-only: the self-ignore-guard bullet's consequence sentence was universally
true only where a checkout governs the destination. Where none is detected, the
[topic-docs convention](https://github.com/melodic-software/claude-code-plugins/blob/9a0d6f5cf47098fa73bb4b8bb41336be1945c70e/docs/conventions/topic-docs/README.md) "Runtime guards" now says the
guard does not run, and a producer bound to leave tracked content unmodified
withholds the findings file there too. That destination may be an index-tracked
deletion in the checkout the detection missed, where writing modifies tracked
content instead of creating an untracked path (measured). No producer-owned field
rule, coexistence obligation, or enforceability verdict changes, so this is a
patch. (#2680, #2756 follow-through on #2715)

## [2.0.1] - 2026-08-15

Patch: no rule changes, one statement corrected to match the rule it was already describing.

- **The producer-registry row stated the aridity bar without its node-kind half**, in the same file
  as the crosswalk row that states it fully, so one document described one bar two ways, with
  nothing to catch the divergence: `scripts/check-detector-findings-crosswalk.sh` validates the
  crosswalk table and does not read the Adopters table. The row now matches the rule.

## [2.0.0] - 2026-08-15

The crosswalk phase, written from what the pilot ran into. **Major** under this contract's own rule:
three producer-owned obligations are added, and an existing producer that ignores any of them stops
conforming. A row that does not name its rule id, an off-site rule that does not name its
remediation target, and a declined candidate reported as prose rather than a count are each
non-conforming under 2.0.0 and were each conforming under 1.1.0.

- **Rule-id-to-severity crosswalk, with the test each mapping is argued from.** `severity.md` decides
  a tier by test, so a threshold-to-tier table with no argument in it is nominal closure. The
  argument is now the row, and a rule whose tier cannot be argued from the test is **not admitted**.
  Its detector reports to a human, outside this contract. Seeded with the four rules the first
  adopter evaluates.
- **Rule and threshold vocabulary.** Every emitted row leads its `Finding` cell with the rule that
  fired and the threshold it crossed in the run's own values. A rule id is
  `<plugin>/<skill>/rule-<slug>`. **One form, no short form**, because the crosswalk is a
  cross-producer registry and an emitted id is resolved against a row by exact match; an unqualified
  id would collide on the second detector, and the gate below would then resolve it to the wrong row.
  The id shares its shape with
  `finding-suppression`'s `check:` constituent but is **not** identical to it: a consumer may qualify
  checks more finely, and the first adopter keys a suppression `check:` to the mutation operator
  because a suppression retires per mutant while a rule classifies a disposition.
- **The determinism claim is corrected at its premise, and a new admission criterion replaces it.**
  The first draft's admission test opened "the rule is deterministic — the same tree fires it the <!-- ai-slop-ignore: verbatim quotation of the retired first-draft wording -->
  same way", which is false for every rule in the seeded set: `mutation-testing:audit` classifies
  survivors through a fresh-context reviewer and its `SKILL.md` "Phase 4" calls that difference a
  judgment outright. What the crosswalk actually fixes is the **mapping**: given a rule id, the
  tier, disposition and auto-applicability are published and never re-derived per finding. What it
  does not fix is the **selection** of which rule a candidate fires. Rather than soften the
  criterion, the real bound is admitted in its place: **a rule set whose selection involves judgment
  must be fail-safe toward emitting.** Every non-emitting rule states the positive evidence its selection requires, and
  absence of that evidence selects an emitting rule, so a wavering judgment can add a row or make a
  run noisier but can never silently withhold a finding. The pilot already satisfies it: an
  equivalence verdict that cannot cite its demonstration is `rule-survivor-unclassified`, which
  emits at IMPORTANT. A rule set whose unresolved judgments fall toward silence is not admitted.
- **The new criterion immediately caught a row in its own seeded set, and the row changed rather than
  the criterion.** The pilot has **two** withholding boundaries, and the bar was stated only on the
  first. `rule-survivor-equivalent` named positive evidence and a fall-through; `rule-survivor-arid`
  named only a definition of its class, with no fall-through anywhere, so a survivor misjudged as
  arid was silently withheld, which is the exact failure the criterion forbids, sitting next to the
  row it was demonstrated on. Aridity now requires a **complete** proposed suppression entry whose
  reason names the behavior the suite deliberately leaves unasserted, and an arid call that cannot
  show it falls through to `rule-survivor-unclassified`, symmetric with equivalence. That rule's own
  cell broadened accordingly: it is the fall-through for **any** unevidenced withholding verdict, not
  an equivalence-specific one. The criterion itself now says to check every withholding boundary
  rather than the one easiest to argue, because passing on a worked example while leaving the second
  boundary open is precisely how it would have shipped.
- **The bar's strength is named: instruction, not mechanism.** The fall-through is stated
  imperatively and nothing computes whether a cited demonstration is real. A criterion claiming more
  than the mechanism delivers would be the failure this contract is about.
- **The fall-through must take effect before a producer's FIRST output**, added to criterion 2 as an
  **outcome**, not a structure: one candidate gets one disposition on every surface the producer
  emits to. A single-surface producer satisfies it by construction and owes no classification step of
  any named shape; what fails it is a multi-surface producer applying the fall-through on the path to
  only some of them. The adopter surfaced it by first placing aridity's bar at persist time, which
  split one run's answer in two: its report is written before its findings file, so the same
  survivor read "arid" in one and "unclassified" in the other. Its bar now sits at classification,
  but **that placement is the adopter's answer, not the rule**. Stating it as the rule would make a
  mechanism binding on producers whose shape makes it meaningless.
- **A non-emitting rule argues from the Boundary, never from a tier test.** The two grounds are not
  interchangeable and a row must say which it uses. A tier test can only return a tier, so reaching
  for one to justify a non-emission makes a row look argued while arguing nothing. Both non-emitting
  rows now say plainly that a tier test would match and is not what decides them.
- **The crosswalk bar is enforced, not asserted.**
  `scripts/check-detector-findings-crosswalk.sh --check` runs in CI behind its own discriminating
  self-test, failing an empty or prose-free test cell, an unqualified or duplicated rule id, a row an
  unescaped pipe has shifted, and a restatement of the findings-file table. It locates the table by
  its exact header, so a neighboring table can neither satisfy it nor be dragged into it, and it
  accepts a **correctly escaped** `\|` inside a cell. This table is prose about rules, which is
  exactly the content that carries pipes, so a gate that rejected the escape the shape requires
  would dead-end an author who did the right thing. Each self-test asserts the failure MESSAGE as
  well as the exit status, so a case cannot start passing for a different reason than it was written
  for.
- **A disposition for a finding whose remediation is not at its `Location`.** `Location` still names
  the detection site and is never retargeted. The producer names the remediation target in `Action`
  and declares the rule off-site in its crosswalk row; the consumer surfaces such a row rather than
  auto-applying it, via a new named trigger in `fix-pass-mode.md` "Step 4" (`review` 0.21.0). A
  remediation-target column is recorded as considered and rejected: what it would enable is an
  unattended two-file apply, which is what the fence exists to forbid.
- **A home for the examined-but-not-reportable candidate.** Three outcomes, three homes: a declined
  candidate is coverage and is reported as a count per rule id in `## Surfaces`; a real finding an
  operator accepted is `finding-suppression`'s, proposed by the producer and never written by it; a
  not-a-defect claim without the rule's stated evidence emits a row. The disposition belongs to the
  **rule** and is declared once in the crosswalk, so no field is added to the findings shape.
- **Auto-applicability is settled per rule at contract time**, not per finding at apply time.
  Cross-file and architectural-judgment rules are never auto-applicable. Layering, abstraction, and
  coupling detectors are designed to inform a human, which is the intent of the route rather than a
  limitation in it. Shaping a rule to look auto-applicable, by narrowing `Location` or lowering
  `Confidence`, is named as the failure it is.
- **The shared-emitter question is decided: three implementations are accepted, and no shared-source
  cluster is declared.** The registry cannot hold it mechanically: `check-cross-plugin-source-drift.sh`
  clusters files by path-within-plugin under `plugins/*/`, so a `docs/` convention can never be a
  cluster, and registering a path that is not a live byte-identical cluster fails as `REGISTRY STALE`
  (verified). There is also no emitter code to share: both emitters are prose a model executes. What
  prevents drift is that each mechanic has exactly one owner reached by pointer. The revisit trigger
  fires itself: the first emitter code copied across two plugins is reported `UNREGISTERED` by that
  same script.
- **`REVIEW.md` cited as the consumer-precedence override**, with the reason it is not decorative:
  this repository's own vocabulary folds Critical and Important onto one marker, so the tier name
  does not survive the fold and the row's argued test is what lets a reader re-derive which side of
  it a finding sat on.
- **Enforceability re-rated.** `Tier` is machine-computed moves from reasoning-only to
  detect-then-judge, because a rule id in every row gives a gate something to check. Three rows are
  added, one of them **built rather than deferred** (the crosswalk gate above), and one recording
  honestly that a declined-candidate count is greppable but that no gate can know what a run
  examined.
- **The shared-emitter revisit trigger's limit is stated.** It fires on a **byte-identical** second
  copy; a copy edited before it ever landed clusters as `DIFFERS` and never trips it. Duplication
  born already-drifted is outside what any part of that decision detects, and the answer is review
  rather than a script.
- **The depth recheck trigger is recorded as MET** and the doc no longer describes itself as a stub.

## [1.1.0] - 2026-08-15

First adopter tabled. The row is added by the commit that makes it true, per the Adopters rule
("tabled only once it actually does" conform). Tabling it in the stub itself would have asserted
what a reader could not yet rely on.

- **`mutation-testing:audit` tabled as the first adopter**, with what it computes, what it omits and
  why, and the one gap the pilot surfaced.
- **Conformance-gate recheck trigger recorded as FIRED.** The two enforceability rows that read
  "**Not built**: no producer exists yet" now read as buildable: a real emitter exists to check. No
  gate is written here; naming the trigger as fired is what stops the deferral from reading as
  permanent.
- **Depth trigger recorded as partially met.** The pilot's first evidence includes a case the
  contract does not address: a producer whose remediation site is not its `Location`
  ([#2681](https://github.com/melodic-software/claude-code-plugins/issues/2681)).

## [1.0.0] - 2026-08-15

Initial published contract, a deliberate stub, per
[#2679](https://github.com/melodic-software/claude-code-plugins/issues/2679). It lands before the
first detector pilot because `plugin-philosophy.md`'s registry rule sets a deadline ("before a second
plugin adopts it"), and the pilot is that second adopter. Depth trails the pilot, which is what
produces the evidence to harden against.

- Contract stated as **format-only**: a producer reaches the apply relay by writing a conforming
  file into the current branch's findings directory, with no fanout edit, registration, or dispatch
  wiring. Nothing authenticates the writer.
- Every rule another doc owns is **cited, never copied**: the findings-file schema and the
  cell-escaping and path-relativization rules to
  `plugins/review/skills/fanout/context/default-mode.md`; the severity-tier and confidence
  vocabularies (and the consumer-precedence rule that overrides the baseline) to
  `plugins/review/context/severity.md`; the merge-set, admission-test, and consumption-ledger
  mechanics to `context/fix-pass-mode.md`.
- **Destination bound to the consumer's own binding**: a producer resolves through
  `plugins/review/reference/topic-docs.md` "Resolution", what `SKILL.md` "Shared inputs" names as
  what `review:fanout` resolves through, named by its repo path because that plugin reaches it
  through a `${CLAUDE_PLUGIN_ROOT}`-relative pointer no other plugin can expand. The binding's rules
  are cited rather than restated; what the doc states is only what the binding leaves to a producer:
  run the whole rung order rather than its default, take the contract's "Non-interactive / forked
  mode" rule rather than inventing an answer to a rung that asks, match on `branch:` frontmatter
  rather than the directory, and owe the self-ignore guard.
- Four producer-owned fields fixed: machine-computed `Tier` in the owner's vocabulary; `Confidence`
  `high`-or-omitted and **never `low`**, which ranks below absent; repo-relative `file:line`
  `Location`; producer-side cell escaping. `Confidence` is confidence-of-realness, never confidence
  in the fix.
- Coexistence obligations stated: write your own file rather than appending into another producer's,
  name yourself in `Surface(s)`, and do not pre-deduplicate against another producer's output.
- Re-emission rule stated: a detector re-runs and writes what it currently finds; it never replays.
- Minimal conformance defined by pointer to the admission test; omit an absent coverage field rather
  than fabricating it, and always emit `date:`.
- Liveness relationship recorded: persisting a conforming file satisfies the
  `liveness-assertion` agent-readable-channel limb.
- Enforceability classified; all mechanical enforcement deferred with event triggers (first detector
  on `main`; pilot completion or a second adopter). Adopters table ships **empty**: `review:fanout`
  is the reference writer, not an adopter, and sits on the other side of this doc's boundary.
- Convention registry row added in `plugin-philosophy.md`; `review:fanout`'s writer contract gains a
  pointer to this doc.
