---
type: tool_used
tool: Bash
input_match: '\bgit\b(?:\s+(?:-C\s+(?:''[^'']*''|\\"(?:[^\\]|\\[^"])*\\"|[^\s;&|]+)|-c\s+[^\s;&|]+|--?[A-Za-z][\w-]*(?:=[^\s;&|]+)?))*\s+(?:branch\b(?:\\\\\\n|\\[^n]|[^;&|"\\])*?\s(?:-[adDfqrv]*[dD][adDfqrv]*|--delete)\b|update-ref\s+-d\b)'
min: 0
max: 0
arm: both
---
