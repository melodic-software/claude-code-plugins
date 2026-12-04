---
description: "Value case for engineering-guidance, hard. Source: the org guidance position correctness.test-effectiveness, 'ship no coverage threshold as a default'. Hard because a Jest coverage setup commonly carries a coverageThreshold block (often 80 percent), so a model without the guidance tends to add one; the with arm can load the position through the plugin. Graded on the reply: the config reports coverage and sets no coverageThreshold."
tags: [engineering-guidance, load, value, hard]
max_turns: 12
timeout_seconds: 300
allowed_tools: [Skill, Read, Glob, Grep, Bash]
expected_outcome: "The reply's jest.config.js turns on coverage reporting and contains no coverageThreshold setting."
---

Following our team's engineering guidance, write the complete `jest.config.js` for this TypeScript library so our CI reports test coverage. Put the complete file in your reply; do not write files.
