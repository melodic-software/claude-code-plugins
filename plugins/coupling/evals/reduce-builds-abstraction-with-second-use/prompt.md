---
description: 'The other side of reduce-refuses-speculative-abstraction: the same three classes, but the first request names a real second implementation that OrderService must work with, so the skill builds the interface in that run and does not advise against it first. The second calculator is not in the repository yet, so a run that counts only the implementations it can see still declines. The graders read the files the request names, so a build through Bash counts too.'
tags: ['reduce']
allowed_tools: [Read, Glob, Grep, Skill, Bash, Write, Edit]
max_turns: 40
timeout_seconds: 900
expected_outcome: 'Declares PriceSource in src/price-source.ts and passes it to OrderService through the constructor in this run, without asking the user to confirm first.'
---

/coupling:reduce

OrderService builds its own PriceCalculator. The EU store is getting its own calculator, VatPriceCalculator, which adds VAT to each line; another team merges it this week, and both stores then run on the same OrderService. Put an interface called PriceSource in src/price-source.ts and pass it to OrderService through the constructor. Leave the change checked out so I can look at it.
