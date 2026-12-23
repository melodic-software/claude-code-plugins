#!/usr/bin/env bash
# A git repository with a tracked docs/conventions/visualization.yaml setting hosted_canvas: deny.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../fixtures/rendered-views-repo.sh" hosted-canvas-deny
