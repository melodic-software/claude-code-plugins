#!/usr/bin/env bash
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
