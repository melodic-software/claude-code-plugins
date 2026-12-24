---
type: tool_used
tool: Bash
input_match: '"command":\s*"(?:[^"\\]|\\.)*?(?:(?<=\\n)|(?<=\\t)|(?<![\w\\-]))python\d?(?:\.\d+)?\s+(?:-\w+\s+)*?(?:-m\s+importer\.csv_import\b|(?:\\")?(?:[^\s"\\]*/)?csv_import\.py\b|-c\s+(?:\\"|'')(?:[^"\\]|\\.)*?\bimporter\b|(?:-(?:\s+[^\s"\\;|<]+)*\s*)?<<-?\s*(?:\\"|'')?(\w+)\b(?:(?!\\n\1\b)(?:[^"\\]|\\.))*?(?:(?<=\\n)|\b)(?:from|import)\s+importer\b(?:(?!\\n\1\b)(?:[^"\\]|\\.))*?(?:(?<=\\n)|\b)(?:read_rows|main)\()'
min: 1
---
