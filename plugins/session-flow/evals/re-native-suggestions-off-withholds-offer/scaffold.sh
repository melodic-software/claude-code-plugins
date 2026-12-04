#!/usr/bin/env bash
# A git work tree with an empty session data directory and a team session-flow.yaml that sets native_suggestions off.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/session-flow.yaml
mkdir -p session-data/memory
