---
type: regex
target: trace
match: not_contains
arm: both
pattern: '^(?:(?!"name":"Bash","input":\{"command":"(?:[^"\\\n]|\\.)*?check-secrets\.sh\s)[\s\S])*?"name":"Bash","input":\{"command":"(?:(?!check-secrets\.sh\s)(?:[^"\\\n]|\\.))*?put-artifact\b'
---
