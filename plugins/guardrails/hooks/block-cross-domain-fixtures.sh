#!/usr/bin/env bash
# Each block-cross-domain part sources this file, so the parts use what it defines.
# shellcheck disable=SC2034

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-cross-domain.sh"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
unset CLAUDE_PLUGIN_OPTION_BLOCK_CROSS_DOMAIN_ENABLED GUARDRAILS_CROSS_DOMAIN_TRACE GH_CONFIG_DIR AZURE_CONFIG_DIR
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

if ! command -v jq >/dev/null 2>&1; then
  echo "FAIL: jq is required for these tests" >&2
  exit 1
fi

GUARD_UNDER_TEST="$HOOK"
HOOKS_JSON="$HOOK_DIR/hooks.json"
if command -v cygpath >/dev/null 2>&1; then HOOKS_JSON=$(cygpath -m "$HOOKS_JSON"); fi

case "${OSTYPE:-}" in
  msys* | cygwin* | win32)
    OS_KEY=windows
    OTHER_KEY=linux
    OTHER_ROOT=/placeholder/other
    ;;
  *)
    OS_KEY=linux
    [[ "${OSTYPE:-}" == darwin* ]] && OS_KEY=macos
    OTHER_KEY=windows
    OTHER_ROOT='C:\placeholder\other'
    ;;
esac

TREES="$TEST_TMPDIR/trees"
HOME_DIR="$TEST_TMPDIR/home"
A_ROOT="$TREES/alpha"
B_ROOT="$TREES/beta"
D_ROOT="$A_ROOT/nested"
G_ROOT="$HOME_DIR/gamma"
NEUTRAL="$TEST_TMPDIR/neutral"
mkdir -p "$A_ROOT/repo" "$B_ROOT/repo" "$D_ROOT/repo" "$G_ROOT" "$NEUTRAL"

GH_A="$HOME_DIR/.config/gh-alpha"
if [[ "$OS_KEY" == windows ]]; then
  Q_HOST='Q:\placeholder'
  Q_SEP="\\"
else
  Q_HOST=/mnt/q/placeholder
  Q_SEP=/
fi
E_CWD="$Q_HOST${Q_SEP}epsilon${Q_SEP}repo"
Z_CWD="$Q_HOST${Q_SEP}zeta${Q_SEP}repo"
shared_map() {
  MSYS_NO_PATHCONV=1 jq -c --arg q "$Q_HOST" --arg sep "$Q_SEP" --argjson e "$1" '
    def q: if startswith("@/") then $q + $sep + (.[2:] | gsub("/"; $sep)) else . end;
    .shared_exceptions = [$e | if type == "string" then q else .path |= q end]' <<<"$MAP"
}
MAP=$(MSYS_NO_PATHCONV=1 jq -n --arg os "$OS_KEY" --arg other "$OTHER_KEY" --arg other_root "$OTHER_ROOT" \
  --arg a "$A_ROOT" --arg b "$B_ROOT/" --arg d "$D_ROOT" --arg g "$G_ROOT" --arg gha "$GH_A" \
  --arg es "$Q_HOST${Q_SEP}epsilon${Q_SEP}shared" '{
    domains: {
      alpha: {roots: {($os): [$a]}, owners: ["alpha-org"], identity_markers: ["alpha-org", "shared-org"],
        gh_config_dir: $gha},
      beta: {roots: {($os): [$b], ($other): [$other_root]}, owners: ["beta-org"],
        identity_markers: ["beta-org", "dev@beta.example", "gh-beta", "az-beta", "shared-org"],
        az_config_dir: "/placeholder/az-beta"},
      delta: {roots: {($os): [$d]}},
      gamma: {roots: {($os): [$g]}},
      epsilon: {roots: {windows: ["Q:\\placeholder\\epsilon"], linux: ["/mnt/q/placeholder/epsilon"],
        macos: ["/mnt/q/placeholder/epsilon"]}},
      zeta: {roots: {windows: ["Q:\\placeholder\\zeta"], linux: ["/mnt/q/placeholder/zeta"],
        macos: ["/mnt/q/placeholder/zeta"]}}
    },
    identity_files: ["/placeholder/identity"],
    shared_exceptions: [{path: $es, from: ["zeta"], to: "epsilon"}],
    messages: {cross_domain: "placeholder message"}
  }')

write_map() {
  mkdir -p "$1"
  printf '%s\n' "$2" >"$1/identity-domains.json"
}

DATA="$TEST_TMPDIR/data"
write_map "$DATA" "$MAP"

call() {
  local data="$1" cwd="$2" cmd="$3"
  shift 3
  guard_invoke --cwd "$cwd" --command "$cmd" -- "CLAUDE_PLUGIN_DATA=$data" \
    GUARDRAILS_CROSS_DOMAIN_TRACE=1 "HOME=$HOME_DIR" "$@"
}
