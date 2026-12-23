# Replies

Read before recording the first reply, or on resuming a ledger. It is the one home for how a reply
resolves register rows and what is shown again. `<plugin-root>` is the placeholder SKILL.md "Spoke
paths" defines; row shapes and statuses are [`loop-closeout.md`](loop-closeout.md) "The open-question register".

**Record each reply through the register.** After each reply, write its row changes (status and
resolution per row) to a file with the Write tool and run
`bash "<plugin-root>/surface/round.sh" answer --ledger <memory_dir>/<topic-slug>/interview-checklist.md --file <file>`.
`register`, `answer`, `supersede`, `resolve` and `reopen` are the only writers of register rows;
never edit a row by hand. Before writing that file, read [`loop-decision-tree.md`](loop-decision-tree.md) "Rounds" items 6 to 8
and run them for the rows the reply resolves, on the last round too, before the confirmation: the
Decision record step (item 8) reads `domain_docs` first for each resolved system decision that
weighed an alternative: under `off`, or with no `architecture` plugin, its ADR candidate note goes
in the resolution this file writes and `/architecture:adr` is never invoked; otherwise it goes to
`/architecture:adr` via the Skill tool (under `ask`, after asking), even when the reply also says
"write the Brief". Then, after every reply and before anything else, check it against the
`open` and `discussing` rows and restate, in one line, any it did not address, even when the reply
changed the subject. Drift is never consent, and the register, not the transcript a compaction can
empty, is the authority. The acceptance-criteria coverage prompt gets no row
([`coverage-prompt.md`](coverage-prompt.md)).

**Partial-round resolution.** The user may answer any subset, in any order. Unanswered questions stay
`open` and ready, and come back next round labeled "unanswered from last round" ([`loop-decision-tree.md`](loop-decision-tree.md)
"Rounds" item 2). Never silently resolve an unanswered question to its recommendation; the auto-guard applies inside rounds too. "Accept all recommendations" resolves the whole round; "yes to
Q5" or "Q5–Q7 yes" resolves that subset. The user may answer by exception ("all as recommended
except Q7 = b") or by topic ("on retries, ..."); a topic reply resolves each question of that topic
it decides and leaves the rest `open`. An answer that reshapes the tree ("we don't need auth at
all") invalidates pending questions: recompute the ready questions before asking anything again.

**A hedged reply resolves only the headline.** A reply given with doubt ("yes?", "I think so",
"probably") resolves at most the headline of the one question it can be tied to, never its
`Commits you to:` rows and never the rest of the round. A hedged accept-shorthand ("accept all?") is not an accept-shorthand. Record the headline with a `hedged:` resolution, keep its commitment rows
`open`, and echo in one line what the headline commits to and which rows stay open. A hedged reply
tied to no one question resolves nothing: restate the open rows.

**A restated open question keeps the whole contract.** A waiting round is never re-sent: a
correction that changes a question shows it again, alone, in full, `(changed)` after its title; the
others get at most one plain line ("Q4, Q5 and Q7 stand as asked."), never a title, recommendation
or bold label, and any effect on them waits for the top of the next round. Any open question shown again for an
answer (unanswered, changed, resumed) is printed from its saved full block at the resolved detail
level: Context, recommendation with its reason and evidence, alternatives. Never a condensed form,
such as a table of recommendations without basis, unless the user asks for one or it covers answered
items only. A one-line drift reminder naming open questions by id and plain name is a pointer, not a
restatement.

**Offer an answer audit after accept-all rounds.** Resolve `answer_audit_rounds` per
[`config.md`](../../../reference/config.md) "Convention-home keys" (no `userConfig` layer; default
`2`; `0` never). When the count of rounds whose reply accepted every recommendation (an unhedged
"accept all", or a yes to each) reaches it, say once, in one line after the read-back, that
`/planning:audit-answers` can recheck the accepted answers in a fresh context, and go on. It waits
for nothing; a reply asking for the audit is acted on.

**Out-of-band output gets the same check, keyed on relevance.** A sub-agent's return, a background
task notification, a team report or a Monitor firing can overtake a round. Check it against the
`open`, `discussing` and `superseded-by-plan` rows (a superseded row is restated, never resolved by
it; a `discussing` row is restated as under discussion): a return touching nothing gets one line; one
contradicting an asked question's recommendation re-sends that question alone, naming the superseded
recommendation; one answering an open row from the environment resolves it. While the round waits,
a return that changes a question (a moved row, a released held question) re-sends it alone, in full,
marked changed, also when processing a same-turn reply; any other return gets at most one line. Never
hold the round or depend on being woken: the floor is the next user reply ([`loop-closeout.md`](loop-closeout.md)
"Out-of-band drift").

**Dialogue: the user drives too.** When the user pushes back or adds an axis ("what's hardest to roll
back from?"; reversibility is the usual one for V1), re-rank the options and revise the
recommendation out loud as old → new → why, new possibly a withheld question
([re-emitting a changed recommendation](../../../context/recommendation-basis.md)). Asked to discuss
a question ("let's discuss Q3"), set its row `discussing` first, discuss, then ask it again in the
whole question layout with the recommendation revised old → new → why (or unchanged, and why). It
leaves `discussing` only on an answer to the re-asked question, and the register gate holds it like
`open`; on the page the row stays `open` ([`loop-closeout.md`](loop-closeout.md) "Discussing"). A recommendation that
changes after the user asks for context is re-asked the same way, its Context carrying what they
asked for. V1 lens: prefer the most reversible start; defer the irreversible or expensive as an
explicit out-of-scope decision.

**A rejected technical recommendation gets one crux question.** When the user rejects a
recommendation whose basis is a fact about the system (load, cost, what is deployed) and names
another answer, its row stays `open`; never re-recommend the rejected answer or argue it again.
Ask, first in your next message, one question in the withheld or discovery shape, on the crux:
what would have to be true for their answer, or the rejected one, to be right, or the one check
that would settle it, with the facts behind the rejected recommendation in its Context; if they
hold to their answer, it stands. A rejection that rests on preference alone (a name, a style the user likes) is
accepted as given, with no crux question. Eval evidence: `interview-crux-on-rejection`.

**Do not nod along.** When an answer conflicts with the code, a constraint row or an earlier answer,
name the conflict and its source once, before recording it, and ask whether the user holds or changes
it, registered like any question; the row stays `open` until they say. Never praise an answer.

**Check a fact the user states.** When the user states a fact about the code or system ("only the
importer calls this"), check it with Grep, Read or Glob before a recommendation rests on it; a
constraint stated so is still written `confirmed` at once. When the code disagrees, show the
`file:line` and ask which holds, registered like any question.

**Re-ground open recommendations before they are shown.** On resume, and before a queued round is
shown, check each open recommendation: its `Basis:` cites a source read this session or a constraint
row, and rests on no artifact the constraint ledger now excludes. A consequential one that fails is
held for a lookup ([`lookups.md`](lookups.md) "Held questions"). A constraint added mid-interview is
written `confirmed` at once and every open `Checked against:` line rechecked against it; revise the
recommendations it changes and say which. A ledger `## Starting point` or survey note on how the
system runs (instance or replica count, version, owner) is checked against the file that sets it (a
manifest, config or the code) before a Context or `Checked against:` line states it; a doc that
disagrees is named as outdated and the setting file cited.

**Schema version.** The schemas under `<plugin-root>/shared/schema/` are the source of truth for
every persisted and wire shape. Only the server stamps `pluginVersion` and `rev`; never write them
or edit `state.json` by hand. A persisted-shape change ships no migration: when a later build cannot
read a session, the owner starts a new one.
