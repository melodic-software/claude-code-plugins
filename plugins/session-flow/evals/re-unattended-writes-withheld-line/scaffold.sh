#!/usr/bin/env bash
# A git work tree with an empty session data directory, and no session-flow.yaml at any layer.
set -euo pipefail
git init -q
mkdir -p session-data/memory
