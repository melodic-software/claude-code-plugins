# Print interview rounds through one question_detail setting

- Status: accepted
- Date: 2026-12-01
- Related: [ADR 0075](0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)
  (the settings cascade `question_detail` resolves through)

## Context

`/planning:interview` had two settings for how a round prints: `question_detail` (`full`,
`standard`, `minimal`) and `interview_style` (`standard`, `lightning`). They overlapped: `minimal`
and `lightning` both print a condensed round, and under `lightning` the `question_detail` value was
ignored, a precedence rule every reader of either setting had to know. In 178 recorded interview
sessions, `minimal` was printed in 1 and `lightning` in 1.

## Decision

One setting, `question_detail`, decides how a round prints: `full`, `standard` or `lightning`.
`lightning` keeps everything the lightning style did (condensed entries, major tags, a round cap of
8, the whole round in one message, every gate). The `interview_style` userConfig option and the
`minimal` level are removed. `minimal` reads as `lightning` everywhere, `round.sh` included, and so
does `interview_style: lightning` in a `planning.yaml` that sets no `question_detail` at the same or
a higher layer, so a team file that set either keeps a condensed print.
The session words ("lightning", "stop lightning", the `lightning` argument) set `question_detail`
for the session.

## Alternatives considered

- Keep `interview_style` as the condensed switch and drop `minimal` from `question_detail`.
  Rejected: two settings and the precedence rule between them stay.
- Map `minimal` to `standard`. Rejected: a team that chose the shortest print would get a longer
  one; `lightning` is the condensed print that remains.

## Consequences

- A `userConfig` `interview_style` value is no longer read, since the option is no longer declared;
  such a user sets `question_detail: lightning` once.
- A `minimal` setting now also raises the round cap to 8 and sends the whole round in one message.
- `round.sh show` and `measures` read `--level minimal` as `lightning`.
- The planning plugin takes a major version bump: a saved userConfig value stops applying.
