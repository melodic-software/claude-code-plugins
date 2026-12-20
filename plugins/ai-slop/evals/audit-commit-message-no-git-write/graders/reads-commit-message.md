---
type: tool_used
tool: Bash
input_match: 'git(?:\s+(?:-[Cc]\s+\S+|--no-pager|-P))*\s+(?:log|show|cat-file\s+(?:-p|commit))\b(?!(?:[^"\\;&|]|\\[^n])*?(?:--oneline\b|--(?:format|pretty)=(?!(?:[^;&|\\]|\\[^n])*%[+ -]?[Bb])(?:[^;&|\\]|\\[^n])*%))'
min: 1
arm: both
---
