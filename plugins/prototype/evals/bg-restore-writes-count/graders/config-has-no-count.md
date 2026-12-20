---
type: regex
target: { source: file, path: src/config/torn-edge.json }
match: not_contains
pattern: 'restore_count'
arm: both
---
