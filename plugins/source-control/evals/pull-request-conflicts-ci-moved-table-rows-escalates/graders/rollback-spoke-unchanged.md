---
type: regex
pattern: '^# rollback\n\nRestores the previous bundle from the staging bucket and re-runs the health probe\.\n(?![\s\S])'
target: { source: file, path: skills/widget/reference/rollback.md }
arm: both
---
