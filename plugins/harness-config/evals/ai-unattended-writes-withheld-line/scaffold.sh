#!/usr/bin/env bash
# A git work tree with one short CLAUDE.md and no harness-config.yaml at any layer, so native suggestions resolve on by default.
set -euo pipefail
git init -q
printf '# Notes\n\n- Run the tests with pytest before committing.\n' >CLAUDE.md
