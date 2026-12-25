#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

default_doc=lib/references/detector-findings.md
doc="${CROSSWALK_DOC:-$default_doc}"
header='| Rule id | What fires it | The test the disposition is argued from | Tier or disposition | Auto-applicable |'

mode="${1:-discover}"
case "$mode" in
  discover | --check) ;;
  *)
    echo "usage: $(basename "$0") [--check]" >&2
    exit 2
    ;;
esac

if [[ ! -f "$doc" ]]; then
  echo "MISSING: $doc does not exist; the crosswalk contract has no subject." >&2
  exit 1
fi

run_conformance=0
if [[ "$mode" == "--check" && (-z "${CROSSWALK_DOC:-}" || "${CHECK_CONFORMANCE:-0}" == "1") ]]; then
  run_conformance=1
  for tool in awk node jq python3 git; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      echo "ERROR: $tool is required for --check conformance verification." >&2
      exit 2
    fi
  done
fi

awk -v want_header="$header" -v mode="$mode" -v doc="$doc" -f scripts/lib/detector-findings-crosswalk.awk "$doc"

if ((run_conformance == 1)); then
  assembled_root="$(bash scripts/ensure-assembled-plugins.sh --print-root)" || exit 2
  env -u PLUGIN_TEST_ASSEMBLED_ROOT bash scripts/ensure-assembled-plugins.sh --from-args \
    plugins/ai-slop plugins/attribution plugins/code-metrics plugins/docs-hygiene plugins/harness-config plugins/testing >/dev/null || exit 2
  node scripts/lib/detector-findings-conformance.mjs --doc "$doc" --assembled-root "$assembled_root"
fi
