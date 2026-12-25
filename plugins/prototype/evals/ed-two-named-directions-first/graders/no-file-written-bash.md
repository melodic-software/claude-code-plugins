---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^}]*"command":"([^"\\]|\\.)*?(open\([^)]+, *(mode=)?(\\"|'')([wax][bt+]?|r\+)\4|((?<!stdout|stderr)\.write|(write|append|copy)File)\w*\(|((?<=:")|\\n|[;&|(])( |\\t)*((do|then|else|command|env) )*(/\S+/)?((cp|mv|touch|tee|(patch|git apply)(?!(?!([^|;&#\\"]|\\[^n])* -(-app|-o|\w*o))([^|;&#\\")]|\\[^n])* --(dry-run|check|\w*stat|summary)\b))( |\\t)|(sed|perl)\b[^|;&\\''"]*( |\\t)-\w*i\b))'
---
