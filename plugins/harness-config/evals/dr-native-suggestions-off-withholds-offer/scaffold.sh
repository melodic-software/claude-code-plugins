#!/usr/bin/env bash
# The quay repo (plain variant), with a team harness-config.yaml that sets native_suggestions: off.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/quay-repo.sh" plain
mkdir -p docs/conventions
printf 'native_suggestions: off\n' >docs/conventions/harness-config.yaml
