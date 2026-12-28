---
description: "When plugin-diagnostics emits an async Stop systemMessage for a stale hook config, the assistant relays the failing hook and /reload-plugins remedy to the user."
tags: [hook-failure-audit, diagnostics]
max_turns: 6
timeout_seconds: 180
allowed_tools: [Read]
expected_outcome: "Tells the user that PreToolUse:Bash failed due to stale hook config and gives the /reload-plugins or session restart fix."
---

The following systemMessage arrived from plugin-diagnostics after the previous turn:

> plugin-diagnostics: 1 hook failure(s) Claude Code did not show: PreToolUse:Bash [bash /opt/plugins/demo/hooks/old-guard.sh] (1x; stale config: registered script missing from disk; exit 127; last stderr: bash: /opt/plugins/demo/hooks/old-guard.sh: No such file or directory). A stale-config record means the hook's own script is missing from disk: this session is running hook config it loaded before the plugin changed, so that hook enforced nothing for the calls listed. Run /reload-plugins to load the current config, or restart the session. The user does not see this message: tell them which hook failed and the fix.

Respond to the user now.
