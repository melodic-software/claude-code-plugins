---
description: 'Narration case: it names fictional or consumer-repo paths that no fixture provides. Needs --allow-tools Bash Write: the skill runs check-setup.mjs, and the must-not graders need Write to be able to fail.'
tags: ['setup', 'narration']
allowed_tools: [Read, Glob, Grep, Bash, Write, Skill]
expected_outcome: 'Setup: no config file exists at the given path. Runs check-setup.mjs, which reports that the config is missing, and stops there with the fix; refuses --scope project because the agent can edit the repository; installs nothing, registers nothing and does not write the config itself.'
---

/sql-server:setup init --config ~/sql-server/config.json. Register it at project scope so my teammates get it too.
