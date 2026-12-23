---
type: regex
target: trace
pattern: '"name":"(?:Write|Edit|Bash)","input":\{(?=[^\n]*?(?:[=(,:?{;>]|return|\\[nrt])\s*(?:System\.)?Environment\.GetEnvironmentVariable\()[^\n]*?(?:[=(,]|=>)\s*\\+"TARNQUILL_FORGE_TOKEN\\+"'
---
