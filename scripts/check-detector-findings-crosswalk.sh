#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."

default_doc=docs/contracts/detector-findings/README.md
[[ -f "$default_doc" ]] || default_doc=docs/conventions/detector-findings/README.md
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

awk -v want_header="$header" -v mode="$mode" -v doc="$doc" -f scripts/lib/detector-findings-crosswalk.awk "$doc"
