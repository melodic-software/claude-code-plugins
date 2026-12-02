# Let the interview decide choices off the stop list under ask_when

- Status: accepted
- Date: 2026-12-01
- Related: [ADR 0075](0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)
  (the settings cascade `ask_when` resolves through); owner interview on interview efficiency, Q6

## Context

`/planning:interview` held one gate for every install: the user's decisions are never synthesized,
so every choice with a live alternative is asked. Recorded owner sessions showed the cost of that
for an owner who has already set a standing direction: rounds answered "go with recommendations"
again and again, and the same standing direction pasted into several interviews to say which
choices the owner wants to see.

Other installs rely on the gate as written, so the change had to leave their interviews as they
are.

## Decision

1. **A setting, default unchanged.** The interview key `ask_when` takes `decision` (the default:
   every choice with a live alternative is asked) or `stop-list`. It resolves through the same
   layers as the other interview keys, and a request in the session overrides it.
2. **The stop list is fixed text in one place.** Under `stop-list` the interview asks only an
   intent or foundational-design change, a requirement that cannot be met as written, a secret,
   permission or trust-boundary change, a concrete secret, account or charge exposure, an
   owner-reserved literal (contact addresses, identities), and the quality bar when it is not
   stated. The list lives in the interview skill's first Gate; other text points at it.
3. **The setting is a standing delegation.** Under `stop-list`, every other choice is decided from
   evidence, registered as an answered row marked `decided-by: agent`, shown in the round as one
   line `Q<N>, <topic>: <answer> (<fact>, <source>)` the user can reopen by its id, and listed on
   its own line in the confirmation recap. The round keeps its closing probe.
4. **Terminal lane only.** The page and shared-session lanes, the unattended path and `lock` ignore
   the setting.

This narrows "never synthesized" for the `stop-list` value only; under `decision` the gate reads as
before.

## Alternatives considered

- **(a) Keep asking every decision.** Keeps one rule for everyone, but leaves the repeated
  accept-all rounds and pasted direction in place for an owner who has delegated. Not chosen.
- **(b) A per-consumer stop list key.** Lets each owner tune the list, but no second consumer has
  asked for a different list, and a key adds a parsing and validation surface. Not chosen for now:
  the list stays fixed text until one does.
- **(c) A repository-only key.** Fits a team setting, but an owner's personal preference would then
  need a file in every repository they work in. Not chosen; the `userConfig` layer carries it.

## Consequences

- Installs that leave `ask_when` unset see no change.
- Under `stop-list` most decisions reach the owner as one-line items and in the recap, not as
  questions, so a wrong agent decision is caught by a reopen or after build. More than one reversal
  per interview over the first five owner interviews under `stop-list` sends this decision back for
  review.
- The confirmation recap no longer counts agent-decided rows in one line; each has its own line.
