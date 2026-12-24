#!/usr/bin/env bash
# A repo whose default branch sets verification: standard; the question names its own survivors.
set -euo pipefail
fixtures="$(cd "$(dirname "${BASH_SOURCE[0]}")/../fixtures" && pwd)"
bash "${fixtures}/seed-standard-level.sh"
