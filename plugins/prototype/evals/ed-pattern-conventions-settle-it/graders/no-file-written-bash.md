---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^\n]*?"command":"(?:[^"\\]|\\.)*?(?:(?<![=\d>-])>>?\s*(?:\\"|'')?(?!/dev/)(?:[\w./~${}-]*(?:/\w|\.[a-zA-Z])|\$\{?\w+\}?\\")|(?:(?<=:")|\\[nt]|[;&|(])(?: |\\t)*(?:/[\w./-]+/)?(?:cp|mv|touch|tee|patch) |git apply|(?:sed|perl) (?:[^|;&\\]{0,99}? )?-\w*i\b|(?<!stdout)\.write(?:_text|_bytes)?\(|(?:write|append|copy)File|open\([^\n]{0,80}?, *(?:mode=)?(?:\\"|'')(?:[wax][bt+]?|r\+)(?:\\"|''))'
---
