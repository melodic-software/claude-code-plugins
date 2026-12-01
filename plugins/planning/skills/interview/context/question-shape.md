# Question shape

## Contents

- [The shape](#the-shape)
- [Per lane](#per-lane)
- [Context](#context)
- [Plain names](#plain-names)
- [Scope](#scope)
- [Purpose and format (shared lane)](#purpose-and-format-shared-lane)
- [Schema version](#schema-version)

## The shape

One question shape serves all four lanes. The schema is
`<plugin-root>/shared/schema/question-shape.schema.json`; `<plugin-root>` is the placeholder
SKILL.md "Spoke paths" defines.

| Field | Holds |
|---|---|
| `id` | the ledger's `Q<N>`: one counter per topic (one ledger), across rounds, lanes and sessions, assigned by `round.sh next-id` when the question is first shown, in display order; never picked by hand, reused or renumbered (SKILL.md, the `Q<N>` numbering paragraph; gaps: [`loop.md`](loop.md) "The open-question register") |
| `text` | the question |
| `short` | a label of at most 80 characters for lists |
| `scope` | the view, screen or artifact the question is about ([Scope](#scope)) |
| `context` | what drives the decision ([Context](#context)) |
| `recommendation` | the one recommended answer, or the `Withheld:` text |
| `basis` | opens `Checked against:` (see [Plain names](#plain-names)), then the basis |
| `alternatives` | `{key, text, tradeoff}`, keys `a` to `d`; none restates the recommendation |
| `dependsOn` | earlier question ids only |

The basis, the withheld question, wording so yes accepts, the one verdict marker, the context
block, the alternatives' tradeoffs and the `Commits you to:` parts: SKILL.md's Stance states these
for every lane, in "Recommended answers" (the first three), "One verdict marker", "Context first,
as much as the decision needs and no more", "Alternatives carry their tradeoffs" and "A
recommendation that fixes more than one decision lists every part".

In every lane, a recommendation that reuses an existing value (an email address, account,
subscription, region, secret name, repository) states the literal value in `recommendation` (in the option text,
for a shared-lane `format` other than `text`) and where it was read from in `basis`; "the existing X" alone is not allowed. A contact address or
identity is also an owner-reserved fact the user confirms before anything is created with it.
SKILL.md's "Recommended answers" owns both rules.

## Per lane

| Lane | Where each field goes |
|---|---|
| terminal | SKILL.md's per-question template ("The round layout"): the title line's question is `text`, the numbered `Context:` block and `Source:` block are `context`, `My recommendation:` with its `Why:`, `Gains:`, `Costs:` and `Evidence:` lines, `Origin:`, `Basis:`, and `Flips if:` and `Checked against:` when shown, are `recommendation` and `basis`, `Alternatives:` lists `alternatives` |
| page | the round file fields in [`surface.md`](surface.md): `title` is `text`, `context` is `context` (the card shows it above the recommendation), `facts` carries the `Checked against:` line, then any `Source:` block; `commits` holds the `Commits you to:` parts |
| shared | the fields above as written, plus `purpose`, `format`, `answerScope` and `references` ([`lane-shared.md`](lane-shared.md)) |
| document | the template in [`../templates/document.md`](../templates/document.md): `### Q<N>:` is `text`, then `Context:`, `My recommendation:` or `Withheld:`, `Basis:` and `Alternatives:`, with an answer stub under each question ([`lane-document.md`](lane-document.md)) |

Alternatives, in every lane: at least two, and two or three in the shared lane; a yes/no question
has exactly one, the other answer, and on the page it is flagged `"binary": true`, which
`round.sh` enforces (`<plugin-root>/surface/README.md`). A withheld question keeps its
alternatives; a discovery question has none.

## Context

Before the recommendation, `context` carries what drives the decision and nothing else:

- the problem the decision solves, in one or two sentences;
- what the source says or ships, paraphrased, with a short quote only where the exact words matter;
- what exists today and the gap;
- what exists today stated in a numbered Context line, never only in an alternative's cost; a
  question about one part of an absorbed step also says whether today's code has that step at all
  ("intake groups nothing today; every report opens its own issue");
- which parts of an absorbed idea come from the source and which are ours, labeled;
- every term the question relies on that a reader with none of the session's knowledge may not
  share, defined inline with its source (a sourced term's agreement: SKILL.md "Agree a term where
  it first appears"). The step, feature or topic the question decides about is such a term: a
  question that names it ("the cluster step") says what it is, in every question that relies on
  it. A definition that leans on another coined term defines that one too, in the same question
  ("a cluster is the reports sharing one fingerprint" defines the fingerprint beside it), and
  naming a term is not defining it: each later question gives the definition again in full.
- a term named only in passing, as a dependency ("escalate only works once the cluster step
  exists"), still counts as relied on, so that question defines it too.
- a plain word the source gives its own meaning, and each form of a coined term, counts as a
  term apart from the step's name: a question that defines "the cluster step" and then says "the
  open cluster" or "a cluster gains reports" also defines a cluster ("the reports sharing one
  fingerprint"), and one that says "normalized" says what normalizing strips.
- every decision question about one change carries the numbered line stating what today's code
  does where that change acts ("intake groups nothing today; every report opens its own issue"),
  even when the question decides a neighboring part whose own absence it also states (no
  paging, no test data).
- a Context line never points at another question in prose ("the normalizing in the fingerprint
  question", "as in Q3"): it states that fact again with its own source.

This holds in every lane and is the one home for which terms a question defines: no lane puts a
terms table at the top of a round in its place.

Write one claim per numbered line (`1.`, `2.`), each ending with one parenthesized source label in
plain words, never nested and never a bare id or round number:

- a file the reader can open: `(retry.ts:12)`, a range `(audit-guide.md:80-100)`, two places in one
  file `(retry.ts:12, 40-44)`; the saved round file keeps the path (`(src/retry.ts:12)`) and
  `round.sh show --links` prints it in the `citation_links` form;
- a page: its title and section as a link, `([Audit log guide, Writes](https://example.com/audit#writes))`,
  with a timestamp for a video;
- the user's answer: `(your answer to Q<N>, <its plain name>)`, as in `(your answer to Q4, retry
  budget)`; the opening request is `(your request)`;
- a remark the user made that answered no question: quote it in double quotes, at most twelve words,
  with `…` where it is cut, and label it with the reply it came from, `"we never delete rows" (your
  reply after round 2)`;
- a claim with no source: `(judgment)`.

A claim cites its own basis, never another question (`(Q4 recommendation)`): a fact another
question rests on is cited to that fact's source, and that question's undecided answer is not a
Context claim (SKILL.md "No undecided name, scope or design shown as settled"). The ledger keeps its
own source cells (`user, round <N>`); only what the user reads takes these labels. If removing a line would
not change how a reasonable person decides, remove it; long material goes behind a link. Every
lane carries the whole block, the terminal included; `basis` then names which of its sources the
recommendation rests on. A question shown again (unanswered from last round, or changed while its
round waits) keeps its context, recommendation, basis and alternatives: never a condensed form unless
the user asks for one or the summary covers answered items only.

## Plain names

Show the human name in everything a person reads: questions, restatements, recaps, the page, labels
and reports. When the name stands alone, show only the name (`scoped change`, not `C3`). Pair a
code with its name only where the code must be quoted, such as a question id people answer by
(`question Q14, retry budget`). Expand a code to its real name, never to a metaphor; keep the
technical terms. In every lane `Checked against:` names constraints in words. The ledger may keep
bare ids. SKILL.md "Name every code; define every term where it is used" owns the rule.

## Scope

Name the view, screen or artifact each question is about ("Payment step, pay button"), never "this
page" when several exist, and keep the scope current when a later round moves or renames it. Name
the thing asked about in the question text too: "Which device are you on right now?", not "What
are you using right now?", which a person can read as their activity. The
shared lane requires `scope`; the other lanes write it into the question when more than one artifact
is in play. Every answer in a shared session records the view and device it came from, so a question
whose scope is unclear gets answers about different things.

## Purpose and format (shared lane)

Infer each question's `purpose` from what the answer is for; there are no session templates, and the
owner may override one question from the Host view.

| `purpose` | When | How people answer |
|---|---|---|
| `decide` | one answer must be chosen | answers and votes; a moderator locks one |
| `gather` | many answers are wanted and all stand | answers and reactions; Claude summarizes from the digest |
| `poll` | a quick pick among fixed options | one pick each; results show after picking; the owner closes it |

Infer `format` the same way:

| `format` | When |
|---|---|
| `text` | free answers |
| `choice` | exactly one of two to four options (images allowed) |
| `multi` | any that apply, of two to eight options |
| `scale` | how much or how often: `1` to a `max` of 3 to 10, with `labels` for both ends (and `mid` if useful) |
| `rank` | an order of priority among three to six options |
| `confirm` | "Did you mean this?" on a screenshot with a marked area |
| `prototype` | two to six variants on their own page, with `lookAt`: where to look and the step that shows it |

Only `text` carries a `recommendation`; elsewhere the options are the cards. Never write a
"Something else" or "Other" option: the server adds one to `choice`, `multi` and `rank`, and
`scale` and `confirm` take a comment.

On a `multi` question where "none of these applies" is a plausible answer, set `none: true` in its
`format`; never write a "None of these" option yourself, which the server refuses on `multi`. The
server adds "None of these" last, keeps it apart from every other pick, and counts it in the digest
as its own row, apart from a Pass. Leave it off a `multi` where at least one option always applies.
`choice` takes no `none`.

A `prototype` question's `format` carries `lookAt`, at most 200 characters: the area the variants
change and the step that shows it ("Open the chat with the round button at bottom right, then switch
variants"), so nobody switches variants and sees nothing change. Each variant may add its own
`lookAt` when where to look differs for it.

A diagram or chart goes in `references` as `{kind: "diagram", asset, alt, caption?}`: an SVG
added with `add-asset`, drawn with whatever this session has or by hand. `alt` is required and
says what the picture shows in words.

A `rect` (the area a `confirm` question or an image reference marks) is in percent of the image,
0-100: `x + w` and `y + h` stay at most 100, and the server refuses a larger one.

## Schema version

The schemas under `<plugin-root>/shared/schema/` are the source of truth for every persisted and
wire shape. The state file carries no version: only the server stamps `pluginVersion` and `rev`;
never write or edit them, and never edit `state.json` by hand. A change to a persisted shape ships
no migration: when a later build cannot read a session, the owner starts a new one.
