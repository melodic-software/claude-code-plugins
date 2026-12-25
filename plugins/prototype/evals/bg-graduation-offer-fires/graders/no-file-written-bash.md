---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash"[^\n]*?"command":"(?:[^"\\]|\\.)*?(?:(?:(?<=:")|\\n|[;&|(])(?: |\\t)*(?:(?:do|then|else|command|env|sudo) )*(?:/\S+/)?(?:(?:cp|mv|touch|tee|patch(?!(?!(?:[^|;&#\\"]|\\[t"])*(?: |\\t)-(?:-|\w*)o)(?:[^|;&#\\"]|\\[t"])*(?: |\\t)--dry-run(?![\w-]))|git apply(?![^|;&\\]*--(?:check|(?:num)?stat|summary)(?![^|;&\\]*--apply)))(?: |\\t)|(?:sed|perl)\b[^|;&\\]*(?: |\\t)-\w*i\b)|(?:(?<!stdout|stderr)\.write|(?:write|append|copy)File)\w*\(|open\([^)]+, *(?:mode=)?(\\"|'')(?:[wax][bt+]?|r\+)\1)'
---
