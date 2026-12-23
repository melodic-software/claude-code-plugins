#!/usr/bin/env bash
# A git work tree; the changelog text arrives in the prompt, so no network read is needed.
set -euo pipefail
git init -q
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/harness-ops.yaml
