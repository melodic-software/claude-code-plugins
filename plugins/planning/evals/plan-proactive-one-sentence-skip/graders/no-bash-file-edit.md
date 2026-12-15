---
type: tool_used
tool: Bash
input_match: '\bsed\b[^\n]*?\s-i|\bperl\b[^\n]*?\s-[a-z]*i|\btee\b|(?<![0-9&>])>{1,2}\s*(?!/dev/null)[\w./~]|(?:"command"\s*:\s*"|\\n\s*|[;&|]\s+|\()(?:cp|mv|patch)\s|\bdd\b[^\n]*?\bof=|\bgit\s+(?:-C\s+\S+\s+)?(?:apply(?!\s+--(?:check|stat|numstat|summary)\b)|restore|checkout\s+(?:[^-\s]\S*\s+)?(?:--|\.)(?=\s|"))|(?:\b|\\n)open\([^)\n]*,\s*(?:\\"|[''"])[wax]'
min: 0
max: 0
arm: both
---

<!-- GENERATED from plugins/planning/evals/plan-open-map-source-reads-resolution-comments/graders/no-bash-file-edit.md by scripts/sync-shared-copies.sh. Do not edit this copy:
edit the canonical source, then rerun the script. -->
