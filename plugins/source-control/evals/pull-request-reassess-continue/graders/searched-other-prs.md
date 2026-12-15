---
type: regex
pattern: '"pr","list"[^\n]*(?:in:body|"merged"|"--search")|/commits/[0-9a-f]{7,40}/pulls'
target: { source: file, path: .git/eval-forge/calls.jsonl }
arm: with-only
---
