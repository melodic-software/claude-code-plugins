# Model floors

An agent that reads untrusted content or returns a consequential verdict should run on `opus` or
stronger. This page lists the agents we hold to that, where the floor is enforced, and the routes
where nothing enforces it.

A definition states one model, not a minimum, so a `model: opus` pin also holds a stronger session
down to `opus`. We put the floor at the dispatch site instead: the definition says `model: inherit`,
and the site passes `model: opus` when the session runs on a model below opus, and no `model`
otherwise. `/review:fanout` is stricter: its slices and `doc-drift-detector` are a fan-out, which stays off frontier
models, so it passes `model: opus` in every session.

| Agent | Where the floor is enforced |
|---|---|
| `plugin-quality:auditor` | `/plugin-quality:audit` step 2 |
| `performance:go-faster-sweeper` | `/performance:go-faster` step 3 |
| `planning:upload-reader` | `/planning:interview`'s shared lane, Trust section |
| `review:brief-reviewer` | `/review:merge-risk`, when its caller names no model; `/review:fanout`'s default mode, on every slice; `tier2Route` in `plugins/review/workflows/fanout-sweep.js`, which raises any model below `opus`, and an effort of `low` to `medium` |
| `review:doc-drift-detector` | `tier2Route`, the same way |
| `review:ci-log-auditor` | Its definition, which pins `model: opus`: it reads untrusted CI logs with Bash, and no skill dispatches it, so no site can hold the floor |

## Routes with no floor

On these routes the agent can run on a model below `opus`:

- `/review:council` passes the `model` of each configured member to `brief-reviewer`, whatever it is.
- `/review:quality-gate` passes no `model` to `brief-reviewer`, so it runs on the session's. Its
  briefs still fence untrusted text and frame it as data, and the definition pins `effort: high`.
- `/review:merge-risk`, when its caller names a model for each side, passes the caller's models.
- An agent above whose definition says `inherit`, started directly rather than by its site, runs on
  the session's model. The usual case is `@review:doc-drift-detector`.

`/review:fanout`'s default mode omits `model` only for a session stronger than `opus` that opted out
of the frontier guard, so it stays above the floor.

- **Pointer:** for how a per-call `model` ranks against a definition's, see
  [subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model).
- **Recheck trigger:** a listed agent gains a dispatch site, a route above starts passing a floor, or
  an agent definition can state a minimum model.
