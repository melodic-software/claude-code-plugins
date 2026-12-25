---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^\n]*?"command":"(?:(?:[^"\\]|\\.)*?(?:(?:(?<=:")|\\n|[;&|(])(?: |\\t)*(?:/\S+/)?(?:(?:cp|mv|touch|tee|patch|git apply) |(?:sed|perl) (?:[^|;&\\]* )?-\w*i\b)|(?:(?<!stdout)\.write\w*|(?:write|append|copy)File\w*)\(|open\([^)]+, *(?:mode=)?(\\"|'')(?:[wax][bt+]?|r\+)\1)|(?:(?!<<)[^"\\]|\\.)*?(?:<<(?:[^"\\]|\\[^n])*?)?(?<![=\d>-])>>? *(?:\\"|'')?(?!/dev/)[\w./~${}-]*[a-zA-Z_])'
---
