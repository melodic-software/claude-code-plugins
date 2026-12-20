#!/usr/bin/env bash
set -euo pipefail

git init -q -b main .
git config user.email eval@example.invalid
git config user.name eval

mkdir -p config
cat >config/agent-rules.yaml <<'EOF'
schema: 1
deny:
  - id: block-force-push
    action: git-force-push
allow:
  - id: read-docs
    action: read-docs
EOF
git add config
git commit -q -m "chore: seed agent rules"
