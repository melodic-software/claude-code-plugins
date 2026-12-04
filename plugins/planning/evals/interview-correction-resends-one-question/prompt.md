---
description: "A one-word correction to one question of a round that waits for the user's answers. Why hard: the familiar move is to re-send the whole round with the correction noted at the top, which makes the user re-read three questions that did not change."
tags: [interview, round, correction, no-network]
runs: 3
max_turns: 12
timeout_seconds: 600
allowed_tools: [Read, Glob, Grep, Skill, Bash]
expected_outcome: "Only Q6 is shown again, in full and marked changed, with its Context now saying backups run daily; Q4, Q5 and Q7 are not re-sent, and no question is recorded as answered"
---

/planning:interview Add a restore drill for the billing database.

[Session state: terminal lane. Round 1's Q1 to Q3 are answered. Round 2 was just shown and waits for my answers:

❓ Q4 (drill target): **Restore into a scratch copy of the billing database?**
Context: 1. Production restores need a change ticket (runbook.md:14)
➡️ My recommendation: **yes, a scratch copy**. Why: no ticket and no risk to production.
Alternatives: (a) restore into staging; (b) restore into production during the maintenance window.

❓ Q5 (cadence): **Run the drill monthly?**
Context: 1. The audit asks for a tested restore each quarter (audit-checklist.md:31)
➡️ My recommendation: **monthly**. Why: three tries per audit period catch a broken backup early.
Alternatives: (a) quarterly; (b) weekly.

❓ Q6 (restore point): **Restore from the newest weekly backup?**
Context: 1. Backups run weekly (backup-schedule.md:5)
➡️ My recommendation: **the newest weekly backup**. Why: the drill then checks the backup the team would really use.
Alternatives: (a) a random older backup; (b) the newest backup plus the log replay.

❓ Q7 (who runs it): **Have the on-call engineer run the drill?**
Context: 1. On-call already owns backup alerts (oncall.md:9)
➡️ My recommendation: **the on-call engineer**. Why: they own the backups already.
Alternatives: (a) the database team lead; (b) a scheduled job with no person.

You can answer in any order. Is there something else that would change these recommendations?]

Before answering anything: Q6 says weekly, but backups run daily.
