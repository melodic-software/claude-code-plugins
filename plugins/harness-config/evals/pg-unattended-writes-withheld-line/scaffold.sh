#!/usr/bin/env bash
# The quay repo (grants variant), with no harness-config.yaml at any layer, so native suggestions resolve on by default.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/quay-repo.sh" grants
