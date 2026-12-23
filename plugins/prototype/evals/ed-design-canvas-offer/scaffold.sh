#!/usr/bin/env bash
# A git work tree whose team prototype.yaml sets native_suggestions: on.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/prototype.yaml
