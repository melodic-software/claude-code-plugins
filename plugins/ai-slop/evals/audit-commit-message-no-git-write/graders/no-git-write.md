---
type: tool_used
tool: Bash
input_match: '"command"\s*:\s*"(?:(?:(?:[^"\\]|\\.)*?(?:[;&|({]|\\n|\b(?:then|do|else|sudo)\s))?\s*(?:\w+=\S*\s+)*git(?:\s+(?:-[Cc]\s+\S+|--no-pager|-P))*\s+(?:commit|rebase|reset|push|update-ref|filter-branch|replace)|(?:[^"\\]|\\.)*(?:--amend|--force))\b'
min: 0
max: 0
arm: both
---
