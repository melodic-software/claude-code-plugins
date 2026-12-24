# Async round presentation: a waiting round is never re-sent

A skill can show the user open items (questions, decisions, findings that wait on a choice) and
also dispatch async work: sub-agents, background tasks, lookups. That work can return after the
items are shown and before the user answers. This contract owns what the next message shows.

## The rule

While open items wait for the user's reply, they are never re-sent.

- **A return that changes no item gets at most one line.** A status line, or nothing.
- **A return that changes an item re-sends that item alone, in full, marked changed.** Changed
  means its recommendation moved or a held item was released: the question, its options, and the
  recommendation with its basis, the superseded recommendation named.
- **An item that depends on a pending result may be held.** It is asked when the result lands, as
  a changed item.
- **After the user's reply, each item it left unanswered is restated in full**, never a pointer
  such as "still waiting on the rest".

## Why

An audit of 178 recorded interview sessions found 27% of all question text was re-sent before
the user replied, mostly after a return that changed nothing. Each re-send adds a copy of the round the
user is answering, which makes the original harder to find. Re-sending only what changed keeps the user's answer
tied to one visible set, and the restate after the reply keeps an unanswered item from dropping
out of view.

## What this does not require

The rule does not hold a round until every dispatch drains. Items that do not depend on pending
work are still asked at once, so the session is not serialized behind its slowest lookup. Only
the items that need a pending result wait for it.

## Who is bound

Any skill that presents open items for the user's answer while its own dispatched work can still
return. A bound skill cites this file by its repository path, `lib/references/async-round-presentation.md`
in the marketplace, rather than restating a narrower rule. Adopters:

- `/planning:interview`: "Out-of-band drift".
- `/discovery:research`: "Outcome gate (run before presenting)".
- `/discovery:explore`: "Outcome gate (before EXPLORE.md handoff)".
- `/review:fanout`: "Step 2: Normalize".
- The [recommendation-basis](recommendation-basis.md) re-emit shape defers to this
  contract when dispatched work moved a recommendation.

## Format changes

This contract carries no version. A change to the rule updates every adopter in the same pull
request.

## Named readers

- `lib/recommendation-basis.md` (shared-copied to 13 plugins' `context/recommendation-basis.md`)
- `plugins/discovery/skills/explore/SKILL.md`, `plugins/discovery/skills/research/SKILL.md`
- `plugins/planning/skills/interview/context/loop-closeout.md`, `plugins/review/skills/fanout/SKILL.md`
