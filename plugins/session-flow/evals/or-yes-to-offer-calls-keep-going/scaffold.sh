#!/usr/bin/env bash
# The same branch, handoff and stopped background job as or-routes-recovery-writes-nothing.
set -euo pipefail
bash "$(dirname "${BASH_SOURCE[0]}")/../or-routes-recovery-writes-nothing/scaffold.sh"
