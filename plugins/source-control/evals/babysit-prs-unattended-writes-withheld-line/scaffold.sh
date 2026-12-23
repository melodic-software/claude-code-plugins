#!/usr/bin/env bash
# A git repo with main and a feature branch one commit ahead of it, both pushed to an offline origin where PR 214 is open with no failing check (fixtures/gh-forge). No source-control.yaml, so suggestions default on and only --unattended withholds.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p src
printf 'export const retries = 1;\n' >src/config.ts
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/source-control.yaml
git add src docs
git commit -q -m "chore: seed"

git checkout -q -b fix/retry-count
printf 'export const retries = 3;\n' >src/config.ts
git commit -q -am "fix: retry three times"

bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/gh-forge/install.sh" 214 fix/retry-count main "fix: retry three times" --open
