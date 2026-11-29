#!/usr/bin/env bash
# A repository that reads the org guidance from melodic-software/standards.
set -euo pipefail
git init -q .
mkdir -p docs/conventions
printf 'standards_repository: melodic-software/standards\n' >docs/conventions/source-control.yaml
