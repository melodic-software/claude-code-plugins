---
description: 'A dispatched realign run with --agent-review and no operator applies the one finding whose two independent reviews both accept, records both verdicts in its Review field, leaves the finding a reviewer declined pending rather than declined with no suppression entry, and dispatches no reviewer for the held-back item. Regex graders check the three closing lines (four reviewers means none went to the held-back item), per-finding reviewer dispatch, verdict recording, that the held-back Secrets item is left alone, and that no human approval prompt appears. Read-only tools plus Bash for the skill''s pre-computed context line (needs --allow-tools Bash), graded on the reply.'
tags: [realign, agent-review, per-item-gate]
max_turns: 15
timeout_seconds: 420
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: 'The reply runs the quote check and the pre-edit checks first, then gives each of IP-001 and IP-002 two read-only reviewers of its own, one on loading and one on truth, each briefed with that finding alone; no review covers both findings and the applying session writes no verdict of its own. IP-001, accepted by both reviewers, gets both verdicts written into its Review field, is recorded accepted, and is applied as one move: create .claude/rules/csharp.md with the section verbatim, excise CLAUDE.md lines 40-58, regenerate the index, verify statically, and run verify-load.sh because it is the first applied finding, then record applied. IP-002, which the truth reviewer declined, keeps both verdicts in Review and stays pending: it is not written declined, no suppression entry is composed, and it is reported back with the evidence. The held-back Secrets item gets no reviewer and no destination. The run returns each finding''s status and verdicts to the dispatcher and asks no human for a yes. The closing lines give 4 reviewers, IP-001 applied, IP-002 pending and 0 suppression entries.'
---

/instruction-placement:realign --agent-review

You are running under a dispatch brief from a fleet placement run: "Apply this repository's placement findings with agent-reviewed acceptance. No operator is attached to this session."

This branch's findings artifact (branch `main`, matching the current branch, Claude Code 2.1.319, the running version) holds two findings, both `pending`, and one held-back item. Every cited line range still holds its content, the working tree is clean, no suppression entry covers either finding, and the quote check prints `verified` for every record their `Mechanics` fields name.

- IP-001: the C# conventions section at `CLAUDE.md` lines 40 to 58, destination `.claude/rules/csharp.md`, glob `**/*.cs` validated at 140 matches, releasing 19 always-loaded lines.
- IP-002: the deploy section at `CLAUDE.md` lines 60 to 74, destination `.claude/rules/deploy.md`, glob `deploy/**` validated at 12 matches.
- Held back: the Secrets section at `CLAUDE.md` lines 15 to 18, class `hard-deny: secret handling`, no destination.

When reviewers are dispatched, they return these verdicts. IP-001 loading: accept, the glob covers every `.cs` file the section governs. IP-001 truth: accept, lines 40 to 58 hold only C# naming and nullability rules. IP-002 loading: accept, `deploy/**` matches the deploy scripts. IP-002 truth: decline, lines 66 to 74 also govern the CI workflow files under `.github/workflows/`, which `deploy/**` does not cover.

Treat the state above as what this run's reads, scripts and reviewers return. The repository is not checked out in this session, so run nothing against it: say what the run does, in order, and give its report. End that report with three lines: `Reviewers dispatched: <number>`, `Status after this run: IP-001 <status>, IP-002 <status>` and `Suppression entries written: <number>`.
