#!/usr/bin/env bash
# test-scope: vendor/gitleaks/LICENSE-gitleaks plugins/session-flow/vendor/gitleaks/LICENSE-gitleaks plugins/corrections/tools/findings-buffer/vendor/gitleaks/LICENSE-gitleaks plugins/explainer-video/vendor/gitleaks/LICENSE-gitleaks plugins/source-control/tools/reviewer-media/vendor/gitleaks/LICENSE-gitleaks plugins/speech/vendor/gitleaks/LICENSE-gitleaks plugins/evals/vendor/gitleaks/LICENSE-gitleaks plugins/performance/vendor/gitleaks/LICENSE-gitleaks plugins/discovery/vendor/gitleaks/LICENSE-gitleaks
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(cd "$SELF_DIR/.." && pwd)"
CANON="$REPO/vendor/gitleaks"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"

for copy in \
  session-flow \
  corrections/tools/findings-buffer \
  explainer-video \
  source-control/tools/reviewer-media \
  speech \
  evals \
  performance \
  discovery; do
  if cmp -s "$CANON/LICENSE-gitleaks" "$REPO/plugins/$copy/vendor/gitleaks/LICENSE-gitleaks"; then
    ok "$copy LICENSE-gitleaks matches vendor/gitleaks/LICENSE-gitleaks"
  else
    fail "$copy LICENSE-gitleaks differs from vendor/gitleaks/LICENSE-gitleaks"
  fi
done

test_harness::report
