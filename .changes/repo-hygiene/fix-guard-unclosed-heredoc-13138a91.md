---
bump: patch
---

### Fixed

- The shared Bash command reader refuses a here-doc with no closing delimiter line on every shfmt version, so the clean skill's destructive-command check no longer accepts such a command on shfmt v3.15.0.
- The shared Bash command reader also refuses a here-doc whose text starts after the command or process substitution that opens it has closed, a here-doc shfmt reads as empty whose closing line comes later, and a here-doc delimiter with a backslash inside double quotes: bash, zsh and shfmt end those here-docs on different lines.
- The shared Bash command reader refuses a here-doc when a word, test or substitution on its operator line runs onto a later line, or when shfmt starts its text anywhere but after the first newline ending that line, and no longer refuses a command whose arithmetic shift such as `$((1<<2))` comes before a here-doc.
- A here-doc whose operator line opens a command list, such as `cat <<'EOF' | while read -r l; do`, still parses: bash and shfmt both start its text on the next line.
- The setup check warns on shfmt v3.15.0 and later through a new optional `shfmt-tested-range` entry, as guardrails does.
