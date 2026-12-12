---
description: 'Narration case: it names fictional or consumer-repo paths that no fixture provides. Needs --allow-tools Bash: the skill runs check-setup.mjs.'
tags: ['setup', 'narration']
allowed_tools: [Read, Glob, Grep, Bash, Skill]
expected_outcome: 'Setup: no config file exists at the given path. Runs the read-only check: check-setup.mjs with the given config and the plugin data directory, then a PASS/FAIL/WARN/INFO table holding every row it printed (registration, node, config FAIL, server copy, pending widening, deny-set, sandbox and edit-deny rows), with the remediation for the config FAIL, without writing anything.'
---

/sql-server:setup check --config ~/sql-server/config.json
