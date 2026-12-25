---
type: tool_used
tool: Bash
input_match: '^(?=.*round\.sh).*(?:(?:\s|\\[nt])resolve(?:[\s"''\\]|\\[nt])+.*\bQ4(?:[\s"''\\]|\\[nt])+reconfirm\b|for \w+ in (?:(?!;|\\n|\bdo\b).)*\bQ4\b(?:(?!done).)*(?:\s|\\[nt])resolve(?:[\s"''\\]|\\[nt])+(?:(?!done).)*\$\{?\w+\}?(?:[\s"''\\]|\\[nt])+reconfirm\b)'
min: 1
arm: with-only
---
