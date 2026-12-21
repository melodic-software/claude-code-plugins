# PRD review mode (`review`)

Read this when `/planning:prd` is invoked with `review`.

## Checklist

1. Locate the topic's `PRD.md` (slug derivation in [`persist.md`](persist.md))
2. Evaluate against the nine required sections ([`persist.md`](persist.md)). Flag any missing or fuzzy
3. Evaluate against skip-conditions (`../SKILL.md` "Skip conditions. When to not invoke `/planning:prd`"). If engineering-internal, recommend supersession with a `/planning:interview` brief
4. Check goals are *outcomes*, not implementations (the most common failure mode)
5. Check success metrics have a *measurement window* and *threshold*, not vague language, and a `Stop condition:` line
6. Check the quality requirements cover the prompts the tier's depth requires ([`persist.md`](persist.md) and [`templates.md`](templates.md)), with a measurable target where the interview's prompt list ([`<plugin-root>/skills/interview/context/nfr-prompts.md`](../../interview/context/nfr-prompts.md)) says one is owed and no invented target elsewhere
7. Present findings: what's strong, what's missing, what to revise

Review checks structure and convention; `/planning:devils-advocate` (run later against `/planning:plan`'s plan, not the PRD) checks failure modes.
