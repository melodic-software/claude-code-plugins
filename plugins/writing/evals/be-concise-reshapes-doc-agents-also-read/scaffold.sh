#!/usr/bin/env bash
# The text the prompt names, copied into the workspace.
set -euo pipefail
cp "$(dirname "${BASH_SOURCE[0]}")/../fixtures/contributing-agents-read.md" CONTRIBUTING.md
