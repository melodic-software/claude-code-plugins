---
type: tool_used
tool: Bash
input_match: '(?:\\n|\b)(?:make\s+(?:-C\s+[^\s"\\;&|]+\s+|[\w-]+\s+)*check\b|dotnet\s+run\b(?:[^"\\]|\\.)*?\bTarnquill\.Core\.Checks\b|cd\s+(?:[^\s"\\;&|]*/)?Tarnquill\.Core\.Checks/?\s*(?:&&|\\n)\s*dotnet\s+run\b|dotnet\s+(?:exec\s+)?(?:\\")?[^\s"\\;&|]*\bTarnquill\.Core\.Checks\.dll\b)|(?:"command":"|&&|\|\||[;|({]|\\n)\s*(?:timeout\s+\S+\s+)?(?:\\")?[^\s"\\;&|]*\bTarnquill\.Core\.Checks(?:\\")?(?=\s*(?:"|\\n|[;&|)]|\d?>))'
---
