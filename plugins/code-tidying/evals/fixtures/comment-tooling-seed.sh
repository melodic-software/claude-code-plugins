#!/usr/bin/env bash
# Installs pygments and tree-sitter with its grammars into the run's user site, so the agent's
# python3 imports them and change-shape.py can certify a deletion. The eval sandbox hides the
# operator's home, with any interpreter or package installed there, and has no network for an
# install of its own; the scaffold shares the run's HOME with the agent and has the network.
# Hash-pinned wheels only, so no build code runs. Exits non-zero when the import still fails,
# so no run is scored that could only propose deletions.
# The pins are the pygments and tree-sitter* blocks of the repository's
# .github/requirements-ci.txt, read at seed time, so the seed installs exactly what CI installs
# and a bump there needs no second file moved. A plugin copy run outside its checkout names the
# checkout in <plugin>.checkout beside it.
# Usage: comment-tooling-seed.sh [--print-requirements [<ci requirements>]]
#   --print-requirements prints the requirement blocks the seed installs, then exits.
set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || true

plugin="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
checkout="$plugin/../.."
if [[ -f "$plugin.checkout" ]]; then
  checkout="$(<"$plugin.checkout")"
fi
ci_requirements="$checkout/.github/requirements-ci.txt"

requirements() {
  awk '
    !cont {
      name = tolower($1)
      sub(/[^a-z0-9._-].*/, "", name)
      keep = (name == "pygments" || name ~ /^tree-sitter(-|$)/)
    }
    keep { print }
    { cont = /\\$/ }
  ' "$1"
}

if [[ "${1:-}" == --print-requirements ]]; then
  requirements "${2:-$ci_requirements}"
  exit 0
fi

[[ -f "$ci_requirements" ]] || {
  echo "comment-tooling-seed: $ci_requirements is missing; the seed installs the pins of the repository's .github/requirements-ci.txt" >&2
  exit 1
}
pins="$(mktemp)"
trap 'rm -f "$pins"' EXIT
requirements "$ci_requirements" >"$pins"

install() {
  "$1" -m pip install --user --break-system-packages --require-hashes --only-binary=:all: \
    --no-deps --no-cache-dir --disable-pip-version-check --no-warn-script-location --quiet \
    -r "$pins" &&
    "$1" -c 'import pygments, tree_sitter, tree_sitter_bash, tree_sitter_python'
}
minor() { "$1" -c 'import sys; print("%d.%d" % sys.version_info[:2])'; }

install python3
[[ -x /usr/bin/python3 ]] || exit 0
own="$(minor python3)"
# shellcheck disable=SC2310 # best-effort by design: a fallback that does not run is skipped
fallback="$(minor /usr/bin/python3)" || {
  echo "comment-tooling-seed: /usr/bin/python3 does not run; skipping the fallback" >&2
  exit 0
}
[[ "$fallback" != "$own" ]] || exit 0
# shellcheck disable=SC2310 # best-effort by design: a failure only warns
install /usr/bin/python3 ||
  echo "comment-tooling-seed: /usr/bin/python3 $fallback did not take the tooling (wheels cover 3.11, 3.12 and 3.14); continuing" >&2
