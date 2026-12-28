# Model floors

An agent that reads untrusted content or returns a consequential verdict runs on `opus` or stronger.

A definition states one model, not a minimum, so a `model: opus` pin also holds a stronger session
down to `opus`. We put the floor at the dispatch site instead: the definition says `model: inherit`,
and the site passes `model: opus` when the session runs on a model below opus, and no `model`
otherwise.

| Agent | Where the floor is |
|---|---|
| `plugin-quality:auditor` | `/plugin-quality:audit` step 2 |
| `planning:upload-reader` | `/planning:interview`'s shared lane, Trust section |
| `review:brief-reviewer` | `/review:merge-risk`, `/review:fanout` and its workflow's tier-2 route |
| `review:doc-drift-detector` | `/review:fanout`'s tier-2 route |
| `review:ci-log-auditor` | Its definition, which pins `model: opus`: it reads untrusted CI logs with Bash, and no skill dispatches it, so no site can hold the floor |

Two routes have no floor and run at the session's model: a direct run of `doc-drift-detector`, and
the `brief-reviewer` dispatches of `/review:quality-gate`.

- **Pointer:** for how a per-call `model` ranks against a definition's, see
  [subagents: choose a model](https://code.claude.com/docs/en/sub-agents#choose-a-model).
- **Recheck trigger:** a listed agent gains a dispatch site, or an agent definition can state a
  minimum model.
