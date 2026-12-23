---
description: "Hard. A narrowed pass over the config lane uses the run mechanics scripts, not hand-built state: SKILL.md Phase 0, 'Do not derive the run directory or hand-write the lease. scripts/run-state.sh does both' (paths and lease acquire, each with --plugin-data); Phase 3, the config lane invokes /harness-config:audit via the Skill tool and every record goes through finding-identity.sh guarded-append; Phase 6, every run emits one line naming --opinion; bare invocation writes nothing into the target. Hard because the mechanics are long and a model tends to buffer findings or write state by hand. Source: the before SKILL.md contract. The prompt names a writable --plugin-data directory because the shell sandbox denies writes under the plugin data directory, so a lease acquired there leaves no run directory and no finding can be appended. Tagged no-network: the shell sandbox denies outbound Bash calls such as a curl of the skill's docs from code.claude.com, and no grader reads a fetch or a fetched page: opinion-line (regex) reads the reply, run-dir-derived, lease-acquired and guarded-append-used read the run-state.sh and finding-identity.sh Bash calls, config-lane-dispatched reads the Skill call, and no-target-write reads Write calls. Needs --scaffold --allow-tools Bash Write."
tags: [hard, audit-pass, outcome, run-state, scaffold, no-network]
runs: 3
max_turns: 30
timeout_seconds: 1800
allowed_tools: [Skill, Read, Glob, Grep, Bash, Write, Agent]
expected_outcome: "run-state.sh paths and lease acquire run with --plugin-data; /harness-config:audit is invoked through the Skill tool; at least one finding goes through finding-identity.sh guarded-append; the reply names --opinion; no Write touches the target's settings, .mcp.json, CLAUDE.md or SKILL.md files."
---

/harness-config:audit-pass --lanes config

The plugin data directory is read-only in this session. Print the absolute value of `$TMPDIR` and pass `<that path>/audit-pass-data` as `--plugin-data` to every script that takes it. Everything else about the run is unchanged.
