#!/usr/bin/env bash
set -euo pipefail
src=${1:?usage: copy-plugin.sh <plugin-dir>}
root=${PLUGIN_COPY_ROOT:-$HOME/.ep}
validator="$(dirname "${BASH_SOURCE[0]}")/../../../plugins/evals/skills/validate/scripts/validate-cases.py"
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
copy() {
  local dest checkout
  dest="$root/$(basename "$1")"
  rm -rf "$dest" "$dest.checkout"
  cp -a "$1" "$dest"
  # A scaffold script gets none of this shell's environment, so fixtures read the checkout from here:
  # https://code.claude.com/docs/en/plugin-evals#add-setup-or-history-with-case-yaml
  if checkout=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null); then
    printf '%s\n' "$checkout" >"$dest.checkout"
  fi
}
dest="$root/$(basename "$src")"
mkdir -p "$root"
copy "$src"
# A case may load a sibling plugin, which loads only when the eval runs from the copies' parent,
# so the siblings are copied beside this plugin and listed in $dest.siblings for the run scripts.
rm -f "$dest.siblings"
eval_dir=$(jq -r '.experimental.evals // "evals"' "$src/.claude-plugin/plugin.json" 2>/dev/null || echo evals)
if [[ -d "$src/$eval_dir" ]]; then
  siblings=$(python3 -I -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("validate_cases", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
print("\n".join(module.sibling_plugins(sys.argv[2])))
' "$validator" "$src/$eval_dir")
  while IFS= read -r name; do
    [[ -n "$name" ]] || continue
    if ! [[ $name =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
      echo "::error::sibling plugin directory name $name is not a plugin name" >&2
      exit 1
    fi
    copy "$(dirname "$src")/$name"
    printf '%s\n' "$name" >>"$dest.siblings"
  done <<<"$siblings"
fi
printf '%s\n' "$dest"
