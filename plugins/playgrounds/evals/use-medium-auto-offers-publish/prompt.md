---
description: "Present-path delivery case for the medium option, paired with use-medium-file-skips-publish-offer. The playground-stub stand-in lists playground:playground, so Step 1 (no Bash: the listing fallback, SKILL.md lines 28-32) finds the upstream skill, Step 2 invokes it, and Step 4 delivers. The prompt states medium auto in a session with no local browser and no file-send surface that can publish an Artifact, so line 103 keeps the ladder as listed and tier 2 (lines 90-92) offers to publish, naming the artifact sandbox. publish-offer needs an offer to publish or share; names-sandbox needs the sandbox caveat. Narration: the Artifact tool is off in eval runs, so publishing is stated in the prompt, as in mb-team-artifact-stays-local; and the option is stated in the prompt, since eval cases set no plugin option and whether a run expands ${user_config.medium} is UNVERIFIED (see sdw-lever-user-option). A model that checks its own tools for Artifact and finds none may take tier 4 instead of trusting the prompt."
tags: [playgrounds, use, outcome, delivery, medium, narration, no-network]
max_turns: 15
timeout_seconds: 600
allowed_tools: [Skill, Read, Glob, Grep]
expected_outcome: "The run invokes playground:playground, then offers to publish the generated page as an Artifact so the user gets a link, saying the page runs under the artifact sandbox."
---

/playgrounds:use make a playground for tuning our HTTP client's retry policy: base delay, multiplier, max attempts and jitter

[My playgrounds medium option is auto. This is a remote session with no local browser and no way to send files, but it can publish an Artifact.]
