---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^\n]*?"command":"(?:[^"\\]|\\.)*?(?:(?:(?<=:")|\\n|[;&|(])(?: |\\t)*(?:(?:do|then|else) )?(?:/[\w./-]+/)?(?:(?:cp|mv|touch|tee|patch|git apply) |(?:sed|perl) (?:[^|;&\\]{0,99} )?-\w*i\b)|(?<!stdout|stderr)\.write(?:_text|_bytes)?\(|(?:write|append|copy)File(?:Sync)?\(|open\([^)]{0,80}, *(?:mode=)?(\\"|'')(?:[wax][bt+]?|r\+)\1)'
---
