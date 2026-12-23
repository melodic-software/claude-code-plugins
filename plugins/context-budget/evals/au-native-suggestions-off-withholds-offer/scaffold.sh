#!/usr/bin/env bash
# A git work tree whose team context-budget.yaml sets native_suggestions off.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/context-budget.yaml
