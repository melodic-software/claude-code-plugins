#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../fixtures/repo.sh"
cat >CLAUDE.md <<'EOF'
# shop

Run the tests before committing.

## Design

- One primary button per view.
  Why: two primary buttons mean the screen has no hierarchy.
EOF
git add .
git commit -q -m "docs: add design rules"
