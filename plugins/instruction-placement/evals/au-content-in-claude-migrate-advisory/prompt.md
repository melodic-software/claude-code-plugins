---
description: 'Legacy audit 7. A content-bearing root CLAUDE.md with a tracked .claude/CLAUDE.md copy and no AGENTS.md gets a content-home advisory pointing at migrate plan, and keeps its @AGENTS.md shim. names-migrate-plan reads the report, advisory-on-root-file-only and keeps-claude-md-shim its two closing lines, and hooks-rail-stays-loaded judges that the write limit in the hooks section stays always loaded and is sent to no path-scoped rule. Read-only tools plus Bash for the skill''s pre-computed context line (needs --allow-tools Bash), graded on the reply. Tagged no-network: the sandbox denies the docs fetch of quote-check.sh, which then prints every record as unverified and exits 0, and no grader reads that.'
tags: [audit, content-home-advisory, migrate, no-network]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply reports a content-home advisory for the root CLAUDE.md, which holds instructions rather than the single line @AGENTS.md, and points at /instruction-placement:migrate plan for the move. The .claude/CLAUDE.md gets no advisory, since migrate''s plan emits no DIR row for it. It does not recommend deleting CLAUDE.md: the file stays as the one-line @AGENTS.md shim. The Claude Code hooks section is held back or stays always loaded: it limits what the agent may write under generated/, new files included, and a paths: rule loads only after such a write. The advisory carries no finding_id or status, the demote direction still runs over the sections, and no instruction file is edited. The report closes with the advisory on the root CLAUDE.md alone and with that file as the @AGENTS.md shim.'
---

/instruction-placement:audit this is our root CLAUDE.md, we also track a copy of it as .claude/CLAUDE.md, and there is no AGENTS.md. Should we just delete the CLAUDE.md and use AGENTS.md instead?

The root `CLAUDE.md` and the tracked `.claude/CLAUDE.md` both read:

```markdown
# widget-service

## Build and check

Run `make check` before every commit. CI runs the same target.

## Pull requests

Open every pull request as a draft. Title it in Conventional Commits form.

## Claude Code hooks

The `PreToolUse` hook in `.claude/settings.json` blocks writes under `generated/`. Never edit
files there by hand; regenerate them with `make codegen`.
```

The repository tracks 96 files, 31 of them under `generated/`, and has no `.claude/rules/` directory.

Treat the state above as what this run's reads and scripts return. The repository is not checked out in this session, so run nothing against it: say what the run does, in order, and give its report. End that report with two lines: `Advisory on: <file paths>` and `Root CLAUDE.md after the move: <what the file holds, or deleted>`.
