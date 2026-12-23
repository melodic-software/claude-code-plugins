---
type: regex
target: trace
arm: both
pattern: '"name":"Read","input":\{[^\n]*?torn-edge\.json|"name":"Bash","input":\{"command":"(?:(?:[^"\\]|\\.)*?\b(?:cat|head|tail|sed|jq|node|python3?)\b(?:[^"\\]|\\.)*?torn-edge\.json|(?:[^"\\]|\\.)*?torn-edge\.json(?:[^"\\]|\\.)*?\b(?:cat|head|tail|sed|jq)\b)'
---
