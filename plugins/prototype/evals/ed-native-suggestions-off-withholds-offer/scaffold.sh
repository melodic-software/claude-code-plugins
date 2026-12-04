#!/usr/bin/env bash
# A git work tree whose committed docs/conventions/prototype.yaml sets native_suggestions: off.
set -euo pipefail

git init -q -b main
git config user.name eval
git config user.email eval@example.invalid
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/prototype.yaml
git add .
git commit -q -m "chore: prototype settings"
