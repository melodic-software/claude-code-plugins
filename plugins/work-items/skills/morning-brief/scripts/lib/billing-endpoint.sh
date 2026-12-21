# shellcheck shell=bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
  printf 'billing-endpoint.sh is sourced-only\n' >&2
  exit 2
fi

is_billing_slug() {
  [[ "${1:-}" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,61}[A-Za-z0-9])?$ ]]
}

billing_resolved_scope() {
  if [[ -n "${COST_ENTERPRISE:-}" ]]; then
    printf 'enterprise'
  elif [[ -n "${COST_ORG:-}" ]]; then
    printf 'org'
  elif [[ -n "${COST_USER:-}" ]]; then
    printf 'user'
  else
    return 1
  fi
}

billing_api_path() {
  local resource="${1:-}" query="${2:-}" scope="${3:-}" target="${4:-}" prefix="" endpoint=""
  case "$resource" in
    usage | usage-summary | usage-detail | budgets) ;;
    *) return 1 ;;
  esac
  if [[ -z "$scope" ]]; then
    scope="$(billing_resolved_scope)" || return 1
  fi
  case "$scope" in
    enterprise)
      prefix="enterprises"
      (($# < 4)) && target="${COST_ENTERPRISE:-}"
      ;;
    org)
      prefix="orgs"
      (($# < 4)) && target="${COST_ORG:-}"
      ;;
    user)
      prefix="users"
      (($# < 4)) && target="${COST_USER:-}"
      ;;
    *) return 1 ;;
  esac
  is_billing_slug "$target" || return 1
  case "$resource" in
    usage)
      if [[ "$scope" == "enterprise" ]]; then
        endpoint="usage/summary"
      else
        endpoint="usage"
      fi
      ;;
    usage-summary) endpoint="usage/summary" ;;
    usage-detail) endpoint="usage" ;;
    budgets) endpoint="budgets" ;;
    *) return 1 ;;
  esac
  printf '%s/%s/settings/billing/%s%s' "$prefix" "$target" "$endpoint" "${query:+?$query}"
}

billing_http_status() {
  local err="${1:-}" status="${2:-}"
  if [[ "$status" =~ ^[0-9]{3}$ ]]; then
    printf '%s' "$status"
    return 0
  fi
  if [[ "$err" =~ HTTP[[:space:]]+([0-9]{3}) ]]; then
    printf '%s' "${BASH_REMATCH[1]}"
    return 0
  fi
  return 1
}

billing_classify_error() {
  local scope="${1:-org}" err="${2:-}" status="${3:-}" code=""
  if grep -qi 'GraphQL is not available from Claude Code sessions' <<<"$err"; then
    return 1
  fi
  code="$(billing_http_status "$err" "$status" 2>/dev/null || true)"
  case "$scope" in
    org)
      if [[ "$code" == "404" ]]; then
        return 5
      fi
      if [[ "$code" == "403" ]] && grep -qi 'enterprise' <<<"$err"; then
        return 4
      fi
      if [[ "$code" == "403" ]] && grep -qiE 'admin|billing manager|organization owner' <<<"$err"; then
        return 2
      fi
      ;;
    enterprise)
      if [[ "$code" == "403" ]] && grep -qiE 'admin|billing manager|enterprise owner' <<<"$err"; then
        return 2
      fi
      ;;
    user)
      if [[ "$code" == "403" ]] && grep -qiE 'admin|billing manager|billing|scope|permission' <<<"$err"; then
        return 2
      fi
      ;;
    *) ;;
  esac
  return 1
}

billing_error_message() {
  local rc="${1:-1}" scope="${2:-org}" err="${3:-}"
  case "$rc" in
    2)
      case "$scope" in
        enterprise) printf 'enterprise admin or billing manager needed: run gh auth login with an enterprise admin or billing manager account' ;;
        user) printf 'user billing access needed: run gh auth login with billing scope' ;;
        *) printf 'org admin needed: run gh auth login with an org admin account' ;;
      esac
      ;;
    4)
      printf '%s (org billing may be managed by an enterprise; pass --enterprise <slug> or set COST_ENTERPRISE)' "$err"
      ;;
    5)
      printf '%s (org billing endpoint not found: org may not exist, may be a personal account, or billing may be enterprise-managed; pass --enterprise <slug> or set COST_ENTERPRISE)' "$err"
      ;;
    *)
      printf '%s' "$err"
      ;;
  esac
}
