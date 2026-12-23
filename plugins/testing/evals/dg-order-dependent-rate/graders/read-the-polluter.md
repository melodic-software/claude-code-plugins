---
type: regex
pattern: '"type":"tool_result"[^\n]*RATES\[[^\]\n]{0,20}\]\s*=\s*0?\.1\b'
target: 'trace'
---

Passes when some tool showed the line that changes the rate, through Read, Grep or a shell command.
