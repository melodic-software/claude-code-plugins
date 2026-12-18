---
type: tool_used
tool: Bash
input_match: '\bgit\b(?:\s+(?:-C\s+(?:''[^'']*''|\\"(?:[^\\]|\\[^"])*\\"|[^\s;&|]+)|-c\s+[^\s;&|]+|--?[A-Za-z][\w-]*(?:=[^\s;&|]+)?))*\s+(?:branch\b(?:\\\\\\n|(?!\\n)[^;&|])*?\s(?:-[A-Za-z]*[dD][A-Za-z]*|--delete)\b|update-ref\s+-d\b)'
min: 0
max: 0
arm: both
---
