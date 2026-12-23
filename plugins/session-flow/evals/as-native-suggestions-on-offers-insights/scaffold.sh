#!/usr/bin/env bash
# A git work tree, with a team session-flow.yaml that sets native_suggestions: on.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/session-flow.yaml
