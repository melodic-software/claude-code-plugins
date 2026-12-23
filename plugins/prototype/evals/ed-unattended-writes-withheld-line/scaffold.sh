#!/usr/bin/env bash
# A git work tree, with a team prototype.yaml that sets native_suggestions: on and no rendered-views file.
set -euo pipefail

git init -q -b main
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/prototype.yaml
