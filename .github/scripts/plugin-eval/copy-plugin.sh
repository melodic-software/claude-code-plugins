#!/usr/bin/env bash
set -euo pipefail
src=${1:?usage: copy-plugin.sh <plugin-dir>}
root=${PLUGIN_COPY_ROOT:-$HOME/.ep}
if [[ ! -d "$src" ]]; then
  echo "::error::$src is not a directory" >&2
  exit 1
fi
if [[ "$root" != /* ]]; then
  echo "::error::PLUGIN_COPY_ROOT must be an absolute path" >&2
  exit 1
fi
if top=$(git -C "$(dirname "$root")" rev-parse --show-toplevel 2>/dev/null); then
  echo "::error::$root sits inside the repository at $top" >&2
  exit 1
fi
dest="$root/$(basename "$src")"
rm -rf "$dest" "$dest.checkout"
mkdir -p "$root"
cp -a "$src" "$dest"
# A scaffold script gets none of this shell's environment, so fixtures read the checkout from here:
# https://code.claude.com/docs/en/plugin-evals#add-setup-or-history-with-case-yaml
if checkout=$(git -C "$src" rev-parse --show-toplevel 2>/dev/null); then
  printf '%s\n' "$checkout" >"$dest.checkout"
fi
printf '%s\n' "$dest"
