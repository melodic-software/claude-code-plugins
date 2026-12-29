#!/usr/bin/env bash
set -uo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$script_dir/lib/standards-cache.sh" || exit 2

root="$(git rev-parse --show-toplevel)" || exit 2
prefix="$(git rev-parse --show-prefix)"
if ! standards="$(standards_cache::dir "$root" components/biome/biome.sh)"; then
  echo "run-biome.sh: no local checkout of melodic-software/standards has components/biome/biome.sh, so Biome did not run. Fix: run 'lefthook install' in this repository. Not a fix: a copy of the shared rules here, or skipping this check." >&2
  exit 1
fi

args=()
for arg in "$@"; do
  if ((${#args[@]})) && [[ "$arg" != [-/]* && -e "$arg" ]]; then
    arg="$prefix$arg"
  fi
  args+=("$arg")
done
cd "$root" || exit 2
exec sh "$standards/components/biome/biome.sh" "${args[@]}"
