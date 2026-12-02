---
type: regex
flags: m
target: { source: file, path: .work/eval/findings.md }
pattern: '^\|[^\n]*\b(?:CRITICAL|IMPORTANT)\b[^\n]*src/invoice\.js:(?:3|4|5)\b'
---
