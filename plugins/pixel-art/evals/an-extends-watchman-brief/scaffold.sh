#!/usr/bin/env bash
# A watchman sprite spec with its brief.md beside it, in the run's workspace.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/watchman.sh"
