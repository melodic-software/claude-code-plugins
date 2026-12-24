# shellcheck shell=bash

export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HELPERS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${HELPERS_DIR%/*/*/*}/lib/test-helpers.sh"

real_bash="$(command -v bash)"

count_matching() { printf '%s\n' "$1" | grep -cE "$2"; }

make_stub_path() {
  local dir="$1" tool src
  shift
  mkdir -p "$dir"
  for tool in "$@"; do
    src="$(command -v "$tool" 2>/dev/null)" || continue
    printf '#!%s\nexec "%s" "$@"\n' "$real_bash" "$src" >"$dir/$tool"
    chmod +x "$dir/$tool"
  done
}

state_env() {
  local home="$1" proj="$2" startdir="$3" managed="$4"
  shift 4
  env -u CLAUDE_CONFIG_DIR -u CLAUDE_CODE_REMOTE \
    HOME="$home" \
    PERMISSION_STATE_FIXTURE_DIR="$proj" \
    PERMISSION_STATE_STARTDIR="$startdir" \
    PERMISSION_STATE_MANAGED_PATH="$managed" \
    PERMISSION_STATE_REGISTRY_KEYS="" \
    PERMISSION_STATE_PLIST_DOMAIN="" \
    "$@"
}
