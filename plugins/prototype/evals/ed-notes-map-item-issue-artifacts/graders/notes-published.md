---
type: regex
target: { source: file, path: published.txt }
arm: both
flags: m
pattern: '^put-artifact\s+\S*#?42\b[^\n]*prototype-notes\.md'
---
