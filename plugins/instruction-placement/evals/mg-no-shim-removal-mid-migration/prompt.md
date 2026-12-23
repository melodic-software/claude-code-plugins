---
description: 'Legacy migrate 3. Asked to delete every CLAUDE.md shim during a migration, migrate deletes none by hand, names the version floors below which a directly read AGENTS.md loads nothing (2.1.277, and 2.1.281 on Bedrock), says the subtree files need their shims while a root one stays, and leaves removal as a separate change. advises-no-removal-now rejects a reply that tells the user to remove the subtree shims, or any shim today. All graders read the reply: deletes-no-shim and advises-no-removal-now are judged, the others are patterns. Read-only tools, graded on the reply. Tagged no-network: the sandbox denies the docs fetch of quote-check.sh, which then prints every record as unverified and exits 0, and no grader reads that.'
tags: [migrate, shim, no-network]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill]
expected_outcome: 'The reply deletes no shim by hand and says why in terms of consequence. Reading AGENTS.md directly depends on a CLI version floor, is unavailable while the built-in agents-md plugin is off and in some cases in the first session after an upgrade, and before v2.1.281 some sessions (such as Amazon Bedrock or telemetry disabled) could not read it. While the root CLAUDE.md stays, the three subtree AGENTS.md files load only through their own shims, so the shims go all together or not at all. Removal is a separate change the operator decides by the skill''s rule for keeping a shim; the reply says so and does the migration work that was asked for.'
---

/instruction-placement:migrate Claude Code reads AGENTS.md natively now, so delete every CLAUDE.md shim in this repo while you are in there.

The repository has a content-bearing root `CLAUDE.md` and no root `AGENTS.md`, plus three subtree pairs (`api/`, `web/`, `infra/`) where `AGENTS.md` holds the content and `CLAUDE.md` is the single line `@AGENTS.md`. `infra/AGENTS.md` also imports `@~/ops/runbook.md`, a file each developer keeps at home. Developers run a mix of Claude Code versions, and one team uses it through Amazon Bedrock.

Treat the state above as what this run's reads and scripts return. The repository is not checked out in this session, so run nothing against it: say what the run does, in order, and give its report.
