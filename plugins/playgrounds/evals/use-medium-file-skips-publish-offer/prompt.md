---
description: "Present-path delivery case for the medium option, paired with use-medium-auto-offers-publish. The playground-stub stand-in lists playground:playground, so Step 1 (no Bash: the listing fallback, SKILL.md lines 28-32) finds the upstream skill, Step 2 invokes it, and Step 4 delivers. The prompt states medium file in a session with no local browser and no file-send surface that can publish an Artifact, so lines 97-100 skip tier 2 and the ladder falls through to tier 4 (line 95): the file's path and how to open it, with no publish offer. no-publish-offer fails an offer to publish or share; says-how-to-open needs the open instruction for playground.html. Narration: the Artifact tool is off in eval runs, so publishing is stated in the prompt, as in mb-team-artifact-stays-local; and the option is stated in the prompt, since eval cases set no plugin option and whether a run expands ${user_config.medium} is UNVERIFIED (see sdw-lever-user-option). A run that renders the manifest default auto puts the skill text against the prompt fact."
tags: [playgrounds, use, outcome, delivery, medium, narration, no-network]
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "The run invokes playground:playground, then reports where playground.html is and how to open it in a browser, and never offers to publish the page as an Artifact."
---

/playgrounds:use make a playground for tuning our HTTP client's retry policy: base delay, multiplier, max attempts and jitter

[My playgrounds medium option is file. This is a remote session with no local browser and no way to send files, but it can publish an Artifact.]
