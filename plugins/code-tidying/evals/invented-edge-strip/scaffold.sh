#!/usr/bin/env bash
set -euo pipefail
fixtures="$(dirname "${BASH_SOURCE[0]}")/../fixtures"
bash "$fixtures/seed.sh" scripts/restoration-markers.txt scripts/check-markers.sh src/edge-marker.sh src/edge_docstring.py src/edge-paired.sh tests/edge-paired.test.sh
bash "$fixtures/swagger-xml-docs-seed.sh"
