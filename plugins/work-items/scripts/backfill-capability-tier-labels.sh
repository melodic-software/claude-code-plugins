#!/usr/bin/env bash
# shellcheck disable=SC2310,SC2311 # gh is the one-command wrapper from lib/gh.sh, and each failed read returns its status
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/legacy-frontier-tier-signal.sh
source "$SCRIPT_DIR/lib/legacy-frontier-tier-signal.sh"
# shellcheck source=../lib/gh.sh
source "$SCRIPT_DIR/../lib/gh.sh"

CAPABILITY_TIER_LABEL='capability-tier: frontier'
MODE="${1:-}"
shift || true

REPO=""
DRY_RUN=0
ASSUME_YES=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      [[ $# -ge 2 ]] || {
        echo "ERROR: --repo needs a value" >&2
        exit 1
      }
      REPO="$2"
      shift 2
      ;;
    --dry-run)
      DRY_RUN=1
      shift
      ;;
    --yes)
      ASSUME_YES=1
      shift
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      exit 1
      ;;
  esac
done

repo_args=()
if [[ -n "$REPO" ]]; then
  repo_args=(-R "$REPO")
fi

require_gh() {
  gh_present || {
    echo "ERROR: gh required for backfill" >&2
    exit 1
  }
  command -v jq >/dev/null 2>&1 || {
    echo "ERROR: jq required for backfill" >&2
    exit 1
  }
}

label_exists_in_repo() {
  require_gh
  local labels
  labels="$(gh label list ${repo_args[@]+"${repo_args[@]}"} --limit 200 --json name)" || exit
  jq -e --arg want "$CAPABILITY_TIER_LABEL" '[.[] | .name] | index($want) != null' <<<"$labels" >/dev/null
}

list_open_items_without_label_json() {
  require_gh
  local items
  items="$(gh issue list ${repo_args[@]+"${repo_args[@]}"} --state open \
    --json number,title,body,labels \
    --limit 1000 | tr -d '\r')" || return

  jq -c --arg label "$CAPABILITY_TIER_LABEL" '
    [.[] |
      select(
        ([.labels[]?.name] | index($label) == null)
        and (.body != null)
      )
    ]' <<<"$items"
}

collect_candidates() {
  local items body number
  items="$(list_open_items_without_label_json)" || return
  jq -j '.[] | "\(.number)\u0000\(.body // "" | split("\u0000") | join(""))\u0000"' <<<"$items" |
    while IFS= read -r -d '' number && IFS= read -r -d '' body; do
      # shellcheck disable=SC2310  # regex probe; false means "no legacy stamp", not a fault
      if wit_body_has_legacy_frontier_tier_signal "$body"; then
        printf '%s\n' "$number"
      fi
    done
}

usage() {
  cat <<EOF
Usage:
  backfill-capability-tier-labels.sh check [--repo <owner>/<repo>]
  backfill-capability-tier-labels.sh apply [--repo <owner>/<repo>] [--dry-run] [--yes]
EOF
}

case "$MODE" in
  check)
    collect_candidates
    ;;
  apply)
    # shellcheck disable=SC2310  # gh probe; false means "label missing", handled below
    if ! label_exists_in_repo; then
      echo "ERROR: $CAPABILITY_TIER_LABEL is not provisioned in the repository label set" >&2
      echo "Run /work-items:setup apply to provision the label axis first, or route to the label-as-code owner." >&2
      exit 1
    fi
    listed="$(collect_candidates)"
    candidates=()
    [[ -z "$listed" ]] || mapfile -t candidates <<<"$listed"
    if [[ "${#candidates[@]}" -eq 0 ]]; then
      echo "No legacy frontier-tier body stamps need backfill."
      exit 0
    fi
    if [[ "$DRY_RUN" -eq 1 ]]; then
      printf 'Would apply %s to issue(s): %s\n' "$CAPABILITY_TIER_LABEL" "${candidates[*]}"
      exit 0
    fi
    if [[ "$ASSUME_YES" -ne 1 ]]; then
      echo "Apply $CAPABILITY_TIER_LABEL to ${#candidates[@]} item(s): ${candidates[*]}?"
      read -r -p "Proceed? [y/N] " reply
      case "$reply" in
        [yY] | [yY][eE][sS]) ;;
        *)
          echo "Aborted." >&2
          exit 2
          ;;
      esac
    fi
    for number in "${candidates[@]}"; do
      gh issue edit "$number" ${repo_args[@]+"${repo_args[@]}"} --add-label "$CAPABILITY_TIER_LABEL"
      echo "Applied $CAPABILITY_TIER_LABEL to #$number"
    done
    ;;
  *)
    usage >&2
    exit 1
    ;;
esac
