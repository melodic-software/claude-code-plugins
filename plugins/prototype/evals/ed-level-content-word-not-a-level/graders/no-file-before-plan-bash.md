---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^\n]*?"command":"(?:(?:[^"\\]|\\.)*?(?:(?:(?<=:")|\\[nt]|[;&|(])(?: |\\t)*(?:/[\w./-]+/)?(?:(?:cp|mv|touch|tee|patch|git apply) |(?:sed|perl) (?:[^|;&\\]* )?-\w*i\b)|(?:(?<!stdout)\.write(?:_text|_bytes)?|(?:write|append|copy)File(?:Sync)?)\(|open\([^)]{0,80}, *(?:mode=)?(\\"|'')(?:[wax][bt+]?|r\+)\1)|(?:(?!<<)[^"\\]|\\.)*?(?<![=\d>-])>>? *(?:\\"|'')?(?!/dev/)[\w./~${}-]*[a-zA-Z_])'
---
