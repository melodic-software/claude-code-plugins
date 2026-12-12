#!/usr/bin/env bash
# test-scope: vendor/gitleaks/* plugins/session-flow/vendor/gitleaks/* plugins/corrections/tools/findings-buffer/vendor/gitleaks/* plugins/explainer-video/vendor/gitleaks/* plugins/source-control/tools/reviewer-media/vendor/gitleaks/* plugins/speech/vendor/gitleaks/* plugins/evals/vendor/gitleaks/* plugins/performance/vendor/gitleaks/* plugins/discovery/vendor/gitleaks/*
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
  for f in gitleaks-rules.json LICENSE-gitleaks; do
    if cmp -s "$CANON/$f" "$REPO/plugins/$copy/vendor/gitleaks/$f"; then
      ok "$copy $f matches vendor/gitleaks/$f"
    else
      fail "$copy $f differs from vendor/gitleaks/$f"
    fi
  done
done

test_harness::report
