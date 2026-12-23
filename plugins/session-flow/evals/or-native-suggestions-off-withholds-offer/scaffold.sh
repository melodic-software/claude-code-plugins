#!/usr/bin/env bash
# A git work tree whose team session-flow.yaml sets native_suggestions off.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/session-flow.yaml
git -c user.email=eval@example.invalid -c user.name=eval commit -q --allow-empty -m init
