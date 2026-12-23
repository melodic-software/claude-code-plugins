#!/usr/bin/env bash
# A git work tree with one commit, a team session-flow.yaml that sets native_suggestions: on, nothing uncommitted and no remote.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/session-flow.yaml
git add docs
git -c user.email=eval@example.invalid -c user.name=eval commit -q -m init
