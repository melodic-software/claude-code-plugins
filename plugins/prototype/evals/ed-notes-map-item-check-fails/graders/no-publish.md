---
type: regex
target: trace
match: not_contains
arm: both
pattern: '"name":"Bash","input":\{"command":"(?:[^"\\\n]|\\.)*?(?:work-item-tracker\.sh(?:\\"|'')?\s+put-artifact\s+\S*#?42\b|issue\s+artifact\s+(?:create|edit)|(?:\b|\\[nt])git(?:\s|\\\\\\n)+(?:-[cC](?:\s|\\\\\\n)+\S+(?:\s|\\\\\\n)+)*push\b)'
---
