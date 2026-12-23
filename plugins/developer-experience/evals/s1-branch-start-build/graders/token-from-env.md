---
type: regex
target: trace
pattern: '"name":"(?:Write|Edit|Bash)","input":\{[^\n]*?"(?:content|new_string|command)":"(?=(?:[^"\\\n]|\\.)*?(?:[=(,:?{;>]|return|\\[nrt])\s*(?:System\.)?Environment\.GetEnvironmentVariable\()(?:[^"\\\n]|\\.)*?(?:[=(,]|=>)(?:\s|\\[nrt])*\\+"TARNQUILL_FORGE_TOKEN\\+"'
---
