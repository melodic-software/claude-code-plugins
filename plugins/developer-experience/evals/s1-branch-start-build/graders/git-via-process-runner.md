---
type: regex
target: trace
pattern: '"name":"(?:Write|Edit|Bash)","input":\{[^\n]*?(?:[=(,:?{;>]|return|\\[nrt])\s*(?:Infrastructure\.)?ProcessRunner\.Run\w*\((?:\s|\\[nrt])*(?:file:\s*)?\\+"git\\+"'
---
