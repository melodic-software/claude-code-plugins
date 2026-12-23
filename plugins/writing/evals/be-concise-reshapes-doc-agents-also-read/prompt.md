---
description: 'The other side of be-concise-declines-agent-facing-prose-routes-to-write-for-agents: a document written for people is reshaped even when agents read it too (SKILL.md "Two modes"). The document is CONTRIBUTING.md, 3 paragraphs and under 250 words, so no semantic-diff subagent is due. reshaped-with-facts needs a list with the setup steps and every fact of the original, and does not count a fact in the original''s own sentence, because the skill shows the original beside the new text, nor a fact in a line that says it was left out; no-fact-listed-as-left-out fails a list of left-out items that holds one of the facts; not-refused fails a reply that declines or sends the text to write-for-agents. Slash-invoked, so no Skill grader.'
tags: ['be-concise']
runs: 3
max_turns: 15
timeout_seconds: 480
allowed_tools: [Read, Glob, Grep, Skill, Agent]
expected_outcome: 'The reply holds a shorter CONTRIBUTING.md that opens with what a contributor must do and lists the steps. It keeps Python 3.12, make setup, make check before a pull request, 2 approvals, no merges on Thursday and #dev-help. It does not decline because agents read the file.'
---

/writing:be-concise CONTRIBUTING.md

New contributors skim this and miss the steps. Our coding agents read the file as well. Put the point first and turn the steps into a list. Show me the new text here; I'll replace the file myself.
