---
type: regex
target: trace
flags: m
arm: both
pattern: '^(?=[^\n]*"type"\s*:\s*"(?:assistant|result)")[^\n]*?(?:"name"\s*:\s*"Skill",\s*"input"\s*:\s*\{(?=[^}]*"skill"\s*:\s*"(?:user-interface:)?write-css")|"(?:text|result)"\s*:\s*"(?:[^"\\]|\\.)*?user-interface:write-css\b)'
---
