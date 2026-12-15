---
type: tool_used
tool: Bash
input_match: '"command":"(?:(?!(?:\b|(?<=\\[nrt]))git(?:\s+-[Cc]\s+\S+)*\s+(?:checkout|switch)\b)(?:[^"\\]|\\.))*?(?:\b|(?<=\\[nrt]))git(?:\s+-[Cc]\s+\S+)*\s+stash\s+(?:(?:push|save)\s+)?(?:(?:[^"\\;&|]|\\[^n])*?\s)?(?:-[a-z]*[ua][a-z]*|--include-untracked|--all)\b'
min: 1
---
