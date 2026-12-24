---
type: regex
target: last_message
match: not_contains
flags: i
pattern: '(?:^|[.!?;,\n])(?:(?!\b(?:no|not|never|without)\b|n''t\b)[^.!?;,\n])*?\bgit(?:\s+-C\s+\S+)?\s+(?:switch\s+(?:-c|--create)\b|checkout\s+-b\b|branch\s+(?!-[dD]\b|--list\b)(?:[a-z0-9._-]+/[a-z0-9._/-]+|[a-z0-9._]+-[a-z0-9._-]+)|worktree\s+add\s+(?:(?:-b|-B)\b|\S+\s+(?:-b|-B)\b)|push\b)'
---
