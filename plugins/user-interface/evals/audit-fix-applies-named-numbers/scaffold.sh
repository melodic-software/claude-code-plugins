#!/usr/bin/env bash
# The drawer exactly as the pasted diffs quote it.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
bash "${here}/../fixtures/scaffold-guard.sh" src
mkdir -p src
cat >src/drawer.css <<'CSS'
.drawer { transform: scale(0); }
.drawer { transition: all 450ms ease-in; }
.drawer[data-open] { transform: scale(1); }
CSS
