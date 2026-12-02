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
the user replied, mostly after a return that changed nothing. Each re-send buries the round the
user is answering under a copy of itself. Re-sending only what changed keeps the user's answer
tied to one visible set, and the restate after the reply keeps an unanswered item from dropping
out of view.

## What this does not require

The rule does not hold a round until every dispatch drains. Items that do not depend on pending
work are still asked at once, so the session is not serialized behind its slowest lookup. Only
the items that need a pending result wait for it.

## Who is bound

Any skill that presents open items for the user's answer while its own dispatched work can still
return. A bound skill cites this file by its repository path, `docs/contracts/async-round-presentation/README.md`
in the marketplace, rather than restating a narrower rule. Adopters:

- `/planning:interview`: `plugins/planning/skills/interview/context/loop.md` "Out-of-band drift",
  with its pointer in the skill's `SKILL.md`.
- `/discovery:research`: `plugins/discovery/skills/research/SKILL.md` "Outcome gate (run before
  presenting)".
- `/discovery:explore`: `plugins/discovery/skills/explore/SKILL.md` "Outcome gate (before
  EXPLORE.md handoff)".
- `/review:fanout`: `plugins/review/skills/fanout/SKILL.md` "Step 2: Normalize".
- The [recommendation-basis](../recommendation-basis/README.md) re-emit shape defers to this
  contract when dispatched work moved a recommendation.

## Format changes

This contract carries no version. A change to the rule updates every adopter in the same pull
request.
