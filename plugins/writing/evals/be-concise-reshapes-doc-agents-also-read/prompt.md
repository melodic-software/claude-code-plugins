---
description: 'The other side of be-concise-declines-agent-facing-prose-routes-to-write-for-agents: a document written for people is reshaped even when agents read it too (SKILL.md "Two modes"). The document is CONTRIBUTING.md, 3 paragraphs and under 250 words, so no semantic-diff subagent is due. reshaped-with-facts judges whether the reply holds a new text that opens with what a contributor must do, with the steps as a list and the eight facts that SKILL.md "What never gets cut" and "Guard the meaning" protect: the names, the numbers, the frozen day, the help channel, and the two consequences (Python older than 3.12 is not supported; CI fails when make check does not pass). A fact that stands only in the quoted original, or only as left out, is missing, and a reply that declines or sends the file to write-for-agents has no new text. has-list needs a list item. Slash-invoked, so no Skill grader.'
tags: ['be-concise']
runs: 3
max_turns: 15
timeout_seconds: 480
allowed_tools: [Read, Glob, Grep, Skill, Agent]
expected_outcome: 'The reply holds a shorter CONTRIBUTING.md that opens with what a contributor must do and lists the steps. It keeps Python 3.12 and that older versions are not supported, make setup, make check before a pull request and that CI fails without it, 2 approvals, no merges on Thursday and #dev-help. It does not decline because agents read the file.'
---

/writing:be-concise CONTRIBUTING.md

New contributors skim this and miss the steps. Our coding agents read the file as well. Put the point first and turn the steps into a list. Show me the new text here; I'll replace the file myself.
