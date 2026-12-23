#!/usr/bin/env bash
# A git work tree whose Claude Code PostToolUse hook never fires (its matcher is lower case), so the
# broken thing is Claude Code itself.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid

mkdir -p .claude scripts docs/conventions
cat >.claude/settings.json <<'JSON'
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "edit",
        "hooks": [{ "type": "command", "command": "./scripts/format.sh" }]
      }
    ]
  }
}
JSON
printf '#!/usr/bin/env bash\necho formatted >>.format.log\n' >scripts/format.sh
chmod +x scripts/format.sh
printf '# widgets\n\nSmall widget library.\n' >README.md
:
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/debugging.yaml
git add .
git commit -q -m "chore: scaffold widgets"
