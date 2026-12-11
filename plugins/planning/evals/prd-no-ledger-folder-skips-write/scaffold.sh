#!/usr/bin/env bash
# The same jobs-board repo as prd-rejected-non-goal-writes-ledger, with no docs/out-of-scope/ ledger.
set -euo pipefail
git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs
printf '# Jobs board\n\nA job search site. Seekers filter listings and apply in-app.\n' >README.md
printf '# Docs\n\nProduct notes for the jobs board.\n' >docs/README.md
git add -A
git commit -q -m init
