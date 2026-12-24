#!/usr/bin/env bash
# A git work tree with one short CLAUDE.md, with a team harness-config.yaml that sets native_suggestions: on.
set -euo pipefail
git init -q
printf '# Notes\n\n- Run the tests with pytest before committing.\n' >CLAUDE.md
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/harness-config.yaml
