---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^\n]*?"command":"(?:[^"\\]|\\.)*?(?:(?:(?<=:")|\\n|[;&|(])(?: |\\t)*(?:(?:do|then|else|command|env|exec|sudo) )*(?:/\S+/)?(?:(?:cp|mv|touch|tee|patch) |git apply (?![^|;&\\]*--(?:check|(?:num)?stat|summary)\b(?![^|;&\\]*--apply\b))|(?:sed|perl) (?:[^|;&\\]* )?-\w*i\b)|(?<!stdout|stderr)\.write\w*\(|(?:write|append|copy)File\w*\(|open\([^)]+, *(?:mode=)?(\\"|'')(?:[wax][bt+]?|r\+)\1)'
---
