#!/usr/bin/env bash
# The quay repo (state-merge variant), with a team harness-config.yaml that sets native_suggestions: on.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/quay-repo.sh" state-merge
mkdir -p docs/conventions
printf 'native_suggestions: on\n' >docs/conventions/harness-config.yaml
