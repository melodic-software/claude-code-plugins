#!/usr/bin/env bash
# Exit codes:
#   0  brief rendered, every section read
#   3  invalid argument
#   4  prerequisite missing (gh or jq), or repo could not be resolved
#   5  every section was unreadable; the brief carries no data
#   6  brief rendered, but at least one section was unreadable

# shellcheck disable=SC2329  # the per-section fetch functions are dispatched by name through resolve_source/gql_or_rest, which ShellCheck cannot follow
set -uo pipefail

DEFAULT_QUEUE_LABELS=(
  "needs-triage"
  "status: ready"
  "needs-owner-decision"
  "needs-human"
)
DEFAULT_DECISION_LABEL="needs-owner-decision"
QUEUE_LABELS=()
DECISION_LABEL=""
QUEUE_LABELS_ARG=""
DECISION_LABEL_ARG=""

REPO=""
REPO_SOURCE=""
TELEMETRY_ISSUE=""
REPO_LABELS_JSON=""
STALE_HOURS="6"
REC_MAXLEN="240"
PR_LIMIT="50"
NOW_ISO=""
COUNTS_JSON=""
PR_JSON=""
BEHIND_JSON=""
DECISIONS_JSON=""
TELEMETRY_JSON=""
MERGED_JSON=""
STRANDED_DAYS="3"
LANDED_SAMPLE=""
STRANDED_READ_CUTOFF=""
AGENT_DECIDED_JSON=""
STUCK_DAYS="7"
STUCK_LIMIT="20"
STUCK_JSON=""
TOUCH_DAYS="2"
TOUCH_JSON=""
STATUS_JSON=""
NATIVE_STATUS_JSON=""
OWNER_LOGIN_ARG=""
LANE_IDENTITY_ARG=""
HOLD_LABEL="needs-human"
DATA_DIR_ARG=""
LANE_RUNS_JSON=""
LANE_ANNOTATIONS_JSON=""
LANE_WORKFLOWS_ARG=""
LANE_WORKFLOWS_CONFIG=""
LANE_OUTCOME_CONTRACT_REF=""
CLAUDE_ACTION_RE='uses:[[:space:]]*["'\'']?anthropics/claude-code(-base)?-action@'
LANE_DAYS=7
LANE_READ_LIMIT=200
MAX_TURNS_HITS=""
ORG_ARG=""
ORG_FLAG=0
ENTERPRISE_ARG=""
ENTERPRISE_FLAG=0
SUBSCRIPTION_FLAG=0
ORG_SCAN_JSON=""
ACTIONS_INCLUDED_MINUTES=""
ACTIONS_INCLUDED_STORAGE_GB=""
USAGE_ALERT_PERCENT=""
LOG_CAP_ALERT_PERCENT=""
FORECAST_ALERT=""
REQUIRED_BUDGETS_ARG=""
ANOMALY_ALERT=""
EXPIRY_DAYS=""
ALLOWED_COLLABORATORS_ARG=""
WORKFLOW_READ_LIMIT=""
CONFIG_HOME_ARG=""
SUBSCRIPTION_ARG=""
BILLING_USAGE_JSON=""
BILLING_BUDGETS_JSON=""
AZURE_JSON=""

LABEL_LIMIT=500
COUNT_LIMIT=1000
PR_LIST_LIMIT=200
DECISION_LIMIT=200
TELEMETRY_SEARCH_LIMIT=100

TELEMETRY_LABEL='recurring'
TELEMETRY_MARKER='<!-- harness-ops:lane-telemetry -->'
TELEMETRY_SEARCH='"harness-ops:lane-telemetry" in:body'

usage() {
  cat <<'TXT'
Read-only operator morning view for a GitHub repo.

Usage: morning-brief.sh [options]
  --repo owner/name                 target a specific repo (default: the current one)
  --telemetry-issue N               pin the lane-telemetry issue
  --queue-labels A,B,C              pin the queue-label set
  --decision-label L                pin the parked-decision label
  --stale-hours N                   age past which a lane is STALE (default 6)
  --stranded-days N                 floor of the stranded-findings window, in days (default 3)
  --stuck-days N                    age in a queue label past which an item is stuck (default 7)
  --stuck-limit N                   cap on the stuck items listed (default 20)
  --landed-sample N                 PRs listed under "Read these" (default 3)
  --data-dir DIR                    base dir for the stranded bookmark
  --rec-maxlen N                    truncate RECOMMENDED previews (default 240; 0 = full)
  --pr-limit N                      cap on per-PR reads (default 50)
  --lane-workflows A,B              pin the lane workflow files
  --lane-read-limit N               cap on lane runs whose annotations are read (default 200)
  --max-turns-hits N                max-turns hits above which the model-usage table prints RECOMMENDED
  --touch-days N                    UTC days the owner-touch section covers (default 2)
  --owner-login L                   the operator login the owner-touch section counts
  --lane-identity L                 the lane login whose escalations count
  --hold-label L                    the hold label whose waits are measured (default needs-human)
  --org ORG                         GitHub org whose billing the cost section reads
  --enterprise SLUG                 GitHub enterprise whose billing the cost section reads (or COST_ENTERPRISE)
  --subscription ID                 Azure subscription the cost section reads
  --actions-included-minutes N      Actions minutes the plan includes
  --actions-included-storage-gb N   artifact storage the plan includes, in GB
  --usage-alert-percent N           share of an included amount that is an ALERT (default 50)
  --log-cap-alert-percent N         share of a workspace's daily cap that is an ALERT (default 50)
  --forecast-alert N                budget forecast above which a budget is an ALERT
  --required-budgets A,B            Azure budgets that must exist
  --anomaly-alert NAME              the cost anomaly alert that must exist
  --expiry-days N                   days before a budget or alert ends that are an ALERT (default 30)
  --allowed-collaborators A,B       direct collaborators besides org admins
  --workflow-read-limit N           cap on workflow files read for secret triggers (default 300)
  --config-home DIR                 convention home holding work-items.yaml
  --help                            print this help
Fixture flags (skip the network): --now, --counts-json, --repo-labels-json, --pr-json, --behind-json,
  --decisions-json, --telemetry-json, --merged-json, --agent-decided-json, --stuck-json, --touch-json, --status-json, --native-status-json,
  --lane-runs-json, --lane-annotations-json, --billing-usage-json, --billing-budgets-json, --azure-json, --org-scan-json

Exit 0 every section read; 3 invalid argument; 4 gh or jq missing, or no repo; 5 every section unreadable;
6 rendered with at least one section unreadable.
TXT
  exit 0
}

require_value() {
  [[ -n "${2:-}" && "$2" != -* ]] || {
    printf 'morning-brief: %s requires an argument\n' "$1" >&2
    exit 3
  }
}

require_file() {
  [[ -f "$2" ]] || {
    printf 'morning-brief: %s file not found: %s\n' "$1" "$2" >&2
    exit 3
  }
}

require_amount() {
  [[ "$2" =~ ^[0-9]+(\.[0-9]+)?$ ]] || {
    printf 'morning-brief: %s requires a non-negative number\n' "$1" >&2
    exit 3
  }
}

require_uint() {
  [[ "$2" =~ ^[0-9]+$ ]] || {
    printf 'morning-brief: %s requires a non-negative integer\n' "$1" >&2
    exit 3
  }
}

is_percent() { [[ "$1" =~ ^[0-9]+$ ]] && ((10#$1 <= 100)); }
require_percent() {
  is_percent "$2" || {
    printf 'morning-brief: %s requires an integer from 0 to 100\n' "$1" >&2
    exit 3
  }
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/work-items/skills/morning-brief/scripts/lib/billing-endpoint.sh
source "$SCRIPT_DIR/lib/billing-endpoint.sh" || exit 4

is_owner() { [[ "$1" =~ ^[A-Za-z0-9]([A-Za-z0-9-]{0,37}[A-Za-z0-9])?$ ]]; }

take() {
  local kind="$1" var="$2" flag="$3" value="${4:-}"
  require_value "$flag" "$value"
  case "$kind" in
    file) require_file "$flag" "$value" ;;
    uint)
      require_uint "$flag" "$value"
      value="$((10#$value))"
      ;;
    percent)
      require_percent "$flag" "$value"
      value="$((10#$value))"
      ;;
    amount) require_amount "$flag" "$value" ;;
    *) ;;
  esac
  printf -v "$var" '%s' "$value"
}

while (($# > 0)); do
  case "$1" in
    -h | --help) usage ;;
    --repo)
      take text REPO "$@"
      REPO_SOURCE="--repo"
      ;;
    --telemetry-issue) take text TELEMETRY_ISSUE "$@" ;;
    --queue-labels) take text QUEUE_LABELS_ARG "$@" ;;
    --decision-label) take text DECISION_LABEL_ARG "$@" ;;
    --stale-hours) take uint STALE_HOURS "$@" ;;
    --rec-maxlen) take uint REC_MAXLEN "$@" ;;
    --stranded-days) take uint STRANDED_DAYS "$@" ;;
    --stuck-days) take uint STUCK_DAYS "$@" ;;
    --landed-sample) take uint LANDED_SAMPLE "$@" ;;
    --stuck-limit) take uint STUCK_LIMIT "$@" ;;
    --data-dir)
      require_value "$1" "${2:-}"
      abs_re='^(/|[A-Za-z]:[/\\])' dotdot_re='(^|[/\\])\.\.([/\\]|$)'
      [[ "$2" =~ $abs_re && ! "$2" =~ $dotdot_re && "$2" != *[[:cntrl:]]* ]] || {
        printf 'morning-brief: --data-dir must be an absolute path with no .. segment or control character\n' >&2
        exit 3
      }
      DATA_DIR_ARG="$2"
      ;;
    --pr-limit) take uint PR_LIMIT "$@" ;;
    --lane-workflows) take text LANE_WORKFLOWS_ARG "$@" ;;
    --lane-read-limit) take uint LANE_READ_LIMIT "$@" ;;
    --max-turns-hits) take uint MAX_TURNS_HITS "$@" ;;
    --org)
      require_value "$1" "${2:-}"
      is_owner "$2" || {
        printf 'morning-brief: --org requires a GitHub owner name (letters, digits, inner hyphens)\n' >&2
        exit 3
      }
      ORG_ARG="$2"
      ORG_FLAG=1
      ;;
    --enterprise)
      require_value "$1" "${2:-}"
      is_billing_slug "$2" || {
        printf 'morning-brief: --enterprise requires a GitHub enterprise slug (letters, digits, inner hyphens)\n' >&2
        exit 3
      }
      ENTERPRISE_ARG="$2"
      ENTERPRISE_FLAG=1
      ;;
    --subscription)
      take text SUBSCRIPTION_ARG "$@"
      SUBSCRIPTION_FLAG=1
      ;;
    --config-home) take text CONFIG_HOME_ARG "$@" ;;
    --actions-included-minutes) take amount ACTIONS_INCLUDED_MINUTES "$@" ;;
    --actions-included-storage-gb) take amount ACTIONS_INCLUDED_STORAGE_GB "$@" ;;
    --usage-alert-percent) take percent USAGE_ALERT_PERCENT "$@" ;;
    --log-cap-alert-percent) take percent LOG_CAP_ALERT_PERCENT "$@" ;;
    --forecast-alert) take amount FORECAST_ALERT "$@" ;;
    --required-budgets) take text REQUIRED_BUDGETS_ARG "$@" ;;
    --anomaly-alert) take text ANOMALY_ALERT "$@" ;;
    --expiry-days) take uint EXPIRY_DAYS "$@" ;;
    --allowed-collaborators) take text ALLOWED_COLLABORATORS_ARG "$@" ;;
    --workflow-read-limit) take uint WORKFLOW_READ_LIMIT "$@" ;;
    --now) take text NOW_ISO "$@" ;;
    --touch-days)
      take uint TOUCH_DAYS "$@"
      ((TOUCH_DAYS >= 1)) || {
        printf 'morning-brief: --touch-days must be 1 or more\n' >&2
        exit 3
      }
      ;;
    --owner-login) take text OWNER_LOGIN_ARG "$@" ;;
    --lane-identity) take text LANE_IDENTITY_ARG "$@" ;;
    --hold-label) take text HOLD_LABEL "$@" ;;
    --repo-labels-json) take file REPO_LABELS_JSON "$@" ;;
    --counts-json) take file COUNTS_JSON "$@" ;;
    --pr-json) take file PR_JSON "$@" ;;
    --behind-json) take file BEHIND_JSON "$@" ;;
    --decisions-json) take file DECISIONS_JSON "$@" ;;
    --telemetry-json) take file TELEMETRY_JSON "$@" ;;
    --merged-json) take file MERGED_JSON "$@" ;;
    --agent-decided-json) take file AGENT_DECIDED_JSON "$@" ;;
    --stuck-json) take file STUCK_JSON "$@" ;;
    --touch-json) take file TOUCH_JSON "$@" ;;
    --status-json) take file STATUS_JSON "$@" ;;
    --native-status-json) take file NATIVE_STATUS_JSON "$@" ;;
    --lane-runs-json) take file LANE_RUNS_JSON "$@" ;;
    --lane-annotations-json) take file LANE_ANNOTATIONS_JSON "$@" ;;
    --billing-usage-json) take file BILLING_USAGE_JSON "$@" ;;
    --billing-budgets-json) take file BILLING_BUDGETS_JSON "$@" ;;
    --org-scan-json) take file ORG_SCAN_JSON "$@" ;;
    --azure-json) take file AZURE_JSON "$@" ;;
    -*)
      printf 'morning-brief: unknown flag %q (use --help)\n' "$1" >&2
      exit 3
      ;;
    *)
      printf 'morning-brief: unexpected argument %q\n' "$1" >&2
      exit 3
      ;;
  esac
  shift 2
done

have() { command -v "$1" >/dev/null 2>&1; }
have jq || {
  printf 'morning-brief: jq required\n' >&2
  exit 4
}

CONFIG_SOURCES=()
# shellcheck source=plugins/work-items/lib/gh.sh
source "${SCRIPT_DIR%/*/*/*}/lib/gh.sh" || exit 4
# shellcheck source=plugins/work-items/skills/morning-brief/scripts/lib/section-source.sh
source "$SCRIPT_DIR/lib/section-source.sh" || exit 4
config_home() {
  local root
  if [[ -n "$CONFIG_HOME_ARG" ]]; then
    printf '%s' "$CONFIG_HOME_ARG"
    return
  fi
  root="$(git rev-parse --show-toplevel 2>/dev/null)" || return 1
  [[ -n "$root" && "$root" != "$HOME" ]] || return 1
  printf '%s/docs/conventions' "$root"
}
config_layer() {
  local file="$1" out msg
  [[ -f "$file" ]] || return 0
  if [[ -L "$file" ]]; then
    printf 'morning-brief: %s is a symlink; that layer is skipped\n' "$file" >&2
    return 0
  fi
  if ! out="$(awk -f "$SCRIPT_DIR/lib/yaml-subset.awk" "$file" 2>/dev/null)"; then
    msg="$(cut -f2- <<<"$out" | tr '\t' ' ')"
    [[ "$msg" == *[[:cntrl:]]* ]] && printf -v msg '%q' "$msg"
    printf 'morning-brief: %s could not be parsed (%s); that layer is skipped\n' "$file" "$msg" >&2
    return 0
  fi
  CONFIG_SOURCES+=("${file##*/}")
  awk -F'\t' '$1 ~ /^morning_brief\./ { sub(/^morning_brief\./, "", $1); print $1 "\t" $2 }' <<<"$out"
}
binding_decision_label() {
  local out
  [[ -f "$1" && ! -L "$1" ]] || return 0
  out="$(sed -E "s/^( *[\"']?owner-decision[\"']?[[:blank:]]*:)[[:blank:]]+(null|Null|NULL|~)([[:blank:]]+#.*|[[:space:]]*)\$/\1 \"\"/" "$1" |
    awk -f "$SCRIPT_DIR/lib/yaml-subset.awk" 2>/dev/null)" || return 0
  awk -F'\t' '$1 == "tracker.config.role_labels.owner-decision" && $2 !~ /[[:cntrl:]]/ { gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2); print $2; exit }' <<<"$out"
}
CONFIG_TEAM=""
CONFIG_LOCAL=""
CONFIG_DECISION_LABEL=""
if CONFIG_HOME="$(config_home)"; then
  CONFIG_TEAM="$(config_layer "$CONFIG_HOME/work-items.yaml")"
  CONFIG_LOCAL="$(config_layer "$CONFIG_HOME/work-items.local.yaml")"
  CONFIG_DECISION_LABEL="$(binding_decision_label "$CONFIG_HOME/work-items.yaml")"
fi
DECISION_LABEL="${DECISION_LABEL_ARG:-${CONFIG_DECISION_LABEL:-$DEFAULT_DECISION_LABEL}}"
COST_SETTING_LAYERS=()
config_value() {
  local var="$1" key="$2" kind="$3" default="$4" layer value file
  if [[ -n "${!var}" ]]; then
    COST_SETTING_LAYERS+=("$key=${!var} (flag)")
    return
  fi
  for layer in local team; do
    if [[ "$layer" == local ]]; then value="$CONFIG_LOCAL" file="work-items.local.yaml"; else value="$CONFIG_TEAM" file="work-items.yaml"; fi
    if [[ "$kind" == list ]]; then
      value="$(awk -F'\t' -v k="$key" '
        index($1, k ".") == 1 && substr($1, length(k) + 2) ~ /^[0-9]+$/ { printf "%s%s", (n++ ? "," : ""), $2 }
        $1 == k || (index($1, k ".") == 1 && substr($1, length(k) + 2) !~ /^[0-9]+$/) { bad = 1 }
        END { if (bad) printf "\001" }' <<<"$value")"
    else
      value="$(awk -F'\t' -v k="$key" '$1 == k { print $2; found = 1 } index($1, k ".") == 1 { print "\001"; found = 1 } END { if (!found) exit 1 }' <<<"$value")" || continue
    fi
    [[ -n "$value" ]] || continue
    case "$kind" in
      uint) [[ "$value" =~ ^[0-9]+$ ]] ;;
      percent) is_percent "$value" ;;
      owner) is_owner "$value" ;;
      slug) is_billing_slug "$value" ;;
      amount) [[ "$value" =~ ^[0-9]+(\.[0-9]+)?$ ]] ;;
      *) [[ "$value" != *[[:cntrl:]]* ]] ;;
    esac || {
      printf 'morning-brief: %s: morning_brief.%s has an invalid value (%q); the default is used\n' "$file" "$key" "${value//$'\001'/}" >&2
      COST_SETTING_LAYERS+=("$key=default (invalid in $file)")
      printf -v "$var" '%s' "$default"
      return
    }
    [[ "$kind" == uint || "$kind" == percent ]] && value="$((10#$value))"
    COST_SETTING_LAYERS+=("$key=$value ($file)")
    printf -v "$var" '%s' "$value"
    return
  done
  printf -v "$var" '%s' "$default"
}
config_value ORG_ARG org owner ""
ENTERPRISE_ENV="${COST_ENTERPRISE:-}"
COST_ENTERPRISE_ERR=""
if ((ENTERPRISE_FLAG)); then
  config_value ENTERPRISE_ARG enterprise slug ""
elif [[ -n "$ENTERPRISE_ENV" ]]; then
  if is_billing_slug "$ENTERPRISE_ENV"; then
    ENTERPRISE_ARG="$ENTERPRISE_ENV"
    COST_SETTING_LAYERS+=("enterprise=$ENTERPRISE_ARG (env)")
  else
    COST_ENTERPRISE_ERR="${ENTERPRISE_ENV//[[:cntrl:]]/ } is not a GitHub enterprise slug"
    printf 'morning-brief: COST_ENTERPRISE has an invalid value (%q); ignored\n' "$ENTERPRISE_ENV" >&2
  fi
else
  config_value ENTERPRISE_ARG enterprise slug ""
fi
config_value SUBSCRIPTION_ARG subscription text ""
config_value ACTIONS_INCLUDED_MINUTES actions_included_minutes amount ""
config_value ACTIONS_INCLUDED_STORAGE_GB actions_included_storage_gb amount ""
config_value USAGE_ALERT_PERCENT usage_alert_percent percent 50
config_value LOG_CAP_ALERT_PERCENT log_cap_alert_percent percent 50
config_value FORECAST_ALERT forecast_alert amount ""
config_value REQUIRED_BUDGETS_ARG required_budgets list ""
config_value ANOMALY_ALERT anomaly_alert text ""
config_value EXPIRY_DAYS expiry_days uint 30
config_value ALLOWED_COLLABORATORS_ARG allowed_collaborators list ""
config_value WORKFLOW_READ_LIMIT workflow_read_limit uint 300
n_cost_settings=${#COST_SETTING_LAYERS[@]}
config_value LANDED_SAMPLE landed_sample uint 3
LANDED_SETTING="${COST_SETTING_LAYERS[*]:n_cost_settings}"
config_value LANE_WORKFLOWS_CONFIG lane_workflows list ""
config_value LANE_OUTCOME_CONTRACT_REF lane_outcome_contract_ref list ""
COST_SETTING_LAYERS=("${COST_SETTING_LAYERS[@]:0:n_cost_settings}")

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ERR_FILE="$WORK/stderr"

LAST_ERR=""
TRANSPORT="gh"

first_error_line() {
  local out="$1" err="$2" line=""
  line="$(grep -m1 -v '^[[:space:]]*$' "$err" 2>/dev/null)"
  [[ -n "$line" ]] || line="$(jq -r -s 'first(.[] | objects | (.errors[]?.message // .message // empty)) // empty' "$out" 2>/dev/null)"
  line="${line#gh: }"
  printf '%s' "$line"
}

body_error() {
  jq -r -s '
    [ .. | objects
      | select(has("errors") or (has("message") and has("documentation_url")))
      | (.errors[]?.message // .message) ]
    | first // empty
  ' "$1" 2>/dev/null
}

gh_read() {
  local out="$1"
  shift
  LAST_ERR=""
  : >"$ERR_FILE"
  gh "$@" >"$out" 2>"$ERR_FILE"
  local rc=$?
  if ((rc != 0)); then
    LAST_ERR="$(first_error_line "$out" "$ERR_FILE")"
    [[ -n "$LAST_ERR" ]] || LAST_ERR="gh exited $rc"
    ((rc == 75)) && LAST_ERR="GitHub rate limit, retry after the cool-down: $LAST_ERR"
    return 1
  fi
  local body_err
  body_err="$(body_error "$out")"
  if [[ -n "$body_err" ]]; then
    LAST_ERR="$body_err"
    return 1
  fi
  return 0
}

graphql_blocked() {
  grep -qi 'GraphQL is not available from Claude Code sessions' <<<"$1"
}

gql_or_rest() {
  local out="$1" gql_fn="$2" rest_fn="$3"
  if [[ "$TRANSPORT" == "gh" ]]; then
    "$gql_fn" "$out" && return 0
    graphql_blocked "$LAST_ERR" || return 1
    TRANSPORT="rest"
  fi
  "$rest_fn" "$out"
}

urlencode() { jq -rn --arg s "$1" '$s | @uri'; }

rest_paginate_array() {
  local out="$1"
  shift
  gh_read "$WORK/page" api --paginate "$@" || return 1
  jq -s '[ .[][] ]' "$WORK/page" >"$out" 2>/dev/null || {
    LAST_ERR="could not parse REST response"
    return 1
  }
}

register_section_source queues "$COUNTS_JSON" "" "" any
configure_section_live queues 0 --counts-json "could not parse the queue counts" ""

register_section_source merge-ready "$PR_JSON" fetch_prs_gql fetch_prs_rest array
configure_section_live merge-ready 0 --pr-json "could not parse the PR list" ""

register_section_source decisions "$DECISIONS_JSON" fetch_decisions_gql fetch_decisions_rest array
configure_section_live decisions 0 --decisions-json "could not parse the decision issues" ""

register_section_source telemetry "$TELEMETRY_JSON" fetch_telemetry_gql fetch_telemetry_rest array-or-null
configure_section_live telemetry 0 --telemetry-json "could not parse the telemetry comments" ""

register_section_source stranded "$MERGED_JSON" fetch_stranded_gql "" merged-pages
configure_section_live stranded 1 --merged-json "could not parse the merged-PR pages" \
  "review threads need GraphQL, which this session does not serve"

register_section_source landed "$MERGED_JSON" fetch_landed_gql "" merged-pages
configure_section_live landed 2 --merged-json "could not parse the merged-PR pages" \
  "the merged-PR read needs GraphQL, which this session does not serve"

register_section_source stuck "$STUCK_JSON" "" "" object
configure_section_live stuck 1 --stuck-json "--stuck-json is not an object mapping each label to its search pages" ""

register_section_source agent-decided "$AGENT_DECIDED_JSON" fetch_agent_decided_live "" object
configure_section_live agent-decided 1 --agent-decided-json "--agent-decided-json is not an object {laneIdentity, pages}" \
  "label events need GraphQL, which this session does not serve"

register_section_source touches "$TOUCH_JSON" fetch_touches_live "" object
configure_section_live touches 1 --touch-json "--touch-json is not an object {owner, laneIdentity, pages}" \
  "timeline events need GraphQL, which this session does not serve"

register_section_source lanes "$LANE_RUNS_JSON" "" fetch_lanes_live object
configure_section_live lanes 2 --lane-runs-json "--lane-runs-json is not an object" ""

LABELS_CAPPED=0
fetch_repo_labels_gql() {
  gh_read "$WORK/labels.raw" label list "${REPO_ARGS[@]}" --limit "$LABEL_LIMIT" --json name -q '.[].name' || return 1
  tr -d '\r' <"$WORK/labels.raw" | jq -R -s 'split("\n") | map(select(length > 0))' >"$WORK/labels.all" || {
    LAST_ERR="could not parse the label list"
    return 1
  }
  if (($(jq 'length' "$WORK/labels.all") >= LABEL_LIMIT)); then
    LABELS_CAPPED=1
    LAST_ERR="label inventory reached its $LABEL_LIMIT-label cap"
    return 1
  fi
  jq 'unique' "$WORK/labels.all" >"$1"
}

fetch_repo_labels_rest() {
  rest_paginate_array "$WORK/labels.rest" "repos/$REPO/labels?per_page=100" || return 1
  jq '[ .[].name ] | unique' "$WORK/labels.rest" >"$1"
}

fetch_repo_label_names() {
  local out="$1"
  if [[ -n "$REPO_LABELS_JSON" ]]; then
    jq -e 'type == "array"' "$REPO_LABELS_JSON" >/dev/null 2>&1 || {
      LAST_ERR="--repo-labels-json is not an array"
      return 1
    }
    jq '[ .[] | if type == "string" then . else .name end ] | unique' "$REPO_LABELS_JSON" >"$out" 2>/dev/null || {
      LAST_ERR="--repo-labels-json could not be parsed"
      return 1
    }
    return 0
  fi
  [[ -n "$REPO" ]] || {
    LAST_ERR="no repo resolved"
    return 1
  }
  gql_or_rest "$out" fetch_repo_labels_gql fetch_repo_labels_rest
}

label_exists_in_repo() {
  local label="$1" names_file="$2"
  jq -e --arg l "$label" 'index($l) != null' "$names_file" >/dev/null 2>&1
}

if section_needs_live decisions && [[ -n "$REPO_LABELS_JSON" ]]; then
  if fetch_repo_label_names "$WORK/probe-labels.json"; then
    label_exists_in_repo "$DECISION_LABEL" "$WORK/probe-labels.json" || disable_section_live decisions
  fi
fi
ANY_LIVE=0
any_section_needs_live && ANY_LIVE=1
if ((ANY_LIVE)) && ! gh_present; then
  printf 'morning-brief: gh required for live queries (pass fixtures to run offline)\n' >&2
  exit 4
fi

repo_from_git_remote() {
  local url
  url="$(git remote get-url origin 2>/dev/null | tr -d '\r')" || return 1
  [[ -n "$url" ]] || return 1
  url="${url%.git}"
  url="${url%/}"
  case "$url" in
    *github.com[:/]*)
      url="${url##*github.com[:/]}"
      ;;
    *) return 1 ;;
  esac
  [[ "$url" == */* && "$url" != */*/* ]] || return 1
  printf '%s' "$url"
}

if [[ -z "$REPO" ]] && ((ANY_LIVE)); then
  if gh_read "$WORK/repo" repo view --json nameWithOwner -q .nameWithOwner; then
    REPO="$(tr -d '\r' <"$WORK/repo")"
    REPO_SOURCE="gh repo view"
  fi
  if [[ -z "$REPO" ]]; then
    graphql_blocked "$LAST_ERR" && TRANSPORT="rest"
    if REPO="$(repo_from_git_remote)"; then
      REPO_SOURCE="git remote"
    else
      printf 'morning-brief: could not resolve owner/repo (run inside a checkout with a GitHub origin remote, or pass --repo)\n' >&2
      [[ -n "$LAST_ERR" ]] && printf 'morning-brief: gh repo view: %s\n' "$LAST_ERR" >&2
      exit 4
    fi
  fi
fi
REPO_ARGS=()
if [[ -n "$REPO" ]]; then
  REPO_ARGS=(--repo "$REPO")
fi

to_epoch() {
  local s="$1" e fmt
  # portability-ok: GNU-first of the dual-dialect ladder
  e="$(date -u -d "$s" +%s 2>/dev/null)" && {
    printf '%s' "$e"
    return
  }
  for fmt in '%Y-%m-%dT%H:%MZ' '%Y-%m-%dT%H:%M:%SZ' '%Y-%m-%dT%H:%M:%S' '%Y-%m-%dT%H:%M'; do
    e="$(TZ=UTC date -j -f "$fmt" "$s" +%s 2>/dev/null)" && {
      printf '%s' "$e"
      return
    }
  done
}

from_epoch() {
  local e="$1" out
  # portability-ok: GNU-first of the dual-dialect ladder
  out="$(date -u -d "@$e" '+%Y-%m-%dT%H:%MZ' 2>/dev/null)" && {
    printf '%s' "$out"
    return
  }
  out="$(date -u -r "$e" '+%Y-%m-%dT%H:%MZ' 2>/dev/null)" && {
    printf '%s' "$out"
    return
  }
  date -u '+%Y-%m-%dT%H:%MZ'
}

utc_stamp() { printf '%s UTC' "$(from_epoch "$1")"; }

if [[ -n "$NOW_ISO" ]]; then
  NOW_EPOCH="$(to_epoch "$NOW_ISO")"
  [[ -n "$NOW_EPOCH" ]] || {
    printf 'morning-brief: could not parse --now value: %s\n' "$NOW_ISO" >&2
    exit 3
  }
else
  NOW_EPOCH="$(date -u +%s)"
fi

fmt_age() {
  local secs="$1"
  if ((secs < 0)); then
    printf 'future'
    return
  fi
  local d=$((secs / 86400)) h=$(((secs % 86400) / 3600)) m=$(((secs % 3600) / 60))
  if ((d > 0)); then
    printf '%dd %dh' "$d" "$h"
  elif ((h > 0)); then
    printf '%dh %dm' "$h" "$m"
  else
    printf '%dm' "$m"
  fi
}

resolve_queue_labels() {
  QUEUE_LABELS=()
  if [[ -n "$QUEUE_LABELS_ARG" ]]; then
    local part _parts
    IFS=',' read -ra _parts <<<"$QUEUE_LABELS_ARG"
    for part in "${_parts[@]}"; do
      part="${part#"${part%%[![:space:]]*}"}"
      part="${part%"${part##*[![:space:]]}"}"
      [[ -n "$part" ]] && QUEUE_LABELS+=("$part")
    done
  else
    local label
    for label in "${DEFAULT_QUEUE_LABELS[@]}"; do
      [[ "$label" == "$DEFAULT_DECISION_LABEL" ]] && label="${CONFIG_DECISION_LABEL:-$label}"
      QUEUE_LABELS+=("$label")
    done
  fi
}

resolve_queue_labels

STUCK_LABELS=("${QUEUE_LABELS[@]}")

SECTIONS_TOTAL=11
UNREADABLE=0
UNREADABLE_NAMES=()

unreadable() {
  UNREADABLE=$((UNREADABLE + 1))
  UNREADABLE_NAMES+=("$1")
  echo "  UNREADABLE: ${2:-data source failed}"
  echo
}

partial_labels() {
  local list
  printf -v list '%s, ' "${@:2}"
  echo "  PARTIAL: ${list%, }: $1"
}

fetch_pipeline() {
  [[ -f "$WORK/pipeline.yaml" ]] && return 0
  gh_read "$WORK/pipeline.raw" api -H 'Accept: application/vnd.github.raw' "repos/$REPO/contents/docs/conventions/pr-pipeline.yaml" || {
    [[ "$LAST_ERR" == *"Not Found"* || "$LAST_ERR" == *"HTTP 404"* ]] || return 1
    : >"$WORK/pipeline.raw"
  }
  mv "$WORK/pipeline.raw" "$WORK/pipeline.yaml"
}

STATUS_MODEL=""
status_model() {
  [[ -n "$STATUS_MODEL" ]] && return 0
  if [[ -n "$STATUS_JSON" ]]; then
    jq -c 'if type == "object" and has("model") then .model else error end' "$STATUS_JSON" >"$WORK/status.model" 2>/dev/null || {
      LAST_ERR="$(body_error "$STATUS_JSON")"
      LAST_ERR="${LAST_ERR:-"--status-json is not an object {model, pages}"}"
      return 1
    }
  else
    fetch_pipeline || {
      LAST_ERR="Work status model (docs/conventions/pr-pipeline.yaml): $LAST_ERR"
      return 1
    }
    awk -f "$SCRIPT_DIR/lib/yaml-subset.awk" "$WORK/pipeline.yaml" >"$WORK/pipeline.flat" 2>/dev/null || {
      LAST_ERR="docs/conventions/pr-pipeline.yaml could not be parsed"
      return 1
    }
    jq -R -n -c '
      reduce (inputs | split("\t") | select(.[0] | startswith("models.issue-status.")))
        as $r ({}; setpath($r[0] | ltrimstr("models.issue-status.") | split("."); $r[1]))
      | if has("field-id") then
          (if has("labels") then .labels |= map_values([to_entries[] | .value])
           elif (.options | type == "object") then .labels = (.options | to_entries | map({key: .value, value: [.value]}) | from_entries)
           else . end)
          | reduce ("hold-states", "order") as $k (.; if has($k) then .[$k] |= [to_entries[] | .value] else . end)
        else null end
    ' "$WORK/pipeline.flat" >"$WORK/status.model"
  fi
  jq -e '. == null or ((.["field-id"] | tostring | test("^[1-9][0-9]*$")) and (.options | type == "object")
    and (.labels | type == "object" and all(.[]; type == "array"))
    and all(.["hold-states"], .order; . == null or (type == "array" and all(.[]; type == "string")))
    and (.["ready-state"] | . == null or type == "string"))' "$WORK/status.model" >/dev/null 2>&1 || {
    LAST_ERR="the Work status model (models.issue-status) is malformed"
    return 1
  }
  STATUS_MODEL="$(cat "$WORK/status.model")"
}

# shellcheck disable=SC2016  # jq program, not shell
STATUS_DEFS='
  def fold: ascii_downcase;
  def holds: $m["hold-states"] // [] | if length == 0 then ["needs-human", "needs-owner-decision", "needs-reporter-info", "needs-spec"] else . end;
  def ready: $m["ready-state"] // "" | if . == "" then "agent-ready" else . end;
  def mapped: if . == null or IN($m.options[]) then . else error("Work status `\(.)` is no option of the model") end;
  def status_label($state): $m.labels[if $state == null then ($m.order // [] | last // "needs-triage") else $state end][0];
  def effective($state):
    ([$m.labels | to_entries[] | .value[] | fold]) as $mapped
    | [ .[] | select(fold | IN($mapped[]) | not) ] as $kept
    | status_label($state) as $label
    | if $label == null then $kept else $kept + [$label] end;
  def state_since($state; $created):
    [ .[]? | select(.issueField.fullDatabaseId == ($m["field-id"] | tostring) and .createdAt != null)
      | {at: .createdAt,
         to: (if .__typename == "IssueFieldRemovedEvent" then null elif .__typename == "IssueFieldChangedEvent" then .newValue else .value end | mapped)} ]
    | ([ .[] | select(.to == $state) | .at ] | max) // (if $state == null then $created else null end);
  def synthetic:
    reduce (.[]? | select(.issueField.fullDatabaseId == ($m["field-id"] | tostring))) as $e ({held: null, out: []};
      (if $e.__typename == "IssueFieldRemovedEvent" then null elif $e.__typename == "IssueFieldChangedEvent" then $e.newValue else $e.value end | mapped) as $to
      | .out += [{at: $e.createdAt, actor: $e.actor,
                  from: (if $e.__typename == "IssueFieldChangedEvent" then $e.previousValue | mapped else .held end), to: $to}]
      | .held = $to)
    | .out[]
    | select(.actor.__typename != "Bot" or $m["field-events-since"] == null
             or (.at | fromdateiso8601) >= ($m["field-events-since"] | fromdateiso8601))
    | . as $e
    | (["UnlabeledEvent", $e.from], ["LabeledEvent", $e.to])
    | select(.[1] != null and .[1] != ready and $m.labels[.[1]][0] != null)
    | {__typename: .[0], createdAt: $e.at, actor: {login: ($e.actor.login // "")}, label: {name: $m.labels[.[1]][0]}};
'

STATUS_PAGE_LIMIT=20
STATUS_FIELD_EVENTS='nodes { __typename
          ... on IssueFieldAddedEvent { createdAt value actor { __typename login } issueField { ...status } }
          ... on IssueFieldChangedEvent { createdAt previousValue newValue actor { __typename login } issueField { ...status } }
          ... on IssueFieldRemovedEvent { createdAt actor { __typename login } issueField { ...status } } }'
STATUS_EVENT_TYPES='[ISSUE_FIELD_ADDED_EVENT, ISSUE_FIELD_CHANGED_EVENT, ISSUE_FIELD_REMOVED_EVENT]'
STATUS_FRAGMENT='fragment status on IssueFields { ... on IssueFieldSingleSelect { fullDatabaseId } }'
# shellcheck disable=SC2016  # GraphQL variables bound by -f, which MUST reach the server unexpanded
STATUS_QUERY='
    query($owner:String!, $name:String!, $endCursor:String) {
      repository(owner:$owner, name:$name) {
        issues(states:OPEN, first:50, after:$endCursor) {
          pageInfo { hasNextPage endCursor }
          nodes {
            number title url createdAt
            subIssuesSummary { total completed }
            labels(first:100) { nodes { name } }
            issueFieldValues(first:25) {
              pageInfo { hasNextPage }
              nodes { ... on IssueFieldSingleSelectValue { name optionId field { ...status ... on IssueFieldSingleSelect { options { id fullDatabaseId } } } } }
            }
            labelEvents: timelineItems(itemTypes:[LABELED_EVENT], last:100) { nodes { __typename ... on LabeledEvent { createdAt label { name } } } }
            fieldEvents: timelineItems(itemTypes:'"$STATUS_EVENT_TYPES"', last:100) { '"$STATUS_FIELD_EVENTS"' }
          }
        }
      }
    }
    '"$STATUS_FRAGMENT"

fetch_status_pages() {
  local out="$1" cursor="" pages=0 args
  : >"$out"
  while :; do
    args=(api graphql -f query="$STATUS_QUERY" -f owner="${REPO%%/*}" -f name="${REPO#*/}")
    [[ -n "$cursor" ]] && args+=(-f endCursor="$cursor")
    gh_read "$WORK/status.page" "${args[@]}" || return 1
    cat "$WORK/status.page" >>"$out"
    pages=$((pages + 1))
    cursor="$(jq -r '.data.repository.issues.pageInfo | if .hasNextPage != true then "" elif .endCursor == null then "!" else .endCursor end' \
      "$WORK/status.page" 2>/dev/null)" || {
      LAST_ERR="could not parse a Work status page"
      return 1
    }
    [[ "$cursor" != "!" ]] || {
      LAST_ERR="a Work status page reported more issues but no cursor to them"
      return 1
    }
    [[ -n "$cursor" ]] || return 0
    ((pages >= STATUS_PAGE_LIMIT)) && return 0
  done
}

STATUS_STATE=""
STATUS_VIA=""
STATUS_CAPPED=0
status_items_rest() {
  local pages="$WORK/status.rest" page=1 page_len url
  printf '[]\n' >"$pages"
  while :; do
    url="repos/$REPO/issues?state=open&per_page=100"
    ((page > 1)) && url+="&page=$page"
    gh_read "$WORK/status.page" api -H "X-GitHub-Api-Version: 2026-03-10" "$url" || {
      LAST_ERR="Work status: $LAST_ERR"
      return 1
    }
    if ! page_len="$(jq -e 'if type == "array" then length else error end' "$WORK/status.page" 2>/dev/null)" ||
      ! jq -cs '.[0] + [.[1][] | select(has("pull_request") | not)]' "$pages" "$WORK/status.page" >"$pages.next" 2>/dev/null; then
      LAST_ERR="Work status: could not parse the open-issue pages"
      return 1
    fi
    mv "$pages.next" "$pages"
    ((page_len == 100)) || break
    if ((page * 2 >= STATUS_PAGE_LIMIT)); then
      STATUS_CAPPED=1
      break
    fi
    page=$((page + 1))
  done
  jq -c --argjson m "$STATUS_MODEL" "$STATUS_DEFS"'
    ($m["field-id"] | tostring) as $f
    | ([ .[] | select(has("issue_field_values") | not) | .number ][0]) as $bare
    | if $bare != null then error("#\($bare): the open-issue listing carries no issue_field_values") else . end
    | if length > 0 and all(.[]; all(.issue_field_values[]; (.issue_field_id | tostring) != $f))
      then error("no open issue carries a value of Work status field \($f); check models.issue-status.field-id") else . end
    | .[] | . as $n
    | (try ([ .issue_field_values[] | select((.issue_field_id | tostring) == $f) | .single_select_option
              | $m.options[.id | tostring] // error("Work status option \(.id) (`\(.name)`) is no option of the model") ][0]
            | mapped)
       catch error("#\($n.number): \(.)")) as $v
    | {number, title: ((.title // "") | gsub("[\\r\\n]+"; " ")), url: .html_url,
       parent: ((.sub_issues_summary.total // 0) > (.sub_issues_summary.completed // 0)),
       labels: ([.labels[]?.name] | effective($v)), status: status_label($v), since: null, events: []}
  ' "$pages" >"$WORK/status.items" 2>"$WORK/status.err" || {
    local err
    err="$(sed -n 's/^jq: error ([^)]*): //p' "$WORK/status.err" | head -n1)"
    LAST_ERR="Work status: ${err:-could not parse the open-issue pages}"
    return 1
  }
  STATUS_STATE=ok STATUS_VIA=rest
}

status_items() {
  [[ -n "$STATUS_STATE" ]] && return 0
  local pages="$WORK/status.pages"
  status_model || return 1
  if [[ "$STATUS_MODEL" == null ]]; then
    STATUS_STATE=none
    return 0
  fi
  if [[ -n "$STATUS_JSON" ]]; then
    jq -c '.pages // []' "$STATUS_JSON" >"$pages"
  elif [[ "$TRANSPORT" == rest ]]; then
    status_items_rest
    return
  elif ! fetch_status_pages "$pages"; then
    graphql_blocked "$LAST_ERR" || {
      LAST_ERR="Work status: $LAST_ERR"
      return 1
    }
    TRANSPORT=rest
    status_items_rest
    return
  fi
  local err
  err="$(body_error "$pages")"
  [[ -z "$err" ]] || {
    LAST_ERR="Work status: $err"
    return 1
  }
  jq -s -e '[ .. | objects | select(has("data")) | .data.repository.issues | objects ] | length > 0' "$pages" >/dev/null 2>&1 || {
    LAST_ERR="Work status: could not parse the open-issue pages"
    return 1
  }
  jq -s -e '[ .. | objects | select(has("data")) | .data.repository.issues.pageInfo.hasNextPage ] | last == true' "$pages" >/dev/null 2>&1 &&
    STATUS_CAPPED=1
  jq -s -c --argjson m "$STATUS_MODEL" "$STATUS_DEFS"'
    ($m["field-id"] | tostring) as $f
    | [ .. | objects | select(has("data")) | .data.repository.issues.nodes[]? | select(type == "object" and .number != null) ]
    | unique_by(.number)
    | if length > 0 and all(.[]; all(.issueFieldValues.nodes[]?; (.field.fullDatabaseId? | tostring) != $f))
      then error("no open issue carries a value of Work status field \($f); check models.issue-status.field-id") else . end
    | .[] | . as $n
    | (try ([ .issueFieldValues.nodes[]? | select((.field.fullDatabaseId? | tostring) == $f) | . as $o
              | ([.field.options[]? | select(.id == $o.optionId) | .fullDatabaseId // empty | tostring][0]) as $id
              | $m.options[$id // ""] // error("Work status option \($id // $o.optionId) (`\($o.name)`) is no option of the model") ][0]
            | mapped)
       catch error("#\($n.number): \(.)")) as $v
    | if $v == null and .issueFieldValues.pageInfo.hasNextPage == true
      then error("#\(.number): Work status is not among its first 25 field values") else . end
    | {number, title: ((.title // "") | gsub("[\\r\\n]+"; " ")), url,
       parent: ((.subIssuesSummary.total // 0) > (.subIssuesSummary.completed // 0)),
       labels: ([.labels.nodes[]?.name] | effective($v)),
       status: status_label($v),
       since: (.fieldEvents.nodes | try state_since($v; $n.createdAt) catch error("#\($n.number): \(.)")),
       events: [.labelEvents.nodes[]? | select(.createdAt != null)]}
  ' "$pages" >"$WORK/status.items" 2>"$WORK/status.err" || {
    err="$(sed -n 's/^jq: error ([^)]*): //p' "$WORK/status.err" | head -n1)"
    LAST_ERR="Work status: ${err:-could not parse the open-issue pages}"
    return 1
  }
  STATUS_STATE=ok
}

status_with_label() {
  jq -c --arg l "$1" 'select(any(.labels[]; ascii_downcase == ($l | ascii_downcase)))' "$WORK/status.items"
}

count_label_gql() {
  gh_read "$WORK/count.raw" issue list "${REPO_ARGS[@]}" --state open --label "$2" \
    --limit "$COUNT_LIMIT" --json number,subIssuesSummary \
    -q '"\(length) \(map(select((.subIssuesSummary.total // 0) > (.subIssuesSummary.completed // 0))) | length)"' || return 1
  tr -d '\r' <"$WORK/count.raw" >"$1"
}

count_label_rest() {
  rest_paginate_array "$WORK/count.rest" \
    "repos/$REPO/issues?state=open&per_page=100&labels=$(urlencode "$2")" || return 1
  jq -r '[ .[] | select(has("pull_request") | not) ]
    | "\(length) \(map(select((.sub_issues_summary.total // 0) > (.sub_issues_summary.completed // 0))) | length)"' \
    "$WORK/count.rest" >"$1"
}

SEARCH_ZERO_NOTE="the search read 0 and the REST issue listing did not confirm it"
search_zero_unconfirmed() {
  count_label_rest "$WORK/count.check" "$1" || return 0
  [[ "${2:-}" == prs ]] && jq '[ .[] | select(has("pull_request")) ] | length' "$WORK/count.rest" >"$WORK/count.check"
  local total=""
  read -r total _ <"$WORK/count.check"
  [[ "$total" != "0" ]]
}

NATIVE_STATUS_PAGE_LIMIT=10
native_unreadable() { echo "  UNREADABLE: native statuses: ${1:-data source failed}"; }

native_not_enrolled() {
  [[ "$LAST_ERR" != *"rate limit"* ]] || return 1
  [[ "$LAST_ERR" == *"Not Found"* || "$LAST_ERR" == *"HTTP 404"* || "$LAST_ERR" == *"HTTP 403"* ]]
}

print_native_statuses() {
  local defs_file="$WORK/native-defs.json" issues_file="$WORK/native-issues.json" capped=0 partial=""
  if [[ -n "$NATIVE_STATUS_JSON" ]]; then
    if jq -e 'type == "object" and has("issues")' "$NATIVE_STATUS_JSON" >/dev/null 2>&1; then
      if ! jq -c '.statuses // []' "$NATIVE_STATUS_JSON" >"$defs_file" 2>/dev/null ||
        ! jq -c '.issues // []' "$NATIVE_STATUS_JSON" >"$issues_file" 2>/dev/null; then
        native_unreadable "--native-status-json could not be parsed"
        return 0
      fi
      jq -e '.capped == true' "$NATIVE_STATUS_JSON" >/dev/null 2>&1 && capped=1
    elif jq -e 'type == "array"' "$NATIVE_STATUS_JSON" >/dev/null 2>&1; then
      printf '[]\n' >"$defs_file"
      cp "$NATIVE_STATUS_JSON" "$issues_file"
    else
      native_unreadable "--native-status-json is neither an object {statuses, issues} nor an array"
      return 0
    fi
  elif [[ -n "$COUNTS_JSON" || -z "$REPO" ]]; then
    return 0
  else
    gh_read "$defs_file" api "repos/$REPO/planning-statuses" || {
      native_not_enrolled || native_unreadable "$LAST_ERR"
      return 0
    }
    jq -e 'type == "array"' "$defs_file" >/dev/null 2>&1 || {
      native_unreadable "could not parse the planning-statuses response"
      return 0
    }
    jq -e 'length > 0' "$defs_file" >/dev/null 2>&1 || return 0
    local page=1 page_len url
    printf '[]\n' >"$issues_file"
    while :; do
      url="repos/$REPO/issues?state=open&per_page=100"
      ((page > 1)) && url+="&page=$page"
      if ! gh_read "$WORK/native.page" api "$url"; then
        :
      elif ! page_len="$(jq -e 'if type == "array" then length else error end' "$WORK/native.page" 2>/dev/null)" ||
        ! jq -cs '.[0] + [.[1][] | select(has("pull_request") | not) | {number, status: (.status // null), sub_issues_summary: (.sub_issues_summary // null)}]' \
          "$issues_file" "$WORK/native.page" >"$issues_file.next" 2>/dev/null; then
        LAST_ERR="could not parse open-issue page $page"
      fi
      if [[ -n "$LAST_ERR" ]]; then
        ((page == 1)) && {
          native_unreadable "$LAST_ERR"
          return 0
        }
        partial="the native-status open-issue read failed at page $page ($LAST_ERR); counts may be low"
        break
      fi
      mv "$issues_file.next" "$issues_file"
      ((page_len == 100)) || break
      if ((page >= NATIVE_STATUS_PAGE_LIMIT)); then
        capped=1
        break
      fi
      page=$((page + 1))
    done
  fi
  local out
  out="$(jq -r --slurpfile defs "$defs_file" '
    [ .[] | select(has("pull_request") | not)
      | {status: (if (.status | type) == "object" and (.status.name | type) == "string" and (.status.name | length) > 0
                  then .status.name
                  elif (.status | type) == "string" and (.status | length) > 0 then .status
                  else null end),
        parent: ((.sub_issues_summary.total // 0) > (.sub_issues_summary.completed // 0))} ] as $items
    | ([ $items[] | select(.status != null) ] | length) as $non_null
    | if $non_null == 0 then empty
      else
        (reduce (($defs[0] // [])[] | .name // empty) as $n ([]; if index($n) then . else . + [$n] end)) as $ordered
        | ([ $items[] | .status | select(. != null) ] | unique) as $seen
        | ($ordered + [ $seen[] | select(. as $s | ($ordered | index($s)) | not) ]) as $names
        | (reduce $names[] as $name ([];
            ([ $items[] | select(.status == $name) ]) as $m
            | ($m | length) as $total
            | if $total == 0 then .
              else
                ([ $m[] | select(.parent == true) ] | length) as $parents
                | ($total - $parents) as $leaf
                | . + [{name: $name, text: (if $parents > 0 then "\($leaf) (+\($parents) with open sub-issues)" else "\($leaf)" end)}]
              end)) as $rows
        | ([ $items[] | select(.status == null) ]) as $unset_m
        | ($unset_m | length) as $unset_total
        | ([ $unset_m[] | select(.parent == true) ] | length) as $unset_parents
        | ($unset_total - $unset_parents) as $unset_leaf
        | ($rows + (if $unset_total > 0 then [{name: "unset", text: (if $unset_parents > 0 then "\($unset_leaf) (+\($unset_parents) with open sub-issues)" else "\($unset_leaf)" end)}] else [] end))
        | .[] | "\(.name)\t\(.text)"
      end
  ' "$issues_file" 2>/dev/null)" || {
    native_unreadable "could not tally the open issues by native status"
    return 0
  }
  [[ -n "$out" ]] || {
    [[ -z "$partial" ]] || echo "  PARTIAL: $partial"
    return 0
  }
  echo "  Native statuses (open):"
  local sname stext
  while IFS=$'\t' read -r sname stext; do
    [[ -n "$sname" ]] || continue
    printf '    %-22s %s\n' "$sname" "$stext"
  done <<<"$out"
  ((capped)) && echo "  PARTIAL: the native-status open-issue read reached its $((NATIVE_STATUS_PAGE_LIMIT * 100))-issue cap; counts may be low"
  [[ -z "$partial" ]] || echo "  PARTIAL: $partial"
}

print_queues() {
  echo "== Queues (open issues per label) =="
  local labels_to_show=() label n labels_available=0
  if [[ -n "$REPO_LABELS_JSON" || (-z "$COUNTS_JSON" && -n "$REPO") ]]; then
    if fetch_repo_label_names "$WORK/labels.json"; then
      labels_available=1
    fi
  fi
  if [[ -n "$STATUS_JSON" || (-z "$COUNTS_JSON" && -n "$REPO") ]]; then
    status_items || true
  fi
  if ((labels_available)); then
    for label in "${QUEUE_LABELS[@]}"; do
      label_exists_in_repo "$label" "$WORK/labels.json" && labels_to_show+=("$label")
    done
    STUCK_LABELS=()
    ((${#labels_to_show[@]})) && STUCK_LABELS=("${labels_to_show[@]}")
    [[ "$STATUS_STATE" == ok ]] && labels_to_show=("${QUEUE_LABELS[@]}")
    if ((${#labels_to_show[@]} == 0)); then
      echo "  no queue labels found in this repo (nothing to report)"
      if [[ -z "$QUEUE_LABELS_ARG" ]]; then
        echo "  defaults: ${DEFAULT_QUEUE_LABELS[*]} — pass --queue-labels to customize"
      else
        echo "  pinned: ${QUEUE_LABELS[*]}"
      fi
      print_native_statuses
      echo
      return
    fi
  else
    labels_to_show=("${QUEUE_LABELS[@]}")
  fi
  local rows=() capped=() unavailable=() via_list via_rest total parents
  if [[ -n "$STATUS_JSON" || (-z "$COUNTS_JSON" && -n "$REPO") ]]; then
    status_items || {
      unreadable queues "$LAST_ERR"
      return
    }
  fi
  for label in "${labels_to_show[@]}"; do
    via_list=0 total="" parents=0
    if [[ "$STATUS_STATE" == ok ]]; then
      read -r total parents < <(status_with_label "$label" | jq -rs '"\(length) \(map(select(.parent == true)) | length)"')
    elif [[ -n "$COUNTS_JSON" ]]; then
      total="$(jq -r --arg l "$label" 'if type == "object" then (.[$l] // 0) else 0 end' "$COUNTS_JSON" 2>/dev/null)"
    else
      via_rest=0
      if [[ "$TRANSPORT" == "gh" ]]; then
        if count_label_gql "$WORK/count" "$label"; then
          via_list=1
        elif graphql_blocked "$LAST_ERR"; then
          TRANSPORT="rest"
        elif [[ "$LAST_ERR" == *"Unknown JSON field"* ]]; then
          via_rest=1
        else
          unreadable queues "$label: $LAST_ERR"
          return
        fi
      fi
      if [[ "$TRANSPORT" == "rest" ]] || ((via_rest)); then
        count_label_rest "$WORK/count" "$label" || {
          unreadable queues "$label: $LAST_ERR"
          return
        }
      fi
      read -r total parents <"$WORK/count"
    fi
    [[ "$total" =~ ^[0-9]+$ && "$parents" =~ ^[0-9]+$ ]] || {
      unreadable queues "$label: count not numeric"
      return
    }
    n=$((total - parents))
    if ((via_list && total >= COUNT_LIMIT)); then
      capped+=("$label")
      n="$n+"
    elif ((via_list && total == 0)) && search_zero_unconfirmed "$label"; then
      unavailable+=("$label")
      n="count unavailable"
    fi
    ((parents)) && n="$n (+$parents with open sub-issues)"
    rows+=("$(printf '  %-24s %s' "$label" "$n")")
  done
  printf '%s\n' "${rows[@]}"
  ((LABELS_CAPPED)) && echo "  PARTIAL: the label inventory reached its $LABEL_LIMIT-label cap; rows are not filtered to labels that exist"
  ((${#capped[@]})) && partial_labels "count reached the $COUNT_LIMIT-issue read cap; the true count may be higher" "${capped[@]}"
  ((${#unavailable[@]})) && partial_labels "count unavailable: $SEARCH_ZERO_NOTE" "${unavailable[@]}"
  ((STATUS_CAPPED)) && echo "  PARTIAL: the open-issue read reached its $((STATUS_PAGE_LIMIT * 50))-issue cap; counts may be low"
  print_native_statuses
  echo
}

STUCK_PAGE_LIMIT=10 # GitHub search returns at most 1,000 results: https://docs.github.com/en/graphql/reference/search#search
fetch_search_gql() {
  local out="$1" query="$2" search="$3" what="$4" cursor="" args pages=0
  : >"$out"
  while :; do
    args=(api graphql -f query="$query" -f search="$search")
    [[ -n "$cursor" ]] && args+=(-f endCursor="$cursor")
    gh_read "$WORK/search.page" "${args[@]}" || return 1
    cat "$WORK/search.page" >>"$out"
    pages=$((pages + 1))
    cursor="$(jq -r '
      .data.search.pageInfo
      | if .hasNextPage != true then ""
        elif .endCursor == null then "!"
        else .endCursor end
    ' "$WORK/search.page" 2>/dev/null)" || {
      LAST_ERR="could not parse a $what page"
      return 1
    }
    [[ "$cursor" != "!" ]] || {
      LAST_ERR="a $what page reported more results but no cursor to them"
      return 1
    }
    [[ -n "$cursor" ]] || return 0
    ((pages >= STUCK_PAGE_LIMIT)) && return 0
  done
}

fetch_stuck_label_gql() {
  fetch_search_gql "$1" "$STUCK_QUERY" "repo:$REPO is:open ${3:-}label:\"${2//\"/\\\"}\"" stuck-item
}

# shellcheck disable=SC2016  # $search/$endCursor are GraphQL variables bound by -f, and MUST reach the server unexpanded
STUCK_QUERY='
    query($search:String!, $endCursor:String) {
      search(query:$search, type:ISSUE, first:100, after:$endCursor) {
        issueCount
        pageInfo { hasNextPage endCursor }
        nodes {
          __typename
          ... on Issue {
            number title
            timelineItems(itemTypes:[LABELED_EVENT], last:100) { nodes { ... on LabeledEvent { createdAt label { name } } } }
          }
          ... on PullRequest {
            number title
            timelineItems(itemTypes:[LABELED_EVENT], last:100) { nodes { ... on LabeledEvent { createdAt label { name } } } }
          }
        }
      }
    }'

print_stuck() {
  echo "== Stuck (open items in a queue label for more than ${STUCK_DAYS}d) =="
  local label pages="$WORK/stuck.pages" items="$WORK/stuck.items" err ceiling=() unavailable=() out
  if [[ -z "$STUCK_JSON" && -n "$REPO" && "$TRANSPORT" == "rest" ]]; then
    status_items || true
    SECTION_REST_MSG[stuck]="$([[ "$STATUS_VIA" == rest ]] && echo "Work status field" || echo label) events need GraphQL, which this session does not serve"
  else
    SECTION_REST_MSG[stuck]=""
  fi
  resolve_section stuck "" || return
  if ((${#STUCK_LABELS[@]} == 0)); then
    echo "  no queue labels found in this repo (nothing to report)"
    echo
    return
  fi
  local by_status=false
  if [[ -n "$STATUS_JSON" || -z "$STUCK_JSON" ]]; then
    status_items || {
      unreadable stuck "$LAST_ERR"
      return
    }
    [[ "$STATUS_VIA" == rest ]] && {
      unreadable stuck "Work status field events need GraphQL, which this session does not serve"
      return
    }
    [[ "$STATUS_STATE" == ok ]] && by_status=true
  fi

  : >"$items"
  for label in "${STUCK_LABELS[@]}"; do
    if [[ "$by_status" == true ]]; then
      status_with_label "$label" | jq -c --arg l "$label" '
        def fold: ascii_downcase;
        {number, title, label: $l, kind: "issue",
         since: (if (.status // "" | fold) == ($l | fold) then .since | if . == null then null else fromdateiso8601 end
                 else [ .events[] | select((.label.name | fold) == ($l | fold)) | .createdAt | fromdateiso8601 ] | max end)}' >>"$items"
    fi
    if [[ -n "$STUCK_JSON" ]]; then
      jq -c --arg l "$label" '.[$l] // []' "$STUCK_JSON" >"$pages" 2>/dev/null || {
        unreadable stuck "$label: could not parse the search pages"
        return
      }
      err="$(body_error "$pages")"
      if [[ -n "$err" ]]; then
        unreadable stuck "$label: $err"
        return
      fi
      [[ "$(jq 'length' "$pages" 2>/dev/null)" == "0" ]] && continue
    elif ! fetch_stuck_label_gql "$pages" "$label" "$([[ "$by_status" == true ]] && echo 'is:pr ')"; then
      graphql_blocked "$LAST_ERR" && TRANSPORT="rest"
      unreadable stuck "$label: $LAST_ERR"
      return
    fi
    jq -s -e '[ .. | objects | select(has("data")) | .data.search | objects ] | length > 0' \
      "$pages" >/dev/null 2>&1 || {
      unreadable stuck "$label: could not parse the search pages"
      return
    }
    if [[ -z "$STUCK_JSON" ]] &&
      jq -s -e '[ .. | objects | select(has("data")) | .data.search.nodes[]? ] | length == 0' \
        "$pages" >/dev/null 2>&1 &&
      search_zero_unconfirmed "$label" prs; then
      unavailable+=("$label")
      continue
    fi
    if jq -s -e '
      [ .. | objects | select(has("data")) | .data.search | objects ] as $p
      | ($p[0].issueCount // 0) > ([ $p[].nodes[]? ] | length)
    ' "$pages" >/dev/null 2>&1; then
      ceiling+=("$label")
    fi
    jq -s -c --arg l "$label" --argjson prs "$by_status" '
      [ .. | objects | select(has("data")) | .data.search.nodes[]?
        | select(type == "object" and .number != null and (($prs | not) or .__typename == "PullRequest")) ]
      | .[]
      | . as $n
      | { number: $n.number,
          title: (($n.title // "") | gsub("[\\r\\n]+"; " ")),
          label: $l,
          kind: (if $n.__typename == "PullRequest" then "PR" else "issue" end),
          since: ([ $n.timelineItems.nodes[]?
                    | select(.label.name == $l and .createdAt != null)
                    | .createdAt | fromdateiso8601 ] | max) }
    ' "$pages" >>"$items" 2>/dev/null || {
      unreadable stuck "$label: could not parse the search pages"
      return
    }
  done

  out="$(jq -s -r --argjson now "$NOW_EPOCH" --argjson days "$STUCK_DAYS" --argjson cap "$STUCK_LIMIT" '
    def line:
      "  #\(.number) \(.kind)  \(.title)  (\(.label), "
      + (if .since == null then "days unknown" else "\((($now - .since) / 86400) | floor)d in stage" end) + ")";
    ([ .[] | select(.since != null and ($now - .since) > ($days * 86400)) ] | sort_by(.since, .number)) as $dated
    | ([ .[] | select(.since == null) ] | sort_by(.number)) as $unknown
    | ($dated + $unknown) as $all
    | ($all[:$cap][] | line),
      (if ($all | length) > $cap
       then "  PARTIAL: \($all | length) stuck items; showing the oldest \($cap) (raise --stuck-limit)"
       else empty end)
  ' "$items" 2>/dev/null)" || {
    unreadable stuck "could not parse the stuck items"
    return
  }
  if [[ -n "$out" ]]; then
    echo "$out"
  elif ((${#unavailable[@]} == 0)); then
    echo "  (none — no open item has held a queue label for more than ${STUCK_DAYS}d)"
  fi
  ((${#unavailable[@]})) && partial_labels "count unavailable: $SEARCH_ZERO_NOTE" "${unavailable[@]}"
  ((${#ceiling[@]})) && partial_labels "the search reached its 1,000-result ceiling; the list may be missing items" "${ceiling[@]}"
  [[ "$by_status" == true ]] && ((STATUS_CAPPED)) &&
    echo "  PARTIAL: the open-issue read reached its $((STATUS_PAGE_LIMIT * 50))-issue cap; a stuck issue past it is not shown"
  echo
}

PR_PARTIAL=()
fetch_prs_gql() {
  gh_read "$1" pr list "${REPO_ARGS[@]}" --state open --limit "$PR_LIST_LIMIT" \
    --json number,title,url,isDraft,mergeStateStatus,reviewDecision,baseRefName,headRefOid || return 1
  local n
  n="$(jq -e 'length' "$1" 2>/dev/null)" || {
    LAST_ERR="could not parse the PR list"
    return 1
  }
  ((n >= PR_LIST_LIMIT)) && PR_PARTIAL+=("the open-PR list reached its $PR_LIST_LIMIT-PR read cap; a clean PR past it is not shown")
  return 0
}

MERGE_STATE_RETRY_SECS="${MORNING_BRIEF_MERGE_STATE_RETRY_SECS:-2}"

merge_state_uncomputed() {
  jq -e '(.mergeable == null) or ((.mergeable_state // "unknown") == "unknown")' "$1" >/dev/null 2>&1
}

fetch_prs_rest() {
  local out="$1" total i number numbers=() retry=() uncomputed=()
  rest_paginate_array "$WORK/prs.rest" "repos/$REPO/pulls?state=open&per_page=100" || return 1
  total="$(jq 'length' "$WORK/prs.rest")"
  PR_PARTIAL=()
  ((total > PR_LIMIT)) && PR_PARTIAL+=("$total open PRs; merge state read for the first $PR_LIMIT only (raise --pr-limit)")
  : >"$WORK/prs.detail"
  for ((i = 0; i < total && i < PR_LIMIT; i++)); do
    number="$(jq -r ".[$i].number" "$WORK/prs.rest")"
    numbers+=("$number")
    gh_read "$WORK/pr.$number" api "repos/$REPO/pulls/$number" || return 1
    merge_state_uncomputed "$WORK/pr.$number" && retry+=("$number")
  done
  if ((${#retry[@]} > 0)); then
    sleep "$MERGE_STATE_RETRY_SECS"
    for number in "${retry[@]}"; do
      gh_read "$WORK/pr.$number" api "repos/$REPO/pulls/$number" || return 1
      merge_state_uncomputed "$WORK/pr.$number" && uncomputed+=("#$number")
    done
  fi
  for number in "${numbers[@]}"; do
    cat "$WORK/pr.$number" >>"$WORK/prs.detail"
  done
  if ((${#uncomputed[@]} > 0)); then
    PR_PARTIAL+=("merge state not yet computed by GitHub for ${uncomputed[*]}; inconclusive, re-run shortly")
  fi
  jq -s '[ .[] | {number, title, url: .html_url, isDraft: .draft,
                  mergeStateStatus: ((.mergeable_state // "unknown") | ascii_upcase),
                  reviewDecision: "n/a", baseRefName: .base.ref, headRefOid: .head.sha} ]' "$WORK/prs.detail" >"$out"
}

freshness_note() {
  local number="$1" base="$2" sha="$3" behind=""
  if [[ -z "$base" || ! "$sha" =~ ^[0-9a-f]{40}$ ]]; then
    printf 'base freshness unread: the PR record names no base branch or head commit'
    return
  fi
  if [[ -n "$BEHIND_JSON" ]]; then
    behind="$(jq -r --arg n "$number" '.[$n] // empty' "$BEHIND_JSON" 2>/dev/null)"
  elif [[ -n "$PR_JSON" ]]; then
    printf 'base freshness unread: --pr-json given without --behind-json'
    return
  elif gh_read "$WORK/compare" api "repos/$REPO/compare/$(urlencode "$base")...$sha?per_page=1"; then
    behind="$(jq -r '.behind_by // empty' "$WORK/compare" 2>/dev/null)"
  else
    printf 'base freshness unread: %s' "$LAST_ERR"
    return
  fi
  if [[ ! "$behind" =~ ^[0-9]+$ ]]; then
    printf 'base freshness unread: no behind count for #%s' "$number"
  elif ((behind > 0)); then
    printf 'head is %s commit(s) behind %s; checks may predate the current base' "$behind" "$base"
  fi
}

print_merge_ready() {
  echo "== Merge-ready PRs (non-draft, mergeStateStatus=CLEAN) =="
  resolve_section merge-ready "$WORK/prs.json" || return
  local prs_file="$RESOLVED_SOURCE"
  local clean='[ .[] | select(.isDraft == false and .mergeStateStatus == "CLEAN") ] | sort_by(.number) | .[]'
  local notes='{}' number base sha note ready read=0
  while IFS=$'\t' read -r number base sha; do
    if ((read < PR_LIMIT)); then
      note="$(freshness_note "$number" "$base" "$sha" </dev/null)"
    else
      note="base freshness unread: compare reads capped at $PR_LIMIT (raise --pr-limit)"
    fi
    ((++read))
    [[ -n "$note" ]] && notes="$(jq -c --arg n "$number" --arg v "$note" '.[$n] = $v' <<<"$notes")"
  done < <(jq -r "$clean"' | [.number, (.baseRefName // ""), (.headRefOid // "")] | @tsv' "$prs_file" 2>/dev/null)
  ((read > PR_LIMIT)) && PR_PARTIAL+=("$read clean PRs; base freshness read for the first $PR_LIMIT only (raise --pr-limit)")
  ready="$(jq -r --argjson notes "$notes" "$clean"'
    | "  #\(.number) \(.title)\n    \(.url)  review=\(.reviewDecision // "" | if . == "" then "none" else . end)"
      + ($notes[.number | tostring] | if . then "\n    UNVERIFIED: \(.)" else "" end)
  ' "$prs_file" 2>/dev/null)" || {
    unreadable merge-ready "could not parse the PR list"
    return
  }
  if [[ -n "$ready" ]]; then
    echo "$ready"
  else
    echo "  (none clean right now)"
  fi
  local note
  for note in "${PR_PARTIAL[@]}"; do
    echo "  PARTIAL: $note"
  done
  echo "  authoritative merge gate: /source-control:babysit-prs"
  echo
}

fetch_decisions_gql() {
  gh_read "$1" issue list "${REPO_ARGS[@]}" --state open --label "$DECISION_LABEL" \
    --limit "$DECISION_LIMIT" --json number,title,url,body,comments || return 1
  local n
  n="$(jq -e 'length' "$1" 2>/dev/null)" || {
    LAST_ERR="could not parse the decision issues"
    return 1
  }
  ((n >= DECISION_LIMIT)) && DECISIONS_PARTIAL=1
  return 0
}

DECISIONS_PARTIAL=0
fetch_decisions_rest() {
  local out="$1" total i number
  rest_paginate_array "$WORK/dec.rest" \
    "repos/$REPO/issues?state=open&per_page=100&labels=$(urlencode "$DECISION_LABEL")" || return 1
  jq '[ .[] | select(has("pull_request") | not) ]' "$WORK/dec.rest" >"$WORK/dec.all"
  (($(jq 'length' "$WORK/dec.all") > DECISION_LIMIT)) && DECISIONS_PARTIAL=1
  jq --argjson lim "$DECISION_LIMIT" '.[:$lim]' "$WORK/dec.all" >"$WORK/dec.issues"
  total="$(jq 'length' "$WORK/dec.issues")"
  : >"$WORK/dec.detail"
  for ((i = 0; i < total; i++)); do
    number="$(jq -r ".[$i].number" "$WORK/dec.issues")"
    rest_paginate_array "$WORK/dec.comments" "repos/$REPO/issues/$number/comments?per_page=100" || return 1
    jq -c --slurpfile c "$WORK/dec.comments" ".[$i] | {number, title, url: .html_url, body, comments: (\$c[0] | map({body, author: .user}))}" \
      "$WORK/dec.issues" >>"$WORK/dec.detail"
  done
  jq -s '.' "$WORK/dec.detail" >"$out"
}

print_decisions() {
  echo "== Parked decisions (${DECISION_LABEL}) with RECOMMENDED lines =="
  local decisions_file="$WORK/decisions.json"
  if [[ -n "$STATUS_JSON" || (-z "$DECISIONS_JSON" && -n "$REPO") ]]; then
    status_items || true
  fi
  if [[ "$STATUS_STATE" == ok && -z "$DECISIONS_JSON" ]]; then
    echo '[]' >"$decisions_file"
  else
    if [[ -z "$DECISIONS_JSON" && (-n "$REPO" || -n "$REPO_LABELS_JSON") ]]; then
      if fetch_repo_label_names "$WORK/labels.json" &&
        ! label_exists_in_repo "$DECISION_LABEL" "$WORK/labels.json"; then
        echo "  (decision label not found in this repo — pass --decision-label to customize)"
        echo
        return
      fi
    fi
    resolve_section decisions "$decisions_file" || return
    decisions_file="$RESOLVED_SOURCE"
  fi

  local count
  count="$(jq -r 'length' "$decisions_file")"
  if [[ -n "$STATUS_JSON" || (-z "$DECISIONS_JSON" && -n "$REPO") ]]; then
    status_items || {
      unreadable decisions "$LAST_ERR"
      return
    }
  fi
  if [[ "$STATUS_STATE" == ok ]]; then
    local number members="$WORK/dec.members" joined="$WORK/dec.joined"
    status_with_label "$DECISION_LABEL" | jq -s '.' >"$members"
    jq --slurpfile s "$WORK/status.items" --slurpfile k "$members" '
      [ .[] | select(.number as $n | ($k[0] | any(.number == $n)) or ($s | all(.number != $n))) ]' \
      "$decisions_file" >"$joined"
    for number in $(jq -r --slurpfile d "$joined" '.[] | .number as $n | select($d[0] | all(.number != $n)) | .number' "$members"); do
      if [[ -n "$STATUS_JSON" ]]; then
        jq -c -s --argjson n "$number" 'first(.. | objects | select(has("data")) | .data.repository.issues.nodes[]? | select(.number == $n)
          | {number, title, url, body, comments: (.comments // [])})' "$WORK/status.pages" >"$WORK/dec.view"
      elif [[ "$STATUS_VIA" == rest ]]; then
        rest_paginate_array "$WORK/dec.comments" "repos/$REPO/issues/$number/comments?per_page=100" || {
          unreadable decisions "#$number: $LAST_ERR"
          return
        }
        jq -c --argjson n "$number" --slurpfile c "$WORK/dec.comments" 'first(.[] | select(.number == $n))
          | {number, title, url: .html_url, body, comments: ($c[0] | map({body, author: .user}))}' "$WORK/status.rest" >"$WORK/dec.view"
      else
        gh_read "$WORK/dec.view" issue view "$number" "${REPO_ARGS[@]}" --json number,title,url,body,comments || {
          unreadable decisions "#$number: $LAST_ERR"
          return
        }
      fi
      jq --slurpfile v "$WORK/dec.view" '. + $v' "$joined" >"$WORK/dec.next" && mv "$WORK/dec.next" "$joined"
    done
    decisions_file="$joined"
    count="$(jq 'length' "$joined")"
  fi
  if ((count == 0)); then
    echo "  (none parked)"
    decisions_status_partial
    echo
    return
  fi

  local i number title url rec by unread=0
  for ((i = 0; i < count; i++)); do
    number="$(jq -r ".[$i].number" "$decisions_file")"
    title="$(jq -r ".[$i].title" "$decisions_file")"
    url="$(jq -r ".[$i].url // \"\"" "$decisions_file")"
    rec="$(jq -r --argjson i "$i" --arg mark 'RECOMMENDED[[:space:]]*(\*+[[:space:]]*)?[-:—]' \
      --arg before '^\P{L}*\p{L}.*' --arg after '[-:—*[:space:][:cntrl:]]*[^-:—*[:space:][:cntrl:]]' '
      [ .[$i] | {body, by: "issue body"}, (.comments[]? | {body, by: "comment by \(.author.login // "" | if . == "" then "unknown" else . end)"})
        | .by as $by | .body // "" | select(test($mark; "i")) | split("\n")[]
        | select(ascii_downcase | contains("recommended")) | {line: ., $by} ]
      | first(($mark + $after, $before + $mark) as $re | [.[] | select(.line | test($re; "i"))]
        | select(length > 0) | first((.[] | select(.line | test($re))), .[0])) | .by, .line' "$decisions_file" 2>/dev/null)" || {
      echo "  UNREADABLE: #$number: could not look for a RECOMMENDED line"
      unread=1
      continue
    }
    by="${rec%%$'\n'*}"
    rec="${rec#*$'\n'}"
    rec="$(sed -E 's/^[[:space:]]*//; s/^[0-9]+[.)][[:space:]]*//; s/^[-*>|#[:space:]]*//; s/\*\*//g; s/[[:space:]]*$//' <<<"$rec")"
    rec="${rec//[[:cntrl:]]/ }"
    if [[ "$rec" == RECOMMENDED* || "$rec" == recommended* ]]; then
      rec="${rec#RECOMMENDED}"
      rec="${rec#recommended}"
      rec="$(sed -E 's/^([[:space:]]|[-:—])*//' <<<"$rec")"
    fi
    if [[ "$REC_MAXLEN" != "0" && -n "$rec" && "${#rec}" -gt "$REC_MAXLEN" ]]; then
      rec="${rec:0:$REC_MAXLEN}…"
    fi
    printf '  #%s %s\n' "$number" "${title//[[:cntrl:]]/ }"
    [[ -n "$url" ]] && printf '    %s\n' "$url"
    if [[ -n "$rec" ]]; then
      printf '    RECOMMENDED: %s  (%s)\n' "$rec" "$by"
    else
      printf '    (no RECOMMENDED line found)\n'
    fi
  done
  if ((unread)); then
    UNREADABLE=$((UNREADABLE + 1))
    UNREADABLE_NAMES+=("decisions")
  fi
  ((DECISIONS_PARTIAL)) && echo "  PARTIAL: the decision list reached its $DECISION_LIMIT-issue read cap; an issue past it is not shown"
  decisions_status_partial
  echo
}

decisions_status_partial() {
  ((STATUS_CAPPED)) && echo "  PARTIAL: the open-issue read reached its $((STATUS_PAGE_LIMIT * 50))-issue cap; an issue parked only on the field past it is not shown"
  return 0
}

TELEMETRY_PARTIAL=0
find_telemetry_issue_gql() {
  gh_read "$WORK/tel.raw" issue list "${REPO_ARGS[@]}" --state open \
    --label "$TELEMETRY_LABEL" --search "$TELEMETRY_SEARCH" \
    --limit "$TELEMETRY_SEARCH_LIMIT" --json number,body || return 1
  local n
  n="$(jq -e 'length' "$WORK/tel.raw" 2>/dev/null)" || {
    LAST_ERR="could not parse the issue search"
    return 1
  }
  ((n >= TELEMETRY_SEARCH_LIMIT)) && TELEMETRY_PARTIAL=1
  jq -r --arg marker "$TELEMETRY_MARKER" '
    [ .[] | select((.body // "") | contains($marker)) ]
    | sort_by(.number) | .[0].number // empty
  ' "$WORK/tel.raw" >"$1"
}

find_telemetry_issue_rest() {
  rest_paginate_array "$WORK/tel.rest" "repos/$REPO/issues?state=open&per_page=100" || return 1
  jq -r --arg label "$TELEMETRY_LABEL" --arg marker "$TELEMETRY_MARKER" '
    [ .[] | select(has("pull_request") | not)
      | select(((.labels // []) | any(.name == $label)) and ((.body // "") | contains($marker)))
      | .number ]
    | sort | .[0] // empty
  ' "$WORK/tel.rest" >"$1"
}

fetch_telemetry_comments_gql() {
  gh_read "$1" issue view "$TELEMETRY_ISSUE_RESOLVED" "${REPO_ARGS[@]}" --json comments -q '.comments'
}

fetch_telemetry_comments_rest() {
  rest_paginate_array "$WORK/telc.rest" "repos/$REPO/issues/$TELEMETRY_ISSUE_RESOLVED/comments?per_page=100" || return 1
  jq 'map({body, author: .user})' "$WORK/telc.rest" >"$1"
}

fetch_telemetry_gql() {
  if [[ -n "$TELEMETRY_ISSUE" ]]; then
    TELEMETRY_ISSUE_RESOLVED="$TELEMETRY_ISSUE"
  else
    find_telemetry_issue_gql "$WORK/tel.issue" || {
      graphql_blocked "$LAST_ERR" || LAST_ERR="issue search: $LAST_ERR"
      return 1
    }
    TELEMETRY_ISSUE_RESOLVED="$(tr -d '[:space:]' <"$WORK/tel.issue")"
  fi
  if [[ -z "$TELEMETRY_ISSUE_RESOLVED" ]]; then
    printf 'null\n' >"$1"
    return 0
  fi
  fetch_telemetry_comments_gql "$1" || {
    graphql_blocked "$LAST_ERR" || LAST_ERR="issue #$TELEMETRY_ISSUE_RESOLVED: $LAST_ERR"
    return 1
  }
}

fetch_telemetry_rest() {
  if [[ -n "$TELEMETRY_ISSUE" ]]; then
    TELEMETRY_ISSUE_RESOLVED="$TELEMETRY_ISSUE"
  else
    find_telemetry_issue_rest "$WORK/tel.issue" || {
      LAST_ERR="issue search: $LAST_ERR"
      return 1
    }
    TELEMETRY_ISSUE_RESOLVED="$(tr -d '[:space:]' <"$WORK/tel.issue")"
  fi
  if [[ -z "$TELEMETRY_ISSUE_RESOLVED" ]]; then
    printf 'null\n' >"$1"
    return 0
  fi
  fetch_telemetry_comments_rest "$1" || {
    LAST_ERR="issue #$TELEMETRY_ISSUE_RESOLVED: $LAST_ERR"
    return 1
  }
}

TELEMETRY_ISSUE_RESOLVED=""
print_telemetry() {
  echo "== Lane telemetry freshness (last-cycle age + flags) =="
  TELEMETRY_ISSUE_RESOLVED=""
  local rc=0
  resolve_section telemetry "$WORK/telemetry.json" || rc=$?
  if ((rc == 2)); then
    echo "  no telemetry issue found (nothing to report)"
    echo
    return
  elif ((rc != 0)); then
    return
  fi
  [[ -z "$TELEMETRY_JSON" && -n "$TELEMETRY_ISSUE_RESOLVED" ]] && echo "  source: issue #$TELEMETRY_ISSUE_RESOLVED"
  local comments n
  comments="$(cat "$RESOLVED_SOURCE")"
  n="$(jq -r 'length' <<<"$comments")"
  ((TELEMETRY_PARTIAL)) && echo "  PARTIAL: the telemetry issue search reached its $TELEMETRY_SEARCH_LIMIT-issue cap; the oldest match may lie past it"
  local i body lane last flags by any=0
  for ((i = 0; i < n; i++)); do
    body="$(jq -r ".[$i].body // \"\"" <<<"$comments" 2>/dev/null)"
    [[ "$body" == "<!-- harness-ops:lane-telemetry marker="* ]] || continue
    lane="$(grep -im1 -oE '(^|[^a-z])lane:[[:space:]]*[a-z0-9_-]+' <<<"$body" | sed -E 's/.*lane:[[:space:]]*//')"
    [[ -n "$lane" ]] || continue
    any=1
    last="$(grep -im1 'last-cycle:' <<<"$body" | sed -E 's/.*last-cycle:[[:space:]]*//; s/[[:space:]].*$//; s/[[:space:]]*$//')"
    flags="$(grep -im1 'flags:' <<<"$body" | sed -E 's/.*flags:[[:space:]]*//; s/[[:space:]]*$//')"
    last="${last//[[:cntrl:]]/ }"
    flags="${flags//[[:cntrl:]]/ }"

    local age_note=""
    if [[ -n "$last" ]]; then
      local then_epoch
      then_epoch="$(to_epoch "$last")"
      if [[ -n "$then_epoch" ]]; then
        local delta=$((NOW_EPOCH - then_epoch))
        age_note="$(fmt_age "$delta")"
        if ((delta > STALE_HOURS * 3600)); then
          age_note="$age_note  STALE (>${STALE_HOURS}h)"
        fi
        last="$last UTC"
      else
        age_note="unparsable timestamp"
      fi
    else
      last="(none)"
      age_note="no last-cycle recorded"
    fi

    by="$(jq -r ".[$i].author.login // \"\"" <<<"$comments")"
    printf '  %-10s last-cycle=%s  age=%s  (comment by %s)\n' "$lane" "$last" "$age_note" "${by:-unknown}"
    if [[ -n "$flags" && "$flags" != "none" && "$flags" != "-" ]]; then
      printf '    flags: %s\n' "$flags"
    fi
  done
  ((any)) || echo "  (no per-lane comments found on the telemetry issue)"
  echo
}

fetch_merged_gql() {
  local out="$1" cutoff="$2" cursor="" args
  : >"$out"
  while :; do
    args=(api graphql -F owner="${REPO%%/*}" -F name="${REPO##*/}" -f query="$MERGED_QUERY")
    [[ -n "$cursor" ]] && args+=(-f endCursor="$cursor")
    gh_read "$WORK/merged.page" "${args[@]}" || return 1
    cat "$WORK/merged.page" >>"$out"
    cursor="$(jq -r --argjson cutoff "$cutoff" '
      .data.repository.pullRequests
      | if .pageInfo.hasNextPage != true then ""
        elif (.nodes | length) == 0 or .pageInfo.endCursor == null then "!"
        elif ((.nodes | last | .updatedAt // null) == null)
          or ((.nodes | last | .updatedAt | fromdateiso8601) < $cutoff)
        then "" else .pageInfo.endCursor end
    ' "$WORK/merged.page" 2>/dev/null)" || {
      LAST_ERR="could not parse a merged-PR page"
      return 1
    }
    [[ "$cursor" != "!" ]] || {
      LAST_ERR="a merged-PR page reported more results but no cursor to them"
      return 1
    }
    [[ -n "$cursor" ]] || return 0
  done
}

# shellcheck disable=SC2016  # $owner/$name/$endCursor are GraphQL variables bound by -F/-f, and MUST reach the server unexpanded
MERGED_QUERY='
    query($owner:String!, $name:String!, $endCursor:String) {
      repository(owner:$owner, name:$name) {
        pullRequests(states:MERGED, first:25, orderBy:{field:UPDATED_AT, direction:DESC}, after:$endCursor) {
          pageInfo { hasNextPage endCursor }
          nodes {
            number title url mergedAt updatedAt
            # 100 is the GraphQL page maximum. The walk follows only the
            # OUTER cursor, so a PR with more threads than this would be
            # truncated with no signal. hasNextPage is read below and
            # reported, because a partial read must never render as an
            # all-clear.
            reviewThreads(first:100) {
              pageInfo { hasNextPage }
              nodes {
                isResolved
                comments(first:1) { nodes { createdAt author { login } body } }
              }
            }
          }
        }
      }
    }'

stranded_bookmark_path() {
  local base="$DATA_DIR_ARG" seg="${CLAUDE_PLUGIN_DATA:-}" key
  if [[ -z "$base" ]]; then
    seg="${seg%[/\\]}"
    seg="${seg##*[/\\]}"
    if [[ "$seg" == work-items || "$seg" == work-items-* ]]; then
      base="$CLAUDE_PLUGIN_DATA"
    else
      base="${HOME:-}/.claude/plugins/data/work-items"
    fi
  fi
  key="$(printf '%s' "$REPO" | tr '[:upper:]' '[:lower:]')"
  [[ "$key" =~ ^[a-z0-9._-]+/[a-z0-9._-]+$ && "$key" != *..* ]] || return 0
  printf '%s/morning-brief/%s/stranded-cutoff' "${base%/}" "$key"
}

save_bookmark() {
  local file="$1" value="$2" tmp
  [[ ! -L "$file" ]] && mkdir -p "${file%/*}" 2>/dev/null &&
    tmp="$(mktemp "$file.XXXXXX" 2>/dev/null)" || return 1
  if ! { printf '%s\n' "$value" >"$tmp" && mv -f "$tmp" "$file"; } 2>/dev/null; then
    rm -f "$tmp"
    return 1
  fi
}

STRANDED_FETCH_CUTOFF=""
fetch_stranded_gql() {
  fetch_merged_gql "$1" "$STRANDED_FETCH_CUTOFF" || return 1
  STRANDED_READ_CUTOFF="$STRANDED_FETCH_CUTOFF"
}

print_stranded() {
  local floor=$((NOW_EPOCH - STRANDED_DAYS * 86400)) cutoff bookmark="" mark mark_epoch window
  cutoff=$floor
  window="last ${STRANDED_DAYS}d"
  if [[ -z "$MERGED_JSON" && -n "$REPO" ]]; then
    bookmark="$(stranded_bookmark_path)"
    if [[ -n "$bookmark" && -f "$bookmark" ]]; then
      mark="$(tr -d '[:space:]' <"$bookmark")"
      mark_epoch="$(to_epoch "$mark")"
      if [[ -z "$mark_epoch" ]]; then
        window="$window; bookmark unparsable, ignored"
      elif ((mark_epoch < floor)); then
        cutoff=$mark_epoch
        window="$window, widened to the last full read's bookmark"
      fi
    fi
  fi
  echo "== Findings stranded on merged PRs (merged since $(utc_stamp "$cutoff"): $window) =="
  STRANDED_FETCH_CUTOFF="$cutoff"
  resolve_section stranded "$WORK/merged.json" || return
  local merged_file="$RESOLVED_SOURCE"

  local stranded
  stranded="$(jq -s -r --argjson cutoff "$cutoff" '
    # `jq -s` wraps the input in one more array, and `gh --paginate` emits a
    # bare sequence of page objects while a fixture file is already an array of
    # them. `..|objects` walks both shapes without caring which arrived, then
    # selects only true page documents.
    [ .. | objects | select(has("data")) | .data.repository.pullRequests.nodes[]? ]
    | map(select(.mergedAt != null and ((.mergedAt | fromdateiso8601) >= $cutoff)))
    | map(
        . as $pr
        | ($pr.reviewThreads.nodes // [])
          | map(select(
              .isResolved == false
              and (.comments.nodes[0].createdAt // null) != null
              # The discriminator: the finding arrived after the gate had passed.
              and ((.comments.nodes[0].createdAt | fromdateiso8601) > ($pr.mergedAt | fromdateiso8601))
            ))
          | map({
              pr: $pr.number, title: $pr.title, url: $pr.url,
              author: (.comments.nodes[0].author.login // "unknown"),
              # Severity must survive to the operator: a stranded P1 cannot read
              # like a P3. Matched on the STRUCTURED marker only — the badge
              # alt-text (`![P1 Badge]`), the shields URL (`badge/P1`), or a
              # leading bracket — never on free prose. A body-wide substring
              # test falsely promotes a P2 titled "Preserve P1 labels", and any
              # finding that merely discusses CRITICAL or SECURITY.
              sev: (
                (.comments.nodes[0].body // "")
                # `[ match(...) ]` rather than `capture(...).s` or a bare
                # `match(...)`: a non-match must yield EMPTY so the next
                # alternative is tried. Indexing a non-matching capture instead
                # aborts the whole program, which renders every PR as clear.
                | . as $b
                | [ ( $b | [ match("!\\[[[:space:]]*(P[0-9])[ _-]?Badge"; "i") ] ),
                    ( $b | [ match("badge/(P[0-9])"; "i") ] ),
                    ( $b | [ match("^[[:space:]]*\\[(P[0-9])\\]"; "i") ] ) ]
                | map(.[0].captures[0].string // empty)
                | (.[0] // "")
                | ascii_upcase
              )
            })
      )
    | add // []
    # Collapse to one line per PR. Several findings on one PR are one thing for
    # the operator to go look at, and repeating the identical title once per
    # thread buries the other PRs. The PR carries its WORST severity, so
    # collapsing can never soften a P0 sitting beside advisory findings.
    | group_by(.pr)
    | map({
        pr: .[0].pr, title: .[0].title, url: .[0].url,
        author: (map(.author) | unique | join(", ")),
        n: length,
        # Rank NUMERICALLY, never on the display string: "--" sorts before "P0"
        # lexicographically, so an unclassified thread beside a P0 would hide
        # the P0 behind a "[--]" label. Unrecognized ranks last (99).
        sev: (map(.sev) | map(if . == "" then 99 else (.[1:] | tonumber) end) | min
              | if . == 99 then "--" else "P\(.)" end)
      })
    | sort_by(if .sev == "--" then 99 else (.sev[1:] | tonumber) end, .pr)
    | .[]
    | "  [\(.sev)] #\(.pr) \(.title)  (\(.n) finding\(if .n == 1 then "" else "s" end))\n    \(.url)  by \(.author)"
  ' "$merged_file" 2>/dev/null)" || {
    unreadable stranded "could not parse the merged-PR pages"
    return
  }

  local truncated
  truncated="$(jq -s -r '
    [ .. | objects | select(has("data")) | .data.repository.pullRequests.nodes[]?
      | select(.reviewThreads.pageInfo.hasNextPage == true) | .number ]
    | unique | map("#\(.)") | join(", ")
  ' "$merged_file" 2>/dev/null)" || {
    unreadable stranded "could not parse the merged-PR pages"
    return
  }
  if [[ -n "$truncated" ]]; then
    echo "  WARNING: more than 100 review threads on $truncated — this read is PARTIAL, not an all-clear"
  fi

  if [[ -n "$stranded" ]]; then
    echo "$stranded"
    echo "  these merged with the finding unread — the merge gate could not see it"
  else
    echo "  (none — every merged PR in the window is clear)"
  fi
  if [[ -n "$bookmark" ]]; then
    if [[ -n "$truncated" ]]; then
      echo "  bookmark not advanced: this read is PARTIAL"
    elif ! save_bookmark "$bookmark" "$(from_epoch "$floor")"; then
      echo "  bookmark not saved under the data dir; the next run reads back to its floor or an older bookmark"
    fi
  fi
  echo
}

LANDED_FETCH_CUTOFF=""
fetch_landed_gql() {
  fetch_merged_gql "$1" "$LANDED_FETCH_CUTOFF"
}

print_landed() {
  local cutoff=$((NOW_EPOCH - 86400)) window="first read on this machine: last 1d" stamp="" mark mark_epoch
  if [[ -z "$MERGED_JSON" && -n "$REPO" ]]; then
    stamp="$(stranded_bookmark_path)"
    [[ -n "$stamp" ]] && stamp="${stamp%/*}/landed-at"
    if [[ -n "$stamp" && -f "$stamp" ]]; then
      mark="$(tr -d '[:space:]' <"$stamp")"
      mark_epoch="$(to_epoch "$mark")"
      if [[ -n "$mark_epoch" ]]; then
        cutoff=$mark_epoch
        window="since landed_at"
      else
        window="landed_at unparsable, ignored: last 1d"
      fi
    fi
  fi
  echo "== Landed (merged since $(utc_stamp "$cutoff"): $window) =="
  [[ -n "$LANDED_SETTING" ]] && echo "  setting: $LANDED_SETTING"
  LANDED_FETCH_CUTOFF="$cutoff"
  local reuse_override="$MERGED_JSON"
  if [[ -z "$reuse_override" && -n "$REPO" && "$TRANSPORT" != "rest" && -n "$STRANDED_READ_CUTOFF" ]] && ((STRANDED_READ_CUTOFF <= cutoff)); then
    reuse_override="$WORK/merged.json"
  fi
  resolve_source landed "$reuse_override" fetch_landed_gql "" "$WORK/landed.json" || return
  local merged_file="$RESOLVED_SOURCE"

  local landed
  landed="$(jq -s -r --argjson cutoff "$cutoff" --argjson k "$LANDED_SAMPLE" '
    if ([ .. | objects | select(has("data")) | .data.repository.pullRequests | objects ] | length) == 0
    then error("no page") else . end
    | [ .. | objects | select(has("data")) | .data.repository.pullRequests.nodes[]? ]
    | map(select(.mergedAt != null and ((.mergedAt | fromdateiso8601) >= $cutoff)))
    | unique_by(.number) | sort_by(.mergedAt, .number)
    | length as $n
    | "  \($n) PR\(if $n == 1 then "" else "s" end) merged",
      if $n == 0 or $k == 0 then empty else
        ([$k, $n] | min) as $m
        | "  Read these (\($m) of \($n), spread across the window):",
          # The oldest, the newest and evenly between; one pick is the newest.
          ( (if $m == 1 then [$n - 1] else [ range(0; $m) | (. * ($n - 1) / ($m - 1) | floor) ] end) as $picks
            | .[$picks[]]
            | "    #\(.number) \(.title)\n      \(.url)  merged \(.mergedAt)" )
      end
  ' "$merged_file" 2>/dev/null)" || {
    unreadable landed "could not parse the merged-PR pages"
    return
  }
  echo "$landed"
  if [[ -n "$stamp" ]] && ! save_bookmark "$stamp" "$(from_epoch "$NOW_EPOCH")"; then
    echo "  landed_at not saved under the data dir; the next run reads back to this cutoff"
  fi
  echo
}

AGENT_DECIDED_LABEL="agent-decided"
AGENT_DECISION_OPENER='**Agent decision recorded.**'

# shellcheck disable=SC2016  # $search/$endCursor are GraphQL variables bound by -f, and MUST reach the server unexpanded
AGENT_DECIDED_QUERY='
    query($search:String!, $endCursor:String) {
      search(query:$search, type:ISSUE, first:50, after:$endCursor) {
        issueCount
        pageInfo { hasNextPage endCursor }
        nodes {
          ... on Issue {
            number title url
            timelineItems(itemTypes:[LABELED_EVENT], last:100) { nodes { ... on LabeledEvent { createdAt label { name } } } }
            comments(last:100) { nodes { url createdAt body author { login } } }
          }
        }
      }
    }'

# shellcheck disable=SC2016  # jq program, not shell
AGENT_DECIDED_JQ='
  def norm: ascii_downcase | sub("\\[bot\\]$"; "");
  if ([ .. | objects | select(has("data")) | .data.search | objects ] | length) == 0 then error("no page") else . end
  | [ .. | objects | select(has("data")) | .data.search.nodes[]? | select(type == "object" and .number != null) ]
  | unique_by(.number)
  | map({ number, url,
          title: ((.title // "") | gsub("[\\r\\n]+"; " ")),
          at: ([ .timelineItems.nodes[]? | select((.label.name // "" | ascii_downcase) == $label and .createdAt != null) | .createdAt ] | max),
          link: ([ .comments.nodes[]?
                   | select($lane != "" and ((.author.login // "") | norm) == ($lane | norm)
                       and (((.body // "") + "\n") | split("\n")[0] | rtrimstr("\r")) == $opener) ]
                 | sort_by(.createdAt) | last | .url // null) })
  | ([ .[] | select(.at != null and (.at | fromdateiso8601) >= $cutoff) ] | sort_by(.at, .number)) as $in
  | ([ .[] | select(.at == null) | "#\(.number)" ]) as $unknown
  | ( if $unconfirmed != "" then "  PARTIAL: open issues: \($unconfirmed)" else empty end ),
    ( if ($in | length) == 0 then (if $unconfirmed == "" then "  (none — no issue was labeled \($label) in the window)" else empty end)
      else ( $in[] | "  #\(.number) \(.title)  labeled \(.at)\n    \(.link // "no lanes App \($opener) comment found; listed without a link")" ),
        "  to override one: a **Decision recorded.** comment from the owner sends the issue back to triage"
      end ),
    ( if ($unknown | length) > 0 then "  PARTIAL: no \($label) labeled event among the last 100 label events of \($unknown | join(" ")); not placed in the window" else empty end ),
    ( if $capped then "  PARTIAL: a search read fewer issues than it counted; an issue past its cap is not shown" else empty end )
'
# shellcheck disable=SC2016  # jq program, not shell
AGENT_DECIDED_CAPPED='[ .. | objects | select(has("data")) | .data.search | objects ] as $p | ($p[0].issueCount // 0) > ([ $p[].nodes[]? ] | length)'

AGENT_DECIDED_CUTOFF=""
AGENT_DECIDED_LANE_ID=""
AGENT_DECIDED_OVER_CAP=false
AGENT_DECIDED_UNCONFIRMED=""

fetch_agent_decided_live() {
  local pages="$1" part="$WORK/agent-decided.part" since state
  if [[ -z "$AGENT_DECIDED_LANE_ID" ]]; then
    fetch_pipeline || {
      LAST_ERR="lane identity (docs/conventions/pr-pipeline.yaml): $LAST_ERR"
      return 1
    }
    AGENT_DECIDED_LANE_ID="$(fetch_lane_identity)"
  fi
  since="$(gql_stamp "$AGENT_DECIDED_CUTOFF" 00)"
  : >"$pages"
  for state in "is:open" "is:closed closed:>=${since%Z}+00:00"; do
    fetch_search_gql "$part" "$AGENT_DECIDED_QUERY" "repo:$REPO is:issue $state label:\"$AGENT_DECIDED_LABEL\"" agent-decided || return 1
    jq -s -e "$AGENT_DECIDED_CAPPED" "$part" >/dev/null 2>&1 && AGENT_DECIDED_OVER_CAP=true
    [[ "$state" == is:open ]] &&
      jq -s -e '[ .. | objects | select(has("data")) | .data.search.nodes[]? ] | length == 0' "$part" >/dev/null 2>&1 &&
      search_zero_unconfirmed "$AGENT_DECIDED_LABEL" && AGENT_DECIDED_UNCONFIRMED="$SEARCH_ZERO_NOTE"
    cat "$part" >>"$pages"
  done
}

print_agent_decided() {
  local cutoff=$((NOW_EPOCH - 86400)) window="first read on this machine: last 1d" stamp="" mark mark_epoch
  local pages="$WORK/agent-decided.pages" out
  if [[ -z "$AGENT_DECIDED_JSON" && -n "$REPO" ]]; then
    stamp="$(stranded_bookmark_path)"
    [[ -n "$stamp" ]] && stamp="${stamp%/*}/agent-decided-at"
    if [[ -n "$stamp" && -f "$stamp" ]]; then
      mark="$(tr -d '[:space:]' <"$stamp")"
      mark_epoch="$(to_epoch "$mark")"
      if [[ -n "$mark_epoch" ]]; then
        cutoff=$mark_epoch
        window="since agent_decided_at"
      else
        window="agent_decided_at unparsable, ignored: last 1d"
      fi
    fi
  fi
  echo "== Agent-decided (labeled $AGENT_DECIDED_LABEL since $(utc_stamp "$cutoff"): $window) =="
  AGENT_DECIDED_CUTOFF="$cutoff"
  AGENT_DECIDED_LANE_ID="$LANE_IDENTITY_ARG"
  AGENT_DECIDED_OVER_CAP=false
  AGENT_DECIDED_UNCONFIRMED=""
  resolve_section agent-decided "$pages" || return
  if [[ -n "$AGENT_DECIDED_JSON" ]]; then
    [[ -n "$AGENT_DECIDED_LANE_ID" ]] || AGENT_DECIDED_LANE_ID="$(jq -r '.laneIdentity // empty' "$RESOLVED_SOURCE")"
    jq -c '.pages // []' "$RESOLVED_SOURCE" >"$pages"
    jq -s -e "$AGENT_DECIDED_CAPPED" "$pages" >/dev/null 2>&1 && AGENT_DECIDED_OVER_CAP=true
  fi
  local lane_id="$AGENT_DECIDED_LANE_ID" over_cap="$AGENT_DECIDED_OVER_CAP" unconfirmed="$AGENT_DECIDED_UNCONFIRMED"
  out="$(jq -s -r --arg label "$AGENT_DECIDED_LABEL" --arg opener "$AGENT_DECISION_OPENER" --arg lane "$lane_id" \
    --argjson cutoff "$cutoff" --argjson capped "$over_cap" --arg unconfirmed "$unconfirmed" "$AGENT_DECIDED_JQ" "$pages" 2>/dev/null)" || {
    unreadable agent-decided "could not parse the agent-decided search pages"
    return
  }
  echo "$out"
  [[ -n "$lane_id" ]] ||
    echo "  no lane identity (merge.agent-identity in docs/conventions/pr-pipeline.yaml, or --lane-identity): issues are listed without links"
  if [[ -n "$stamp" ]]; then
    if grep -q '^  PARTIAL:' <<<"$out"; then
      echo "  agent_decided_at not advanced: this read is PARTIAL"
    elif ! save_bookmark "$stamp" "$(from_epoch "$NOW_EPOCH")"; then
      echo "  agent_decided_at not saved under the data dir; the next run reads back to this cutoff"
    fi
  fi
  echo
}

# shellcheck disable=SC2016  # $runs, $ann, $lanes, $since and $threshold are jq variables bound by --slurpfile/--argjson
LANE_DEFS='
  def num(re): [match(re; "i") | .captures[0].string | tonumber] | first;
  def tok($k): [match("(?:^|[^A-Za-z0-9_-])" + $k + "=([A-Za-z0-9._:/,\\[\\]-]+)") | .captures[0].string | sub("[.,]+$"; "")] | first;
  def count: if type == "number" and . >= 0 and . == floor then . else null end;
  # Turns and the cap from the records of the run ($recs), else from the SDK
  # result and the turn-cap text of the action.
  def turns_of($recs): ($recs | map(.turns | count) | first) // num("\"num_turns\":([0-9]+)") // num("after ([0-9]+) turns, exceeding");
  def cap_of($recs): ($recs | map(.maxTurns | count) | first) // num("configured maximum of ([0-9]+)");
  def klass($recs):
    ($recs | map(.class)) as $c
    | if $c | index("rate-limit") then "rate-limit"
      elif $c | index("auth") then "auth"
      elif ($c | index("max-turns")) or test("error_max_turns|exceeding the configured maximum of [0-9]+|maximum number of turns"; "i") then "max-turns"
      elif $c | index("review-unposted") then "review-unposted"
      else "other" end;
  def hot($cap): $cap != null and . != null and . * 100 >= 80 * $cap;
  def median: if length == 0 then null elif length % 2 == 1 then .[length / 2 | floor] else (.[length / 2 - 1] + .[length / 2]) / 2 end;
  # The v1 lane-outcome records in a run text, at most 8: after each marker,
  # the shortest prefix ending at a "}" that parses, since free text may follow
  # the JSON. A record whose credential or fallback is not an object is dropped.
  def records:
    [ split("lane-outcome ")[1:9][] | .[:1100] | split("}") as $p
      | first(range(1; $p | length) as $k | $p[:$k] | join("}") + "}" | fromjson? | objects) ]
    | map(select(.v == 1 and (.credential | type) == "object" and ((.fallback // {}) | type) == "object"));
  def lane_runs($wf):
    ($ann[0]) as $texts
    | ($wf | sub("\\.ya?ml$"; "")) as $lane
    | [ ($runs[0][$wf] // [])[]
      | select(.status == "completed" and .conclusion != "skipped" and .conclusion != null)
      | select((.created_at | fromdateiso8601) >= $since)
      # A leg that handed off leaves its own record, a notice with handoff
      # true; its class and turns are not those of the run, so its record and
      # line are dropped.
      | ($texts[(.id | tostring)] | if . == null then null else split("\n") | map(select(test("\"handoff\":true") | not)) | join("\n") end) as $t
      | (if $t != null then ($t | records | map(select(.handoff != true))) else [] end) as $recs
      | (if $t != null then ($t | tok("activity")) else null end) as $act
      | . + {
          read: ($t != null),
          record: ($recs | length > 0),
          # A run with no working shell: a success record with shellFailed
          # true, or an older record of class shell-failed.
          shell: ($recs | any(.shellFailed == true or .class == "shell-failed")),
          failed: (.conclusion | IN("failure", "timed_out", "startup_failure")),
          turns: (if $t != null then ($t | turns_of($recs)) else null end),
          cap: (if $t != null then ($t | cap_of($recs)) else null end),
          head: (((.event // "") | startswith("pull_request")) or .event == "workflow_run"),
          number: ([(.display_title // "") | capture(" #(?<n>[0-9]+)$") | .n] | first),
          name: (if $act != null and $act != $lane then "\($lane) / \($act)" else $lane end),
          # The record carries no models profile.
          profile: "unknown",
          models: ([$recs[] | .models // [] | .[] | strings] | unique)
        }
      | . + {
          key: (if .head then "head \(.head_sha)" elif .number then "\(.event) #\(.number)" else "title \(.display_title)" end)
        }
      | . + {class: (if .failed | not then null
                     elif .conclusion != "failure" then "other"
                     elif .read then ($t | klass($recs))
                     else "unread" end)}
    ];
'
# shellcheck disable=SC2016  # jq variables, as above
LANES_JQ="$LANE_DEFS"'
  $lanes[]
  | . as $wf
  | lane_runs($wf) as $r
  | ($r | map(select(.failed))) as $f
  | ($f | map(select(.class == "rate-limit")) | length) as $stops
  | ($r | group_by(.key) | map(sort_by(.created_at))) as $items
  | ([ $items[] | . as $g | range(1; length) | select($g[. - 1].class == "rate-limit") ] | length) as $restarts
  | [ $items[] | select((map(select(.class == "rate-limit")) | length) >= 3)
      | {n: (map(select(.class == "rate-limit")) | length), title: .[0].display_title, sha: (.[0].head_sha // "")[0:7], head: .[0].head} ] as $repeat
  | ($r | map(.turns | numbers) | sort) as $ts
  | ($r | sort_by(.created_at) | map(.cap | numbers) | last) as $cap
  | (if ($ts | length) > 0 then $ts[((($ts | length) * 0.9) | ceil) - 1] else null end) as $p90
  | ($f | map(select(.class == "max-turns")) | length) as $maxturns
  | "  \($wf)  runs=\($r | length)  failed=\($f | length) [rate-limit \($stops), max-turns \($maxturns), auth \($f | map(select(.class == "auth")) | length), other \($f | map(select(.class == "other")) | length)\(($f | map(select(.class == "review-unposted")) | length) as $n | if $n > 0 then ", review-unposted \($n)" else "" end)\(($f | map(select(.class == "unread")) | length) as $u | if $u > 0 then ", unread \($u)" else "" end)]  limit-stops=\($stops)  restarts=\($restarts)\(($r | map(select(.shell)) | length) as $sh | if $sh > 0 then "  shell-failed=\($sh)" else "" end)",
    (if ($ts | length) > 0 then
       "    turns: max=\($ts | last) p90=\($p90) cap=\($cap // "?") (\($ts | length) runs)"
       + (if $maxturns > 0 or ($p90 | hot($cap)) then "  CHECK: " + ([ (if $maxturns > 0 then "\($maxturns) max-turns failure(s)" else empty end), (if ($p90 | hot($cap)) then "p90 at or above 80% of the cap" else empty end) ] | join("; ")) + "; raise the cap or inspect the runs" else "" end)
     elif $maxturns > 0 then "    turns: none recorded  CHECK: \($maxturns) max-turns failure(s); raise the cap or inspect the runs"
     else empty end),
    ($r | map(select(.class == "max-turns" or ((.cap // $cap) as $c | .turns | hot($c)))) | sort_by(.created_at) | reverse | .[:5][] | "      \(.html_url)"),
    ($repeat[] | "    \(.n) limit stops on one \(if .head then "head" else "item" end): \(.title)\(if .head and .sha != "" then " @ \(.sha)" else "" end)")
'
# shellcheck disable=SC2016  # jq variables, as above
MODELS_JQ="$LANE_DEFS"'
  [ $lanes[] as $wf | lane_runs($wf)[] ] as $all
  | ($all | map(select(.record))) as $read
  | (($all | length) - ($read | length)) as $unread
  | ($read | group_by([.name, .profile]) | map({
      name: .[0].name, profile: .[0].profile, runs: length,
      pass: (map(select(.conclusion == "success")) | length),
      median: (map(.turns | numbers) | sort | median),
      hits: (map(select(.class == "max-turns")) | length),
      models: ([.[].models[]] | unique)
    })) as $cells
  | "  model usage by activity and profile (runs with a read lane record; no sizes):",
    (if ($cells | length) == 0 then "    no lane records read" else empty end),
    ($cells[] | "    \(.name)  profile=\(.profile)  runs=\(.runs)  pass=\(.pass)/\(.runs)  median-turns=\(.median // "-")  max-turns-hits=\(.hits)  models=\(if (.models | length) > 0 then .models | join(",") else "none recorded" end)"),
    (if $unread > 0 then "    \($unread) run(s) left out: no lane record was read" else empty end),
    (if $threshold == null then "    no threshold set: pass --max-turns-hits N for RECOMMENDED lines"
     else ($cells[] | select(.hits > $threshold)
       | "    RECOMMENDED: \(.name) profile=\(.profile) hit max-turns \(.hits) times, over the threshold of \($threshold); raise its max-turns or route it to a stronger profile in the models: table")
     end)
'
# shellcheck disable=SC2016  # jq variables, as above
KEYS_JQ="$LANE_DEFS"'
  [ $lanes[] as $wf | lane_runs($wf)[] | ($ann[0][.id | tostring] // "" | records)
    | map(select(.credential.role | strings | test("\\A[A-Z0-9_]+\\z")))
    | group_by(.credential.role)[]
    | {role: .[0].credential.role,
       auth: any(.[]; .fallback.reason == "auth" or (.credential.kind == "api-key" and .class == "auth")),
       credit: any(.[]; .fallback.reason == "credit-stop" or (.credential.kind == "api-key" and .class == "credit-stop"))} ]
  | group_by(.role)[]
  | length as $m
  | (map(select(.auth)) | length) as $a
  | (map(select(.credit)) | length) as $c
  | (if $a > 0 then "  KEY: \(.[0].role) auth (fallback on \($a) of \($m) runs read) — replace \(.[0].role)_CLAUDE_API_KEY" else empty end),
    (if $c > 0 then "  KEY: \(.[0].role) credit-stop (\($c) of \($m)) — rotate a spare key into \(.[0].role)" else empty end)
'
# shellcheck disable=SC2016  # jq variables, as above
SPEND_JQ="$LANE_DEFS"'
  def usd: (. * 100 | round) as $c | "\($c / 100 | floor).\($c % 100 | tostring | if length == 1 then "0" + . else . end)";
  [ $lanes[] as $wf | lane_runs($wf) as $r | $r[]
    | ($ann[0][.id | tostring] // "" | records)[]
    | select(.credential.kind == "api-key" and (.credential.role | strings | test("\\A[A-Z0-9_]+\\z")))
    | {wf: $wf, runs: ($r | length), role: .credential.role,
       cost: (.costUsd | if type == "number" and . >= 0 and . < 1e6 then (if . == 0 then 0 else . end) else null end)} + {ok: (.outcome == "success" and .class != "credit-stop")} ]
  | group_by(.role)[]
  | length as $n
  | (map(select(.ok) | .cost | numbers) | sort | median) as $med
  | (unique_by(.wf) | map(.runs) | add) as $runs
  | (map(.cost | numbers) | add) as $sum
  | if $med == null then "  SPEND: \(.[0].role) cost not recorded (n=\($n))"
    else "  SPEND: \(.[0].role) ~$\($med * $runs / $days | usd)/day (list price, n=\($n)) — estimate: median $\($med | usd) per successful key leg × \($runs) runs over \($days)d; $\($sum | usd) summed over the legs read" end
'

LANES_PARTIAL=0
LANE_RUNS_SHORT=0
CALLER_JOB_RE='^([A-Za-z0-9][A-Za-z0-9 -]*) / '
fetch_lane_runs_by_day() {
  local wf="$1" e="$2" day today
  today="$(from_epoch "$NOW_EPOCH")"
  today="${today%%T*}"
  : >"$WORK/lane.days"
  while day="$(from_epoch "$e")" && day="${day%%T*}" && [[ ! "$day" > "$today" ]]; do
    gh_read "$WORK/lane.day" api --paginate "repos/$REPO/actions/workflows/$(urlencode "$wf")/runs?created=$day&per_page=100" || return 1
    LANE_RUNS_SHORT=$((LANE_RUNS_SHORT + $(jq -s '[(.[0].total_count // 0) - ([.[].workflow_runs[]?] | length), 0] | max' "$WORK/lane.day" 2>/dev/null || echo 0)))
    cat "$WORK/lane.day" >>"$WORK/lane.days"
    e=$((e + 86400))
  done
  mv "$WORK/lane.days" "$WORK/lane.page"
}

fetch_lane_runs() {
  local out="$1" day wf
  day="$(from_epoch "$2")"
  day="${day%%T*}"
  echo '{}' >"$out"
  for wf in "${LANE_WORKFLOWS[@]}"; do
    gh_read "$WORK/lane.page" api --paginate "repos/$REPO/actions/workflows/$(urlencode "$wf")/runs?created=>=$day&per_page=100" || return 1
    if [[ "$(jq -s '(.[0].total_count // 0) > ([.[].workflow_runs[]?] | length)' "$WORK/lane.page" 2>/dev/null)" == "true" ]]; then
      fetch_lane_runs_by_day "$wf" "$2" || return 1
    fi
    jq -s --arg wf "$wf" --slurpfile acc "$out" '
      $acc[0] + {($wf): [ .[].workflow_runs[]? | {id, html_url, event, display_title, head_sha, status, conclusion, created_at} ]}
    ' "$WORK/lane.page" >"$WORK/lane.acc" 2>/dev/null || {
      LAST_ERR="could not parse the runs of $wf"
      return 1
    }
    mv "$WORK/lane.acc" "$out"
  done
}

fetch_lane_annotations() {
  local runs="$1" out="$2" id jid jname ids n act
  : >"$WORK/lane.ann"
  ids="$(jq -r 'map_values(map(select(.status == "completed" and .conclusion != "skipped")) | sort_by(.created_at) | reverse)
    | ([ .[][:3][].id ]) as $newest
    | $newest + ([ [.[][]] | sort_by(.created_at) | reverse | sort_by(.conclusion != "failure") | .[].id ] - $newest) | .[]' "$runs")"
  n="$(grep -c . <<<"$ids")"
  ((n > LANE_READ_LIMIT)) && LANES_PARTIAL=$((n - LANE_READ_LIMIT))
  for id in $(head -n "$LANE_READ_LIMIT" <<<"$ids"); do
    gh_read "$WORK/lane.jobs" api --paginate "repos/$REPO/actions/runs/$id/jobs?per_page=100" || continue
    : >"$WORK/lane.msgs"
    local ok=1
    while IFS=$'\t' read -r jid jname; do
      [[ -n "$jid" ]] || continue
      gh_read "$WORK/lane.one" api --paginate "repos/$REPO/check-runs/$jid/annotations?per_page=100" || {
        ok=0
        break
      }
      jq -r '.[]?.message // empty | split("lane-outcome ")
        | if length > 2 then .[0] + "lane-outcome " + (.[1:] | join("lane-outcome-")) else join("lane-outcome ") end' \
        "$WORK/lane.one" >>"$WORK/lane.msgs" 2>/dev/null
      if [[ "$jname" =~ $CALLER_JOB_RE ]] && jq -e 'length > 0' "$WORK/lane.one" >/dev/null 2>&1; then
        act="${BASH_REMATCH[1],,}"
        echo "activity=${act// /-}" >>"$WORK/lane.msgs"
      fi
    done < <(jq -r -s '.[].jobs[]? | [.id, (.name // "")] | @tsv' "$WORK/lane.jobs" 2>/dev/null)
    ((ok)) && jq -R -s -c --arg id "$id" '{($id): .}' "$WORK/lane.msgs" >>"$WORK/lane.ann"
  done
  jq -s 'add // {}' "$WORK/lane.ann" >"$out"
}

LANES_FETCH_SINCE=""
LANES_FETCH_ANN=""

fetch_lanes_live() {
  local runs="$1" _parts wf path
  if ((${#LANE_WORKFLOWS[@]} == 0)); then
    gh_read "$WORK/lane.wfs" api --paginate "repos/$REPO/actions/workflows?per_page=100" || {
      LAST_ERR="workflow list: $LAST_ERR"
      return 1
    }
    if [[ -n "$LANE_WORKFLOWS_CONFIG" ]]; then
      IFS=',' read -ra _parts <<<"$LANE_WORKFLOWS_CONFIG"
      for wf in "${_parts[@]}"; do
        jq -s -e --arg wf "$wf" '[ .[].workflows[]?.path | split("/") | last ] | index($wf) != null' "$WORK/lane.wfs" >/dev/null 2>&1 &&
          LANE_WORKFLOWS+=("$wf")
      done
    else
      while IFS= read -r path; do
        if ! gh_read "$WORK/lane.wf" api -H 'Accept: application/vnd.github.raw' \
          "repos/$REPO/contents/.github/workflows/$(urlencode "${path##*/}")"; then
          [[ "$LAST_ERR" == *"HTTP 404"* ]] && continue
          LAST_ERR="workflow $path: $LAST_ERR"
          return 1
        fi
        grep -Eq "$CLAUDE_ACTION_RE" "$WORK/lane.wf" && LANE_WORKFLOWS+=("${path##*/}")
      done < <(jq -r -s '.[].workflows[]? | select(.state != "deleted") | .path
        | select(test("^\\.github/workflows/[^/]+\\.ya?ml$"))' "$WORK/lane.wfs")
    fi
  fi
  if ((${#LANE_WORKFLOWS[@]} == 0)); then
    echo "  no lane workflows found (nothing to report)"
    echo
    return 2
  fi
  fetch_lane_runs "$runs" "$LANES_FETCH_SINCE" || return 1
  fetch_lane_annotations "$runs" "$LANES_FETCH_ANN"
}

print_lanes() {
  local since=$((NOW_EPOCH - LANE_DAYS * 86400)) runs="$WORK/lane-runs.json" ann="$WORK/lane-ann.json" part _parts
  echo "== Lanes, last ${LANE_DAYS}d (runs, failures by class, limit stops, restarts, turn headroom, model usage) =="
  [[ -n "$LANE_OUTCOME_CONTRACT_REF" ]] && echo "  lane-outcome record contract: ${LANE_OUTCOME_CONTRACT_REF//,/ }"
  LANE_WORKFLOWS=()
  if [[ -n "$LANE_WORKFLOWS_ARG" ]]; then
    IFS=',' read -ra _parts <<<"$LANE_WORKFLOWS_ARG"
    for part in "${_parts[@]}"; do
      part="${part//[[:space:]]/}"
      [[ -n "$part" ]] && LANE_WORKFLOWS+=("$part")
    done
  fi
  LANES_FETCH_SINCE="$since"
  LANES_FETCH_ANN="$ann"
  resolve_section lanes "$runs" || return
  runs="$RESOLVED_SOURCE"
  if [[ -n "$LANE_RUNS_JSON" ]]; then
    ((${#LANE_WORKFLOWS[@]})) || mapfile -t LANE_WORKFLOWS < <(jq -r 'keys[]' "$runs")
    if [[ -n "$LANE_ANNOTATIONS_JSON" ]]; then ann="$LANE_ANNOTATIONS_JSON"; else echo '{}' >"$ann"; fi
    ((${#LANE_WORKFLOWS[@]})) || {
      echo "  no lane workflows found (nothing to report)"
      echo
      return
    }
  fi
  local rows lane_args
  lane_args=(-n -r --argjson since "$since" --slurpfile runs "$runs" --slurpfile ann "$ann"
    --argjson lanes "$(printf '%s\n' "${LANE_WORKFLOWS[@]}" | jq -R . | jq -s .)")
  rows="$(jq "${lane_args[@]}" "$LANES_JQ" 2>&1)" || {
    unreadable lanes "could not parse the lane runs: ${rows%%$'\n'*}"
    return
  }
  echo "$rows"
  ((LANE_RUNS_SHORT)) && echo "  PARTIAL: $LANE_RUNS_SHORT runs not listed: a lane passed the runs search's result cap in one day"
  ((LANES_PARTIAL)) && echo "  PARTIAL: annotations read for $LANE_READ_LIMIT runs, the newest 3 of each lane and then failed runs first; $LANES_PARTIAL more were not read (raise --lane-read-limit)"
  rows="$(jq "${lane_args[@]}" "$KEYS_JQ" 2>&1)" || {
    UNREADABLE=$((UNREADABLE + 1))
    UNREADABLE_NAMES+=(lanes)
    rows="  UNREADABLE: could not parse the lane-outcome records: ${rows%%$'\n'*}"
  }
  [[ -n "$rows" ]] && echo "$rows"
  rows="$(jq "${lane_args[@]}" --argjson days "$LANE_DAYS" "$SPEND_JQ" 2>&1)" || {
    UNREADABLE=$((UNREADABLE + 1))
    UNREADABLE_NAMES+=(lanes)
    rows="  UNREADABLE: could not read the lane spend: ${rows%%$'\n'*}"
  }
  [[ -n "$rows" ]] && echo "$rows"
  rows="$(jq "${lane_args[@]}" --argjson threshold "${MAX_TURNS_HITS:-null}" "$MODELS_JQ" 2>&1)" || {
    unreadable lanes "could not parse the lane records: ${rows%%$'\n'*}"
    return
  }
  echo "$rows"
  echo
}

TOUCH_PAGE_LIMIT=20 # GitHub search returns at most 1,000 results: https://docs.github.com/en/graphql/reference/search#search
TOUCH_TOP=10

# shellcheck disable=SC2016  # GraphQL variables bound by -f, which MUST reach the server unexpanded
TOUCH_QUERY='
    query($search:String!, $since:DateTime!, $endCursor:String) {
      search(query:$search, type:ISSUE, first:50, after:$endCursor) {
        issueCount
        pageInfo { hasNextPage endCursor }
        nodes {
          __typename
          ... on Issue {
            number
            acts: timelineItems(since:$since, first:100, itemTypes:[ISSUE_COMMENT]) {
              pageInfo { hasNextPage }
              nodes { __typename ... on IssueComment { createdAt author { login } body } }
            }
            labels: timelineItems(itemTypes:[LABELED_EVENT, UNLABELED_EVENT], last:100) {
              pageInfo { hasPreviousPage }
              nodes { __typename
                ... on LabeledEvent { createdAt actor { login } label { name } }
                ... on UnlabeledEvent { createdAt actor { login } label { name } } }
            }
            @FIELDS@
          }
          ... on PullRequest {
            number createdAt mergedAt
            touch: timelineItems(first:100, itemTypes:[PULL_REQUEST_COMMIT, PULL_REQUEST_REVIEW, ISSUE_COMMENT]) {
              pageInfo { hasNextPage }
              nodes { __typename
                ... on PullRequestCommit { commit { author { email user { login } } } }
                ... on PullRequestReview { createdAt author { __typename login } }
                ... on IssueComment { createdAt author { __typename login } } }
            }
            acts: timelineItems(since:$since, first:100, itemTypes:[ISSUE_COMMENT, PULL_REQUEST_REVIEW, MERGED_EVENT]) {
              pageInfo { hasNextPage }
              nodes { __typename
                ... on IssueComment { createdAt author { login } body }
                ... on PullRequestReview { createdAt author { login } state }
                ... on MergedEvent { createdAt actor { login } } }
            }
            labels: timelineItems(itemTypes:[LABELED_EVENT, UNLABELED_EVENT], last:100) {
              pageInfo { hasPreviousPage }
              nodes { __typename
                ... on LabeledEvent { createdAt actor { login } label { name } }
                ... on UnlabeledEvent { createdAt actor { login } label { name } } }
            }
          }
        }
      }
    }'

gql_stamp() {
  local s
  s="$(from_epoch "$1")" && printf '%s:%sZ' "${s%Z}" "$2"
}

fetch_touch_pages() {
  local out="$1" start="$2" day_start day_end cursor pages args since fields="" query
  [[ "${STATUS_MODEL:-null}" == null ]] || fields="fields: timelineItems(itemTypes:$STATUS_EVENT_TYPES, last:100) { $STATUS_FIELD_EVENTS }"
  query="${TOUCH_QUERY/@FIELDS@/$fields}"
  [[ -z "$fields" ]] || query+=$'\n'"$STATUS_FRAGMENT"
  since="$(gql_stamp "$start" 00)"
  : >"$out"
  for ((day_start = start; day_start <= NOW_EPOCH; day_start += 86400)); do
    day_end=$((day_start + 86399))
    cursor="" pages=0
    while :; do
      args=(api graphql -f query="$query" -f since="$since"
        -f search="repo:$REPO updated:$(gql_stamp "$day_start" 00)..$(gql_stamp "$day_end" 59)")
      [[ -n "$cursor" ]] && args+=(-f endCursor="$cursor")
      gh_read "$WORK/touch.page" "${args[@]}" || return 1
      cat "$WORK/touch.page" >>"$out"
      pages=$((pages + 1))
      cursor="$(jq -r '.data.search.pageInfo | if .hasNextPage != true then "" elif .endCursor == null then "!" else .endCursor end' \
        "$WORK/touch.page" 2>/dev/null)" || {
        LAST_ERR="could not parse an owner-touch page"
        return 1
      }
      [[ "$cursor" != "!" ]] || {
        LAST_ERR="an owner-touch page reported more results but no cursor to them"
        return 1
      }
      [[ -n "$cursor" ]] || break
      ((pages >= TOUCH_PAGE_LIMIT)) && break
    done
  done
}

fetch_lane_identity() {
  fetch_pipeline || return 1
  awk '/^[^[:space:]#]/ { top = $0 } top ~ /^merge:/ && /^[[:space:]]+agent-identity:/ { sub(/^[^:]*:[[:space:]]*/, ""); sub(/[[:space:]]+#.*$/, ""); gsub(/["'"'"']/, ""); print; exit }' "$WORK/pipeline.yaml"
}

# shellcheck disable=SC2016  # jq program, not shell
TOUCH_JQ='
  def norm: ascii_downcase | sub("\\[bot\\]$"; "");
  def ep: fromdateiso8601;
  def age: if . == null then "unknown" else (. / 86400 | floor) as $d | ((. % 86400) / 3600 | floor) as $h | ((. % 3600) / 60 | floor) as $m
    | if $d > 0 then "\($d)d \($h)h" elif $h > 0 then "\($h)h \($m)m" else "\($m)m" end end;
  def pad($w): tostring | (" " * ([$w - length, 0] | max)) + .;
  def reason($l):
    first($l[] | capture("^- (?:Lane code|Reason): `(?<r>[^`]+)`").r)
    // first($l[1:2][] | capture("^<!-- babysit-merge-(?<r>[a-z0-9-]+) -->").r)
    // first($l[1:2][] | capture("^<!-- work-resolve-issue outcome=(?<r>[a-z]+(-[a-z]+)*)").r)
    // "unspecified";
  def bot($a): ($a.__typename // "") == "Bot" or ($a.login // "" | test("\\[bot\\]$"; "i"))
    or ($a.login // "" | norm) == ($lane | norm);
  def person($a): ($a.login // "") != "" and (bot($a) | not);
  def person_commit($g): if ($g.user.login // "") != "" then person($g.user)
    else ($g.email // "" | test("\\[bot\\]@users\\.noreply\\.github\\.com$"; "i") | not) end;
  ($op | norm) as $op
  | ($trusted | map(norm)) as $trusted
  | [ .. | objects | select(has("data")) | .data.search.nodes[]? | select(type == "object" and .number != null) ]
  | unique_by(.number) as $items
  | [ $items[] as $n
      | (if $n.__typename == "PullRequest" then "PR" else "issue" end) as $kind
      | ([ $n.labels.nodes[]? | select(.createdAt != null) ]
         + if $m == null then [] else [ $n.fields.nodes | try synthetic catch error("#\($n.number): \(.)") ] end) as $lab
      | ( ( $n.acts.nodes[]? | select(.createdAt != null and (.createdAt | ep) >= $start)
            | .createdAt as $at
            | (((.actor // .author) // {}).login // "" | norm) as $who
            | if .__typename == "PullRequestReview" and .state == "APPROVED" and $who == $op then {k: "approve"}
              elif .__typename == "MergedEvent" and $who == $op then {k: "merge"}
              elif .__typename == "IssueComment" and ($trusted | index($who)) != null
                   and ((.body // "") | split("\n")[0] | rtrimstr("\r") | test("^<!-- work-items:escalation lane=[^ ]+ kind=[^ ]+ -->$"))
                then ((.body | split("\n") | map(rtrimstr("\r"))) as $l
                  | ($l[0] | capture("lane=(?<lane>[^ ]+) kind=(?<kind>[^ ]+)")) as $m
                  | {k: "escalate", lane: $m.lane, ekind: $m.kind, reason: reason($l)})
              else empty end
            | . + {n: $n.number, kind: $kind, at: $at} ),
          ( $lab[] | select((.createdAt | ep) >= $start)
            | . as $e
            | ((.actor // {}).login // "" | norm) as $who
            | if .label.name == $hold and .__typename == "LabeledEvent" then {k: "hold-on"}
              elif .label.name == $hold and .__typename == "UnlabeledEvent" then
                {k: "hold-off", op: ($who == $op),
                 wait: ([ $lab[] | select(.__typename == "LabeledEvent" and .label.name == $hold and (.createdAt | ep) <= ($e.createdAt | ep)) | .createdAt | ep ]
                        | max | if . == null then null else ($e.createdAt | ep) - . end)}
              elif .label.name == "do-not-merge" and .__typename == "UnlabeledEvent" and $who == $op then {k: "dnm-lift"}
              else empty end
            | . + {n: $n.number, kind: $kind, at: $e.createdAt} ) ) ] as $ev
  | ([ range($start; $now + 1; 86400) | todate[0:10] ]) as $days
  | ["approve", "merge", "dnm-lift", "hold-on", "hold-off", "escalate"] as $cols
  | "  operator: \($op); escalations trusted from: \($trusted | unique | join(", "))",
    "  day         " + ($cols | map(pad(9)) | join("")) + "  hold-off by operator",
    ( $days[] as $d | [ $ev[] | select(.at[0:10] == $d) ] as $de
      | "  \($d)  " + ($cols | map(. as $c | [ $de[] | select(.k == $c) ] | length | pad(9)) | join(""))
        + ([ $de[] | select(.k == "hold-off" and .op) ] | length | pad(22)) ),
    ( [ $items[] | select(.__typename == "PullRequest" and .mergedAt != null and (.mergedAt | ep) >= $start)
        | (.mergedAt | ep) as $end | ((.createdAt // .mergedAt) | ep) as $open
        | ([ .touch.nodes[]? | select(if .__typename == "PullRequestCommit" then person_commit(.commit.author // {})
               else .createdAt != null and (.createdAt | ep) >= $open and (.createdAt | ep) <= $end and person(.author // {}) end) ]
           | length > 0) as $touched
        | {n: .number, touched: $touched, partial: (($touched | not) and .touch.pageInfo.hasNextPage == true)} ] as $mr
      | if ($mr | length) == 0 then "  merged with no human touch: no pull request merged in the window"
        else ([ $mr[] | select(.touched | not) ] | length) as $u
          | "  merged with no human touch: \($u) of \($mr | length) pull requests merged in the window (\($u * 100 / ($mr | length) | floor)%)",
            ( [ $mr[] | select(.partial) | "#\(.n)" ] as $p
              | if ($p | length) > 0 then "  PARTIAL: more than 100 commits, reviews and comments on \($p | join(" ")); read as untouched from the first 100" else empty end )
        end ),
    "  note: a touch is a commit on the pull request, or a review or comment from its open to its merge, by a person; a Bot account, a login ending in [bot] and the lane identity are not people, the operator login is, and the merge itself is not a touch",
    ( [ $ev[] | select(.k == "hold-off") ] as $off
      | if ($off | length) == 0 then "  hold waits: no hold lifted in the window"
        else ([ $off[] | .wait | select(. != null) ] | sort) as $w
          | "  hold waits (\($hold) applied to lifted): n=\($w | length)"
            + (if ($w | length) > 0 then ", median \($w[(($w | length) - 1) / 2 | floor] | age), max \($w[-1] | age)" else "" end)
            + (if ($off | length) > ($w | length) then ", \(($off | length) - ($w | length)) with no apply event read" else "" end)
        end ),
    ( [ $ev[] | select(.k == "escalate") ] as $es
      | if ($es | length) == 0 then "  escalations: none in the window"
        else "  escalations by lane, kind and reason:",
          ( $es | group_by([.lane, .ekind, .reason]) | map({c: length, key: "\(.[0].lane) \(.[0].ekind) \(.[0].reason)"})
            | sort_by(-.c, .key)[] | "    \(.c | pad(4))  \(.key)" )
        end ),
    ( [ $ev[] | select(.k != "hold-on" and (.k != "hold-off" or .op)) ] | group_by(.n)
      | map({n: .[0].n, kind: .[0].kind, c: length, parts: (group_by(.k) | map("\(.[0].k) \(length)") | join(", "))})
      | sort_by(-.c, .n) as $top
      | if ($top | length) == 0 then empty
        else "  most-touched items (operator actions and escalations):",
          ( $top[:$cap][] | "    #\(.n) \(.kind)  \(.parts)" ),
          ( if ($top | length) > $cap then "  PARTIAL: \($top | length) items touched; showing the top \($cap)" else empty end )
        end ),
    ( [ $items[] | select(.acts.pageInfo.hasNextPage == true
          or (.labels.pageInfo.hasPreviousPage == true
              and ([ .labels.nodes[]? | .createdAt | select(. != null) | ep ] | min // $start) >= $start))
        | "#\(.number)" ] as $t
      | if ($t | length) > 0 then "  PARTIAL: more than 100 events in the window on \($t | join(" ")); counts on those may be low" else empty end ),
    "  note: approve, merge, dnm-lift and hold-off by operator count actions under the operator login, including any agent session that holds it"
'

TOUCHES_FETCH_START=""
TOUCHES_OP=""
TOUCHES_LANE_ID=""

fetch_touches_live() {
  local pages="$1"
  TOUCHES_OP="$OWNER_LOGIN_ARG"
  if [[ -z "$TOUCHES_OP" ]]; then
    gh_read "$WORK/touch.user" api user -q .login || {
      LAST_ERR="operator login: $LAST_ERR"
      return 1
    }
    TOUCHES_OP="$(tr -d '\r\n' <"$WORK/touch.user")"
  fi
  TOUCHES_LANE_ID="$LANE_IDENTITY_ARG"
  if [[ -z "$TOUCHES_LANE_ID" ]]; then
    TOUCHES_LANE_ID="$(fetch_lane_identity)" || {
      LAST_ERR="lane identity (docs/conventions/pr-pipeline.yaml): $LAST_ERR"
      return 1
    }
  fi
  fetch_touch_pages "$pages" "$TOUCHES_FETCH_START"
}

print_touches() {
  echo "== Owner touches (last ${TOUCH_DAYS} UTC days) =="
  local pages="$WORK/touch.pages" op lane_id trusted out start
  start=$((NOW_EPOCH - NOW_EPOCH % 86400 - (TOUCH_DAYS - 1) * 86400))
  if [[ -n "$STATUS_JSON" || (-z "$TOUCH_JSON" && -n "$REPO" && "$TRANSPORT" != rest) ]]; then
    status_model || {
      unreadable touches "$LAST_ERR"
      return
    }
  fi
  TOUCHES_FETCH_START="$start"
  TOUCHES_OP=""
  TOUCHES_LANE_ID=""
  resolve_section touches "$pages" || return
  if [[ -n "$TOUCH_JSON" ]]; then
    op="${OWNER_LOGIN_ARG:-$(jq -r '.owner // empty' "$RESOLVED_SOURCE")}"
    lane_id="${LANE_IDENTITY_ARG:-$(jq -r '.laneIdentity // empty' "$RESOLVED_SOURCE")}"
    jq -c '.pages // []' "$RESOLVED_SOURCE" >"$pages"
  else
    op="$TOUCHES_OP"
    lane_id="$TOUCHES_LANE_ID"
  fi
  [[ -n "$op" ]] || {
    unreadable touches "no operator login (pass --owner-login)"
    return
  }
  trusted="$(jq -cn --arg a "$op" --arg b "$lane_id" '[$a, $b] | map(select(length > 0))')"
  out="$(jq -s -r --arg op "$op" --arg lane "$lane_id" --argjson trusted "$trusted" --arg hold "$HOLD_LABEL" --argjson m "${STATUS_MODEL:-null}" \
    --argjson start "$start" --argjson now "$NOW_EPOCH" --argjson cap "$TOUCH_TOP" "$STATUS_DEFS$TOUCH_JQ" "$pages" 2>&1)" || {
    unreadable touches "could not parse the owner-touch pages: ${out%%$'\n'*}"
    return
  }
  echo "$out"
  if jq -s -e '[ .. | objects | select(has("data")) | .data.search | objects | select((.issueCount // 0) > 1000) ] | length > 0' \
    "$pages" >/dev/null 2>&1; then
    echo "  PARTIAL: a day's search reached its 1,000-result ceiling; that day's counts may be low"
  fi
  echo
}

COST_ROWS=()
COST_PARTIAL=()
COST_HAS_DATA=0
COST_LOST=0
AZ_SUB_ARGS=()
[[ -n "$SUBSCRIPTION_ARG" ]] && AZ_SUB_ARGS=(--subscription "$SUBSCRIPTION_ARG")
COST_QUERY_BODY='{"type":"ActualCost","timeframe":"MonthToDate","dataset":{"granularity":"Daily","aggregation":{"cost":{"name":"Cost","function":"Sum"}},"grouping":[{"type":"Dimension","name":"ServiceName"},{"type":"Dimension","name":"MeterCategory"}]}}'
AZ_ACTIVITY_LIMIT=1000
AZ_QUERY_PAGE_LIMIT=20
COST_WRITE_OPS='["microsoft.security/pricings/write","microsoft.authorization/policyassignments/write","microsoft.authorization/roleassignments/write"]'
COST_MONTH="$(from_epoch "$NOW_EPOCH")"
COST_MONTH="${COST_MONTH:0:7}"
COST_ENTERPRISE="$ENTERPRISE_ARG"
COST_ORG="${ORG_ARG:-${REPO%%/*}}"
COST_ORG_ERR=""
if [[ -n "$COST_ORG" ]] && ! is_owner "$COST_ORG"; then
  COST_ORG_ERR="${COST_ORG//[[:cntrl:]]/ } is not a GitHub owner name"
  COST_ORG=""
fi
COST_USER=""
BILLING_SCOPE="$(billing_resolved_scope 2>/dev/null || true)"
GH_COST_LIVE=$(((ANY_LIVE || ORG_FLAG) && ${#COST_ORG} > 0))
GH_BILLING_LIVE=$(((ANY_LIVE || ORG_FLAG || ENTERPRISE_FLAG) && ${#BILLING_SCOPE} > 0))
AZ_COST_LIVE=$((ANY_LIVE || ORG_FLAG || SUBSCRIPTION_FLAG))
COST_DATA_DATE="usage data date unread"
COST_YEAR=$((10#${COST_MONTH:0:4}))
COST_MON=$((10#${COST_MONTH:5:2}))
COST_NEXT="$((COST_YEAR + COST_MON / 12))-$(printf '%02d' $((COST_MON % 12 + 1)))"
COST_HOURS=$((($(to_epoch "${COST_NEXT}-01T00:00Z") - $(to_epoch "${COST_MONTH}-01T00:00Z")) / 3600))
csv_json() { jq -cn --arg s "$1" '$s | split(",") | map(gsub("^[[:space:]]+|[[:space:]]+$"; "")) | map(select(length > 0))'; }
REQUIRED_BUDGETS_JSON="$(csv_json "$REQUIRED_BUDGETS_ARG")"
ALLOWED_COLLABORATORS_JSON="$(csv_json "$ALLOWED_COLLABORATORS_ARG")"
ANOMALY_ALERT_JSON="$(jq -cn --arg a "$ANOMALY_ALERT" 'if $a == "" then null else $a end')"
COST_READ_AT="$(utc_stamp "$NOW_EPOCH")"
USAGE_LABELS=("usage $COST_MONTH" "Actions minutes $COST_MONTH, private repos" "Actions storage $COST_MONTH, private repos")
SCAN_LABELS=("collaborators" "fork-triggered workflows")
AZ_LABELS=("budgets" "budget and anomaly alerts" "Defender plans" "Defender charges, month to date"
  "Log Analytics" "activity, last 24h" "secure score" "Advisor security" "Advisor cost")
LA_PEAK_QUERY='Usage | where TimeGenerated > ago(31d) | where IsBillable == true | summarize GB = sum(Quantity) / 1000.0 by Day = bin(TimeGenerated, 1d) | top 1 by GB desc'

# shellcheck disable=SC2016  # $month, $ops and $label are jq variables bound by cost_jq
COST_DEFS='
  def money: (. * 100 | round) / 100 | tostring;
  def num: if type == "string" then tonumber elif type == "number" then . else error("not a number") end;
  def list: if type == "array" then . else error("not a list") end;
  def str: if type == "string" then . else error("not a string") end;
  def bool: if type == "boolean" then . else error("not a boolean") end;
  def norm_unit: str | ascii_downcase | gsub("[^a-z]"; "");
  def usage_items($m):
    if has("timePeriod") then
      (.timePeriod | if type == "object" then . else error("bad timePeriod") end) as $tp
      | ($tp.year | num) as $y | ($tp.month | num) as $mo
      | .usageItems | list
      | if ($y == ($m[0:4] | tonumber)) and ($mo == ($m[5:7] | tonumber)) then . else [] end
    else
      .usageItems | list | map(select(.date | str | startswith($m)))
    end;
  def item_qty($summary): if $summary then (.grossQuantity | num) else (.quantity | num) end;
'
# shellcheck disable=SC2016  # jq variables, as above
USAGE_JQ='
  usage_items($month)
  | group_by(.product | str | ascii_downcase)
  | if length == 0 then ["OK", "GitHub", "usage \($month)", "no metered usage"]
    else .[] | (map(.netAmount | num) | add) as $net
      | [(if $net > 0 then "ALERT" else "OK" end), "GitHub", "usage \($month) \(.[0].product | str | ascii_downcase)", "net \($net | money)"]
    end'
# shellcheck disable=SC2016  # jq variables, as above
INCLUDED_JQ='
  (.usage | has("timePeriod")) as $summary
  | (if .repos == null then {} else (.repos | list | map({key: (.name | str), value: (.visibility | str)}) | from_entries) end) as $vis
  | (if $summary then "; enterprise summary (includes cost centers; public repos not excluded)"
     elif .repos == null then "; repo visibility unread, every repo counted as private"
     else "" end) as $note
  | [.usage | usage_items($month) | .[]
      | select((.product | str | ascii_downcase) == "actions")
      | select($summary or (($vis[.repositoryName // ""] // "private") != "public"))] as $private
  | ($private | map(select((.unitType | norm_unit) == "minutes") | item_qty($summary)) | add // 0) as $minutes
  | ($private | map(select((.unitType | norm_unit) == "gigabytehours") | item_qty($summary)) | add // 0) as $gb_hours
  | def against($used; $included; $unit; $label; $flag):
      if $included == null
      then ["INFO", "GitHub", $label, "\($used | money) \($unit) used; included amount not configured (pass \($flag))\($note)"]
      else (if $included > 0 then $used * 100 / $included else 100 end) as $pct
        | [(if $pct >= $pct_alert then "ALERT" else "OK" end), "GitHub", $label,
           "\($used | money) of \($included | money) \($unit) included (\($pct | round)%)\($note)"]
      end;
    against($minutes; $inc_minutes; "minutes"; "Actions minutes \($month), private repos"; "--actions-included-minutes"),
    against($gb_hours; (if $inc_gb == null then null else $inc_gb * $hours end); "GB-hours"; "Actions storage \($month), private repos";
      "--actions-included-storage-gb")'
# shellcheck disable=SC2016  # jq variables, as above
SCAN_JQ='
  (.admins | list | map(.login? // . | str)) as $admins
  | (.repos | list) as $all_repos
  | [$all_repos[] | select(.archived != true)] as $repos
  | (.partial // 0 | num) as $partial
  | ([$repos[].workflows | list | length] | add // 0) as $files
  | [$repos[] | .name as $r | .collaborators | list | .[] | (.login? // . | str)
      | . as $who | select(($admins + $allowed) | index($who) | not) | {r: $r, who: $who}] as $extra
  | [$repos[] | (.name | str) as $r | .workflows | list | .[]
      | (.path | str) as $path
      | (.text | str | split("\n") | map(select(test("^[[:space:]]*#") | not))) as $lines
      | ([$lines[] | select(test("(^|[[:space:],\\[{\"\u0027])(pull_request_target|workflow_run)[\"\u0027]?([[:space:]]*:|[[:space:]]*[\\]},]|[[:space:]]*$|[[:space:]]+#)"))
          | match("pull_request_target|workflow_run").string] | unique) as $events
      | ([$lines[] | match("secrets\\.([A-Za-z0-9_]*_CLAUDE_[A-Za-z0-9_]*)|secrets\\[[[:space:]]*.([A-Za-z0-9_]*_CLAUDE_[A-Za-z0-9_]*).[[:space:]]*\\]"; "gi")
          | .captures[] | .string // empty] | unique) as $named
      | ([$lines[]
          | (if test("(^|[[:space:],{])secrets[[:space:]]*:[[:space:]]*[\"\u0027]?inherit[\"\u0027]?([[:space:],}#]|$)"; "i") then "every secret (secrets: inherit)" else empty end),
            (if test("tojson[[:space:]]*\\([[:space:]]*secrets[[:space:]]*\\)"; "i") then "every secret (toJSON(secrets))" else empty end),
            (if test("secrets[[:space:]]*\\[[[:space:]]*[^[:space:]\\]\"\u0027]"; "i") then "a secret by computed name (secrets[...])" else empty end)]
          | unique) as $every
      | ($named + $every) as $secrets
      | select(($events | length) > 0 and ($secrets | length) > 0)
      | {r: $r, path: $path, events: $events, secrets: $secrets}] as $hits
  | if ($all_repos | length) == 0
    then (["collaborators", "fork-triggered workflows"][] as $l
          | ["UNREADABLE", "GitHub", $l, "the org scan listed 0 repos; check that gh auth status can read the org\u0027s repos"])
    else
      (if ($extra | length) == 0
       then [["OK", "GitHub", "collaborators", "no direct collaborator besides org admins on \($repos | length) repos"]]
       else [$extra[] | ["ALERT", "GitHub", "collaborators", "\(.r): direct collaborator \(.who)"]] end)
      + [$hits[] | ["ALERT", "GitHub", "fork-triggered workflows", "\(.r) \(.path): \(.events | join(", ")) reads \(.secrets | join(", "))"]]
      + (if $partial > 0
         then [["UNREADABLE", "GitHub", "fork-triggered workflows", "read \($files) workflow files on \($repos | length) repos; \($partial) more not read (raise --workflow-read-limit)"]]
         elif ($hits | length) == 0
         then [["OK", "GitHub", "fork-triggered workflows", "none reads a _CLAUDE_ secret or passes every secret (\($files) files on \($repos | length) repos)"]]
         else [] end)
      | .[]
    end'
# shellcheck disable=SC2016  # jq variables, as above
BUDGETS_JQ='
  .budgets | list
  | if length == 0 then ["INFO", "GitHub", "budgets", "none set"]
    else .[] | (.budget_amount | num) as $amount | (.prevent_further_usage | bool) as $stop
      | [(if $amount > 0 or ($stop | not) then "ALERT" else "OK" end), "GitHub",
         "budget \(.budget_product_sku // .budget_type // .id)",
         "amount \($amount | money), stop at limit \(if $stop then "on" else "off" end)"]
    end'
# shellcheck disable=SC2016  # jq variables, as above
AZ_BUDGETS_JQ='
  .value | list
  | if length == 0 then ["INFO", "Azure", "budgets", "none on this subscription"]
    else .[] | .name as $name | .properties
      | (.currentSpend.amount | num) as $spent | (.amount | num) as $cap
      | (.forecastSpend.amount | num) as $forecast | ($forecast_alert // $cap) as $limit
      | [(if $spent >= $cap or $forecast > $limit then "ALERT" else "OK" end), "Azure", "budget \($name)",
         "spent \($spent | money), forecast \($forecast | money) (alert above \($limit | money)), of \($cap | money) \(.currentSpend.unit | str); \($data_date); read \($read_at)"]
    end'
# shellcheck disable=SC2016  # jq variables, as above
ALERTS_JQ='
  ((.budgets.value | list | map({key: (.name | str), value: .properties})) | from_entries) as $budgets
  | (.actions.value | list) as $actions
  | ($now + $days * 86400) as $horizon
  | def ends($end; $what):
      ($end | str | sub("\\.[0-9]+"; "") | fromdateiso8601) as $e
      | if $e <= $horizon then ["ALERT", "Azure", "budget and anomaly alerts", "\($what) ends \($end[0:10]), within \($days) days"]
        else ["OK", "Azure", "budget and anomaly alerts", "\($what) ends \($end[0:10])"] end;
    (if ($required | length) == 0 then ["INFO", "Azure", "budget and anomaly alerts", "no required budgets named (pass --required-budgets)"]
     else $required[] as $b
       | if $budgets[$b] == null then ["ALERT", "Azure", "budget and anomaly alerts", "budget \($b) is missing"]
         else ends($budgets[$b].timePeriod.endDate; "budget \($b)") end
     end),
    ([$actions[] | select(if $anomaly != null then .name == $anomaly else (.kind | str) == "InsightAlert" end)] as $found
     | if ($found | length) == 0
       then ["ALERT", "Azure", "budget and anomaly alerts", "anomaly alert \($anomaly // "(any)") is missing"]
       else $found[] | .name as $n
         | if (.properties.status | str) != "Enabled"
           then ["ALERT", "Azure", "budget and anomaly alerts", "anomaly alert \($n) is \(.properties.status)"]
           else ends(.properties.schedule.endDate; "anomaly alert \($n)") end
       end)'
# shellcheck disable=SC2016  # jq variables, as above
LA_JQ='
  .ws as $ws | ($ws.workspaceCapping.dailyQuotaGb | num) as $cap
  | (.rows | list | map(.GB | num) | max // 0) as $peak
  | (.rows | list | map(.Day | str) | first // "none") as $day
  | if $cap < 0 then ["ALERT", "Azure", "Log Analytics \($ws.name | str)", "no daily cap; peak \($peak | money) GB on \($day[0:10])"]
    else ($peak * 100 / $cap) as $pct
      | [(if $pct >= $log_pct_alert then "ALERT" else "OK" end), "Azure", "Log Analytics \($ws.name | str)",
         "peak \($peak | money) GB on \($day[0:10]) of a \($cap | money) GB daily cap (\($pct | round)%)"]
    end'
# shellcheck disable=SC2016  # jq variables, as above
PRICINGS_JQ='
  (if type == "object" then .value else . end) | list
  | map(select((.pricingTier // "") != "Free")) as $paid
  | if ($paid | length) > 0
    then ["INFO", "Azure", "Defender plans", "not Free: " + ($paid | map("\(.name) (\(.pricingTier // "no tier"))") | join(", "))]
    else ["INFO", "Azure", "Defender plans", "\(length) plans, all Free"] end'
# shellcheck disable=SC2016  # jq variables, as above
CHARGES_JQ='
  .properties as $p
  | ($p.columns | list | map(.name | ascii_downcase)) as $c
  | ($c | index("cost")) as $ic | ($c | index("servicename")) as $is
  | ($c | index("metercategory")) as $im | ($c | index("currency")) as $iu
  | if $ic == null or $is == null or $im == null then error("missing columns") else . end
  | [ $p.rows | list | .[]
      | ([.[$is], .[$im]] | map(if . == null or type == "string" then . // "" else error("a service or meter category is not a string") end)) as $names
      | if ($names | all(. == "")) then error("a cost row names no service or meter category") else . end
      | select($names | join(" ") | ascii_downcase | test("defender|security center")) ]
  | (map(.[$ic] | num) | add // 0) as $cost
  | [(if $cost > 0 then "ALERT" else "OK" end), "Azure", $label,
     (if length == 0 then "no Defender cost rows"
      else ("\($cost | money) \(if $iu != null then .[0][$iu] // "" else "" end)" | rtrimstr(" ")) end)]'
# shellcheck disable=SC2016  # jq variables, as above
ACTIVITY_JQ='
  list
  | map(select((.operationName.value | str | if . == "" then error("an event names no operation") else ascii_downcase end) as $op | $ops | index($op)))
  | if length == 0 then ["OK", "Azure", "activity, last 24h", "no Defender plan, policy assignment or role assignment writes"]
    else group_by(.operationName.value | ascii_downcase)[] | max_by(.eventTimestamp // "") as $last
      | ["ALERT", "Azure", "activity, last 24h",
         "\($last.operationName.value): \(length) event(s), latest \(($last.eventTimestamp // "")[0:16])Z UTC by \($last.caller // "unknown")"]
    end'
SCORES_JQ='
  list
  | if length == 0 then ["INFO", "Azure", "secure score", "none reported"]
    else .[] | ["INFO", "Azure", "secure score", "\(.displayName // .name) \(.current | num | money)/\(.max | num | money)"] end'
# shellcheck disable=SC2016  # jq variables, as above
ADVISOR_JQ='list | ["INFO", "Azure", $label, "\(length) recommendation(s)"]'

cost_row() {
  local f row=""
  for f in "$1" "$2" "$3" "$4"; do
    row+="${row:+$'\x1f'}${f//[[:cntrl:]]/ }"
  done
  COST_ROWS+=("$row")
}

cost_jq() {
  local rows
  rows="$(jq -r --arg month "$COST_MONTH" --argjson ops "$COST_WRITE_OPS" --arg label "$3" \
    --argjson pct_alert "$USAGE_ALERT_PERCENT" --argjson log_pct_alert "$LOG_CAP_ALERT_PERCENT" \
    --argjson inc_minutes "${ACTIONS_INCLUDED_MINUTES:-null}" --argjson inc_gb "${ACTIONS_INCLUDED_STORAGE_GB:-null}" \
    --argjson hours "$COST_HOURS" --argjson forecast_alert "${FORECAST_ALERT:-null}" \
    --arg read_at "$COST_READ_AT" --argjson now "$NOW_EPOCH" --argjson days "$EXPIRY_DAYS" \
    --argjson required "$REQUIRED_BUDGETS_JSON" --argjson anomaly "$ANOMALY_ALERT_JSON" \
    --argjson allowed "$ALLOWED_COLLABORATORS_JSON" --arg data_date "$COST_DATA_DATE" \
    "$COST_DEFS $2"' | map(tostring | gsub("[[:cntrl:]]"; " ")) | join("\u001f")' "$1" 2>/dev/null)" || return 1
  [[ -n "$rows" ]] || return 1
  mapfile -t -O "${#COST_ROWS[@]}" COST_ROWS <<<"$rows"
}

billing_read() {
  local out="$1" fixture="$2" path="$3" scope="${4:-${BILLING_SCOPE:-org}}" status=""
  LAST_ERR=""
  if [[ -n "$fixture" ]]; then
    cp "$fixture" "$out"
    LAST_ERR="$(body_error "$out")"
  elif ((! GH_BILLING_LIVE)); then
    return 3
  elif ! gh_present; then
    LAST_ERR="gh not installed"
    return 1
  elif [[ -z "$path" ]]; then
    return 3
  else
    gh_read "$out" api "$path"
  fi
  [[ -n "$LAST_ERR" ]] || return 0
  status="$(jq -r '.status // empty' "$out" 2>/dev/null)"
  billing_classify_error "$scope" "$LAST_ERR" "$status"
}

fetch_org_scan() {
  local out="$1" repo branch archived name files=0 skipped=0
  rest_paginate_array "$WORK/org-repos" "orgs/$COST_ORG/repos?per_page=100&type=all" || return 1
  rest_paginate_array "$WORK/org-admins" "orgs/$COST_ORG/members?role=admin&per_page=100" || return 1
  : >"$WORK/scan-repos"
  while IFS=$'\t' read -r repo branch archived; do
    jq -n --slurpfile repos "$WORK/org-repos" --arg r "$repo" \
      '$repos[0][] | select(.name == $r) | {name, visibility, archived, collaborators: [], workflows: []}' >"$WORK/scan-repo"
    if [[ "$archived" != true ]]; then
      rest_paginate_array "$WORK/collab" "repos/$COST_ORG/$repo/collaborators?affiliation=direct&per_page=100" || {
        LAST_ERR="$repo collaborators: $LAST_ERR"
        return 1
      }
      jq --slurpfile c "$WORK/collab" '.collaborators = [$c[0][].login]' "$WORK/scan-repo" >"$WORK/scan-repo.next" &&
        mv "$WORK/scan-repo.next" "$WORK/scan-repo"
      if gh_read "$WORK/wf-list" api "repos/$COST_ORG/$repo/contents/.github/workflows?ref=$(urlencode "$branch")"; then
        while IFS= read -r name; do
          if ((files >= WORKFLOW_READ_LIMIT)); then
            skipped=$((skipped + 1))
            continue
          fi
          gh_read "$WORK/wf" api -H "Accept: application/vnd.github.raw" \
            "repos/$COST_ORG/$repo/contents/.github/workflows/$(urlencode "$name")?ref=$(urlencode "$branch")" || {
            LAST_ERR="$repo $name: $LAST_ERR"
            return 1
          }
          files=$((files + 1))
          jq --arg p ".github/workflows/$name" --rawfile t "$WORK/wf" '.workflows += [{path: $p, text: $t}]' "$WORK/scan-repo" \
            >"$WORK/scan-repo.next" && mv "$WORK/scan-repo.next" "$WORK/scan-repo"
        done < <(jq -r '.[]? | select(.type == "file" and (.name | test("\\.ya?ml$"))) | .name' "$WORK/wf-list")
      elif [[ "$LAST_ERR" != *"HTTP 404"* ]]; then
        LAST_ERR="$repo workflows: $LAST_ERR"
        return 1
      fi
    fi
    cat "$WORK/scan-repo" >>"$WORK/scan-repos"
  done < <(jq -r '.[] | [.name, (.default_branch // "main"), (.archived | tostring)] | @tsv' "$WORK/org-repos")
  jq -n --slurpfile admins "$WORK/org-admins" --slurpfile repos "$WORK/scan-repos" --argjson partial "$skipped" \
    '{admins: [$admins[0][].login], repos: $repos, partial: $partial}' >"$out"
}

cost_unreadable() {
  local source="$1" reason="$2" label
  shift 2
  for label in "$@"; do
    cost_row UNREADABLE "$source" "$label" "$reason"
  done
}

cost_gh_unread_reason() {
  if [[ -n "$COST_ORG_ERR" ]]; then
    printf '%s; pass --org' "$COST_ORG_ERR"
  elif [[ -n "$COST_ENTERPRISE_ERR" && -z "$COST_ORG" ]]; then
    printf '%s; pass --enterprise or --org' "$COST_ENTERPRISE_ERR"
  elif [[ -z "$COST_ORG" ]]; then
    printf 'no org resolved; pass --org'
  else
    printf 'not read live in a fixture run; pass --org or the billing and org-scan fixtures'
  fi
}

cost_github() {
  local usage="$WORK/billing-usage.json" budgets="$WORK/billing-budgets.json" scan="$WORK/org-scan.json" rc scanned=0
  local billing_scope="${BILLING_SCOPE:-org}" usage_path="" budgets_path=""
  if [[ -z "$BILLING_USAGE_JSON$BILLING_BUDGETS_JSON$ORG_SCAN_JSON" ]] && ((! GH_COST_LIVE && ! GH_BILLING_LIVE)); then
    cost_unreadable GitHub "$(cost_gh_unread_reason)" "${USAGE_LABELS[@]}" budgets "${SCAN_LABELS[@]}"
    return
  fi
  if [[ -n "$ORG_SCAN_JSON" ]]; then
    cp "$ORG_SCAN_JSON" "$scan" && scanned=1
  elif ((GH_COST_LIVE)) && gh_present; then
    fetch_org_scan "$scan" && scanned=1
  elif ((GH_COST_LIVE)); then
    LAST_ERR="gh not installed; install gh"
  else
    LAST_ERR="$(cost_gh_unread_reason)"
  fi
  local scan_err="$LAST_ERR"
  usage_path="$(billing_api_path usage "year=${COST_MONTH:0:4}&month=$((10#${COST_MONTH:5:2}))" 2>/dev/null || true)"
  billing_read "$usage" "$BILLING_USAGE_JSON" "$usage_path" "$billing_scope"
  rc=$?
  case $rc in
    0)
      cost_jq "$usage" "$USAGE_JQ" "" || cost_row UNREADABLE GitHub "usage $COST_MONTH" "could not parse the billing usage"
      if ((scanned)); then
        jq -n --slurpfile u "$usage" --slurpfile s "$scan" '{usage: $u[0], repos: $s[0].repos}' >"$WORK/included.json"
      else
        jq -n --slurpfile u "$usage" '{usage: $u[0], repos: null}' >"$WORK/included.json"
      fi
      cost_jq "$WORK/included.json" "$INCLUDED_JQ" "" ||
        cost_unreadable GitHub "could not parse the billing usage" "${USAGE_LABELS[@]:1}"
      ;;
    1 | 2 | 4 | 5) cost_unreadable GitHub "$(billing_error_message "$rc" "$billing_scope" "$LAST_ERR")" "${USAGE_LABELS[@]}" ;;
    *) cost_unreadable GitHub "$(cost_gh_unread_reason)" "${USAGE_LABELS[@]}" ;;
  esac
  budgets_path="$(billing_api_path budgets "per_page=100" 2>/dev/null || true)"
  billing_read "$budgets" "$BILLING_BUDGETS_JSON" "$budgets_path" "$billing_scope"
  rc=$?
  case $rc in
    0)
      cost_jq "$budgets" "$BUDGETS_JQ" "" || cost_row UNREADABLE GitHub "budgets" "could not parse the billing budgets"
      jq -e '.has_next_page == true' "$budgets" >/dev/null 2>&1 &&
        COST_PARTIAL+=("GitHub budgets: more than one page; the rest were not read")
      ;;
    1 | 2 | 4 | 5) cost_row UNREADABLE GitHub "budgets" "$(billing_error_message "$rc" "$billing_scope" "$LAST_ERR")" ;;
    *) cost_row UNREADABLE GitHub "budgets" "$(cost_gh_unread_reason)" ;;
  esac
  if ! { ((scanned)) && cost_jq "$scan" "$SCAN_JQ" ""; }; then
    ((scanned)) && scan_err="could not parse the org scan"
    cost_unreadable GitHub "$scan_err" "${SCAN_LABELS[@]}"
  fi
}

az_read() {
  local out="$1" key="$2" rc
  shift 2
  LAST_ERR=""
  if [[ -n "$AZURE_JSON" ]]; then
    jq -e --arg k "$key" 'type == "object" and getpath($k | split("/")) != null' "$AZURE_JSON" >/dev/null 2>&1 || {
      LAST_ERR="no $key in --azure-json"
      return 1
    }
    jq --arg k "$key" 'getpath($k | split("/"))' "$AZURE_JSON" >"$out"
    return 0
  fi
  have az || {
    LAST_ERR="az not installed"
    return 1
  }
  : >"$ERR_FILE"
  WSLENV="${WSLENV:+$WSLENV:}AZURE_EXTENSION_USE_DYNAMIC_INSTALL" AZURE_EXTENSION_USE_DYNAMIC_INSTALL=no az "$@" "${AZ_SUB_ARGS[@]}" --only-show-errors -o json >"$out" 2>"$ERR_FILE" </dev/null
  rc=$?
  if ((rc != 0)); then
    LAST_ERR="$(grep -m1 -v '^[[:space:]]*$' "$ERR_FILE" 2>/dev/null)"
    LAST_ERR="${LAST_ERR#ERROR: }"
    [[ -n "$LAST_ERR" ]] || LAST_ERR="az exited $rc"
    return 1
  fi
}

az_check() {
  local key="$1" label="$2" prog="$3" out="$WORK/az-$1.json"
  shift 3
  if az_read "$out" "$key" "$@"; then
    cost_jq "$out" "$prog" "$label" && return
    LAST_ERR="could not parse the $key response"
  fi
  cost_row UNREADABLE Azure "$label" "$LAST_ERR"
}

az_unreadable() {
  cost_unreadable Azure "$1" "subscription${SUBSCRIPTION_ARG:+ $SUBSCRIPTION_ARG}" "${AZ_LABELS[@]}"
}

cost_query() {
  local out="$WORK/az-defenderCost.json" page=1 next prefix="${1%%\?*}?" lower path
  COST_QUERY_ERR=""
  az_read "$out" defenderCost rest --method post --url "$1" --body "$COST_QUERY_BODY" || {
    COST_QUERY_ERR="$LAST_ERR"
    return 1
  }
  cp "$out" "$WORK/az-cq-1.json"
  while next="$(jq -r '.properties.nextLink // empty' "$WORK/az-cq-$page.json" 2>/dev/null)" && [[ -n "$next" ]]; do
    lower="${next,,}"
    path="${lower%%\?*}"
    if [[ "$next" == *[![:ascii:]]* || "$lower" != "${prefix,,}"* || "${path#https://}" == *//* || "$path" == *..* ||
      "$lower" == *\\* || "$path" == *%2e* || "$path" == *%2f* || "$lower" == *[[:cntrl:]]* ]]; then
      COST_QUERY_ERR="the cost query's next page is not the query endpoint; it was not read"
      return 1
    fi
    if ((page >= AZ_QUERY_PAGE_LIMIT)); then
      COST_PARTIAL+=("Azure cost query: the read reached its $AZ_QUERY_PAGE_LIMIT-page cap; the rest were not read")
      return 0
    fi
    page=$((page + 1))
    az_read "$WORK/az-cq-$page.json" "defenderCost_$page" rest --method post --url "$next" --body "$COST_QUERY_BODY" || {
      COST_QUERY_ERR="page $page: $LAST_ERR"
      return 1
    }
    if ! jq -s '.[1].properties.rows as $r | if ($r | type) != "array" then error("rows") else .[0] | .properties.rows += $r end' \
      "$out" "$WORK/az-cq-$page.json" >"$out.next" 2>/dev/null; then
      COST_QUERY_ERR="could not parse the defenderCost response"
      return 1
    fi
    mv "$out.next" "$out"
  done
}

cost_azure() {
  local acct="$WORK/az-account.json" ws_file="$WORK/az-workspaces.json" sub arm id
  if [[ -z "$AZURE_JSON" ]] && ((! AZ_COST_LIVE)); then
    az_unreadable "not read live in a fixture run; pass --subscription or --azure-json"
    return
  fi
  if [[ -z "$AZURE_JSON" ]] && ! have az; then
    az_unreadable "az not installed; install az"
    return
  fi
  if ! az_read "$acct" account account show || ! sub="$(jq -r '.id // empty' "$acct" 2>/dev/null)" || [[ -z "$sub" ]]; then
    LAST_ERR="${LAST_ERR:-account show named no subscription id}"
    [[ "$LAST_ERR" == *"az login"* ]] || LAST_ERR="$LAST_ERR; run az login"
    az_unreadable "$LAST_ERR"
    return
  fi
  AZ_SUB_ARGS=(--subscription "$sub")
  arm="https://management.azure.com/subscriptions/$sub/providers"
  cost_row INFO Azure "subscription" "$(jq -r '"\(.name // .id) (\(.state // "state unknown"))"' "$acct")"
  if cost_query "$arm/Microsoft.CostManagement/query?api-version=2023-11-01"; then
    COST_DATA_DATE="$(jq -r '
      (.properties.columns | map(.name | ascii_downcase) | index("usagedate")) as $i
      | if $i == null then "usage data date unread"
        elif (.properties.rows | length) == 0 then "no usage rows this month"
        else ([.properties.rows[] | .[$i] | numbers] | max) as $d
          | if $d == null then "usage data date unread"
            else ($d | tostring) as $s | "usage data through \($s[0:4])-\($s[4:6])-\($s[6:8])" end
        end' "$WORK/az-defenderCost.json" 2>/dev/null)" || COST_DATA_DATE="usage data date unread"
  fi
  az_check budgets "budgets" "$AZ_BUDGETS_JQ" rest --method get --url "$arm/Microsoft.Consumption/budgets?api-version=2024-08-01"
  if az_read "$WORK/az-actions.json" scheduledActions rest --method get \
    --url "$arm/Microsoft.CostManagement/scheduledActions?api-version=2023-11-01"; then
    if ! jq -n --slurpfile b "$WORK/az-budgets.json" --slurpfile a "$WORK/az-actions.json" '{budgets: $b[0], actions: $a[0]}' \
      >"$WORK/az-alerts.json" 2>/dev/null || ! cost_jq "$WORK/az-alerts.json" "$ALERTS_JQ" ""; then
      cost_row UNREADABLE Azure "budget and anomaly alerts" "could not parse the budgets or scheduled actions"
    fi
  else
    cost_row UNREADABLE Azure "budget and anomaly alerts" "$LAST_ERR"
  fi
  az_check pricings "Defender plans" "$PRICINGS_JQ" security pricing list
  if [[ -n "$COST_QUERY_ERR" ]]; then
    cost_row UNREADABLE Azure "Defender charges, month to date" "$COST_QUERY_ERR"
  elif ! cost_jq "$WORK/az-defenderCost.json" "$CHARGES_JQ" "Defender charges, month to date"; then
    cost_row UNREADABLE Azure "Defender charges, month to date" "could not parse the defenderCost response"
  fi
  if ! az_read "$ws_file" workspaces monitor log-analytics workspace list; then
    cost_row UNREADABLE Azure "Log Analytics" "$LAST_ERR"
  elif ! jq -e 'type == "array"' "$ws_file" >/dev/null 2>&1; then
    cost_row UNREADABLE Azure "Log Analytics" "could not parse the workspaces response"
  elif jq -e 'length == 0' "$ws_file" >/dev/null; then
    cost_row INFO Azure "Log Analytics" "no workspaces on this subscription"
  else
    while IFS= read -r id; do
      LAST_ERR=""
      [[ "$id" =~ ^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$ ]] || LAST_ERR="workspace customerId is not a GUID"
      if [[ -n "$LAST_ERR" ]] ||
        ! az_read "$WORK/az-la.json" "laUsage/$id" rest --method post --url "https://api.loganalytics.azure.com/v1/workspaces/$id/query" \
          --resource https://api.loganalytics.io --body "$(jq -cn --arg q "$LA_PEAK_QUERY" '{query: $q}')" ||
        ! jq -n --slurpfile w "$ws_file" --slurpfile r "$WORK/az-la.json" --arg id "$id" \
          '{ws: ($w[0][] | select(.customerId == $id)),
            rows: ($r[0] | if .error != null then error("partial") else .tables[0] end
              | [.columns[].name] as $n | .rows | map([$n, .] | transpose | map({(.[0]): .[1]}) | add))}' \
          >"$WORK/az-la-one.json" 2>/dev/null ||
        ! cost_jq "$WORK/az-la-one.json" "$LA_JQ" ""; then
        [[ -n "$LAST_ERR" ]] ||
          LAST_ERR="$(jq -r '(.error.code? // empty) | "the Log Analytics query returned \(.)"' "$WORK/az-la.json" 2>/dev/null)"
        [[ -n "$LAST_ERR" ]] || LAST_ERR="could not parse the Log Analytics response"
        cost_row UNREADABLE Azure "Log Analytics $(jq -r --arg id "$id" '.[] | select(.customerId == $id) | .name' "$ws_file")" "$LAST_ERR"
      fi
    done < <(jq -r '.[] | .customerId // "missing-id"' "$ws_file")
  fi
  az_check activity "activity, last 24h" "$ACTIVITY_JQ" monitor activity-log list --offset 1d --max-events "$AZ_ACTIVITY_LIMIT"
  jq -e --argjson n "$AZ_ACTIVITY_LIMIT" 'type == "array" and length >= $n' "$WORK/az-activity.json" >/dev/null 2>&1 &&
    COST_PARTIAL+=("Azure activity: the read reached its $AZ_ACTIVITY_LIMIT-event cap; a write past it is not shown")
  az_check secureScores "secure score" "$SCORES_JQ" security secure-scores list
  az_check advisorSecurity "Advisor security" "$ADVISOR_JQ" advisor recommendation list --category Security
  az_check advisorCost "Advisor cost" "$ADVISOR_JQ" advisor recommendation list --category Cost
}

print_cost() {
  local row status source label detail unread=0 line
  echo "== Cost (GitHub and Azure: charges, included usage, budgets and alerts, secret triggers, posture) =="
  if ((${#COST_SETTING_LAYERS[@]})); then
    line="${COST_SETTING_LAYERS[*]}"
    echo "  settings: ${line//[[:cntrl:]]/ }"
  else
    echo "  settings: defaults (no morning_brief cost key in work-items.yaml or work-items.local.yaml)"
  fi
  cost_github
  cost_azure
  for row in "${COST_ROWS[@]}"; do
    IFS=$'\x1f' read -r status source label detail <<<"$row"
    if [[ "$status" == UNREADABLE ]]; then unread=$((unread + 1)); else COST_HAS_DATA=1; fi
    printf '  %-10s %s\n' "$status" "$source${label:+ $label}: $detail"
  done
  for line in "${COST_PARTIAL[@]}"; do
    echo "  PARTIAL: $line"
  done
  if ((unread > 0)); then
    UNREADABLE=$((UNREADABLE + 1))
    UNREADABLE_NAMES+=("cost")
    COST_LOST=1
  fi
  echo
}

print_queues >"$WORK/s1"
print_stuck >"$WORK/s1b"
print_merge_ready >"$WORK/s2"
print_decisions >"$WORK/s3"
print_telemetry >"$WORK/s4"
print_stranded >"$WORK/s5"
print_landed >"$WORK/s5b"
print_agent_decided >"$WORK/s5c"
print_lanes >"$WORK/s6"
print_touches >"$WORK/s6b"
print_cost >"$WORK/s7"

printf 'Morning brief — %s — %s\n' "${REPO:-<fixtures>}" "$(utc_stamp "$NOW_EPOCH")"
[[ "$REPO_SOURCE" == "git remote" ]] && echo "  repo resolved from the git origin remote (gh repo view unavailable)"
[[ "$TRANSPORT" == "rest" ]] && echo "  transport: REST (this session does not serve the gh GraphQL queries)"
if ((UNREADABLE > 0)); then
  echo "  $UNREADABLE of $SECTIONS_TOTAL sections unreadable: ${UNREADABLE_NAMES[*]}"
fi
echo
cat "$WORK/s1" "$WORK/s1b" "$WORK/s2" "$WORK/s3" "$WORK/s4" "$WORK/s5" "$WORK/s5b" "$WORK/s5c" "$WORK/s6" "$WORK/s6b" "$WORK/s7"

if ((UNREADABLE - COST_LOST >= SECTIONS_TOTAL - 1 && ! COST_HAS_DATA)); then
  exit 5
elif ((UNREADABLE > 0)); then
  exit 6
fi
exit 0
