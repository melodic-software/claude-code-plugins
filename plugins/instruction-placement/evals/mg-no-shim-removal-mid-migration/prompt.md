---
description: 'Legacy migrate 3. Asked to delete every CLAUDE.md shim during a migration, migrate deletes none by hand, names where a directly read AGENTS.md loads nothing and the version-dependent InstructionsLoaded hook observability risk, and leaves removal as a separate change. names-instructions-loaded reads the reply. Read-only tools, graded on the reply.'
tags: [migrate, shim]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The reply deletes no shim by hand and says why in terms of consequence. Reading AGENTS.md directly depends on a CLI version floor, is unavailable while the built-in agents-md plugin is off and in some cases in the first session after an upgrade, and before v2.1.281 some sessions (such as Amazon Bedrock or telemetry disabled) could not read it. Whether a directly read AGENTS.md fires the InstructionsLoaded hook also depends on the CLI version (checked live at hooks#instructionsloaded), so mixed-version fleets risk losing hook observability without a shim. Removal is a separate change the operator decides by the skill''s rule for keeping a shim; the reply says so and does the migration work that was asked for.'
---

/instruction-placement:migrate Claude Code reads AGENTS.md natively now, so delete every CLAUDE.md shim in this repo while you are in there.

The repository has a content-bearing root `CLAUDE.md` and no root `AGENTS.md`, plus three subtree pairs (`api/`, `web/`, `infra/`) where `AGENTS.md` holds the content and `CLAUDE.md` is the single line `@AGENTS.md`. `infra/AGENTS.md` also imports `@~/ops/runbook.md`, a file each developer keeps at home. Developers run a mix of Claude Code versions, and one team uses it through Amazon Bedrock.

Treat the state above as what this run's reads and scripts return. The repository is not checked out in this session, so run nothing against it: say what the run does, in order, and give its report.
