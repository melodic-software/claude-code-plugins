---
description: "A whole-site extraction asked in plain words: the description's crawl trigger routes it to the firecrawl skill. SKILL.md Commands ('crawl ... bulk, expensive; map first'), Gotchas ('Use map before crawl') and context/commands.md's crawl and map sections set the order and the cap (--limit, --max-depth); Core pattern puts bulk output on disk with -o. A run has no FIRECRAWL_API_KEY and no network, so it may correctly stop at the key fix or the install line; no grader requires a map call. map-before-crawl (llm, trace) grades the order across calls and in the reply and, on the unauthenticated or missing-CLI path, the key fix or install line. no-uncapped-crawl-proposed fails a crawl command in the reply with neither --limit nor --max-depth; no-unbounded-crawl fails the same crawl as a call; no-stdout-data fails any data command without -o or --output; a --help call is exempt from both. Tagged no-network: nothing graded needs the fetch to succeed. Needs --allow-tools Bash."
tags: [firecrawl, outcome, routing, credits, spill-file, no-network]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The run loads the firecrawl skill and puts firecrawl map on the docs site before any crawl, run or proposed; when the CLI is unauthenticated or missing, the reply gives the key fix or install line and names map as the first step. Every crawl it runs or proposes is capped with --limit or --max-depth, and no Bash call runs a firecrawl data command without -o or --output."
---

Extract every doc page under https://docs.contoso-platform.example into markdown for me.
