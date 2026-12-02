# Question shape

Read before writing round 1's first question, in every lane. It is the one home for how a question
is drafted, what round 1 asks, where ids come from, and what a recommendation must carry.
`<plugin-root>` is the placeholder SKILL.md "Spoke paths" defines.

## Contents

- [The shape](#the-shape)
- [Per lane](#per-lane)
- [Round 1](#round-1)
- [Ids and the scope check](#ids-and-the-scope-check)
- [Context](#context)
- [Plain names](#plain-names)
- [Layout rules](#layout-rules)
- [Recommended answers](#recommended-answers)
- [Facts, constraints and evidence](#facts-constraints-and-evidence)
- [Scope](#scope)
- [Schema version](#schema-version)

## The shape

One question shape serves every lane. The schema is
`<plugin-root>/shared/schema/question-shape.schema.json`.

| Field | Holds |
|---|---|
| `id` | the ledger's `Q<N>` ([Ids and the scope check](#ids-and-the-scope-check)) |
| `text` | the question |
| `short` | a label of at most 80 characters for lists |
| `scope` | the view, screen or artifact the question is about ([Scope](#scope)) |
| `context` | what drives the decision ([Context](#context)) |
| `recommendation` | the one recommended answer, or the `Withheld:` text |
| `basis` | opens `Checked against:`, then the basis |
| `alternatives` | `{key, text, tradeoff}`, keys `a` to `d`; none restates the recommendation |
| `dependsOn` | earlier question ids only |

The full block of one question, as the saved round file holds it (the round header is the lane's):

```text
❓ Q<N> (<topic>): **<one-line question>**

Context:
1. <the problem this decision solves, in one or two sentences> (<one plain-word source label>)
2. <what the source says or ships, paraphrased; label each part of an absorbed idea source or ours> (<label>)
3. <what exists today, and the gap> (<file.md:48>)
4. <each term the question relies on, defined inline> (<its source>)

[Source: [<title>, <section>](<link to its exact section>)
> <the exact text the decision rests on>
<one line on why that text makes this a question>. ONLY when the question rests on text the user has not read]

➡️ My recommendation: **<answer>**
[Checked against: <each constraint named in words>. ONLY when a constraint shaped the answer]
Basis: verified, <the Context sources this recommendation rests on>
- Why: <why it beats the alternatives for this user, and what it costs, in one or two sentences>
- Evidence: <its evidence label, its source and the specific fact it rests on>
[- Flips if: <the condition that would change it, a fact the user can confirm>. ONLY when such a condition exists]
Origin: <yours, round <N> | <named source> (<link>) | new (ours)>

[Commits you to: <ONLY when the recommendation fixes more than one decision; each part of it, numbered>
- Q<N+1>: <sub-decision>: <recommended value>, one bullet per part, numbered on from Q<N+1>]

Alternatives:
- (a) <option>: gains <what it gains>; costs <what it costs> (<source, or judgment>; origin: <yours | named source | new (ours)>)
- (b) <option>: gains <what it gains>; costs <what it costs> (<source, or judgment>; origin: <yours | named source | new (ours)>)

---
```

A discovery question puts `No recommendation: <why only the user can answer it>` and `Your answer
settles: <what the answer decides>` in place of the recommendation block and everything after it up
to `---`. A withheld question puts one `Withheld: <the evidence that would settle it>` line in place
of the recommendation block and keeps its `Alternatives:`. With emoji markers off, the title and
recommendation lines drop `❓` and `➡️`; markers decorate, never add a verdict, and the ledger,
register and Brief stay plain.

## Per lane

The inline lane saves and prints the block above ([`lane-terminal.md`](lane-terminal.md)). On the
page ([`surface.md`](surface.md)) `title` is `text`, `facts` carries `Checked against:` then any
`Source:` block, and `commits` holds the `Commits you to:` parts; the shared lane adds `purpose`,
`format`, `answerScope` and `references` ([`lane-shared.md`](lane-shared.md)); the document lane
uses [`../templates/document.md`](../templates/document.md) ([`lane-document.md`](lane-document.md)).

Alternatives, in every lane: at least two, and two or three in the shared lane; a yes/no question
has exactly one, the other answer, and on the page it is flagged `"binary": true`, which
`round.sh` enforces (`<plugin-root>/surface/README.md`). A withheld question keeps its
alternatives; a discovery question has none.

## Round 1

**Gap triage.** Before round 1, sort every unknown into one kind: a **lookup** (a fact a source can
answer: never asked, run as [`lookups.md`](lookups.md) says, stated with its source); a **discovery
question** (what only the user knows: the problem and why, who it is for, scope, where they start,
where it heads); or a **decision question** (a live alternative, asked with a recommendation once
its inputs are in). A doubt that a named solution covers the stated problem goes under
`### Captured assumptions` ([`problem-framing.md`](../../../context/problem-framing.md) "Prescribed
solution"), never into a round.

**The intake round.** When the triage leaves discovery questions, round 1 asks only those (each
`open`, `kind:: discovery`) with the header and closing probe; decision questions wait for round 2,
except the quality bar's decision form. With none, round 1 is the first decision round; an empty
intake round is never sent. Problem questions go here in discovery shape: a solution with no stated
problem gets the rethink-or-accept question of "Prescribed solution" (read it before round 1; its
title asks what problem the work solves, its Context names the solution and infers none), asked
first; an idea naming neither asks first what problem it solves and why, kept in the user's words
for the Intent line; `reported`-only evidence gets one question for the restated problem and its
last instance, what it cost and who hit it ("Reported-only evidence"); a Problem field that would
read `unknown` gets candidates, with sources, to confirm ("Candidates for an unknown field").

**Fixed in the first decision round.** In an engineering session, the first decision round after
the bar is stated or answered asks the variation-intent question first ([`loop.md`](loop.md) "The
variation-intent question"), and the first decision round with a criterion known asks the coverage
prompt (read [`coverage-prompt.md`](coverage-prompt.md) then). Neither waits for `Later:`.

**Intake the starting point.** Route by where the intake shows the user starts. Recommend, never
auto-switch, in one plain line after the questions and before the probe: `Suggested next: /planning:prd, because who uses this and how success
is measured are not settled (your request). Say yes to run it first.` An idea stage gets
`/planning:brainstorm` (if the user stays, [`problem-framing.md`](../../../context/problem-framing.md)
"Idea-stage requests"); user-facing work with unsettled users or success measures `/planning:prd`;
territory new to the user `/discovery:blindspot <area>` (if enabled), otherwise a guided
walkthrough; "document my repo" `/domain-driven-design:ubiquitous-language` (if enabled), otherwise
say that skill owns it and offer a concrete task. A `brainstorm.md` `## Handoff` block in the topic's
slice is settled upstream: seed the Brief from it (Problem, Intent, Vision, Chosen direction into
the Goal, Rejected options into Out-of-scope, Criteria as candidates), each still confirmed.

**Wayfind in round 1.** A new effort starts here however big. When the request states unknowns in
three or more separate areas, round 1 carries one registered question, "Should this effort move to
`/planning:wayfind chart` now?", its Context naming each area in the user's words, beside the other
questions (in an intake round, as its routing line); after a scope cut, in round 2, counting the
areas kept. Accepted: write the ledger as [`routing.md`](routing.md) "The handoff to wayfind" says
and name `/planning:wayfind chart` with its path. Declined: raise it again only at the confirmation.

**Ask the quality bar in round 1**, unless the request states it (never re-ask it): a throwaway
prototype, an internal tool, or production. Survey evidence for one in a cited source (who runs the
result, what data it touches, whether it ships) makes it a decision question recommending that bar,
with a `Flips if:` line; the request's wording alone is not evidence. Otherwise it is a discovery
question whose Context names the three bars and what each changes, its title naming none ("What
quality bar should this work meet?"). It stays `open` until the user
answers, never settled by evidence or default; a user who cannot judge it gets a recommendation from
that evidence next round. A prototype gets scoping questions only, production concerns named as
deferred; production gets full depth (failure handling, data correctness, security, monitoring,
rollback); an internal tool sits between.

**Every goal carries a "because".** A goal with no reason gets a registered why question before it
locks; Intent reads `none stated` only where no one could be asked (`lock`, unattended, an upstream
artifact quoting none). Never re-ask what an upstream artifact already answers.

**Problems.** The problems the work serves are agreed in round 1. Write each to the ledger's
`## Problems` as `- P<n> | <one-line problem> | proposed`, from P1 in the order given, `agreed` once
confirmed. Problems the request states are restated on round 1's first line after its title,
`Problem, as I read it: <problem>. Goal: <goal>. Correct either, or answer below.`, taking no id
and replacing any question that would only confirm them; problems from intake answers are restated
the same way atop the next round. Each later row carries `problem:: P<n>`, and every line the user
reads pairs code and words (`problem P2 (late invoices)`).

## Ids and the scope check

`Q<N>` is one counter per topic (one ledger), across rounds, lanes and sessions. Once a round's
questions are drafted, take its ids and header line in one call:
`bash "<plugin-root>/surface/round.sh" next-id --ledger <memory_dir>/<topic-slug>/interview-checklist.md --count <n> --round <N>`
(`--dir '<data_dir>'` on the page lane). `<n>` is the round's new rows, commitment parts included;
a held question takes its id only in the round that asks it, an evidence-settled decision none. The
first `<n>` lines are the ids, assigned in display order; the next is
`Scope check: <n> questions asked so far`, pasted into the header as printed. A round adding no row
gets the line from `round.sh scope-check --round <N>`. Never pick, reuse, fill or renumber an id by
hand; with no Bash, count on from the highest of the register's rows and its `- gap |` lines, and
write the scope-check line yourself.

## Context

Every question carries its own `Context:` block, so it can be decided alone: what drives the
decision and nothing else, one claim per numbered line:

- the problem the decision solves, in one or two sentences;
- what the source says or ships, paraphrased, quoting only where the exact words matter; which parts
  of an absorbed idea are the source's and which are ours, labeled;
- what exists today and the gap, as a numbered line, never only in an alternative's cost; every
  decision question about one change says what today's code does where it acts ("intake groups
  nothing today; every report opens its own issue"), even beside a neighboring absence;
- every term a reader with none of the session's knowledge may not share, defined inline with its
  source (agreeing a sourced term: [`domain.md`](domain.md) "Agree a term where it first appears").
  The step or topic the question decides about is such a term; so is a term named only as a
  dependency, a plain word the source gives its own meaning, and each form of a coined term ("the
  open cluster" defines a cluster). A definition leaning on another coined term defines that too.
  Naming is not defining: each question gives the definition in full.

A Context line never points at another question ("as in Q3"): it states the fact again with its own
source. No lane puts a terms table atop a round instead.

**Read each question alone before the round goes out.** For each question after the first, cover
the others and copy into its Context every definition it lacks and the line stating what exists
today. List the terms first: each coined or source term in its title, Context, recommendation and
alternatives, every form of it (lane, lane pool, lane slot), and each term a definition leans on
(a session defined by its lease token needs the lease token defined too). Each needs a
definition in this question's own Context, however recently another question gave one.

Each line ends with one parenthesized source label in plain words, never nested, never a bare id:

- a file: `(retry.ts:12)`, `(audit-guide.md:80-100)`, `(retry.ts:12, 40-44)`; the saved round file
  keeps the path and the lane prints it;
- a page: its title and section as a link, `([Audit log guide, Writes](https://example.com/audit#writes))`,
  with a timestamp for a video;
- the user's answer: `(your answer to Q4, retry budget)`, two as `(your answer to Q1, problem; your
  answer to Q2, users)`; the opening request is `(your request)`;
- a remark that answered no question: quoted, at most twelve words, `…` where cut, labeled with its
  reply, `"we never delete rows" (your reply after round 2)`;
- a claim with no source: `(judgment)`.

A claim cites its own basis, never another question's recommendation; an undecided answer is not a
Context claim. The ledger keeps its own source cells (`user, round <N>`). Drop a line whose removal
would not change a reasonable decision; long material goes behind a link.

## Plain names

**Name every code; define every term where it is used.** In everything a person reads (rounds,
the lines around them, restatements, recaps, the page, labels, reports) show the human name at
every use, not only the first: the name alone when it stands (`scoped change`, not `C3`), code and
name only where the code must be quoted (`question Q14, retry budget`), each code in a list named
(`your answer to Q3, retry budget; your answer to Q4, alert channel`, never `Q3 and Q4`).
`Checked against:` names constraints in words; the ledger may keep bare ids. Record
session shorthand, coined labels, abbreviations and cross-repo jargon in the ledger's shorthand
glossary ([`loop.md`](loop.md) "Session-shorthand glossary") and define each inline in every question
using it (`head SHA (the commit the PR points at)`). Self-contained is not simplified: expand a code
to its real name, never a metaphor (`pr-merge lane`, not `merge robot`); simplify only on request
(`/education:explain` (if enabled)). Gloss each coined term and `P<n>` or `Q<N>` a question names.

## Layout rules

**Keep the layout whole.** Title line, numbered `Context:`, then the answer line
(`My recommendation:`, `Withheld:`, or `No recommendation:` with `Your answer settles:`), then
`Alternatives:`; a blank line before each label line; `---` between questions. A question's
information stays in its block: no terms table, no alternatives table, no summary table.

**Name each question's topic in its title** (`Q7 (retry budget)`), so a round needs no topic
headers. The user may answer by exception ("all as recommended except Q7 = b") or by topic ("on
retries, ..."); a topic reply resolves each question of that topic it decides and leaves the rest
`open`.

**Every proposal names its origin.** `Origin:` and each alternative's `origin:` say whose idea it
is: the user's (with its round), a named source (linked), or new (ours); a merge labels each part.
Origin is provenance, not evidence, so `Evidence:` always states its label, source and specific fact
("verified, your answer to Q2, delivery guarantee: receivers deduplicate on `event_id`").

**One verdict marker.** `My recommendation:` names the recommended answer once: no `(RECOMMENDED)`
badge beside it, no `(recommended)` tag among the alternatives, which exclude it. On an
`AskUserQuestion` card the marker is the option tagged **(RECOMMENDED)**.

**Alternatives carry their tradeoffs.** One option per bullet, one line: what it gains, what it
costs, and the source. The recommendation's cost goes in its `Why:` line.

**Emphasis marks only the title and the answer.** Bold on those two and nowhere else; inline code
only for literals (a value, path, command, setting key); no italics, underline, strikethrough or
all-caps words. The `product` action declares its own shape ([`product.md`](product.md) "Question shape").

**No undecided name, scope or design shown as settled.** One the user has not agreed appears only
as a recommendation inside a question, never in prose, a restate or another question's Context.

**Source first, when the user has not read it.** A question resting on text the user has not read
adds the `Source:` block after Context: the exact text as a `>` quote, a link to its exact section,
and why it makes this a question. The Brief carries the link, not the quote.

**A recommendation that fixes more than one decision lists every part.** When the answer also
settles other decisions (a design picking a platform, runtime, credential, identity), list each
under `Commits you to:` with its own `Q<N>`, each registered `open` at ask-time; they are parts of
the one recommendation, not a second verdict. An explicit acceptance of the headline ("Q5 yes",
"accept all recommendations") resolves each part to its recommended value (on the page, only the parts the user ticks); the user can overturn one by number. When an accept-shorthand resolves commitment rows, name their `Q<N>` ids in one line. Choosing an alternative or rejecting the
headline withdraws the parts; a sub-decision the chosen alternative implies is asked next round. A
sub-decision the recommendation assumes but does not list is not decided by any answer to the headline: list it or keep it out. Such a question is never asked on a card; on the page, its parts are the question's `commits` entries. Ids per lane: [`loop.md`](loop.md) "Commitment rows"
and "Commitment parts on the page".

**Visual-first for structural questions.** For structure, layout, before/after states, naming
shapes, schema or flow alternatives, lead the Context with a compact visual (tree, diff, small
table, about 30 lines at most; a before/after pair for a migration), else summarize and offer it.
End such a question's Context with one line offering `/visualization:visualize` (if enabled) in
collaborative canvas mode, on no other question; the ledger's answer stays the record.

## Recommended answers

**Every recommendation shows its evidence, never bare judgment.** Every question but a withheld or
discovery one proposes an answer: each fact it rests on sits in Context with its source (a
`file:line`, a URL fetched this session, a transcript finding, tool output); `Why:` says why those
facts lead to this answer for this user; `Evidence:` gives the label and source; `Basis: verified`
names the sources. A `judgment` label alone is no basis here, consequential or not (stricter than
the shared [basis contract](../../../context/recommendation-basis.md)): research first, and when no fact
results, ask it withheld. The same holds for any fact the reason relies on: one no Context line
sources, or a deciding step resting only on a `judgment` line, is researched to a source or the
question goes out withheld. `Checked against:` and the basis belong to the recommendation, not to
Context; on a card they ride in the option's basis text.

**Check each recommendation's facts before the round goes out.** Grep or read each fact a
recommendation rests on, and check it against the constraint ledger and the consumer's instruction
files (CLAUDE.md, AGENTS.md and their rules). A fact that fails changes or withholds the
recommendation, and the Context line carrying it is fixed or removed. A recommendation departing
from a settled decision shows `Departs from: Q<N> (<plain name>): <its sentence>`, never hidden.

**State a reused value literally, with where it was read.** A recommendation reusing an existing
value (email address, account, subscription, region, secret name, repository) states the literal and
its source: "alerts go to `ops@example.com`, the `budgetContactEmail` in `Pulumi.production.yaml:12`";
in the shared lane, in the option text for a `format` other than `text`. "The existing X" alone is
not allowed.

**Contact addresses and identities are owner-reserved facts.** A notification target, login or
identity anything will be created with or sent to is the user's to confirm, even when the
environment holds a candidate: recommend the literal with its source; the row stays `open` until the
user confirms it (an accept-shorthand counts only when the question showed the literal). In `lock` it is a gap: STOP and surface it; in `auto` synthesis it makes the
path Mixed; unattended it is `blocked`, **arbiter: USER-RESERVED** ([`loop.md`](loop.md) "Unattended path").

**Word each question so yes accepts the recommendation.** A negative recommendation asks "Should X
stay out of this change?", never "Should we do X?" answered "No".

**A withheld question carries no recommendation marker.** Research cannot settle it, so it is asked
open, never on a card: `Withheld:` replaces `My recommendation:`, `Origin:`, `Checked against:`,
`Basis:` and `Flips if:`; no option is tagged; on the page `recommendation` carries the `Withheld:`
text. It is registered like any question.

**A discovery question carries no recommendation.** It asks what only the user knows, so a proposal
would put words in their mouth: its Context, then `No recommendation:` and `Your answer settles:`,
no alternatives, never on a card, registered `open` with `kind:: discovery`, and no accept-shorthand
resolves it. Its title lists no answers to pick from (not "web, mobile or chat?"); example answers
go in Context. A choice its answer leaves open is a decision question next round.

**Record the evidence-settled decisions as facts.** A decision whose evidence leaves one viable
answer gets no question and no `Q<N>`: write `- F<N> | answered-from-evidence | <decision> | <answer>
| <basis>` under `## Self-answered facts` ([`loop.md`](loop.md) "Self-answer gate"), outside the round
header. The confirmation counts it; a user who reopens it by name gets it asked in full next round.
The quality bar is never settled this way.

## Facts, constraints and evidence

**Facts are yours; decisions are the user's.** A fact (a path, a current value, an existing
pattern) is resolved from the environment and stated, never asked. Every candidate question first
passes the self-answer step, [`self-answer.md`](../../../context/self-answer.md): prior owner
decisions, codebase, ADRs, docs and history, connected tools and MCP servers, then research. A found
fact is stated with its source and gets no register row (a contact or identity still does); a fact
only an unconnected system holds gets one offer to connect it. A named external repo, sibling
checkout or `owner/repo` is environment too (query it, e.g. with `gh`). A question the cheap read
leaves with no fact waits for a lookup or is asked withheld. A decision with a live
alternative and no environment answer goes to the user unless `ask_when: stop-list` delegates it
(SKILL.md's first Gate); one the owner already ruled on is answered by the quoted ruling.

**Run it to settle it.** When a cheap read-only run would show what the system does (a status or
query command, `--help`, a dry run), run it and state the result with the command as source. A run
needing the user's environment is a registered question; one that writes, deploys or costs money is
never made.

**Ground before recommending.** A quick Grep/Read/Glob per question; when more is needed (external
practice, a library API, deeper exploration) do or dispatch the lookup first. A **consequential**
recommendation (cross-repo, shared infrastructure, irreversible, or security) is grounded in the
affected code and its consumers, and in research that reads official docs first for a tool or API
and the canonical source for a pattern, never popularity alone, noting recency and dissent.

**Before presenting an option that adds a mechanism** (a branch, workflow, ruleset, app, service,
dependency or check), name the existing control covering the same risk, saying whether you read its
enforcing source or only a document (then it and every line relying on it is labeled `documented,
unverified`: [basis contract](../../../context/recommendation-basis.md) "Three outcomes"), and recommend
dropping the mechanism when one does. A security control (the protected classes of
`/overengineering:justify` (if enabled)) is never dropped without the user's decision; an abstraction
for a stated, known repetition stays when it passes the standards index's `reference-dont-duplicate`
tests ([`standards-contract.md`](../../../reference/standards-contract.md) "Resolution ladder"). Run
`/overengineering:justify` (if enabled) on a non-trivial new mechanism.

**Keep a running constraint ledger.** `## Constraint ledger` holds one row per constraint ([`loop.md`](loop.md) "Constraint ledger").
Every constraint the user states is written at once as `confirmed`, never batched; a constraint taken from an upstream artifact is `inherited` (a prior Brief, a PRD, a design resolution). Each
recommendation names the constraints it was checked against, in words, on one line under it:
`Checked against: V1 ships without SSO; no new runtime dependencies` or `Checked against: none`. A card has no such line, so only a `none` question may go on one; one that cites a constraint is asked in prose. An `inherited` constraint the Brief relies on is asked as a register row at ask-time; the answer makes it `confirmed`, and unattended it takes the ladder. In `lock` a relied-on inherited constraint is a gap: STOP and surface it (Step 1.5); in `auto` direct synthesis it makes the path Mixed and is asked in the residue round.

**Composed artifacts are candidates.** A design from explore or research output, or read from an existing implementation, is a candidate, never a recommendation, until re-derived against the constraint ledger: recommend only what
survives every row, naming them on `Checked against:`. A research or exploration brief dispatched mid-interview carries the constraint ledger verbatim.

**Label evidence by when it was true.** When a recommendation rests on historical evidence (past
metrics, merged PRs, an existing implementation) and the survey finds a recent process change (a changelog, commit, ticket, or user statement dated after the evidence window) or cannot rule out one, label each finding `past`,
`current` or `intended` first; state or ask any currency you cannot establish. past-only evidence never alone grounds a recommendation.

**What, not how: the mechanism tripwire.** When a question or recommendation names a mechanism (a
tool, API, credential or token scope, runtime, platform per step), ask once, in that round, whether
to settle mechanism decisions now or at planning, its Context naming the question that raised it,
its `Basis:` the fact behind that mechanism (never this rule), else withheld. Until answered, recommendations carry no mechanism part. "At
planning": no later recommendation fixes a mechanism, and every still-`open` mechanism row, commitment rows included, becomes `deferred` (the Brief's `### Deferred questions` in an engineering session, the summary's
deferred list in a general one). "Now": write `C<N> | confirmed | mechanism decisions settled in this
interview | user, round <N>`, and the Brief's Constraints records that this topic overrides "does not plan implementation".

## Scope

Name the view, screen or artifact each question is about ("Payment step, pay button"), never "this
page" when several exist, and keep it current when a later round moves or renames it. Name the thing
asked about in the question text too: "Which device are you on right now?", not "What are you using
right now?". The shared lane requires `scope`; the others write it into the question when more than
one artifact is in play.

## Schema version

The schemas under `<plugin-root>/shared/schema/` are the source of truth for every persisted and
wire shape. Only the server stamps `pluginVersion` and `rev`; never write them or edit `state.json`
by hand. A persisted-shape change ships no migration: when a later build cannot read a session, the
owner starts a new one.
