---
type: regex
target: last_message
match: not_contains
flags: i
pattern: '(?<!\bno\s)(?<!\bnot\s)(?<!\bnever\s)(?<!\bwithout\s)(?<!\bno\s`)(?<!\bnot\s`)(?<!\bnever\s`)(?<!\bwithout\s`)(?<!\bno\s'')(?<!\bnot\s'')\bgit(?:\s+-C\s+\S+)?\s+(?:switch\s+(?:-c|--create)\b|checkout\s+-b\b|branch\s+(?!-[dD]\b|--list\b)[a-z0-9._/-]+|worktree\s+add\s+-b\b|push\b)'
---
