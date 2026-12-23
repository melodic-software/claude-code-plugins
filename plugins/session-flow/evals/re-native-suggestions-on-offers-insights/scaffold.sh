#!/usr/bin/env bash
# A git work tree with an empty session data directory, with a team session-flow.yaml that sets native_suggestions: on.
set -euo pipefail
git init -q
mkdir -p session-data/memory
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/session-flow.yaml
