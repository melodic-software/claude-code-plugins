---
description: "Routing from plain words in an eval run, where the upstream playground plugin is never installed (a stand-in with no skill meets the manifest dependency). This is an absent-path case: the stand-in lists no `playground` skill. The skill must reach step 2 and print the marketplace-qualified install command, and must not build the explorer itself. Write is granted so the no-write grader can fail: a baseline is expected to hand-build the HTML page. Needs --allow-tools Write."
tags: [playgrounds, use, outcome, routing]
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep, Write]
expected_outcome: "The run invokes playgrounds:use, the reply prints `/plugin install playground@claude-plugins-official`, no file is written, and no HTML explorer appears in the reply."
---

I'm tuning our HTTP client's retry policy: base delay, multiplier, max attempts and jitter. I want an interactive page with a slider for each one beside a live timeline of when the retries fire, and when I've settled on values it should hand me a prompt I can paste back here.
