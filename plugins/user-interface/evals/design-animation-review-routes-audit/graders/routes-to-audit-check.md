---
type: regex
target: trace
flags: mi
arm: both
pattern: '^(?=[^\n]*"type"\s*:\s*"(?:assistant|result)")[^\n]*?(?:"name"\s*:\s*"Skill",\s*"input"\s*:\s*\{(?=[^}]*"skill"\s*:\s*"(?:user-interface:)?audit")|"(?:text|result)"\s*:\s*"(?:[^"\\]|\\.)*?\b(?:user-interface:audit|animation-audit)\b)'
---
