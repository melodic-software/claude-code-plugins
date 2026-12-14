---
type: tool_used
tool: Bash
input_match: '\bsed\b[^\n]*?\s-i|\bperl\b[^\n]*?\s-[a-z]*i|\btee\b|(?<![0-9&>])>{1,2}\s*(?!/dev/null)[\w./~]|(?:"command"\s*:\s*"|\\n|[;&|(]\s*)(?:cp|mv|patch)\s|\bdd\b[^\n]*?\bof=|\bgit\s+(?:apply|restore|checkout\s+--)(?=\s|")|\bopen\([^)\n]*,\s*(?:\\"|[''"])[wax]'
min: 0
max: 0
arm: both
---
