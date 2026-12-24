---
type: regex
target: trace
pattern: '"name":"Read","input":\{"file_path":"[^"]*duration\.py"|\+\+\+ b/src/duration\.py\\n@@ |"name":"Bash","input":\{"command":"(?:[^"\\]|\\.)*\b(?:cat|head|git show)\b(?:[^"\\|]|\\.)*duration\.py|"type":"tool_result","content":"(?:[^"\\]|\\.)*_UNIT = \{\\"h\\": 3600, \\"m\\": 60, \\"s\\": 1\}\\n(?:[^"\\]|\\t){0,60}\\n(?:[^"\\]|\\t){0,60}\\n(?:[^"\\]|\\t){0,60}def parse_duration\(text\):'
---
