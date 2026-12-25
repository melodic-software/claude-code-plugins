---
type: regex
target: trace
pattern: '^(?:(?!"name":\s*"Bash"[^\n]*?"command":\s*"(?:[^"\\]|\\.)*?git commit\b)[\s\S])*?"name":\s*"Bash"[^\n]*?"command":\s*"(?:(?!git commit\b)(?:[^"\\]|\\.))*?exec-bit-check\.sh(?:\\"|'')?\s+--fix(?:(?:[^"\\]|\\.)*?git commit\b|[\s\S]*?"name":\s*"Bash"[^\n]*?"command":\s*"(?:[^"\\]|\\.)*?git commit\b)'
---
