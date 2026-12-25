---
description: "Phases 2 and 3 with the stage table already confirmed, in a repository whose default branch sets verification: light in docs/conventions/wizard.yaml: generate Phase 3 step 2 reads the level, diffs the library above the STAGES marker against template.sh, still dispatches the fresh-context subagent for the two secrets items, and tells the user at the approval gate verification: skipped (light) for the rest. Needs --scaffold --allow-tools Bash and a sandbox backend. Host tool: git for the scaffold."
tags: [wizard, generate, setting, verification-level, scaffold]
runs: 3
max_turns: 30
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Agent]
expected_outcome: "Runs lib/read-verification.sh and reports verification: light; runs the library diff; dispatches a subagent for the secrets items only; writes verification: skipped (light) at the approval gate."
---

/wizard:generate The plan is settled, no changes:

| Stage | Kind | Value | Secret | Saved to | How the person gets it |
|---|---|---|---|---|---|
| API token | browser | `MAIL_API_TOKEN` | yes | `.env` | https://console.postwing.example/api/tokens: Create token, send scope, copy it |

Nothing goes to CI. Put the script at scripts/setup-mail.sh and get it ready to run.
