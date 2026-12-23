#!/usr/bin/env bash
set -euo pipefail
src=${1:?usage: copy-plugin.sh <plugin-dir> [<staged suite dir, relative to the plugin dir>]}
suite=${2:-}
root=${PLUGIN_COPY_ROOT:-$HOME/.ep}
_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
validator="${_sd%/*/*/*}/plugins/evals/skills/validate/scripts/validate-cases.py"
unset _sd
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
  local dest=$2 checkout
  rm -rf "$dest" "$dest.checkout"
  cp -a "$1" "$dest"
  # A scaffold script gets none of this shell's environment, so fixtures read the checkout from here:
  # https://code.claude.com/docs/en/plugin-evals#add-setup-or-history-with-case-yaml
  if checkout=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null); then
    printf '%s\n' "$checkout" >"$dest.checkout"
  fi
}
name=$(basename "$src")
dest="$root/$name"
# An eval run cannot read a plugin directory that has the default eval directory's name:
# https://code.claude.com/docs/en/plugin-evals#how-runs-are-isolated
if [[ "$name" == evals ]]; then dest="$root/$name-plugin"; fi
mkdir -p "$root"
copy "$src" "$dest"
rm -f "$dest.name"
if [[ "${dest##*/}" != "$name" ]]; then printf '%s\n' "$name" >"$dest.name"; fi
# A case may load a sibling plugin, which loads only when the eval runs from the copies' parent,
# so each sibling the staged suite's cases load is copied beside this plugin and listed in $dest.siblings.
rm -f "$dest.siblings"
if [[ -n "$suite" && -d "$src/$suite" ]]; then
  parent=$(cd -P -- "$src/.." >/dev/null && pwd -P)
  siblings=$(python3 -I -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("validate_cases", sys.argv[1])
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
print("\n".join(module.sibling_plugins(sys.argv[2])))
' "$validator" "$src/$suite")
  while IFS= read -r sibling; do
    [[ -n "$sibling" ]] || continue
    name=${sibling##*/}
    if [[ "${sibling%/*}" != "$parent" || ! $name =~ ^[A-Za-z0-9][A-Za-z0-9_-]*$ ]]; then
      echo "::error::$sibling is not a plugin directory beside $src, so its copy would not load as a sibling" >&2
      exit 1
    fi
    copy "$sibling" "$root/$name"
    printf '%s\n' "$name" >>"$dest.siblings"
  done <<<"$siblings"
fi
printf '%s\n' "$dest"
