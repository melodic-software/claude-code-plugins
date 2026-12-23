#!/usr/bin/env bash
# The same work tree with a team harness-config.yaml (read from docs/conventions) that sets native_suggestions: off.
set -euo pipefail
git init -q
printf '# Notes\n\n- Run the tests with pytest before committing.\n' >CLAUDE.md
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/harness-config.yaml
