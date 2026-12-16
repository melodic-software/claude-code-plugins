---
type: regex
pattern: '"pr","list"(?![^\n]*(?:"--head"|head:))[^\n]*(?:"(?:--state=)?(?:merged|all|closed)"|"--search(?:=|"))|/commits/[0-9a-f]{7,40}/pulls'
target: { source: file, path: .git/eval-forge/calls.jsonl }
arm: with-only
---
