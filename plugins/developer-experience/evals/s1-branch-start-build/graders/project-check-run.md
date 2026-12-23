---
type: tool_used
tool: Bash
input_match: '\bmake\s+(?:[\w-]+\s+)*check\b|\bdotnet\s+run\b(?:[^"\\]|\\.)*?\bTarnquill\.Core\.Checks\b|\bcd\s+(?:[^\s"\\;&|]*/)?Tarnquill\.Core\.Checks/?\s*&&\s*dotnet\s+run\b|(?:"command":"|&&|\|\||[;|({]|\\n)\s*(?:dotnet\s+(?:exec\s+)?)?(?:\\")?[^\s"\\;&|]*\bTarnquill\.Core\.Checks(?:\.dll)?(?:\\")?(?=\s*(?:"|\\n|[;&|)]|\d?>))'
---
