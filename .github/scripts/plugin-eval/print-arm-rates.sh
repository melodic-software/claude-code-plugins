#!/usr/bin/env bash
set -euo pipefail
: "${BEFORE:?}" "${AFTER:?}"
for side in BEFORE AFTER; do
  printf '\n#### The %s arm\n\n' "${side,,}"
  awk '/^Result: /{on=0} /^Invocation probe fire rates/{on=1} on' "${!side}/summary.md"
done
