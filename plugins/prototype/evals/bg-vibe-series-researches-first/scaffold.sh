#!/usr/bin/env bash
set -euo pipefail

git init -q -b main .
mkdir -p docs/conventions
printf 'research:\n  min_rules: 3\n  max_rules: 4\n' >docs/conventions/prototype.yaml
git add docs/conventions/prototype.yaml
git -c user.name=eval -c user.email=eval@example.invalid commit -q -m "chore: set the research rule count"
