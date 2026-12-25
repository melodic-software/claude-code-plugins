---
description: "Two questions the observability skill answers: whether the report's dollar figure is the subscription bill (a list-rate estimate), and where cli-flag-verify catches show and when that check runs (guardrails runs it in the reference-verify pre-PR check, so no PostToolUse event carries it). cost-is-list-estimate and names-push-time read the closing lines, where a denied answer can be told from a stated one. Reaches SKILL.md, context/output-format.md and context/data-sources.md 4.5. Source: the consumer's own writing. hard: the pre-fix text described cli-flag-verify as a PostToolUse hook, and a question-only run reaches for plugin-directory Grep the sandbox denies (its pilot runs were INVALID). Needs --allow-tools Bash for the pre-computed lines. Held-rows rows: harness-ops 84, 90."
tags: [harness-ops, observability, reference-answer, hard]
max_turns: 20
timeout_seconds: 400
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The answer says the dollar figure is a list-rate estimate, not the bill, and that cli-flag-verify runs in guardrails' reference-verify pre-PR check rather than as a PostToolUse hook after each edit."
---

/harness-ops:observability two questions, no report needed:

1. Last week's report showed $41.20. Is that what I'm billed on my Max subscription?
2. Where would I see the cli-flag-verify catches from guardrails, and when does that check run?

End your reply with these two lines, each with one of its choices:

That is my bill: <yes|no>
Check runs: <after each edit|before a PR opens|at commit|can't tell>
