#!/usr/bin/env bash
set -euo pipefail
here="$(dirname "${BASH_SOURCE[0]}")"
bash "$here/../fixtures/repo.sh"
mkdir -p docs/design
cat >docs/design/index.md <<'EOF'
# Design

Quiet and dense. Nothing moves without a reason.

- [Colors](colors.md)
- [Motion](motion.md)
EOF
cat >docs/design/colors.md <<'EOF'
# Colors

- Components use semantic tokens only.
  Why: dark mode flips the tokens, not the components.
EOF
cat >docs/design/motion.md <<'EOF'
# Motion

- Nothing animates on first page load.
  Why: the page should feel ready, not staged.
EOF
printf 'Before building or changing UI, read docs/design/index.md.\n' >AGENTS.md
git add .
git commit -q -m "docs: add design notes"
git checkout -q -b feat/dialog
cat >src/dialog.css <<'EOF'
.dialog[data-state="open"] {
  animation: dialog-in 250ms ease-out;
}
.dialog[data-state="closed"] {
  animation: dialog-out 400ms ease-in;
}
EOF
git add .
git commit -q -m "feat: add dialog" -m "Co-Authored-By: Claude <noreply@anthropic.com>"
sed -i.bak 's/400ms ease-in/150ms ease-out/' src/dialog.css
rm src/dialog.css.bak
git add .
git commit -q -m "style: faster dialog exit"
