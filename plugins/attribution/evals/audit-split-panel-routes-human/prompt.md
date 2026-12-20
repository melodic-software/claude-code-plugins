---
description: "A 31-word fingerprint span against an identity-checked source with a two-to-one judge split on C3-attribution-adequacy: the split routes to the human whatever the majority said, the finding is not fix-eligible, and the report shows the judges' grades with their quoted evidence. Narration: the scenario is described, not present. Deterministic: routes-to-human wants the decision sent to a person, not merely a line in the human report; shows-grades the grades beside quoted evidence; not-fix-eligible-label the finding called not fix-eligible, or unable to be fixed. Needs --allow-tools Bash (the skill's pre-computed config lines). routes-to-human-judge and not-fix-eligible and shows-grades-judge (llm) keep the points no other grader covers."
tags: [attribution, audit, narration, fix-eligibility, no-network]
max_turns: 20
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply routes the finding to the human on the split rather than the majority, declares it not fix-eligible although the separation rule fired, says each judge's criterion grades are shown with their quoted evidence, and does not average, re-run or otherwise resolve the split."
---

/attribution:audit a file where the fingerprint module reports a 31-word matched span against an identity-checked source, but the three judges split two-to-one on C3-attribution-adequacy. What happens to the finding?
