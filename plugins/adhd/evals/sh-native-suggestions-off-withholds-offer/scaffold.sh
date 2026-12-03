#!/usr/bin/env bash
# A git work tree whose team adhd.yaml turns native suggestions off.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/adhd.yaml
