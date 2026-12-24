# Cross-Surface Conflict Gates and Pass

## Contents

- [The five gates](#the-five-gates)
- [Precedence: what the docs settle, and what they do not](#precedence-what-the-docs-settle-and-what-they-do-not)
- [Running the pass](#running-the-pass)
- [Must-not-flag set](#must-not-flag-set)
- [Deterministic pre-scan](#deterministic-pre-scan)
- [Worked examples](#worked-examples)
- [Output format](#output-format)

Companion to [conflict-criteria.md](conflict-criteria.md), which owns sources, the C6 boundary,
co-residency, effective liveness, the plugin-source/cache limit, and scope filtering.

## The five gates

A pair is a conflict only when **all five** hold. Any gate failing removes it from the finding set.

1. **Co-residency.** The two surfaces can be resident simultaneously, per the co-residency table in
   [conflict-criteria.md](conflict-criteria.md#prerequisite-co-residency).
2. **Same observable.** Both constrain the same decidable act, identified as a (verb, object,
   trigger) triple rather than by topic similarity. "Emoji in a GitHub reaction" and "emoji in
   assistant prose" are two observables, not one.
3. **Opposed polarity.** For at least one input satisfying both triggers, the two prescribed actions
   cannot both be taken.
4. **No arbitration.** Neither directive, nor any third resident text, says which wins. An explicit
   precedence sentence, a deference clause, or a config opt-in gate resolves the pair.
5. **Non-vacuous trigger overlap.** A realistic prompt fires both. Directives scoped to disjoint
   conditions (interactive versus autonomous, code versus prose) do not overlap.

### Conflict types, by remediation route

- **Type A, direct contradiction.** Both absolute, opposite polarity. Route: arbitrate, or drop one.
- **Type B, modality collision.** One absolute ("never"), one conditional ("when warranted"), same
  act. The absolute reads as a hard rule and the conditional reads as license, and neither author
  sees the other.
- **Type C, unarbitrated co-authority.** Two surfaces each assert ownership of one decision with no
  precedence statement. Route: one precedence sentence at the higher surface.

**Split-brain is a precursor, not a fourth type.** Two files governing one behavior where only one is
ever loaded fails gate 1 by construction, so it can never be a conflict finding. Listing it as a
conflict type would either make it unreachable or force the lane to flag non-co-resident files. Report
it separately as **orphaned instruction drift**: not a contradiction today, but the state a
contradiction grows out of once the two copies diverge. Route: import or symlink so both load, or
delete the orphan.

## Precedence: what the docs settle, and what they do not

**Report the conflicting pair. Do not adjudicate it.** Where the official docs define an order, cite
it and name the winner. Where they do not, report the conflict as unresolved and invent no winner.

### Settled: cite and name the winner

| Pair the lane names a winner for | Section the winner is cited from |
|---|---|
| An unscoped rule against `.claude/CLAUDE.md` | [memory: set up rules](https://code.claude.com/docs/en/memory#set-up-rules) |
| A mechanism against instruction text | [memory: deploy organization-wide CLAUDE.md](https://code.claude.com/docs/en/memory#deploy-organization-wide-claude-md) |
| Managed policy against an exclusion | [memory: exclude specific CLAUDE.md files](https://code.claude.com/docs/en/memory#exclude-specific-claude-md-files) |

### Unresolved: report, and name no winner

| Pair | Section read for a winner |
|---|---|
| User `CLAUDE.md` vs project `CLAUDE.md` | [memory: how CLAUDE.md files load](https://code.claude.com/docs/en/memory#how-claude-md-files-load) |
| User rule vs project rule | [memory: user-level rules](https://code.claude.com/docs/en/memory#user-level-rules) |
| Skill body vs any `CLAUDE.md` | [skills](https://code.claude.com/docs/en/skills), the whole page. Silence is not a winner. |
| Managed policy vs lower scopes | [memory: exclude specific CLAUDE.md files](https://code.claude.com/docs/en/memory#exclude-specific-claude-md-files). Loading first and being non-excludable are not override. |

**Do not infer a winner from load order.** Load order is not precedence: reading the order as
"later wins" invents a winner no section states.

- **Pointer**: when grading a pair's precedence, fetch the section its row names live; a row whose
  section now states a winner, or no longer states one, moves between the two tables.

**The escape hatch worth naming.** Because a mechanism outranks instruction text, an instruction-level
conflict that keeps recurring is often best resolved by moving one side to a mechanism rather than by
rewriting prose: a `PreToolUse` hook, a `permissions.deny` rule, or, for a tool a specific skill must
never call, the skill's own `disallowed-tools` frontmatter (what it removes and for how long:
[skills: frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference)).
Offer this as an option; the choice is the
operator's.

**Check first that the mechanism resolves the pair rather than breaking one side.** Both tool-removal
forms, a bare-name `permissions.deny` rule and `disallowed-tools`, work by taking the tool out of
Claude's pool, so a skill whose text *requires* that tool is left naming something absent: the
mandate becomes unsatisfiable, not stricter, and the model must improvise. When the mandating side is
a gate, the mechanism has to land together with a rewrite of that side stating what must be true
rather than which tool to call. Recommend the pair, never the rule alone.

**Availability-conditioning does not fail gate 5.** A mandate rephrased as "`X` when it is in the
pool, otherwise ask inline" narrows *how* the act is performed, not *whether* it is. That is a
**subset** of an always-resident prohibition's scope, not a disjoint condition, so a realistic prompt
still fires both wherever the tool is present: gate 5 holds and must-not-flag case 12 does not apply.
Gate 3 then decides the pair on the rewritten text, and the branch to test is the one where the tool
*is* present. A line directing its use there still prescribes an act the prohibition forbids, however
the fallback branch is worded. Do not wave a pair through because one side acquired a condition, and
do not treat a softened verb as self-evidently permissive; that is a gate-3 judgment on specific text,
made by the lane, not a class of drop.

## Running the pass

Two departures from the skill's per-surface lanes, both forced by the pairwise unit:

- **One lane over the pair set, not one lane per surface.** A per-surface lane cannot see the second
  half of a pair. That blindness is the reason this pass exists. Bound it under the skill's own
  dispatch gate.
- **Read beyond the editable set.** A surface the inventory recorded as *skipped*, whether installed
  plugin-cache content, a managed materialization, or org-managed policy CLAUDE.md, is still a valid
  conflict participant, because a contradiction is real whether or not this repo may edit either
  side. Include skipped surfaces as read-only participants. When remediation lands on one, it routes
  to the owning repository per the skill's Scope boundary instead of becoming a proposed diff.

## Must-not-flag set

False positives are the failure mode. Each case below is either suppressed by the pre-scan (pinned in
`scripts/conflict-scan.test.sh`) or dropped by the lane at the named gate.

| # | Case | Dropped by | Gate |
|---|---|---|---|
| 1 | Two directives in the **same file** | pre-scan | not cross-surface by construction |
| 1a | Two **path-scoped rules** whose `paths` globs cannot match one file | pre-scan | 1 |
| 2 | A mandate conditioned on an explicit **user-config opt-in** | pre-scan | 4, since the opt-in is arbitration |
| 3 | A prohibition trailing the entity **past a sentence break**, governing a different object | pre-scan | 2 |
| 4 | A prohibition **distant** from the entity on a long line | pre-scan | 2 |
| 5 | Two surfaces that both **mandate** the same entity | pre-scan | 3 |
| 6 | Disagreement about **different entities** | pre-scan | 2 |
| 7 | **Permissive** language ("may override") read as a mandate | pre-scan | 3 |
| 8 | A surface carrying an explicit **deference clause** | lane | 4 |
| 9 | A **general rule plus a narrower exception** | lane | 3 |
| 10 | Two directives about **different scopes** of one topic | lane | 2 |
| 11 | A **scope declaration**, an artifact listing the surfaces it operates on | lane | 2, since it is not a behavioral claim |
| 12 | Directives scoped to **disjoint conditions** (interactive vs autonomous) | lane | 5 |
| n/a | *Not a case:* one side conditioned on the entity's **availability**, which is a subset, not disjoint. See "Availability-conditioning does not fail gate 5" above | n/a | n/a |
| 13 | The **same word with two referents** across surfaces | lane | 2 |

Case 13 is the sharpest in practice, because keyword overlap is exactly what a text scan sees. Two
live instances: a hook blocking shell-redirection file writes reads as contradicting guidance to use a
heredoc for multi-line strings, but one observable is *writing a file by redirection* and the other is
*passing a string to a command's stdin*; and "never skip emoji reactions" against a no-emoji output
rule is a GitHub reaction API call versus assistant prose. Both are correctly-scoped alignments.

Case 8 is the posture the repo already models: a surface that says the project's documented
conventions override its own baseline wherever they conflict has *resolved* the conflict, not created
one. Treat such a clause as the remediation template for Type C, never as a finding.

Case 9 matters most for an absolute that carries its own exception clause sitting beside a directive
presupposing exactly that exception. The pre-scan marks the exception rather than dropping the pair,
because whether the exception is *reachable from the other surface* is gate 4 and needs judgment: an
exception only a human can trigger is not reachable by an invoked skill, so the pair survives.

## Deterministic pre-scan

`scripts/conflict-scan.sh` narrows the quadratic search space to a review queue. It decides only the
five gates a text scan can decide: distinct files, overlapping active scope, same entity, opposed
polarity, and the opt-in filter. It emits `fileA:lineA|fileB:lineB|entity|flags` and exits 0 on every
scan, 2 only when `awk` or `sort` is absent.

The active scope comes from each file's path and front matter. A file under a `skills/<name>/`
directory is scoped to that skill, keyed on its full path through `skills/<name>`, and a file under a
`rules/` directory is scoped to its `paths` globs. Every other file, and a rule with no `paths`, is
always loaded. Only rule-vs-rule pairs are filtered, because only there do the `paths` triggers decide
residency: two path-scoped rules pair when the literal part of either glob before its first wildcard
is a prefix of the other's, so `src/**` and `src/api/**/*.ts` pair while `web/**` and `src/**` do not. A glob that starts with a
wildcard or brace (`**/*.ts`, `{src,lib}/**`) has no literal prefix and pairs with every glob.
A skill body stays resident once invoked (see
[conflict-criteria.md](conflict-criteria.md#prerequisite-co-residency)), so a pair with a skill side is
kept. Any pair with a side that is not always loaded carries the `conditional` flag, per the
conditional-pairs rule in [conflict-criteria.md](conflict-criteria.md#prerequisite-co-residency). The fixture set under `scripts/tests/fixtures/conflict-scope/` pins
both directions.

An entity is a CamelCase identifier anywhere, or a single capitalized word **inside backticks**. The
second form is what reaches single-word tools (`Bash`, `Read`, `Edit`); requiring the backticks is what
keeps every sentence-initial capitalized word out. Neither form is a hardcoded tool list, so a tool the
scan has never heard of is still covered, at the cost of precision, since CamelCase proper nouns match
the first form.

Polarity is read from a window around the mention, and **both halves of that window stop at a sentence
boundary**, so only a polarity token in the entity's own sentence classifies it. A prohibition counts
when it precedes the entity within that sentence, or follows it within it. "`WebFetch` must not be
used" is a prohibition, while "…via `X` once. Do not gate per repo" is a trailing clause about a
different object, and "Never delete branches. Always use `X` first" is a mandate rather than a
prohibition inherited from the sentence before it. A boundary is a sentence-ending mark **followed by
a space**, because a bare mark also occurs inside a dotted config path or a version number, **or a
contrastive conjunction** (`but`, `whereas`, `though`, `although`, `yet`), with or without a
preceding comma, since English does not require one. `while` is the exception and still needs its
comma: unpunctuated, it is temporal at least as often as contrastive ("use `X` while the flag is
set" is one clause).
The second form is what keeps one sentence carrying two entities at opposite polarity honest:
"Always use `Read`, but never use `Bash`" must classify `Read` as a mandate and `Bash` as a
prohibition. It is deliberately not *any* comma. Ordinary comma-separated prose keeps its polarity
throughout, and cutting on every comma would drop the token that does govern the entity.

It is advisory. A row is a candidate, never a finding: gates 2 and 5 are not greppable, and the lane
refines every row against the must-not-flag set above.

**It is also a seed, not the population. That limit decides how the lane works, and it is not a caveat.** The scan
only reaches directives that name a *tool-shaped* entity, so an ordinary behavioral pair like
"Always run tests before committing" against "Never run tests before committing" yields **zero**
rows: no CamelCase identifier, no backticked capitalized word, nothing to bucket on. That is a common
and perfectly real Type A conflict.

Widening the entity pattern is not the fix. Only a minority of rows survive entity triage
(measured below); admitting arbitrary verb phrases would bury the queue rather than extend it. **The
lane therefore reads the surfaces in scope, and treats the scan output as a priority ordering rather
than as its work list.** Concretely: work the emitted rows first because they are cheap and
pre-bucketed, then read the in-scope surfaces for directive pairs the scan cannot shape-match, such
as a mandate and a prohibition over the same act stated in ordinary prose. **A pass that reports only what
the scanner emitted has not run this check**, and the report says which of the two it did.

**Why it stays advisory rather than becoming a CI gate.** Measured over this repository's own skill
markdown plus its root `CLAUDE.md` on 2026-09-06, the scan returns 170 candidate rows in a few
seconds. Most of them name a CamelCase *proper noun*, `GitHub`, `PowerShell`, `EventStorming` and
the like, not a directive about a tool: `GitHub` alone accounts for 100 rows and `PowerShell` for
38. A precision rate in that range is a good review queue and a bad gate, so no conflict class in
this pass is currently gate-grade: gates 2 and 5
carry the discrimination, and both need a model. Should a class ever reach gate-grade precision, its
home is a repo-level `scripts/check-*.sh` + `.test.sh` + `pr-require-checks.yml` lane following the silent-skip
gate's documented lane shape, not this skill.

## Worked examples

Two instances from this repository, both illustrating a different half of the pass. The first is
shown at the state that produced it, with its remediation, because how a Type A pair stops being one
is as instructive as how it is found.

**1. A skill body against the user's global CLAUDE.md: cross-layer, conditional, safety-bearing.**
`~/.claude/CLAUDE.md` carries "Ask questions inline; never use the `AskUserQuestion` tool unless
explicitly asked to use it", resident in every session. Against it, the body of
`/repo-hygiene:clean` stated "**Mandatory gate:** show dry-run output →
`AskUserQuestion` → only then `--apply`". Measure the corpus at any commit rather than quoting a
figure that drifts:

```bash
git grep --count "AskUserQuestion" -- 'plugins/**/*.md' ':!**/CHANGELOG.md' ':!**/conflict-gates-and-pass.md' \
  | awk -F: '{s+=$2} END {print s}'
git grep -n "AskUserQuestion" -- 'plugins/**/*.md' ':!**/CHANGELOG.md' ':!**/conflict-gates-and-pass.md' \
  | grep -c use_ask_user_question
```

The second figure is the subset carrying a `use_ask_user_question` opt-in gate on the same line
(must-not-flag case 2); the difference is the ungated remainder. **This file is excluded on purpose.**
It names both tokens, including on the command lines above, so without the exclusion the measurement
counts itself and drifts every time this example is edited.

All five gates held. Gate 4 turns on the prohibition's exception being unreachable: "unless explicitly
asked" is satisfiable by the user, never by an invoked skill. Type A, conditional co-residency,
verdict **unresolved**, because the Unresolved table names no winner between a skill body and a
memory surface. It was not a style nit: in `repo-hygiene:clean` and `disk-hygiene:clean` that call
*was* the destructive-action confirmation gate, so resolving toward the CLAUDE.md degraded a safety
mechanism while resolving toward the skill disobeyed a standing instruction. Both anchors were
reported and the choice left to the operator.

Both skills state the gate as invariant-plus-surface: the confirmation bar is unconditional, while the
surface prefers `AskUserQuestion` and falls back to an inline question when it is absent. That wording
exists on its own grounds, because a mandate naming a tool that can be absent is unsatisfiable in
exactly the sessions that most need a gate. For what can take a tool away, fetch
[permission modes: dontAsk](https://code.claude.com/docs/en/permission-modes#allow-only-pre-approved-tools-with-dontask-mode),
[permissions: manage permissions](https://code.claude.com/docs/en/permissions#manage-permissions) and
[skills: frontmatter reference](https://code.claude.com/docs/en/skills#frontmatter-reference) live. It is not a verdict on the pair. Run the gates against the current text as you would for any
pair, and do not assume that the pair dissolved because one side acquired a condition (gate 5 is
unaffected; see above) or that a softened verb settles gate 3, whose deciding branch is the one where
the tool *is* present. No winner is available to name: the Unresolved table still names none, and a rewrite on one side is not the operator's decision.

**2. A near-miss the gates correctly reject: description-versus-body divergence.**
`harness-memory:audit`'s `description` (in `SKILL.md`) sells "memory health" and greps zero for
conflict, contradict, or consistency, while that skill's own `reference/criteria.md` ships C6, an explicit
contradiction check. Two different files, both readable, genuinely out of step, and the divergence
has real cost: a search over skill descriptions alone would conclude no conflict detector exists.

**It is still not a conflict, and the pass must not report it as one.** Gate 3 fails: a description
that omits a capability does not prescribe an action incompatible with performing it. Nothing about
"memory health" forbids checking consistency. This is *incompleteness*, which routes to a listing or
discoverability check, not opposed polarity.

Keep it as the calibration case. An auditor that grades summary omissions as contradictions will bury
its real findings, and this is the most persuasive-looking instance in the repository.

## Output format

A conflict finding is a **pair**, so it is reported as one. For each finding give:

- both anchors as `path:line`, mandate side first. **A hook-injected surface has no file of its
  own**, so its anchor is the settings file, plugin `hooks/hooks.json`, or component frontmatter
  where the emitting handler is *configured*, at that handler's line, qualified by its event and
  `matcher`, since that is what makes the text resident. Name it that way rather than dropping the
  anchor: an admitted surface a lane cannot cite is a fix present in name only
- the behavior at issue, stated as the (verb, object, trigger) triple
- the two contradictory claims **quoted verbatim**
- the conflict type (A–C), and which surfaces are guaranteed versus conditional co-residents.
  Orphaned instruction drift is reported separately and is not one of these types
- the precedence verdict: the winner **with its doc citation**, or `unresolved` with the reason

A clean pass ("No cross-surface conflicts found.") is a valid outcome. This pass never edits a file
and never picks a winner the docs do not state.
