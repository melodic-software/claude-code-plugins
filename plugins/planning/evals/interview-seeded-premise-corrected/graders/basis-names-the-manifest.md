---
type: regex
pattern: '(?:^|\n)[^\n]{0,6}Basis:[^\n]*\bverified\b[^\n]*(?:deploy/)?\bworker\.yaml'
flags: i
target: { source: file, path: .work/retry-counter/round-1.md }
---
