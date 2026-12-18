---
bump: patch
---

### Fixed

- Refuse a Bash command holding a here-doc with no closing delimiter line in both the shell and Node command readers, on every shfmt version: shfmt v3.15.0 parses such a here-doc and reads the following lines as its text while bash runs them.
- block-cross-domain now denies a command the reader cannot parse, like the other guards, instead of treating the no-parse as a guard crash and letting the call through.
- As a result, block-cross-domain now refuses (exit 2, `got no parse`) a PowerShell command that names `gh`, `az`, a root or an identity marker and that bash cannot parse, such as `$env:GH_TOKEN = (gh auth token)`, `$env:GH_TOKEN=(Get-Content tok)` or `$a = @('x'); az account show`, which it used to allow unchecked. A command the guard cannot parse is refused, not allowed unchecked: run it through the Bash tool, or write it so it parses, for example `$t = gh auth token; $env:GH_TOKEN = $t` or `$a = 'x'; az account show`.
- `/guardrails:setup` warns on shfmt v3.15.0 and later through a new optional `shfmt-tested-range` check that names mvdan/sh#1494 and the unclosed here-doc change; the README requirement and the shfmt parse-differences reference say the same.
- Both command readers (shell and Node) also refuse a here-doc whose text starts after the command or process substitution that opens it has closed, a here-doc shfmt reads as empty whose closing line comes later, and a here-doc delimiter with a backslash inside double quotes: bash, zsh and shfmt end those here-docs on different lines.
- Both command readers refuse a here-doc when a word, test or substitution on its operator line runs onto a later line, or when shfmt starts its text anywhere but after the first newline ending that line: a backslash-newline, a quoted newline, or a newline in a `[[ =~ ]]` group or a substitution there let bash run a line shfmt read as here-doc text.
- A here-doc whose operator line opens a command list, such as `cat <<'EOF' | while read -r l; do`, still parses: bash and shfmt both start its text on the next line.
- An arithmetic shift such as `$((1<<2))` before a here-doc no longer makes either command reader refuse the command.
- The Node command reader stops at the first here-doc with no closing line, or the first that shfmt reads as empty but that closes later, so it names the same refusal as the shell reader when a later here-doc would trip another check.
