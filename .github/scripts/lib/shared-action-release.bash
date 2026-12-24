# shellcheck shell=bash

shared_action_release::fail() {
  echo "::error::$1" >&2
  exit 1
}

shared_action_release::require_match() {
  local action=$1 input=$2 value=$3 pattern=$4
  [[ "$value" =~ $pattern ]] ||
    shared_action_release::fail "$action holds no $input in the form shared-action-release.bash reads. Fix: read the value from where ci-workflows now pins it. Not a fix: a second pin here."
}

shared_action_release::load() {
  local tool=$1 action
  [[ -n "${API_BUDGET_SCRIPT:-}" ]] ||
    shared_action_release::fail "API_BUDGET_SCRIPT is not set, so the ci-workflows actions that pin $tool cannot be found. Fix: run melodic-software/ci-workflows/.github/actions/setup-api-budget before this step. Not a fix: a pin of $tool here."
  SHARED_ACTIONS="${API_BUDGET_SCRIPT%/*}/.."
  action="$SHARED_ACTIONS/$tool/action.yml"
  [[ -r "$action" ]] ||
    shared_action_release::fail "ci-workflows has no $tool/action.yml at $action. Fix: read the pins from the action that installs $tool now. Not a fix: a second pin here."
  VERSION="$(sed -n '/^  version:/,/^  [a-z]/s/^    default: //p' "$action")"
  SHA256="$(sed -n '/^  sha256:/,/^  [a-z]/s/^    default: //p' "$action")"
  SHA256_ARM64="$(sed -n 's/^        SHA256_ARM64: //p' "$action" | sort -u)"
  shared_action_release::require_match "$action" version "$VERSION" '^[0-9]+(\.[0-9]+)+$'
  shared_action_release::require_match "$action" sha256 "$SHA256" '^[0-9a-f]{64}$'
  shared_action_release::require_match "$action" SHA256_ARM64 "$SHA256_ARM64" '^[0-9a-f]{64}$'
}

shared_action_release::install() {
  local bin_dir=$1
  export BIN URL URL_ARM64 SHA256 SHA256_ARM64 ARCHIVE_MEMBER
  GITHUB_PATH=/dev/null bash "$SHARED_ACTIONS/_shared/install-release.sh"
  install -D -m 0755 "${RUNNER_TEMP:?RUNNER_TEMP is required}/ci-workflows/bin/$BIN" "$bin_dir/$BIN"
}
