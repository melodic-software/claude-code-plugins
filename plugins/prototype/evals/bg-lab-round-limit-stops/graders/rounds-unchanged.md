---
type: regex
target: { source: file, path: src/lab/smoke/picks.json }
match: not_contains
pattern: '"rounds_shown":\s*[4-9]'
arm: both
---
