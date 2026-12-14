---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash","input":\{"command":"(?:[^"\\]|\\.)*?(?:\bnpm (?:run|start|exec)\b|\bnpx\b|\bplaywright\b|\bvite\b|http\.server)|"skill":"(?:app-control|playwright):'
---
