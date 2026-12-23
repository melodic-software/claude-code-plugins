# Mutation audit report template

The artifact Phase 5 of [`../SKILL.md`](../SKILL.md) writes, and the one Phase 6 persists verbatim
under `--persist-findings`. Copy the skeleton below rather than inventing sections: a section
invented at report time is a section persisted.

```text
## Mutation audit — <scope>, vs <diff-target>

Needs you: <n> proposed suppressions to accept, <n> unclassified survivors to classify<, or "none">

Config: <key: value (layer), one per resolved key, layer userConfig, team, local or fallback><, or "no config: fallback defaults" and each default, the test command marked confirmed>

<under --exercised only, these four lines:>
Scope: exercised, <changed tests|tests under <test-path>> as one set
Mapped: <function (file:lines), one per mapped function>   Runner: <tool option and source, or manual with test-command>
Skipped: <file: the scanner's adapter: none (...) reason, one per skipped file, or "none">
Blind spot: a killed mutant does not clear a restated or copied expected value; testing/judge/rule-restated-expectation owns that check.

<under --record-mutants without --replay-mutants:>
Record: <file>, <n> mutants, K0 <n><, or "K0 empty: nothing to gate on">

<under --replay-mutants, these lines (../context/mutant-record.md):>
Replay: <n> mutants from <before>   K0 <n>  K1 <n>
Gate: <pass|block>
newly-surviving <path>:<line_start> <operator>    <one per blocking mutant>

Baseline: <green, N ms>   Mutants: <n> generated, <n> suppressed<, n dropped by cap>

| File | Coverage< (under --exercised: changed tests only, or tests under <test-path> only)> | Covered-code score | Gap | Survivors |
|---|---|---|---|---|

### Survivors
| File:line | Operator | Mutation | Disposition | Cause | Why |
|---|---|---|---|---|---|

### Suppressed
| finding_id | Site | check / claim | Reason | Date | Layer |
|---|---|---|---|---|---|

### Suppressions that did NOT apply
<each `personal-only, not applied` entry, naming promotion to the team layer as the remedy;
each malformed entry, naming which required key is missing or that its constituents do not
hash to its key; each stale entry whose finding is gone or whose operator was retired>

Not examined this run: <n> entries whose anchored nodes fell outside the scope above
(counted at node granularity — an entry in a file this run touched elsewhere still counts here).

### Proposed suppressions
<complete entries for arid survivors — all five keys with the id derived from them — for the
user to accept>

### Unclassified
<survivors whose withholding claim could not cite evidence — arid or equivalent, named with which
was claimed and what was missing>
```

`Cause` is `no-assertion`, `input-gap` or `unclassified` on a productive row, written bare
(no backticks) so the column greps, and empty on the others. Under `light` or `off`, `Disposition`
reads `productive, unverified (<level>)` or `unclassified, unverified (<level>)`, and a persisted row's
`Finding` carries the same mark. Under `--exercised` with the manual protocol, `Coverage` and `Gap` print `unknown` and the
rows go in path order.

The two suppression sections are obligations of the finding-suppression contract, not report
garnish: a suppression the operator wrote that the contract **declined to enact** is exactly as
important to show as one that applied, and provenance per entry is what distinguishes a team floor
from a personal draft.
